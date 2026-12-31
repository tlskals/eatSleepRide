/**
 * 🎖️ 회원 문서 → ride_counts/{uid} (다른 사람에게 보이는 뱃지·칭호)
 *  - 회원 문서에는 이메일 등이 있어, 다른 사람의 앱은 이 값만 읽음
 *  - snowTier: 설질 뱃지 단계 (50P 새싹 1, 150P 수집가 2, 300P 앰버서더 3)
 *  - badgesHidden: 본인이 숨기면 true. 이때 단계와 칭호도 비워 둠
 *  - title: 본인이 고른 칭호의 뱃지 id. 획득한 뱃지인지는 앱이 표시할 때 확인
 */
const snowTier = (points) => [50, 150, 300].filter((p) => Number(points) >= p).length;
const titleOf = (v) => (typeof v === "string" && /^[a-z0-9_]{1,30}$/.test(v) ? v : "");
const badgeFields = (user = {}) => (user.badgesHidden === true
  ? { snowTier: 0, title: "", badgesHidden: true }
  : { snowTier: snowTier(user.snowPoints), title: titleOf(user.titleBadge), badgesHidden: false });
const sameFields = (a, b) => (a.snowTier || 0) === (b.snowTier || 0) && (a.title || "") === (b.title || "") && !!a.badgesHidden === !!b.badgesHidden;

function badgeChanged(before, after) {
  return !sameFields(badgeFields(before), badgeFields(after));
}

function create({ db }) {
  /** 이벤트 순서가 뒤바뀌어도 맞도록 '지금' 회원 문서를 읽어 기록. 탈퇴한 회원은 만들지 않음 */
  return async function syncBadges(uid) {
    return db.runTransaction(async (tx) => {
      const ref = db.collection("ride_counts").doc(uid);
      const [user, saved] = await tx.getAll(db.collection("users").doc(uid), ref);
      if (!user.exists) return false;
      const next = badgeFields(user.data());
      if (sameFields(saved.data() || {}, next)) return false;
      tx.set(ref, next, { merge: true });
      return true;
    });
  };
}

module.exports = { create, badgeFields, badgeChanged };
