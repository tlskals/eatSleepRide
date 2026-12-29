// 상시 매칭 회차 전체를 메모리 DB로 검증: node functions/match_daily_round.test.js
const assert = require("assert");
const lib = require("./match_apply");

/** 매칭 코드가 쓰는 기능만 흉내 낸 Firestore */
function fakeDb() {
  const store = new Map();
  let clock = 0;
  const snap = (ref) => {
    const e = store.get(ref.path);
    return { id: ref.id, ref, exists: !!e, updateTime: e?.t, data: () => (e ? { ...e.v } : undefined) };
  };
  const doc = (path) => {
    const ref = {
      path, id: path.split("/").pop(),
      collection: (n) => col(`${path}/${n}`),
      get: async () => snap(ref),
      set: async (v) => void store.set(path, { v: { ...v }, t: ++clock }),
      update: async (v) => void store.set(path, { v: { ...store.get(path).v, ...v }, t: ++clock }),
      delete: async (pre) => {
        if (pre && store.get(path)?.t !== pre.lastUpdateTime) throw new Error("precondition");
        store.delete(path);
      },
    };
    ref.parent = { get parent() { return doc(path.split("/").slice(0, -2).join("/")); } };
    return ref;
  };
  const col = (path, test = () => true) => ({
    doc: (id) => doc(`${path}/${id}`),
    where: (f, op, v) => col(path, (d) => (op === "array-contains" ? (d[f] || []).includes(v) : d[f] === v)),
    get: async () => {
      const docs = [...store.keys()]
        .filter((k) => k.startsWith(`${path}/`) && !k.slice(path.length + 1).includes("/") && test(store.get(k).v))
        .map((k) => snap(doc(k)));
      return { docs, empty: !docs.length };
    },
  });
  const getAll = async (...refs) => refs.map(snap);
  const batch = () => {
    const ops = [];
    const add = (m) => (ref, v) => void ops.push(() => ref[m](v));
    return { set: add("set"), update: add("update"), delete: add("delete"), commit: async () => { for (const o of ops) await o(); } };
  };
  return { store, collection: (n) => col(n), getAll, batch, runTransaction: async (fn) => { const b = batch(); const r = await fn({ ...b, getAll }); await b.commit(); return r; } };
}

const Timestamp = { now: () => new Date(), fromMillis: (ms) => new Date(ms) };
const at = (s) => Date.parse(`${s}+09:00`);
const DAY = "2027-01-05";
const LATER = "2027-01-06";

(async () => {
  const db = fakeDb();
  const svc = lib.create({ db, Timestamp, FieldValue: { serverTimestamp: () => new Date() }, logger: { info() {} } });
  const users = db.collection("match_applications").doc("daily").collection("users");
  const apply = async (uid, o = {}) => {
    await db.collection("users").doc(uid).set({ nickname: uid });
    await users.doc(uid).set({ uid, nickname: uid, discipline: "스노보드", level: "중급", ageGroup: "30대", days: [DAY], resorts: ["vivaldi"],
      timeSlot: "any", wantDiscipline: "any", wantLevels: [], wantAges: [], partySize: 0, flexible: true, updatedAt: new Date(), ...o });
  };
  const result = async (u, d = DAY) => (await users.doc(u).collection("results").doc(d).get()).data();
  const has = async (u) => (await users.doc(u).get()).exists;
  const notis = () => [...db.store].filter(([k]) => k.startsWith("notifications/")).map(([, e]) => e.v);

  for (const u of ["a", "b", "c"]) await apply(u, { partySize: 3 });
  await apply("d", { resorts: ["jisan"], days: [DAY, LATER] }); // 짝 없음, 다른 날도 신청
  await apply("e", { resorts: ["high1"] });                     // 짝 없음, 하루만

  const night8 = at("2027-01-04T20:00:03");
  let s = await svc.runRound(lib.dailyEvent(night8), 0, night8);
  assert.deepEqual([s.day, s.rooms, s.matched, s.unmatched], [DAY, 1, 3, 2]);
  assert.equal(await svc.runRound(lib.dailyEvent(night8), 0, night8), null, "같은 회차를 두 번 돌리지 않음");
  const { postId } = await result("a");
  const room = db.store.get(`gatherings/${postId}`).v;
  assert.equal(room.participantUids.length, 3);
  assert.equal(room.targetDate.getTime(), at(`${DAY}T00:00:00`), "타는 날까지만 대화방 유지");
  assert(room.purpose.includes("랜덤"), "모집글 목록에 나오지 않음");
  assert.equal(notis().filter((n) => n.postId === "match_daily").length, 1);
  assert(await has("e"), "10시 회차 전에는 신청서 유지");

  // 10시 전에 늦게 신청한 사람과 이어짐
  await apply("f", { resorts: ["high1"] });
  const night10 = at("2027-01-04T22:00:03");
  s = await svc.runRound(lib.dailyEvent(night10), 1, night10);
  assert.deepEqual([s.rooms, s.matched, s.unmatched], [1, 2, 1]);
  assert.equal((await result("d")).status, "unmatched");
  assert.deepEqual(await Promise.all(["a", "e", "f"].map(has)), [false, false, false], "끝난 신청서는 삭제");
  assert(await has("d"), "남은 날이 있으면 유지");
  assert.equal((await result("a")).postId, postId, "결과는 남음");

  // 다음 날 회차는 별도로 진행
  await apply("a", { days: [LATER], resorts: ["jisan"] });
  const next = at("2027-01-05T20:00:03");
  s = await svc.runRound(lib.dailyEvent(next), 0, next);
  assert.deepEqual([s.day, s.rooms, s.matched], [LATER, 1, 2]);
  assert.notEqual((await result("a", LATER)).postId, postId);
  console.log("ok");
})().catch((e) => { console.error(e); process.exit(1); });
