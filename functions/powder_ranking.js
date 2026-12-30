/**
 * ❄️ 파우더 포인트 순위 1~50위 → app_config/powder_ranking
 *  - 회원 문서에는 이메일 등이 있어 앱이 직접 훑지 않고, 서버가 이름·점수만 추려서 올림
 *  - 이름은 본인이 '숨기기'를 끈 경우(rankingNamePublic === true)에만 들어감
 */
const TOP = 50;

function buildRanking(users) {
  const list = users
    .filter((u) => !u.isPermanentlyBanned && Number.isFinite(u.snowPoints) && u.snowPoints > 0)
    .sort((a, b) => b.snowPoints - a.snowPoints)
    .slice(0, TOP);
  let rank = 0;
  return list.map((u, i) => {
    if (i === 0 || u.snowPoints !== list[i - 1].snowPoints) rank = i + 1; // 같은 점수는 같은 순위
    return { rank, points: u.snowPoints, name: u.rankingNamePublic === true ? String(u.nickname || "") : "" };
  });
}

function create({ db, Timestamp }) {
  return async function updatePowderRanking(now = Date.now()) {
    const snap = await db.collection("users").orderBy("snowPoints", "desc").limit(TOP + 30)
      .select("snowPoints", "nickname", "rankingNamePublic", "isPermanentlyBanned").get();
    const top = buildRanking(snap.docs.map((d) => d.data()));
    await db.collection("app_config").doc("powder_ranking").set({ top, updatedAt: Timestamp.fromMillis(now) });
    return top.length;
  };
}

module.exports = { create, buildRanking, TOP };
