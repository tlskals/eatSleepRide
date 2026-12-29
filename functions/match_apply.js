/**
 * 🎉 신청형 이벤트 매칭 (신청을 모아 정해진 시각에 한 번에 매칭)
 *  - 신청서: match_applications/{eventId}/users/{uid}
 *  - 설정: app_config/match_apply (없으면 아래 기본값 사용, 앱의 기본값과 같아야 함)
 *  - 결과: match_applications/{eventId}/users/{uid}/results/{날짜} (서버만 기록)
 *  - 전날 밤에 매칭, 2시간 뒤 재매칭. 새해 이벤트 9시·11시, 상시 매칭 8시·10시 (못 찾은 사람 · 상대가 취소해 혼자 남은 사람 · '다른 사람 찾기'를 누른 사람 · 늦게 신청한 사람)
 *  - 신청은 한 번, 고른 날마다 전날 밤 회차에 새로 매칭. 되도록 전에 만나지 않은 사람과 이어줌
 *  - 같은 나이대 · 같은 날 · 같은 스키장은 항상 지킴. 성별 조건은 서로 맞아야 하고,
 *    '못 찾으면 조건 상관없이'(flexible)를 켠 사람끼리만 조건을 풀거나 3~4명으로 묶음
 *
 * 🏂 상시 매칭 (eventId = daily): 같은 방식으로 매일 진행. 내일부터 3일 뒤까지 신청
 *  - 조건: 종목 · 라이딩 레벨 · 연령대 · 인원수(2~4명, 0 = 상관없음). 성별은 받지 않음
 *  - 같은 날 · 같은 스키장 · 차단은 항상 지킴. flexible 을 켠 사람만 본인 조건을 풀 수 있음
 */
const crypto = require("crypto");

const DEFAULT_EVENT = {
  id: "newyear2027",
  title: "새해 같이타기",
  enabled: true,
  days: ["2026-12-31", "2027-01-01", "2027-01-02"],
  rounds: [
    "2026-12-30T21:00:00+09:00", "2026-12-30T23:00:00+09:00",
    "2026-12-31T21:00:00+09:00", "2026-12-31T23:00:00+09:00",
    "2027-01-01T21:00:00+09:00", "2027-01-01T23:00:00+09:00",
  ],
};

const RESORTS = {
  gonjiam: ["곤지암리조트 (광주)", "곤지암"],
  vivaldi: ["비발디파크 (홍천)", "비발디"],
  yongpyong: ["모나용평 (평창)", "모나용평"],
  phoenix: ["휘닉스파크 (평창)", "휘닉스"],
  high1: ["하이원리조트 (정선)", "하이원"],
  wellihilli: ["웰리힐리파크 (횡성)", "웰리힐리"],
  jisan: ["지산포레스트 (이천)", "지산"],
  o2: ["오투리조트 (태백)", "오투"],
  elysian: ["엘리시안 강촌 (춘천)", "엘리시안"],
  muju: ["무주 덕유산 (무주)", "무주"],
  alpensia: ["알펜시아 (평창)", "알펜시아"],
  oakvalley: ["오크밸리 (원주)", "오크밸리"],
  edenvalley: ["에덴밸리 리조트 (양산)", "에덴밸리"],
};

const MAX_GROUP = 4;

function toMillis(v) {
  if (!v) return NaN;
  if (typeof v.toMillis === "function") return v.toMillis();
  if (v instanceof Date) return v.getTime();
  return Date.parse(v);
}

function prefAccepts(me, other) {
  if (me.pref === "any") return true;
  if (!me.gender || !other.gender) return false;
  return me.pref === "same" ? me.gender === other.gender : me.gender !== other.gender;
}

const intersect = (a, b) => a.filter((x) => b.includes(x));

/** 함께 탈 수 있는 (날짜, 스키장)이 있는지: 나이대·날짜·스키장·차단은 어떤 경우에도 지킴 */
function commonPlan(members, isBlocked) {
  for (let i = 0; i < members.length; i++) {
    for (let j = i + 1; j < members.length; j++) {
      if (members[i].uid === members[j].uid) return null;
      if (members[i].ageGroup !== members[j].ageGroup) return null;
      if (isBlocked(members[i], members[j])) return null;
    }
  }
  const days = members.map((m) => m.days).reduce(intersect);
  const resorts = members.map((m) => m.resorts).reduce(intersect);
  if (!days.length || !resorts.length) return null;
  return { days: [...days].sort(), resorts };
}

function timeScore(a, b) {
  if (a.timeSlot === "any" || b.timeSlot === "any") return 1;
  return a.timeSlot === b.timeSlot ? 2 : 0;
}

function shuffled(list, rand) {
  const a = [...list];
  for (let i = a.length - 1; i > 0; i--) {
    const j = Math.floor(rand() * (i + 1));
    [a[i], a[j]] = [a[j], a[i]];
  }
  return a;
}

/** 서로 짝이 될 수 있는 사람 목록 (한 번만 계산해 여러 번 재사용) */
function buildLinks(pool, canPair) {
  const links = pool.map(() => []);
  for (let i = 0; i < pool.length; i++) {
    for (let j = i + 1; j < pool.length; j++) {
      if (canPair(pool[i], pool[j])) {
        links[i].push(j);
        links[j].push(i);
      }
    }
  }
  return links;
}

/** 상대가 적은 사람부터 짝지음 (무작위로 여러 번 돌려 가장 많이 이어지는 결과를 고름) */
function pairUp(pool, links, active, rand, hasMet) {
  const order = shuffled(active, rand);
  const left = new Set(order);
  const degree = new Map(order.map((i) => [i, links[i].filter((j) => left.has(j)).length]));
  const pairs = [];
  for (;;) {
    let pick = -1;
    for (const i of left) {
      const d = degree.get(i);
      if (d > 0 && (pick < 0 || d < degree.get(pick))) pick = i;
    }
    if (pick < 0) break;
    let best = -1;
    for (const j of shuffled(links[pick].filter((x) => left.has(x)), rand)) {
      if (best < 0) {
        best = j;
        continue;
      }
      const gap = degree.get(j) - degree.get(best) ||
        Number(hasMet(pool[pick], pool[j])) - Number(hasMet(pool[pick], pool[best])) ||
        timeScore(pool[pick], pool[best]) - timeScore(pool[pick], pool[j]);
      if (gap < 0) best = j;
    }
    pairs.push([pick, best]);
    for (const x of [pick, best]) {
      left.delete(x);
      for (const j of links[x]) if (left.has(j)) degree.set(j, degree.get(j) - 1);
    }
  }
  return { pairs, left: [...left] };
}

function attempt(pool, strictLinks, relaxedLinks, isBlocked, rand, hasMet) {
  const first = pairUp(pool, strictLinks, pool.map((_, i) => i), rand, hasMet);
  const second = pairUp(pool, relaxedLinks, first.left, rand, hasMet);
  const members = (pair) => pair.map((i) => pool[i]);
  const groups = [
    ...first.pairs.map(members).map((m) => ({ members: m, open: m.every((x) => x.flexible && x.pref === "any") })),
    ...second.pairs.map(members).map((m) => ({ members: m, open: m.every((x) => x.flexible) })),
  ];
  const left = [];
  for (const i of second.left) {
    const p = pool[i];
    const target = p.flexible
      ? groups
          .filter((g) => g.open && g.members.length < MAX_GROUP && commonPlan([...g.members, p], isBlocked))
          .sort((a, b) => a.members.length - b.members.length)[0]
      : null;
    if (target) target.members.push(p);
    else left.push(p);
  }
  const matched = groups.reduce((n, g) => n + g.members.length, 0);
  const time = groups.reduce((n, g) => n + timeScore(g.members[0], g.members[1]), 0);
  const again = groups.filter((g) => hasMet(g.members[0], g.members[1])).length;
  // 우선순위: 많이 이어지기 > 원하는 조건 > 새로운 사람 > 비슷한 시간대
  return { groups, left, score: matched * 1e6 + first.pairs.length * 1e4 - again * 100 + time / 100 };
}

/**
 * 신청자 목록 → { groups: [{members, day, resortId}], unmatched: [] }
 * days: 이번 회차에 매칭할 수 있는 날짜
 */
function matchApplicants(applicants, { days, isBlocked = () => false, hasMet = () => false, rand = Math.random, tries } = {}) {
  const pool = applicants
    .map((a) => ({ ...a, days: (a.days || []).filter((d) => days.includes(d)), resorts: a.resorts || [] }))
    .filter((a) => a.days.length && a.resorts.length && a.ageGroup);
  // 나이대가 다르면 절대 만나지 않으므로 나이대별로 따로 풀기
  const ages = [...new Set(pool.map((p) => p.ageGroup))];
  const groups = [];
  const unmatched = [];
  for (const age of ages) {
    const same = pool.filter((p) => p.ageGroup === age);
    const sharable = (a, b) => commonPlan([a, b], isBlocked) !== null;
    const strictLinks = buildLinks(same, (a, b) => prefAccepts(a, b) && prefAccepts(b, a) && sharable(a, b));
    // 조건 풀기는 켠 사람에게만: 안 켠 사람의 조건은 그대로 지킴
    const relaxedLinks = buildLinks(same, (a, b) =>
      (a.flexible || prefAccepts(a, b)) && (b.flexible || prefAccepts(b, a)) && sharable(a, b));
    const n = tries || (same.length <= 100 ? 200 : 20);
    let best = null;
    for (let i = 0; i < n; i++) {
      const r = attempt(same, strictLinks, relaxedLinks, isBlocked, rand, hasMet);
      if (!best || r.score > best.score) best = r;
      if (!best.left.length && i >= 40) break;
    }
    for (const g of best.groups) {
      const plan = commonPlan(g.members, isBlocked);
      // 먼저 고른 스키장일수록 우선
      const rank = (r) => g.members.reduce((s, m) => s + m.resorts.indexOf(r), 0);
      const resortId = [...plan.resorts].sort((a, b) => rank(a) - rank(b))[0];
      groups.push({ members: g.members, day: plan.days[0], resortId });
    }
    unmatched.push(...best.left);
  }
  return { groups, unmatched };
}

/** 상시 매칭: me의 조건(종목·레벨·연령대)이 other를 받아들이는지 */
function dailyAccepts(me, other) {
  const want = me.wantDiscipline || "any";
  if (want !== "any" && !String(other.discipline || "").includes(want)) return false;
  const ok = (list, value) => !(list || []).length || list.includes(value);
  return ok(me.wantLevels, other.level) && ok(me.wantAges, other.ageGroup);
}

/** 여러 명이 함께 갈 수 있는 스키장 (없으면 빈 목록) */
const commonResorts = (members) => members.map((m) => m.resorts).reduce(intersect);

/**
 * 상시 매칭 한 번 시도.
 * 1) 모두의 조건과 인원수가 맞는 조합 → 2) 남은 사람끼리, flexible 을 켠 사람의 조건을 풀어서 조합
 * → 3) 그래도 남은 사람은 인원이 열려 있는 조합에 합류
 */
function partyAttempt(pool, strictLinks, relaxedLinks, rand, hasMet) {
  const groups = [];
  const left = new Set(pool.map((_, i) => i));
  const together = (idx) => commonResorts(idx.map((i) => pool[i])).length > 0;

  for (const relaxed of [false, true]) {
    const links = relaxed ? relaxedLinks : strictLinks;
    // 0 = 인원수 상관없음
    const sizeOf = (i) => (relaxed && pool[i].flexible ? 0 : pool[i].partySize || 0);
    const degree = new Map([...left].map((i) => [i, links[i].filter((j) => left.has(j)).length]));
    // 상대가 적은 사람부터
    const order = shuffled([...left], rand).sort((a, b) => degree.get(a) - degree.get(b));
    for (const seed of order) {
      if (!left.has(seed)) continue;
      const fixed = sizeOf(seed);
      const sizes = fixed ? [fixed] : shuffled([2, 3, 4], rand);
      let made = null;
      for (const size of sizes) {
        const fits = (i) => !sizeOf(i) || sizeOf(i) === size;
        const members = [seed];
        const candidates = shuffled(links[seed].filter((j) => left.has(j) && fits(j)), rand).sort((a, b) =>
          Number(hasMet(pool[seed], pool[a])) - Number(hasMet(pool[seed], pool[b])) ||
          degree.get(a) - degree.get(b) ||
          timeScore(pool[seed], pool[b]) - timeScore(pool[seed], pool[a]));
        for (const c of candidates) {
          if (members.length === size) break;
          if (members.every((m) => links[m].includes(c)) && together([...members, c])) members.push(c);
        }
        if (members.length === size) {
          made = members;
          break;
        }
      }
      if (!made) continue;
      made.forEach((i) => left.delete(i));
      groups.push({ idx: made, relaxed });
    }
  }

  for (const i of [...left]) {
    const target = groups
      .filter((g) => {
        if (g.idx.length >= MAX_GROUP) return false;
        // 원하는 인원수대로 묶인 사람에게는 더 끼워 넣지 않음
        const open = g.idx.every((m) => !pool[m].partySize || (g.relaxed && pool[m].flexible));
        const mine = pool[i].partySize || 0;
        const fits = !mine || pool[i].flexible || mine === g.idx.length + 1;
        // 조건대로 묶인 조합에는 조건이 맞는 사람만 합류
        const accepted = g.idx.every((m) => relaxedLinks[m].includes(i) &&
          (g.relaxed || dailyAccepts(pool[m], pool[i])));
        return open && fits && accepted && together([...g.idx, i]);
      })
      .sort((a, b) => a.idx.length - b.idx.length)[0];
    if (!target) continue;
    target.idx.push(i);
    left.delete(i);
  }

  let score = 0;
  for (const g of groups) {
    score += g.idx.length * 1e6 + (g.relaxed ? 0 : g.idx.length * 1e3);
    for (let a = 0; a < g.idx.length; a++) {
      for (let b = a + 1; b < g.idx.length; b++) {
        if (hasMet(pool[g.idx[a]], pool[g.idx[b]])) score -= 100;
        score += timeScore(pool[g.idx[a]], pool[g.idx[b]]) / 100;
      }
    }
  }
  return { groups: groups.map((g) => g.idx.map((i) => pool[i])), left: [...left].map((i) => pool[i]), score };
}

/** 상시 매칭: 신청자 목록 → { groups: [{members, day, resortId}], unmatched: [] } (하루 단위) */
function matchParties(applicants, { day, isBlocked = () => false, hasMet = () => false, rand = Math.random, tries } = {}) {
  const pool = applicants.filter((a) => (a.days || []).includes(day) && (a.resorts || []).length);
  const sharable = (a, b) => a.uid !== b.uid && !isBlocked(a, b) && intersect(a.resorts, b.resorts).length > 0;
  const strictLinks = buildLinks(pool, (a, b) => sharable(a, b) && dailyAccepts(a, b) && dailyAccepts(b, a));
  // 조건 풀기는 켠 사람에게만: 안 켠 사람의 조건은 그대로 지킴
  const relaxedLinks = buildLinks(pool, (a, b) =>
    sharable(a, b) && (a.flexible || dailyAccepts(a, b)) && (b.flexible || dailyAccepts(b, a)));
  const n = tries || (pool.length <= 100 ? 200 : 20);
  let best = { groups: [], left: pool, score: -1 };
  for (let i = 0; i < n; i++) {
    const r = partyAttempt(pool, strictLinks, relaxedLinks, rand, hasMet);
    if (r.score > best.score) best = r;
  }
  return {
    groups: best.groups.map((members) => {
      // 먼저 고른 스키장일수록 우선
      const rank = (r) => members.reduce((s, m) => s + m.resorts.indexOf(r), 0);
      return { members, day, resortId: commonResorts(members).sort((a, b) => rank(a) - rank(b))[0] };
    }),
    unmatched: best.left,
  };
}

const DAILY_ID = "daily";

/** 상시 매칭의 오늘 일정: 오늘 밤 8시·10시에 내일 탈 사람을 매칭 */
function dailyEvent(nowMs) {
  const DAY = 24 * 3600 * 1000;
  const today = kstDay(nowMs);
  return {
    id: DAILY_ID,
    title: "매칭",
    daily: true,
    // 지난 3일(다시 만나는 사이 확인용) + 내일부터 3일 뒤까지
    days: [-2, -1, 0, 1, 2, 3].map((n) => kstDay(nowMs + n * DAY)),
    rounds: [`${today}T20:00:00+09:00`, `${today}T22:00:00+09:00`],
  };
}

/** 지금 실행할 회차 번호 (정해진 시각부터 40분 안). 없으면 -1 */
function dueRound(event, nowMs) {
  return event.rounds.findIndex((r) => {
    const at = toMillis(r);
    return nowMs >= at - 60 * 1000 && nowMs < at + 40 * 60 * 1000;
  });
}

/** 회차가 매칭하는 날짜 = 그 회차 다음 첫 이벤트 날짜 */
const roundDay = (event, round) => event.days.find((d) => d > kstDay(toMillis(event.rounds[round])));

const kstDay = (ms) => new Date(ms + 9 * 3600 * 1000).toISOString().slice(0, 10);
/** 안내 문구용 시각 (밤 8시 → '8시') */
const hourKo = (r) => `${new Date(toMillis(r) + 9 * 3600 * 1000).getUTCHours() % 12 || 12}시`;
const dayKo = (d) => `${Number(d.slice(5, 7))}월 ${Number(d.slice(8, 10))}일`;

module.exports = { DEFAULT_EVENT, DAILY_ID, RESORTS, matchApplicants, matchParties, dailyAccepts, dailyEvent, prefAccepts, dueRound, roundDay, toMillis, kstDay, dayKo };

module.exports.create = ({ db, FieldValue, Timestamp, logger }) => {
  async function loadEvent() {
    const doc = await db.collection("app_config").doc("match_apply").get();
    const e = { ...DEFAULT_EVENT, ...(doc.exists ? doc.data() : {}) };
    return e.enabled === false ? null : e;
  }

  /** 차단·제재 확인용 회원 정보 */
  async function loadUsers(uids) {
    const map = new Map();
    for (let i = 0; i < uids.length; i += 200) {
      const refs = uids.slice(i, i + 200).map((u) => db.collection("users").doc(u));
      if (!refs.length) break;
      (await db.getAll(...refs)).forEach((s) => s.exists && map.set(s.id, s.data()));
    }
    return map;
  }

  function sanctioned(u, nowMs) {
    if (u.isPermanentlyBanned === true) return true;
    const until = toMillis(u.sanctionUntil);
    return Number.isFinite(until) && until > nowMs;
  }

  /** 회차 기록 이름 (상시 매칭은 날마다 회차가 반복되므로 날짜를 붙임) */
  const roundKey = (event, round) => event.daily ? `${roundDay(event, round)}_${round}` : `${round}`;

  const resultRef = (eventRef, uid, day) => eventRef.collection("users").doc(uid).collection("results").doc(day);

  async function createRoom(event, eventRef, round, group) {
    const uids = group.members.map((m) => m.uid);
    const hash = crypto.createHash("sha1").update([...uids].sort().join("|")).digest("hex").slice(0, 12);
    const postId = `event_match_${event.id}_r${roundKey(event, round)}_${hash}`;
    const [resortName, shortName] = RESORTS[group.resortId] || [group.resortId, group.resortId];
    const names = group.members.map((m) => m.nickname || "라이더");
    const roomRef = db.collection("gatherings").doc(postId);
    const size = uids.length;
    const created = await db.runTransaction(async (tx) => {
      const refs = uids.map((u) => eventRef.collection("users").doc(u));
      const snaps = await tx.getAll(...refs);
      const results = await tx.getAll(...uids.map((u) => resultRef(eventRef, u, group.day)));
      // 그사이 취소하거나 내용을 바꾼 사람이 있으면 이 조합은 만들지 않음
      const ok = snaps.every((s, i) => s.exists &&
        (results[i].data()?.postId || "") === group.members[i].oldPostId &&
        toMillis(s.data().updatedAt) === group.members[i].updatedMs);
      if (!ok) return false;
      tx.set(roomRef, {
        title: `[${event.title}] ${dayKo(group.day)} ${shortName}`,
        content: `${resortName} ${event.daily ? "" : `${event.title} `}대화방입니다. 슬로프에서 만나요!`,
        resortName,
        slopes: ["전체 슬로프 (자유)"],
        discipline: "스키/보드 혼합",
        style: "자유 라이딩",
        skillLevel: "무관",
        purpose: "이벤트 랜덤 2인 매칭",
        dateText: dayKo(group.day),
        timeSlot: "대화방에서 조율",
        maxMembers: size - 1,
        currentMembers: size,
        authorName: names[0],
        authorUid: uids[0],
        participantNames: names,
        participantUids: uids,
        isAnonymous: false,
        hasMemberLeft: false,
        needsRefill: false,
        isCustomMatch: false,
        matchFilterAgeGroups: [],
        reportCount: 0,
        isBlinded: false,
        reportedUserIds: [],
        createdAt: Timestamp.now(),
        bumpedAt: null,
        isNewbiePost: false,
        newbieMode: "",
        currentAbility: "",
        growthGoal: "",
        // 이벤트: 끝날 때까지 대화방 유지 (다음 날도 이어서 탈 수 있게) / 상시 매칭: 타는 날까지
        targetDate: Timestamp.fromMillis(
          Date.parse(`${event.daily ? group.day : event.days[event.days.length - 1]}T00:00:00+09:00`)),
        pendingApplicationCount: 0,
      });
      tx.set(roomRef.collection("messages").doc("welcome"), {
        sender: "시스템",
        text: `${dayKo(group.day)} ${shortName}에서 함께 탈 ${size}명이 모였어요!\n` +
          "반갑게 인사하고 만날 시간과 장소를 정해보세요. 만남은 리조트·슬로프 같은 공개된 장소에서 해주세요 ⛷️🏂",
        time: FieldValue.serverTimestamp(),
        isMe: false,
        isSystem: true,
      });
      // 상대가 나가 혼자 남아 있던 이전 방은 종료
      group.members.forEach((m) => {
        if (m.oldRoomAlone) tx.update(db.collection("gatherings").doc(m.oldPostId), { closedAt: Timestamp.now() });
      });
      results.forEach((r) => tx.set(r.ref, {
        status: "matched",
        postId,
        resortId: group.resortId,
        memberUids: uids,
        createdAt: FieldValue.serverTimestamp(),
      }));
      return true;
    });
    if (!created) return false;
    await db.collection("notifications").doc(`${postId}_matched`).set({
      type: "random_match_success",
      postId,
      senderUid: "system",
      senderNickname: "시스템",
      targetUids: uids,
      title: "같이 탈 사람을 찾았어요!",
      body: `${dayKo(group.day)} ${shortName} · 대화방에서 인사해 보세요`,
      createdAt: FieldValue.serverTimestamp(),
    });
    return true;
  }

  async function runRound(event, round, nowMs = Date.now()) {
    const eventRef = db.collection("match_applications").doc(event.id);
    const runRef = eventRef.collection("runs").doc(roundKey(event, round));
    if ((await runRef.get()).data()?.finished) return null;
    const day = roundDay(event, round);
    if (!day) return null;
    const pastDays = event.days.filter((d) => d < day);
    const laterDays = event.days.filter((d) => d > day);
    const isLast = !event.daily && round === event.rounds.length - 1;
    const retryRound = event.rounds.findIndex((_, i) => i > round && roundDay(event, i) === day);
    /** 이 날짜에 짝이 필요한 신청자 */
    const waiting = async () => {
      const snap = await eventRef.collection("users").where("days", "array-contains", day).get();
      if (snap.empty) return [];
      const results = await db.getAll(...snap.docs.map((d) => resultRef(eventRef, d.id, day)));
      const roomIds = [...new Set(results.map((r) => r.data()?.postId).filter(Boolean))];
      const rooms = new Map();
      if (roomIds.length) {
        (await db.getAll(...roomIds.map((id) => db.collection("gatherings").doc(id))))
          .forEach((r) => rooms.set(r.id, r.data()?.participantUids || []));
      }
      const list = [];
      snap.docs.forEach((doc, i) => {
        const res = results[i].data();
        const entry = { doc, oldPostId: res?.postId || "", oldRoomAlone: false, avoid: res?.memberUids || [] };
        if (res?.status === "matched") {
          const inRoom = rooms.get(res.postId) || [];
          const stayed = inRoom.includes(doc.id);
          entry.oldRoomAlone = stayed && inRoom.length === 1;
          // 직접 나간 사람은 '다른 사람 찾기'를 눌렀을 때만 (못 가서 나간 사람을 다시 매칭하지 않음)
          const wants = !stayed && (doc.data().rematch || []).includes(day);
          if (!entry.oldRoomAlone && !wants) return;
        }
        list.push(entry);
      });
      return list;
    };
    const summary = { day, applicants: 0, matched: 0, rooms: 0, groupsOf3Plus: 0 };

    // 매칭하는 사이 취소한 사람이 있으면 남은 사람끼리 다시 맞춤 (최대 3번)
    for (let pass = 0; pass < 3; pass++) {
      const entries = await waiting();
      const users = await loadUsers(entries.map((e) => e.doc.id));
      const pool = entries
        .map(({ doc, ...e }) => ({ ...doc.data(), ...e, uid: doc.id, updatedMs: toMillis(doc.data().updatedAt) }))
        .filter((a) => users.has(a.uid) && !sanctioned(users.get(a.uid), nowMs));
      if (pass === 0) summary.applicants = pool.length;
      const blocks = new Map(pool.map((a) => [a.uid,
        new Set((users.get(a.uid).blockedUsers || []).map((x) => String(x).trim().toLowerCase()))]));
      const hits = (a, b) => [b.uid, users.get(b.uid).nickname, b.nickname]
        .some((k) => k && blocks.get(a.uid).has(String(k).trim().toLowerCase()));
      // 차단한 사이, 그리고 같은 날 이미 매칭됐다가 헤어진 사이는 묶지 않음
      const isBlocked = (a, b) => hits(a, b) || hits(b, a) || a.avoid.includes(b.uid) || b.avoid.includes(a.uid);

      // 앞선 날에 이미 만난 사이
      const met = new Set();
      const refs = pool.flatMap((a) => pastDays.map((d) => resultRef(eventRef, a.uid, d)));
      if (refs.length) {
        (await db.getAll(...refs)).forEach((r) => {
          const me = r.ref.parent.parent.id;
          (r.data()?.memberUids || []).forEach((u) => met.add(`${me}|${u}`));
        });
      }
      const hasMet = (a, b) => met.has(`${a.uid}|${b.uid}`) || met.has(`${b.uid}|${a.uid}`);

      const { groups } = event.daily
        ? matchParties(pool, { day, isBlocked, hasMet })
        : matchApplicants(pool, { days: [day], isBlocked, hasMet });
      let conflicts = 0;
      for (const g of groups) {
        if (await createRoom(event, eventRef, round, g)) {
          summary.rooms++;
          summary.matched += g.members.length;
          if (g.members.length > 2) summary.groupsOf3Plus++;
        } else {
          conflicts++;
        }
      }
      if (!conflicts) break;
    }

    // 짝을 못 찾은 사람 안내 (다음 날도 골랐으면 다음 회차에 자동으로 다시 매칭)
    const rest = await waiting();
    for (let i = 0; i < rest.length; i += 400) {
      const batch = db.batch();
      rest.slice(i, i + 400).forEach((e) => {
        // 혼자 남은 방의 기록은 재매칭 전까지 그대로 두고, 재매칭도 실패했을 때 정리
        if (retryRound >= 0 && e.oldPostId) return;
        batch.set(resultRef(eventRef, e.doc.id, day), {
          status: "unmatched", memberUids: e.avoid, createdAt: FieldValue.serverTimestamp(),
        });
      });
      await batch.commit();
    }
    const restDocs = rest.map((e) => e.doc);
    const hasLater = (d) => d.data().days.some((x) => laterDays.includes(x));
    const retry = retryRound >= 0 ? restDocs : [];
    const again = retryRound >= 0 ? [] : restDocs.filter(hasLater);
    const ended = retryRound >= 0 ? [] : restDocs.filter((d) => !hasLater(d));
    const notify = async (key, docs, title, body) => {
      if (!docs.length) return;
      await db.collection("notifications").doc(`match_apply_${event.id}_r${roundKey(event, round)}_${key}`).set({
        type: "match_apply_result",
        postId: event.daily ? "match_daily" : "match_apply",
        senderUid: "system",
        senderNickname: "시스템",
        targetUids: docs.map((d) => d.id),
        title,
        body,
        createdAt: FieldValue.serverTimestamp(),
      });
    };
    await notify("retry", retry, `${dayKo(day)} 아직 짝을 찾는 중이에요`, `밤 ${hourKo(event.rounds[retryRound])}에 한 번 더 찾아볼게요. 스키장을 더 고르면 매칭이 잘 돼요!`);
    await notify("again", again, `${dayKo(day)} 짝을 찾지 못했어요`, event.daily
      ? `다른 날 신청은 그대로예요. 그 전날 밤 ${hourKo(event.rounds[0])}에 다시 찾아볼게요!`
      : `다음 날 신청은 그대로예요. 내일 밤 ${hourKo(event.rounds[0])}에 다시 찾아볼게요!`);
    await notify("ended", ended, `${dayKo(day)} 짝을 찾지 못했어요`, "같은 스키장 모집글을 둘러보거나 직접 글을 올려보세요.");
    summary.unmatched = rest.length;

    // 마지막 회차가 끝나면 성별·조건이 담긴 신청서는 모두 삭제 (날짜별 결과는 남김)
    if (isLast) {
      const all = await eventRef.collection("users").get();
      for (let i = 0; i < all.docs.length; i += 400) {
        const batch = db.batch();
        all.docs.slice(i, i + 400).forEach((d) => batch.delete(d.ref));
        await batch.commit();
      }
    }
    // 상시 매칭: 남은 날이 없는 신청서는 그날 마지막 회차 뒤에 삭제 (날짜별 결과는 남김)
    if (event.daily && retryRound < 0) {
      const done = await eventRef.collection("users").where("days", "array-contains", day).get();
      // 그사이 다른 날을 더 신청한 사람의 신청서는 지우지 않음
      await Promise.all(done.docs.filter((d) => !hasLater(d))
        .map((d) => d.ref.delete({ lastUpdateTime: d.updateTime }).catch(() => {})));
    }
    await runRef.set({ ...summary, finished: true, finishedAt: FieldValue.serverTimestamp() });
    logger.info(`[matchApply] ${event.id} ${round + 1}차 매칭 완료`, summary);
    return summary;
  }

  /** 신청 인원 수만 공개 (누가 신청했는지는 공개하지 않음) */
  async function updateCount(eventId) {
    if (eventId === DAILY_ID) return; // 상시 매칭은 인원 수를 공개하지 않음
    const agg = await db.collection("match_applications").doc(eventId).collection("users").count().get();
    await db.collection("app_config").doc("match_apply_count").set({ eventId, count: agg.data().count });
  }

  return { loadEvent, runRound, updateCount };
};
