// 닉네임 동기화·공개 기본값 정리를 메모리 DB로 검증: node functions/nickname_sync.test.js
const assert = require("assert");
const { create } = require("./nickname_sync");
const { hideAll } = require("./profile_default");
const { fakeDb } = require("./fake_db");

(async () => {
  const db = fakeDb();
  const set = (p, v) => { const [c, i, c2, i2] = p.split("/"); const r = db.collection(c).doc(i); return (c2 ? r.collection(c2).doc(i2) : r).set(v); };
  const g = (id) => db.store.get(`gatherings/${id}`);
  await set("users/u", { nickname: "나도타자" });
  const base = { participantUids: ["op", "u"], participantNames: ["같이타요", "한결"], authorUid: "op", authorName: "같이타요", isAnonymous: false, lastMessageSender: "한결" };
  await set("gatherings/oper", { ...base, purpose: "운영자 메시지", isAnonymous: true });
  await set("gatherings/mine", { ...base, purpose: "같이타요", authorUid: "u", authorName: "한결", participantUids: ["u", "x"], participantNames: ["한결", "한결"], lastMessageSender: "같이타요" });
  await set("gatherings/anon", { ...base, purpose: "같이타요", isAnonymous: true, participantNames: ["익명의라이더 A", "익명의라이더 B"] });
  await set("gatherings/match", { ...base, purpose: "이벤트 랜덤 2인 매칭", participantNames: ["가", "별명"] });
  await set("gatherings/apply", { ...base, purpose: "같이타요", participantUids: ["op"], participantNames: ["같이타요"], pendingApplicationCount: 1 });
  await set("gatherings/apply/applications/u", { applicantName: "한결", status: "pending" });
  const svc = create({ db });
  assert.deepStrictEqual(await svc.syncNickname("u"), { rooms: 2, applications: 1 });
  assert.deepStrictEqual(g("oper").participantNames, ["같이타요", "나도타자"]);
  assert.deepStrictEqual([g("oper").lastMessageSender, g("oper").authorName], ["나도타자", "같이타요"]);
  assert.deepStrictEqual([g("mine").participantNames, g("mine").authorName, g("mine").lastMessageSender], [["나도타자", "한결"], "나도타자", "같이타요"], "이름이 같은 다른 사람은 그대로");
  assert.deepStrictEqual(g("anon").participantNames, ["익명의라이더 A", "익명의라이더 B"]);
  assert.deepStrictEqual(g("match").participantNames, ["가", "별명"], "매칭방 별명은 그대로");
  assert.strictEqual(db.store.get("gatherings/apply/applications/u").applicantName, "나도타자");
  assert.deepStrictEqual(await svc.syncNickname("u"), { rooms: 0, applications: 0 }, "다시 실행해도 그대로");

  await set("users/v", { nickname: "v", profilePublic: true });
  await set("public_profiles/v", { isPublic: true, ageGroup: "30대", photoUrl: "p" });
  const gone = undefined;
  await hideAll({ db, FieldValue: { delete: () => gone } });
  assert.strictEqual(db.store.get("users/u").profilePublic, false, "값이 없던 회원도 비공개");
  assert.strictEqual(db.store.get("users/v").profilePublic, false);
  const card = db.store.get("public_profiles/v");
  assert.deepStrictEqual([card.isPublic, card.ageGroup, card.photoUrl], [false, undefined, "p"]);
  console.log("nickname_sync ok");
})().catch((e) => { console.error(e); process.exit(1); });
