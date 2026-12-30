const assert = require("node:assert");
const { buildRanking, rideActivity, create } = require("./powder_ranking");
const { fakeDb } = require("./fake_db");

const r = buildRanking([
  { nickname: "나", snowPoints: 100 },
  { nickname: "공개", snowPoints: 300, rankingNamePublic: true, email: "x@x" },
  { nickname: "정지", snowPoints: 900, isPermanentlyBanned: true },
  { nickname: "동점", snowPoints: 100, rankingNamePublic: true },
  { nickname: "다음", snowPoints: 50, rankingNamePublic: "yes" },
  { nickname: "없음" }, { nickname: "영", snowPoints: 0 }, { nickname: "글자", snowPoints: "999" },
]);
assert.deepStrictEqual(r.map(({ uid, ...x }) => x), [
  { rank: 1, points: 300, name: "공개" },
  { rank: 2, points: 100, name: "" }, // 기본은 이름 숨김
  { rank: 2, points: 100, name: "동점" },
  { rank: 4, points: 50, name: "" },
]);
assert.strictEqual(buildRanking(Array.from({ length: 80 }, (_, i) => ({ snowPoints: i + 1 }))).length, 50);

assert.deepStrictEqual(rideActivity({ count: 6, postCount: 4, matchCount: 1 }), { post: 3, newbie: 2, match: 1 });
assert.deepStrictEqual(rideActivity(undefined), { post: 0, newbie: 0, match: 0 });

(async () => {
  const db = fakeDb();
  const user = (id, snowPoints, open = true) => db.collection("users").doc(id).set({ nickname: id, snowPoints, rankingNamePublic: open });
  const badge = (id) => { const d = db.store.get(`ride_counts/${id}`) || {}; return [d.pointRank, d.point2500]; };
  await user("a", 3000); await user("b", 2600); await user("c", 900, false); await user("d", 800); await user("e", 0);
  await db.collection("ride_counts").doc("a").set({ count: 3, postCount: 2, matchCount: 1 });
  for (let i = 0; i < 12; i++) await db.collection("live_snow_comments").doc(`s${i}`).set({ authorUid: "a" });

  const run = create({ db, Timestamp: { fromMillis: (m) => m }, FieldValue: { delete: () => ({ del: true }) } });
  assert.strictEqual(await run(7), 4);
  const saved = db.store.get("app_config/powder_ranking");
  assert.strictEqual(saved.updatedAt, 7);
  assert.deepStrictEqual(saved.top[0], { rank: 1, points: 3000, name: "a", post: 1, newbie: 1, match: 1, snow: 12 });
  assert.deepStrictEqual(saved.top[2], { rank: 3, points: 900, name: "", post: 0, newbie: 0, match: 0, snow: 0 });
  assert.deepStrictEqual(["a", "b", "c", "d"].map(badge), [[1, true], [2, true], [undefined, undefined], [undefined, undefined]], "이름을 숨긴 3위는 표시하지 않음");

  await user("d", 2700); await user("c", 2650); await user("b", 2600); // b는 4위로 내려감
  await run(8);
  assert.deepStrictEqual(["a", "b", "c", "d"].map(badge), [[1, true], [undefined, true], [3, true], [2, true]], "내려오면 순위 뱃지만 사라짐");
  assert.strictEqual(db.store.get("ride_counts/a").count, 3, "동행 기록은 그대로");
  console.log("powder_ranking ok");
})();
