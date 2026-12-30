/**
 * ❄️ 파우더 포인트 순위 1~50위 → app_config/powder_ranking
 *  - 회원 문서에는 이메일 등이 있어 앱이 직접 훑지 않고, 서버가 이름·점수만 추려서 올림
 *  - 이름은 본인이 '숨기기'를 끈 경우(rankingNamePublic === true)에만 들어감
 *  - 활동 횟수(모집·뉴비존·매칭으로 같이 탄 횟수, 설질 한마디 쓴 횟수)는 이름을 숨겨도 보여줌
 *  - 뱃지: ride_counts/{uid}에 pointRank(현재 1~3위, 이름을 공개한 사람만)와 point2500(한 번 달성하면 유지)
 */
const BADGE_RANK = 3;
const BADGE_POINTS = 2500;
const TOP = 50;

function buildRanking(users) {
  const list = users
    .filter((u) => !u.isPermanentlyBanned && Number.isFinite(u.snowPoints) && u.snowPoints > 0)
    .sort((a, b) => b.snowPoints - a.snowPoints)
    .slice(0, TOP);
  let rank = 0;
  return list.map((u, i) => {
    if (i === 0 || u.snowPoints !== list[i - 1].snowPoints) rank = i + 1; // 같은 점수는 같은 순위
    return { uid: u.uid, rank, points: u.snowPoints, name: u.rankingNamePublic === true ? String(u.nickname || "") : "" };
  });
}

/** ride_counts 문서 → 모집 / 뉴비존 / 매칭 (postCount에는 매칭도 들어 있음) */
function rideActivity(c = {}) {
  const { count = 0, postCount = 0, matchCount = 0 } = c;
  return { post: Math.max(0, postCount - matchCount), newbie: Math.max(0, count - postCount), match: matchCount };
}

function create({ db, Timestamp, FieldValue }) {
  /** 순위 뱃지는 바뀐 사람만 기록하고, 내려온 사람은 지움 */
  async function updateBadges(users, list) {
    const rankOf = new Map(list.filter((r) => r.rank <= BADGE_RANK && r.name).map((r) => [r.uid, r.rank]));
    const counts = db.collection("ride_counts");
    const holders = new Map((await counts.where("pointRank", ">", 0).get()).docs.map((d) => [d.id, d.data().pointRank]));
    for (const [uid, rank] of rankOf) if (holders.get(uid) !== rank) await counts.doc(uid).set({ pointRank: rank }, { merge: true });
    for (const uid of holders.keys()) if (!rankOf.has(uid)) await counts.doc(uid).update({ pointRank: FieldValue.delete() });
    for (const u of users.filter((x) => x.snowPoints >= BADGE_POINTS)) {
      const doc = await counts.doc(u.uid).get();
      if (!doc.exists || !doc.data().point2500) await counts.doc(u.uid).set({ point2500: true }, { merge: true });
    }
  }

  return async function updatePowderRanking(now = Date.now()) {
    const snap = await db.collection("users").orderBy("snowPoints", "desc").limit(TOP + 30)
      .select("snowPoints", "nickname", "rankingNamePublic", "isPermanentlyBanned").get();
    const users = snap.docs.map((d) => ({ ...d.data(), uid: d.id }));
    const list = buildRanking(users);
    await updateBadges(users, list);
    // 회원 ID는 공개 문서에 올리지 않음
    const top = await Promise.all(list.map(async ({ uid, ...row }) => {
      const [rides, snow] = await Promise.all([
        db.collection("ride_counts").doc(uid).get(),
        db.collection("live_snow_comments").where("authorUid", "==", uid).count().get(),
      ]);
      return { ...row, ...rideActivity(rides.data()), snow: snow.data().count };
    }));
    await db.collection("app_config").doc("powder_ranking").set({ top, updatedAt: Timestamp.fromMillis(now) });
    return top.length;
  };
}

module.exports = { create, buildRanking, rideActivity, TOP };
