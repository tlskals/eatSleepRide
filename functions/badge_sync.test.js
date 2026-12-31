// 뱃지·칭호 동기화를 메모리 DB로 검증: node functions/badge_sync.test.js
const assert = require("node:assert");
const { create, badgeFields, badgeChanged } = require("./badge_sync");
const { fakeDb } = require("./fake_db");

assert.deepStrictEqual([0, 49, 50, 149, 150, 300, 5000, undefined].map((p) => badgeFields({ snowPoints: p }).snowTier), [0, 0, 1, 1, 2, 3, 3, 0]);
assert.strictEqual(badgeFields({ titleBadge: "<나쁜 값>" }).title, "");
assert.strictEqual(badgeChanged({ snowPoints: 60 }, { snowPoints: 90 }), false);
assert.strictEqual(badgeChanged(undefined, { snowPoints: 50 }), true);
assert.strictEqual(badgeChanged({ titleBadge: "teach_1" }, { titleBadge: "" }), true);

(async () => {
  const db = fakeDb(), run = create({ db });
  await db.collection("users").doc("a").set({ snowPoints: 160, titleBadge: "teach_1", email: "x@x" });
  await db.collection("ride_counts").doc("a").set({ count: 3, pointRank: 1 });
  assert.strictEqual(await run("a"), true);
  assert.deepStrictEqual(db.store.get("ride_counts/a"), { count: 3, pointRank: 1, snowTier: 2, title: "teach_1", badgesHidden: false });
  assert.strictEqual(await run("a"), false, "바뀐 게 없으면 쓰지 않음");
  await db.collection("users").doc("a").set({ snowPoints: 160, titleBadge: "" });
  await run("a");
  assert.strictEqual(db.store.get("ride_counts/a").title, "");
  await db.collection("users").doc("a").set({ snowPoints: 160, titleBadge: "teach_1", badgesHidden: true });
  await run("a");
  assert.deepStrictEqual(db.store.get("ride_counts/a"), { count: 3, pointRank: 1, snowTier: 0, title: "", badgesHidden: true }, "숨기면 칭호와 단계를 비움");
  await db.collection("users").doc("a").set({ snowPoints: 160, titleBadge: "teach_1", badgesHidden: false });
  await run("a");
  assert.deepStrictEqual(db.store.get("ride_counts/a"), { count: 3, pointRank: 1, snowTier: 2, title: "teach_1", badgesHidden: false }, "다시 켜면 돌아옴");
  assert.strictEqual(await run("gone"), false);
  assert(!db.store.has("ride_counts/gone"), "탈퇴한 회원은 만들지 않음");
  console.log("badge_sync ok");
})().catch((e) => { console.error(e); process.exit(1); });
