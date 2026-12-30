const assert = require("node:assert");
const { buildRanking, create } = require("./powder_ranking");

const r = buildRanking([
  { nickname: "나", snowPoints: 100 },
  { nickname: "공개", snowPoints: 300, rankingNamePublic: true, email: "x@x" },
  { nickname: "정지", snowPoints: 900, isPermanentlyBanned: true },
  { nickname: "동점", snowPoints: 100, rankingNamePublic: true },
  { nickname: "다음", snowPoints: 50, rankingNamePublic: "yes" },
  { nickname: "없음" }, { nickname: "영", snowPoints: 0 }, { nickname: "글자", snowPoints: "999" },
]);
assert.deepStrictEqual(r, [
  { rank: 1, points: 300, name: "공개" },
  { rank: 2, points: 100, name: "" }, // 기본은 이름 숨김
  { rank: 2, points: 100, name: "동점" },
  { rank: 4, points: 50, name: "" },
]);
assert.strictEqual(buildRanking(Array.from({ length: 80 }, (_, i) => ({ snowPoints: i + 1 }))).length, 50);

(async () => {
  let saved;
  const q = { orderBy: () => q, limit: () => q, select: () => q, get: async () => ({ docs: [{ data: () => ({ nickname: "a", snowPoints: 5 }) }] }), doc: () => ({ set: async (v) => (saved = v) }) };
  assert.strictEqual(await create({ db: { collection: () => q }, Timestamp: { fromMillis: (m) => m } })(7), 1);
  assert.deepStrictEqual(saved, { top: [{ rank: 1, points: 5, name: "" }], updatedAt: 7 });
  console.log("powder_ranking ok");
})();
