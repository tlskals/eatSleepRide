/**
 * 🤝 성사된 동행 횟수 + 방장 탈퇴 시 대화방 24시간 유지
 *
 * 동행 1회로 세는 기준 (매일 새벽, 전날까지의 방을 한 번씩만 확인)
 *  - 타는 날이 지났고, 그날이 끝나기 전에 방장이 종료하지 않은 방
 *  - 그때까지 방에 남아 있고, 대화를 한 번이라도 보낸 사람이 두 명 이상
 *  - 같은 두 사람은 30일에 한 번만
 *
 * ride_counts/{uid} (배지에 쓰는 값)
 *  - count: 전체 / postCount: 모집글·매칭 (뉴비존 제외) / teachCount: 뉴비존에서 스승으로 탄 횟수
 *  - resortCount: 같이 탄 스키장 수 (어디인지는 아무도 못 읽는 ride_resorts/{uid}에만 저장)
 */
const crypto = require("crypto");
const { resortKey } = require("./resort_key");

const DAY_MS = 24 * 3600 * 1000;
const KST_MS = 9 * 3600 * 1000;
const PAIR_DAYS = 30;
const RIDE_POINTS = 50; // 동행 1회로 인정될 때 주는 파우더 포인트
const START_DAY = "2026-12-30"; // 이 날 이후에 타는 방부터 셈
const LEFT_NAME = "탈퇴한 라이더";

const toMs = (t) => (!t ? 0 : typeof t.toMillis === "function" ? t.toMillis() : +new Date(t));
const kstDay = (ms) => new Date(ms + KST_MS).toISOString().slice(0, 10);
// rideDate: 기간 없이 열어둔 방의 실제 탄 날 (이런 방은 targetDate·createdAt이 먼 미래)
const rideDay = (g) => kstDay(toMs(g.rideDate) || toMs(g.targetDate) || toMs(g.createdAt));
const dayEndMs = (day) => Date.parse(`${day}T00:00:00+09:00`) + DAY_MS;
const pairId = (a, b) => crypto.createHash("sha1").update([a, b].sort().join("|")).digest("hex");
/** 매칭으로 만들어진 방 (이름은 match_apply.js에서 정함). purpose 글자로 판단하지 않음 */
const isMatchRoom = (id) => id.startsWith("event_match_");
const isOperatorRoom = (g) => /운영자/.test(g.purpose || "");

/** pending: 아직 셀 때가 아님 / skip: 세지 않는 방 / check: 대화 참여자 확인 필요 */
function rideState(g, now) {
  if (g.rideCheckedAt) return "skip";
  const day = rideDay(g);
  if (day < START_DAY || isOperatorRoom(g)) return "skip";
  if (dayEndMs(day) > now) return "pending";
  const closed = toMs(g.closedAt);
  if (closed && closed < dayEndMs(day)) return "skip";
  return (g.participantUids || []).filter(Boolean).length >= 2 ? "check" : "skip";
}

/** 방에 남아 있으면서 대화를 보낸 사람 */
function talkers(g, messages) {
  const senders = new Set(messages.filter((m) => !m.isSystem && m.senderUid).map((m) => m.senderUid));
  return [...new Set(g.participantUids || [])].filter((u) => u && senders.has(u));
}

/**
 * 🎓 뉴비존 방의 스승 (방에 남아 있는 사람만)
 *  - 일일스승 글: 글쓴이 / 일일제자 글(1:1): 글쓴이가 아닌 사람 / 뉴비끼리: 없음
 */
function teachersOf(g) {
  if (!g.isNewbiePost) return [];
  const members = [...new Set(g.participantUids || [])].filter(Boolean);
  if (g.newbieMode === "mentor") return members.filter((u) => u === g.authorUid);
  if (g.newbieMode !== "mentee") return [];
  const others = members.filter((u) => u !== g.authorUid);
  return members.length === 2 && others.length === 1 ? others : []; // 셋 이상이면 누가 스승인지 알 수 없음
}

function create({ db, FieldValue, Timestamp }) {
  async function countRoom(ref, now) {
    const first = await ref.get();
    const msgs = (await ref.collection("messages").get()).docs.map((d) => d.data());
    const uids = talkers(first.data(), msgs);
    return db.runTransaction(async (tx) => {
      const [snap] = await tx.getAll(ref);
      if (!snap.exists || rideState(snap.data(), now) !== "check") return 0;
      const room = snap.data();
      const day = rideDay(room);
      const teachers = new Set(teachersOf(room));
      const resort = resortKey(room.resortName);
      const pairs = [];
      for (let i = 0; i < uids.length; i++) {
        for (let j = i + 1; j < uids.length; j++) pairs.push([uids[i], uids[j]]);
      }
      const refs = pairs.map(([a, b]) => db.collection("ride_pairs").doc(pairId(a, b)));
      const seen = refs.length ? await tx.getAll(...refs) : [];
      const users = uids.length ? await tx.getAll(...uids.map((u) => db.collection("users").doc(u))) : [];
      const places = uids.length ? await tx.getAll(...uids.map((u) => db.collection("ride_resorts").doc(u))) : [];
      const alive = new Set(uids.filter((_, i) => users[i].exists));
      const counted = new Set();
      const taught = new Set();
      pairs.forEach(([a, b], i) => {
        const last = seen[i].exists ? seen[i].data().day : "";
        if (last && dayEndMs(day) - dayEndMs(last) < PAIR_DAYS * DAY_MS) return;
        if (!alive.has(a) || !alive.has(b)) return;
        counted.add(a).add(b);
        if (teachers.has(a) !== teachers.has(b)) taught.add(teachers.has(a) ? a : b);
        tx.set(refs[i], { uids: [a, b], day });
      });
      for (const u of counted) {
        const stats = { count: FieldValue.increment(1), updatedAt: Timestamp.fromMillis(now) };
        if (!room.isNewbiePost) stats.postCount = FieldValue.increment(1); // 모집글 + 매칭
        if (isMatchRoom(ref.id)) stats.matchCount = FieldValue.increment(1);
        if (taught.has(u)) stats.teachCount = FieldValue.increment(1);
        const place = places[uids.indexOf(u)];
        const visited = place.exists ? place.data().resorts || [] : [];
        if (resort && !visited.includes(resort)) {
          tx.set(db.collection("ride_resorts").doc(u), { resorts: [...visited, resort] });
          stats.resortCount = visited.length + 1;
        }
        tx.set(db.collection("ride_counts").doc(u), stats, { merge: true });
        // 예전 앱의 '성사된 동행'과 배지는 회원 문서의 값을 봄
        tx.set(db.collection("users").doc(u), { completedRidesCount: FieldValue.increment(1), snowPoints: FieldValue.increment(RIDE_POINTS) }, { merge: true });
      }
      tx.update(ref, { rideCheckedAt: Timestamp.fromMillis(now) });
      return counted.size;
    });
  }

  async function countFinishedRides(now = Date.now()) {
    const summary = { rooms: 0, riders: 0, failed: 0 };
    const recent = await db.collection("gatherings").where("createdAt", ">", Timestamp.fromMillis(now - 31 * DAY_MS)).get();
    for (const doc of recent.docs) {
      if (rideState(doc.data(), now) !== "check") continue;
      try {
        const n = await countRoom(doc.ref, now);
        summary.rooms += n > 0 ? 1 : 0;
        summary.riders += n;
      } catch (e) {
        summary.failed++; // 다음 날 다시 시도 (확인 표시가 남지 않음)
      }
    }
    // 30일이 지난 짝 기록은 더 필요 없음
    const old = await db.collection("ride_pairs").where("day", "<", kstDay(now - (PAIR_DAYS + 2) * DAY_MS)).get();
    for (const d of old.docs) await d.ref.delete();
    return summary;
  }

  /** 탈퇴하는 회원의 동행 기록 삭제 */
  async function deleteRideRecords(uid) {
    await db.collection("ride_counts").doc(uid).delete();
    await db.collection("ride_resorts").doc(uid).delete();
    const pairs = await db.collection("ride_pairs").where("uids", "array-contains", uid).get();
    for (const d of pairs.docs) await d.ref.delete();
  }

  /**
   * 🕯️ 방장이 탈퇴한 방: 남은 사람이 24시간 동안 대화를 볼 수 있게 이름을 지우고 '종료' 처리
   * 반환 false = 남은 사람이 없거나 이미 끝난 방 → 호출한 쪽에서 통째로 삭제
   */
  async function closeRoomForWithdrawal(uid, doc, now = Date.now()) {
    const g = doc.data();
    const uids = [...(g.participantUids || [])];
    const names = [...(g.participantNames || [])];
    if (isOperatorRoom(g) || !uids.some((u) => u && u !== uid)) return false;
    const closed = toMs(g.closedAt);
    if (closed && now - closed > DAY_MS) return false;
    if (now - dayEndMs(rideDay(g)) > DAY_MS) return false;

    const nickname = g.isAnonymous ? "" : g.authorName || "";
    const hideName = (text) => (nickname ? String(text || "").split(nickname).join(LEFT_NAME) : text || "");
    const msgs = (await doc.ref.collection("messages").get()).docs;
    for (let i = 0; i < msgs.length; i += 400) {
      const batch = db.batch();
      for (const m of msgs.slice(i, i + 400)) {
        const d = m.data();
        if (d.senderUid === uid && !d.isSystem) {
          // 사진·영상은 바로 삭제, 글은 이름만 지움
          if (d.mediaUrl) batch.delete(m.ref);
          else batch.update(m.ref, { sender: LEFT_NAME, senderUid: "", realSenderName: "" });
        } else if (d.isSystem) {
          batch.update(m.ref, { text: hideName(d.text), senderUid: "", realSenderName: "" });
        }
      }
      await batch.commit();
    }
    const notice = "방장이 탈퇴해서 모임이 종료됐어요.\n대화 내용은 24시간 동안 볼 수 있고, 이후 자동으로 삭제됩니다.";
    if (!closed) {
      await doc.ref.collection("messages").doc("host_left").set({
        sender: "시스템", senderUid: "", text: notice, time: Timestamp.fromMillis(now), isMe: false, isSystem: true,
      });
    }
    const idx = uids.indexOf(uid);
    if (idx !== -1) {
      uids.splice(idx, 1);
      if (idx < names.length) names.splice(idx, 1);
    }
    await doc.ref.update({
      participantUids: uids,
      participantNames: names,
      currentMembers: uids.length,
      authorUid: "",
      authorName: LEFT_NAME,
      content: "",
      isBlinded: true,
      needsRefill: false,
      closedAt: closed ? g.closedAt : Timestamp.fromMillis(now),
      lastMessageSender: "시스템",
      lastMessageText: closed ? hideName(g.lastMessageText) : notice,
      lastMessageAt: closed ? g.lastMessageAt || g.closedAt : Timestamp.fromMillis(now),
    });
    return true;
  }

  return { countFinishedRides, deleteRideRecords, closeRoomForWithdrawal };
}

module.exports = { create, rideState, talkers, teachersOf, rideDay, START_DAY, LEFT_NAME };
