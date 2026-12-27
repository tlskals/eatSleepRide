// 로컬 Firestore 에뮬레이터에서만 실행 (firebase emulators:exec --only firestore --project demo-apply "node functions/match_apply.emulator.test.js")
if (!process.env.FIRESTORE_EMULATOR_HOST) throw new Error("에뮬레이터에서만 실행할 수 있어요");
const assert = require("assert");
const admin = require("firebase-admin");
const { FieldValue, Timestamp } = require("firebase-admin/firestore");
const PID = process.env.GCLOUD_PROJECT;
admin.initializeApp({ projectId: PID });
const db = admin.firestore();
const lib = require("./match_apply");
const svc = lib.create({ db, FieldValue, Timestamp, logger: console });
const E = lib.DEFAULT_EVENT;
const users = db.collection("match_applications").doc(E.id).collection("users");

const b64 = (o) => Buffer.from(JSON.stringify(o)).toString("base64url");
const token = (uid) => `${b64({ alg: "none" })}.${b64({ sub: uid, user_id: uid, iss: `https://securetoken.google.com/${PID}`, aud: PID, iat: 1, exp: 9999999999 })}.`;
const enc = (v) => typeof v === "boolean" ? { booleanValue: v } : Array.isArray(v) ? { arrayValue: { values: v.map(enc) } } : { stringValue: v };
const base = `projects/${PID}/databases/(default)/documents`;
const url = `http://${process.env.FIRESTORE_EMULATOR_HOST}/v1/${base}`;
const call = async (uid, path, body, method = "POST") => (await fetch(url + path, { method, headers: { Authorization: `Bearer ${token(uid)}` }, body: body && JSON.stringify(body) })).status;
const write = (as, uid, data) => call(as, ":commit", { writes: [{
  update: { name: `${base}/match_applications/${E.id}/users/${uid}`, fields: Object.fromEntries(Object.entries(data).map(([k, v]) => [k, enc(v)])) },
  updateTransforms: ["createdAt", "updatedAt"].map((fieldPath) => ({ fieldPath, setToServerValue: "REQUEST_TIME" })),
}] });
const app = (uid, o = {}) => ({ uid, nickname: `닉${uid}`, gender: "남자", ageGroup: "20대", days: E.days, resorts: ["vivaldi"], timeSlot: "any", pref: "any", flexible: false, ...o });

(async () => {
  // ---- 보안 규칙 ----
  const ok = async (p, m) => assert.equal(await p, 200, m);
  const no = async (p, m) => assert.equal(await p, 403, m);
  await ok(write("a", "a", app("a", { pref: "opposite" })), "본인 신청");
  await ok(write("a", "a", app("a", { pref: "opposite", days: [E.days[0]] })), "대기 중 수정");
  await no(write("b", "a", app("a")), "남의 신청서");
  await no(write("b", "b", app("b", { resorts: ["1", "2", "3", "4"] })), "스키장 4곳");
  await no(write("b", "b", app("b", { ageGroup: "10대" })), "10대");
  await no(write("b", "b", { ...app("b"), postId: "x" }), "허용 안 된 항목");
  await ok(call("a", `/match_applications/${E.id}/users/a`, null, "GET"), "내 신청서 읽기");
  await no(call("b", `/match_applications/${E.id}/users/a`, null, "GET"), "남의 신청서 읽기");
  await no(call("b", `/match_applications/${E.id}/users`, null, "GET"), "신청자 목록");

  // ---- 1차 매칭 (12/31) ----
  const D = E.days;
  const result = async (u, d) => (await users.doc(u).collection("results").doc(d).get()).data();
  await ok(write("a", "a", app("a", { pref: "opposite" })));
  await ok(write("b", "b", app("b", { gender: "여자", pref: "opposite" })));
  await ok(write("c", "c", app("c", { ageGroup: "30대" })));                       // 짝 없음, 다음 날도 신청
  await ok(write("d", "d", app("d", { ageGroup: "40대", days: [D[0]] })));         // 짝 없음, 하루만
  for (const u of ["e", "f"]) await ok(write(u, u, app(u, { ageGroup: "40대", resorts: ["jisan"] })));   // 차단 관계
  for (const u of ["g", "h", "i"]) await ok(write(u, u, app(u, { ageGroup: "30대", resorts: ["high1"], flexible: true, pref: "opposite", days: [D[0]] }))); // 3명 그룹
  await ok(write("z", "z", app("z", { ageGroup: "30대" })));                       // 정지된 회원
  await ok(write("y", "y", app("y", { ageGroup: "30대", days: [D[1]] })));         // 둘째 날만
  for (const u of "abcdefghiyzx") await db.doc(`users/${u}`).set({ nickname: `본명${u}`, blockedUsers: u === "e" ? ["본명f"] : [], ...(u === "z" ? { isPermanentlyBanned: true } : {}) });
  await svc.updateCount(E.id);
  assert.equal((await db.doc("app_config/match_apply_count").get()).data().count, 11);

  const s = await svc.runRound(E, 0, Date.parse(E.rounds[0]));
  assert.equal(s.rooms, 2);
  assert.equal(s.matched, 5);
  assert.equal(await svc.runRound(E, 0, Date.parse(E.rounds[0])), null, "같은 회차를 두 번 돌리지 않음");
  const a1 = await result("a", D[0]);
  assert.equal(a1.postId, (await result("b", D[0])).postId);
  assert.equal((await result("c", D[0])).status, "unmatched");
  assert.equal((await result("e", D[0])).status, "unmatched");
  assert.equal(await result("y", D[0]), undefined, "고르지 않은 날은 결과 없음");
  const room = (await db.doc(`gatherings/${(await result("g", D[0])).postId}`).get()).data();
  assert.equal(room.participantUids.length, 3);
  assert.equal(room.currentMembers, room.maxMembers + 1);
  assert.equal(lib.kstDay(room.targetDate.toMillis()), D[2], "이벤트 끝까지 대화방 유지");
  const noti = async () => (await db.collection("notifications").get()).docs.map((d) => [d.data().title, d.data().targetUids.sort().join("")]);
  console.log(await noti());
  await ok(call("a", `/match_applications/${E.id}/users/a/results/${D[0]}`, null, "GET"), "내 결과 읽기");
  await no(call("c", `/match_applications/${E.id}/users/a/results/${D[0]}`, null, "GET"), "남의 결과 읽기");
  await no(call("a", `/match_applications/${E.id}/users/a/results/${D[1]}`, { fields: {} }, "PATCH"), "결과 직접 쓰기");
  await ok(call("a", `/gatherings/${a1.postId}/messages`, null, "GET"), "내 대화방 읽기");
  await no(call("c", `/gatherings/${a1.postId}/messages`, null, "GET"), "남의 대화방 읽기");

  // ---- 재매칭 (12/30 밤 11시) ----
  // a가 '다른 사람 찾기', b는 혼자 남음 → 늦게 온 p(여)·q(남)와 새로 매칭. g는 못 가서 나감 → 다시 매칭하지 않음
  const leave = async (u, postId) => {
    const ref = db.doc(`gatherings/${postId}`);
    const uids = (await ref.get()).data().participantUids.filter((x) => x !== u);
    await ref.update({ participantUids: uids, currentMembers: uids.length });
  };
  await leave("a", a1.postId);
  await ok(write("a", "a", app("a", { pref: "opposite", rematch: [D[0]] })), "다른 사람 찾기");
  const g1 = (await result("g", D[0])).postId;
  await leave("g", g1);
  for (const u of "pq") await db.doc(`users/${u}`).set({ nickname: `본명${u}` });
  await ok(write("p", "p", app("p", { gender: "여자", pref: "opposite", days: [D[0]] })));
  await ok(write("q", "q", app("q", { pref: "opposite", days: [D[0]] })));
  await svc.runRound(E, 1, Date.parse(E.rounds[1]));
  const a1b = await result("a", D[0]);
  assert.equal(a1b.postId, (await result("p", D[0])).postId, "새 사람과 재매칭");
  assert.equal((await result("b", D[0])).postId, (await result("q", D[0])).postId, "혼자 남은 사람도 재매칭");
  assert((await db.doc(`gatherings/${a1.postId}`).get()).data().closedAt, "빈 방 종료");
  assert.equal((await result("g", D[0])).postId, g1, "못 간다고 나간 사람은 그대로");
  assert.equal((await result("h", D[0])).postId, g1, "두 명 남은 방은 그대로");

  // ---- 1/1: a·b는 다른 날이라 새 사람이 없으면 다시 만남, c는 y와, f는 신청 취소 ----
  await ok(call("f", `/match_applications/${E.id}/users/f`, null, "DELETE"), "남은 날 그만하기");
  const s2 = await svc.runRound(E, 2, Date.parse(E.rounds[2]));
  assert.equal(s2.rooms, 2);
  const a2 = await result("a", D[1]);
  assert.equal(a2.postId, (await result("b", D[1])).postId);
  assert.equal((await result("c", D[1])).postId, (await result("y", D[1])).postId);
  assert.equal(await result("f", D[1]), undefined);
  // a가 나가고 둘 다 새 짝이 없으면 '못 찾음'. 헤어진 둘을 다시 묶지 않음
  await leave("a", a2.postId);
  await ok(write("a", "a", app("a", { pref: "opposite", rematch: [D[1]] })));
  await svc.runRound(E, 3, Date.parse(E.rounds[3]));
  assert.equal((await result("a", D[1])).status, "unmatched");
  assert.equal((await result("b", D[1])).status, "unmatched");

  // ---- 1/2: 새로 온 x(여)와 a가 만나고, 마지막 회차가 끝나면 신청서 삭제 ----
  await ok(write("x", "x", app("x", { gender: "여자", pref: "opposite", days: [D[2]] })));
  await svc.runRound(E, 4, Date.parse(E.rounds[4]));
  assert.equal((await result("a", D[2])).postId, (await result("x", D[2])).postId, "새로운 사람 우선");
  assert((await users.get()).size > 0);
  await svc.runRound(E, 5, Date.parse(E.rounds[5]));
  assert.equal((await result("b", D[2])).status, "unmatched");
  assert.equal((await users.get()).size, 0, "신청서 삭제");
  assert.equal((await result("a", D[0])).postId, a1b.postId, "결과는 유지");
  console.log(await noti());
  console.log("emulator ok");
  process.exit(0);
})().catch((e) => { console.error(e); process.exit(1); });
