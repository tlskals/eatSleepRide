/**
 * 👤 라이딩 정보 공개 기본값을 '비공개'로 바꾸면서, 2.3.0에서 기본값 때문에 공개된 정보를 한 번 내림
 * - 2.3.0은 직접 켠 사람과 기본값으로 켜진 사람을 구분할 수 없어 모두 비공개로 되돌리고, 원하면 다시 켜게 함
 * - 회원 문서에 false를 남기므로 2.3.0 앱을 계속 쓰는 사람도 다시 공개되지 않음
 */
async function hideAll({ db, FieldValue }) {
  const out = { users: 0, cards: 0 };
  for (const d of (await db.collection("users").get()).docs) {
    if (d.data().profilePublic === false) continue;
    await d.ref.update({ profilePublic: false });
    out.users++;
  }
  for (const d of (await db.collection("public_profiles").get()).docs) {
    if (d.data().isPublic !== true) continue;
    const gone = FieldValue.delete();
    await d.ref.update({ isPublic: false, homeResort: gone, preferredDiscipline: gone, level: gone, ageGroup: gone });
    out.cards++;
  }
  return out;
}

module.exports = { hideAll };
