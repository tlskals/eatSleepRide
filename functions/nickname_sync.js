/**
 * 🪪 닉네임 변경 → 참여 중인 대화방·모집글·대기 중인 신청서의 이름을 현재 닉네임으로 맞춤
 * - 익명방과 매칭방은 별명으로 대화하는 방이라 바꾸지 않음 (본래 닉네임이 드러나지 않게)
 * - 회원 문서의 '지금' 닉네임을 읽어 적용하므로 이벤트 순서가 뒤바뀌거나 여러 번 실행돼도 결과가 같음
 */
const hidesIdentity = (g) => !/운영자/.test(g.purpose || "") && (g.isAnonymous !== false || /매칭|랜덤/.test(g.purpose || ""));

/** 바꿀 필드만 반환. 바꿀 게 없으면 null */
function renamePatch(g, uid, nickname) {
  if (hidesIdentity(g)) return null;
  const patch = {};
  const old = new Set();
  const names = [...(g.participantNames || [])];
  const i = (g.participantUids || []).indexOf(uid);
  if (i !== -1 && i < names.length && names[i] !== nickname) {
    old.add(names[i]);
    names[i] = nickname;
    patch.participantNames = names;
  }
  if (g.authorUid === uid && g.authorName !== nickname) {
    old.add(g.authorName);
    patch.authorName = nickname;
  }
  if (old.has(g.lastMessageSender)) patch.lastMessageSender = nickname;
  return Object.keys(patch).length ? patch : null;
}

function create({ db }) {
  async function syncNickname(uid) {
    const user = (await db.collection("users").doc(uid).get()).data();
    const nickname = ((user && user.nickname) || "").trim();
    if (!nickname) return { rooms: 0, applications: 0 };

    const col = db.collection("gatherings");
    const refs = new Map();
    for (const q of [col.where("participantUids", "array-contains", uid), col.where("authorUid", "==", uid)]) {
      for (const d of (await q.get()).docs) if (renamePatch(d.data(), uid, nickname)) refs.set(d.id, d.ref);
    }
    let rooms = 0;
    for (const ref of refs.values()) {
      rooms += await db.runTransaction(async (tx) => {
        const [snap] = await tx.getAll(ref);
        const patch = snap.exists ? renamePatch(snap.data(), uid, nickname) : null;
        if (patch) tx.update(ref, patch);
        return patch ? 1 : 0;
      });
    }

    // 아직 수락 전인 신청서: 옛 이름으로 수락돼 대화방에 들어가지 않게
    let applications = 0;
    for (const d of (await col.where("pendingApplicationCount", ">", 0).get()).docs) {
      const app = await d.ref.collection("applications").doc(uid).get();
      if (!app.exists || app.data().status !== "pending" || app.data().applicantName === nickname) continue;
      await app.ref.update({ applicantName: nickname });
      applications++;
    }
    return { rooms, applications };
  }
  return { syncNickname };
}

module.exports = { create, renamePatch };
