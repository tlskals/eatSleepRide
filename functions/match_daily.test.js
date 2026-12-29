// 상시 매칭 규칙 검증: node functions/match_daily.test.js
const { matchParties, dailyAccepts, dailyEvent, dueRound, roundDay } = require("./match_apply");
const assert = require("assert");
const DAY = "2027-01-05";
const P = (uid, o = {}) => ({ uid, days: [DAY], resorts: ["vivaldi"], discipline: "스노보드", level: "중급", ageGroup: "30대",
  wantDiscipline: "any", wantLevels: [], wantAges: [], partySize: 0, timeSlot: "any", flexible: false, ...o });
const run = (l, o = {}) => matchParties(l, { day: DAY, ...o });
const sizes = (r) => r.groups.map((g) => g.members.length).sort();
const many = (n, o) => [...Array(n)].map((_, i) => P(`u${i}`, o));

// 인원수
assert.deepEqual(sizes(run(many(2))), [2]);
assert.deepEqual(sizes(run(many(3))), [3], "상관없음 3명은 모두 함께");
assert.deepEqual(sizes(run(many(3, { partySize: 4 }))), [], "4명을 원하면 3명으로는 묶지 않음");
assert.deepEqual(sizes(run(many(3, { partySize: 4, flexible: true }))), [3], "flexible 이면 인원수도 풀림");
assert.deepEqual(sizes(run(many(8, { partySize: 4 }))), [4, 4]);
assert.deepEqual(sizes(run([P("a", { partySize: 2 }), P("b"), P("c", { partySize: 3 })])), [2], "2명을 원하는 조합에 끼워 넣지 않음");
assert.deepEqual(sizes(run([P("a", { partySize: 2 }), P("b", { partySize: 3 })])), []);
assert.deepEqual(sizes(run([...many(5)])), [2, 3]);
// 조건
assert(dailyAccepts(P("a", { wantDiscipline: "보드" }), P("b")));
assert(!dailyAccepts(P("a", { wantDiscipline: "스키" }), P("b")));
assert.deepEqual(sizes(run([P("a", { wantAges: ["20대"] }), P("b")])), [], "한쪽 조건만 안 맞아도 묶지 않음");
assert.deepEqual(sizes(run([P("a", { wantAges: ["20대"], flexible: true }), P("b")])), [2], "조건을 건 사람이 풀면 가능");
assert.deepEqual(sizes(run([P("a", { wantAges: ["20대"] }), P("b", { flexible: true })])), [], "안 켠 사람의 조건은 지킴");
assert.deepEqual(sizes(run([P("a", { wantLevels: ["초급", "중급"] }), P("b", { wantLevels: ["상급", "중급"] })])), [2]);
// 항상 지킴
assert.deepEqual(sizes(run(many(2, { flexible: true }), { isBlocked: () => true })), []);
assert.deepEqual(sizes(run([P("a", { flexible: true }), P("b", { flexible: true, resorts: ["jisan"] })])), []);
assert.deepEqual(sizes(run([P("a", { flexible: true }), P("b", { flexible: true, days: ["2027-01-06"] })])), []);
// 셋이 모두 갈 수 있는 스키장이 없으면 셋으로 묶지 않음
assert.deepEqual(sizes(run([P("a", { resorts: ["x", "y"] }), P("b", { resorts: ["y", "z"] }), P("c", { resorts: ["z", "x"] })])), [2]);

// 일정
const e = dailyEvent(Date.parse("2027-01-04T20:00:05+09:00"));
assert.equal(dueRound(e, Date.parse("2027-01-04T20:00:05+09:00")), 0);
assert.equal(dueRound(e, Date.parse("2027-01-04T22:00:05+09:00")), 1);
for (const h of ["21", "23"]) assert.equal(dueRound(e, Date.parse(`2027-01-04T${h}:00:05+09:00`)), -1, "새해 이벤트 시각에는 상시 매칭을 돌리지 않음");
assert.deepEqual([0, 1].map((r) => roundDay(e, r)), [DAY, DAY]);
assert.equal(e.days[e.days.length - 1], "2027-01-07");

// 무작위 신청자로 규칙 위반이 없는지 확인
const pick = (a) => a[Math.floor(Math.random() * a.length)];
const sub = (a, k) => [...a].sort(() => Math.random() - 0.5).slice(0, k);
const R = ["gonjiam", "vivaldi", "jisan", "phoenix", "high1", "yongpyong"];
for (const [n, reps] of [[6, 100], [15, 60], [60, 5], [300, 1]]) {
  let rate = 0;
  const t = Date.now();
  for (let k = 0; k < reps; k++) {
    const list = [...Array(n)].map((_, i) => P(`u${i}`, {
      discipline: pick(["스노보드", "스노보드", "스키"]), level: pick(["초급", "초중급", "중급", "상급"]), ageGroup: pick(["20대", "30대", "40대"]),
      resorts: sub(R, 1 + Math.floor(Math.random() * 3)), wantDiscipline: pick(["any", "any", "보드", "스키"]),
      wantLevels: pick([[], [], ["중급", "상급"]]), wantAges: pick([[], ["20대", "30대"], ["40대"]]),
      partySize: pick([0, 0, 2, 3, 4]), flexible: Math.random() < 0.7, timeSlot: pick(["any", "morning", "night"]),
    }));
    const res = run(list);
    const seen = new Set();
    for (const g of res.groups) {
      const size = g.members.length;
      assert(size >= 2 && size <= 4);
      for (const m of g.members) {
        assert(!seen.has(m.uid));
        seen.add(m.uid);
        assert(m.resorts.includes(g.resortId));
        if (!m.flexible) {
          assert(!m.partySize || m.partySize === size);
          assert(g.members.every((o) => o === m || dailyAccepts(m, o)));
        }
      }
    }
    assert.equal(seen.size + res.unmatched.length, n);
    rate += seen.size / n;
  }
  console.log(`${n}명: 평균 매칭률 ${Math.round((rate / reps) * 100)}%, 회당 ${Math.round((Date.now() - t) / reps)}ms`);
}
console.log("ok");
