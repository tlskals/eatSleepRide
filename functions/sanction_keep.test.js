// 탈퇴 후 재가입 제재 유지를 메모리 DB로 검증: node functions/sanction_keep.test.js
const assert = require("assert");
const lib = require("./sanction_keep");
const { fakeDb } = require("./fake_db");

const Timestamp = { fromMillis: (ms) => new Date(ms) };
const NOW = Date.parse("2027-01-05T12:00:00+09:00");
const DAY = 24 * 3600 * 1000;
const auth = (providerId, uid) => ({ providerData: [{ providerId, uid }] });

(async () => {
  const db = fakeDb();
  const svc = lib.create({ db, Timestamp });
  const users = db.collection("users");
  const user = async (u) => (await users.doc(u).get()).data();
  const kept = () => [...db.store.keys()].filter((k) => k.startsWith("sanction_keep/"));
  const report = (id, targetUid) => db.collection("reports").doc(id).set({ targetUid, category: "no_show" });

  // 문제없는 회원은 아무 기록도 남기지 않음
  assert.equal(await svc.saveOnWithdrawal("clean", { nickname: "깨끗", sanctionCount: 0 }, auth("google.com", "g0"), NOW), false);
  assert.equal(kept().length, 0);

  // 구글: 재가입하면 uid 가 바뀌어도 이어짐
  const until = new Date(NOW + 2 * DAY);
  await report("r1", "old");
  await svc.saveOnWithdrawal("old", { nickname: "비밀닉", email: "x@y.z", sanctionCount: 2, sanctionUntil: until, isPermanentlyBanned: false, sanctionReason: "노쇼 (2차 제재)" }, auth("google.com", "g1"), NOW);
  assert(![...db.store].some(([k, v]) => k.startsWith("sanction_keep/") && /비밀닉|x@y|g1/.test(k + JSON.stringify(v))), "닉네임·이메일·원래 식별값은 남지 않음");
  // 탈퇴를 다시 시도해도 제재 값이 지워지지 않음
  await svc.saveOnWithdrawal("old", undefined, null, NOW);

  await users.doc("other").set({ nickname: "남" });
  assert.equal(await svc.restoreOnSignup("other", auth("google.com", "g2"), NOW), null, "다른 사람에게는 적용되지 않음");
  await users.doc("new").set({ nickname: "새닉" });
  await svc.restoreOnSignup("new", auth("google.com", "g1"), NOW);
  const n = await user("new");
  assert.deepEqual([n.nickname, n.sanctionCount, n.sanctionUntil, n.isPermanentlyBanned], ["새닉", 2, until, false]);
  assert.equal(db.store.get("reports/r1").targetUid, "new", "받은 신고도 이어짐");
  assert.equal(kept().length, 0, "옮긴 뒤 기록 삭제");
  assert.equal(await svc.restoreOnSignup("new", auth("google.com", "g1"), NOW), null, "두 번 실행돼도 안전");

  // 카카오: uid 가 그대로, 제재 전 신고만 받은 경우
  await report("r2", "kakao_1");
  await svc.saveOnWithdrawal("kakao_1", { sanctionCount: 0 }, { providerData: [] }, NOW);
  await users.doc("kakao_1").set({ nickname: "다시" });
  assert.deepEqual(await svc.restoreOnSignup("kakao_1", { providerData: [] }, NOW), {});
  assert.deepEqual(await user("kakao_1"), { nickname: "다시" });
  assert.equal(db.store.get("reports/r2").targetUid, "kakao_1");

  // 영구 정지, 1년 뒤 삭제
  await svc.saveOnWithdrawal("ban", { sanctionCount: 4, sanctionUntil: null, isPermanentlyBanned: true }, auth("apple.com", "a1"), NOW);
  assert.equal(await svc.deleteExpired(NOW + 364 * DAY), 0);
  await users.doc("late").set({});
  assert.equal(await svc.restoreOnSignup("late", auth("apple.com", "a1"), NOW + 366 * DAY), null);
  assert.equal(await svc.deleteExpired(NOW + 366 * DAY), 2);
  assert.equal(kept().length, 0);
  console.log("sanction_keep ok");
})().catch((e) => { console.error(e); process.exit(1); });
