/**
 * ⚖️ 탈퇴 후 다시 가입해도 제재와 받은 신고를 이어감
 *  - 제재를 받았거나 신고를 받은 회원이 탈퇴할 때만 sanction_keep/{로그인 식별값의 해시} 에 최소한의 기록을 남김
 *    (닉네임·이메일은 남기지 않음, 1년 뒤 삭제, 앱에서는 읽을 수 없음)
 *  - 같은 카카오·구글·애플 계정으로 다시 가입하면 새 계정에 옮기고 기록은 삭제
 */
const crypto = require("crypto");

const KEEP_DAYS = 365;
const FIELDS = ["sanctionCount", "sanctionUntil", "isPermanentlyBanned", "sanctionReason", "lastSanctionedAt"];

/** 다시 가입해도 바뀌지 않는 로그인 식별값. 카카오는 uid 자체(kakao_번호)가 그대로라 uid 를 씀 */
function identityKeys(uid, authUser) {
  const ids = ((authUser && authUser.providerData) || [])
    .filter((p) => p.uid && ["google.com", "apple.com"].includes(p.providerId))
    .map((p) => `${p.providerId}:${p.uid}`);
  return [`uid:${uid}`, ...ids].map((id) => crypto.createHash("sha256").update(id).digest("hex"));
}

function create({ db, Timestamp }) {
  const keep = (key) => db.collection("sanction_keep").doc(key);

  /** 탈퇴 직전에 호출. 남길 것이 없으면 아무것도 저장하지 않음 */
  async function saveOnWithdrawal(uid, user, authUser, now = Date.now()) {
    const reports = await db.collection("reports").where("targetUid", "==", uid).get();
    const sanctioned = !!user && (user.sanctionCount > 0 || user.isPermanentlyBanned === true);
    if (!sanctioned && !reports.docs.length) return false;
    const data = { oldUid: uid, expireAt: Timestamp.fromMillis(now + KEEP_DAYS * 24 * 3600 * 1000) };
    // 탈퇴를 다시 시도해 회원 문서가 이미 없을 때는 앞서 남긴 제재 값을 덮어쓰지 않음
    if (sanctioned) FIELDS.forEach((f) => { if (user[f] !== undefined) data[f] = user[f]; });
    const batch = db.batch();
    identityKeys(uid, authUser).forEach((k) => batch.set(keep(k), data, { merge: true }));
    await batch.commit();
    return true;
  }

  /** 새 회원 문서가 생겼을 때 호출 */
  async function restoreOnSignup(uid, authUser, now = Date.now()) {
    const found = [];
    for (const k of identityKeys(uid, authUser)) {
      const s = await keep(k).get();
      if (s.exists && s.data().expireAt.valueOf() > now) found.push(s.data());
    }
    if (!found.length) return null;
    const rec = found.sort((a, b) => (b.sanctionCount || 0) - (a.sanctionCount || 0))[0];
    const oldUids = [...new Set(found.map((r) => r.oldUid))];

    const batch = db.batch();
    const sanction = Object.fromEntries(FIELDS.filter((f) => rec[f] !== undefined).map((f) => [f, rec[f]]));
    if (Object.keys(sanction).length) batch.update(db.collection("users").doc(uid), sanction);
    for (const old of oldUids) {
      const used = await db.collection("sanction_keep").where("oldUid", "==", old).get();
      used.docs.forEach((d) => batch.delete(d.ref));
      if (old === uid) continue;
      // 받은 신고도 새 계정으로 이어서 셈
      const reports = await db.collection("reports").where("targetUid", "==", old).get();
      reports.docs.slice(0, 400).forEach((d) => batch.update(d.ref, { targetUid: uid }));
    }
    await batch.commit();
    return sanction;
  }

  async function deleteExpired(now = Date.now()) {
    const old = await db.collection("sanction_keep").where("expireAt", "<", Timestamp.fromMillis(now)).get();
    for (const d of old.docs) await d.ref.delete();
    return old.docs.length;
  }

  return { saveOnWithdrawal, restoreOnSignup, deleteExpired };
}

module.exports = { create, identityKeys, KEEP_DAYS };
