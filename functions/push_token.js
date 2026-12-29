/** 같은 푸시 주소(기기)를 가진 계정들 중 uid 가 가장 최근에 로그인한 계정인지 */
function isLatestTokenOwner(uid, docs) {
  const at = (d) => {
    const t = d.data().lastTokenUpdated;
    return t && typeof t.toMillis === "function" ? t.toMillis() : 0;
  };
  const mine = docs.find((d) => d.id === uid);
  if (!mine) return true; // 조회 사이에 주소가 바뀐 경우: 기존처럼 발송
  return docs.every((d) => d.id === uid || at(d) <= at(mine));
}

module.exports = { isLatestTokenOwner };
