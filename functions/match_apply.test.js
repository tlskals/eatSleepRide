// 신청형 매칭 규칙 검증: node functions/match_apply.test.js
const { matchApplicants, prefAccepts, dueRound, roundDay, DEFAULT_EVENT } = require("./match_apply");
const assert = require("assert");
const D = DEFAULT_EVENT.days;
const P = (uid, gender, o = {}) => ({ uid, nickname: uid, gender, ageGroup: "20대", days: D, resorts: ["vivaldi"], timeSlot: "any", pref: "any", flexible: false, ...o });
const run = (l, o = {}) => matchApplicants(l, { days: D, ...o });
const sizes = (r) => r.groups.map((g) => g.members.length);
const opp = { pref: "opposite" };
const oppFlex = { pref: "opposite", flexible: true };

assert.deepEqual(sizes(run([P("a", "남자", opp), P("b", "여자", opp)])), [2]);
assert.deepEqual(sizes(run([P("a", "남자", { ageGroup: "30대", flexible: true }), P("b", "여자", { flexible: true })])), [], "나이대는 풀지 않음");
assert.deepEqual(sizes(run([P("a", "남자", opp), P("b", "남자", oppFlex)])), [], "한쪽만 켠 경우");
assert.deepEqual(sizes(run([P("a", "남자", oppFlex), P("b", "남자", oppFlex), P("c", "남자", oppFlex)])), [3]);
assert.deepEqual(sizes(run([P("a", "남자", oppFlex), P("b", "여자", oppFlex), P("c", "남자", oppFlex)])), [2], "원하는 짝에는 끼워 넣지 않음");
let r = run([P("a", "여자", { pref: "same" }), P("b", "여자", { pref: "same" }), P("c", "남자")]);
assert.deepEqual(r.groups[0].members.map((m) => m.gender), ["여자", "여자"]);
assert.deepEqual(sizes(run([P("a", "남자"), P("b", "남자")], { isBlocked: () => true })), [], "차단");
assert.deepEqual(sizes(run([P("a", "남자", { days: [D[0]] }), P("b", "남자", { days: [D[1]] })])), [], "날짜 다름");
assert.deepEqual(sizes(run([P("a", "남자", { days: [D[0]] }), P("b", "남자", { days: [D[0]] })], { days: D.slice(1) })), [], "지난 날짜");
r = run([P("a", "남자", { resorts: ["jisan", "vivaldi"] }), P("b", "남자", { resorts: ["vivaldi", "gonjiam"] })]);
assert.equal(r.groups[0].resortId, "vivaldi");
r = run([P("a", "남자", { resorts: ["r1"] }), P("b", "남자", { resorts: ["r1", "r2"] }), P("c", "남자", { resorts: ["r2", "r3"] }), P("d", "남자", { resorts: ["r3"] })]);
assert.equal(r.groups.length, 2, "아무도 남지 않는 조합을 찾음");

const at = (s) => dueRound(DEFAULT_EVENT, Date.parse(s));
assert.equal(at("2026-12-30T21:00:03+09:00"), 0);
assert.equal(at("2026-12-30T23:00:03+09:00"), 1);
for (const h of ["20", "22"]) assert.equal(at(`2026-12-30T${h}:00:03+09:00`), -1);
assert.equal(at("2026-12-31T21:00:03+09:00"), 2);
assert.equal(at("2026-12-30T22:00:03+09:00"), -1);
assert.equal(at("2026-12-29T21:00:03+09:00"), -1);
assert.equal(at("2027-01-01T23:00:03+09:00"), 5);
assert.equal(at("2027-01-02T21:00:03+09:00"), -1);
assert.deepEqual([0, 1, 2, 3, 4, 5].map((r) => roundDay(DEFAULT_EVENT, r)), [D[0], D[0], D[1], D[1], D[2], D[2]]);

// 어제 만난 a-b, c-d 는 오늘 서로 바꿔서 만남. 둘뿐이면 다시 만남
const met = (x, y) => ["ab", "cd"].includes([x.uid, y.uid].sort().join(""));
for (let i = 0; i < 30; i++) {
  r = run(["a", "b", "c", "d"].map((u) => P(u, "남자")), { hasMet: met });
  assert(r.groups.length === 2 && r.groups.every((g) => !met(...g.members)), "새로운 사람 우선");
}
assert.equal(run([P("a", "남자"), P("b", "남자")], { hasMet: met }).groups.length, 1);

// 무작위 신청자로 규칙 위반이 없는지 확인
const R = ["gonjiam", "vivaldi", "jisan", "phoenix", "high1", "yongpyong"];
const pick = (a) => a[Math.floor(Math.random() * a.length)];
const sub = (a, k) => [...a].sort(() => Math.random() - 0.5).slice(0, k);
for (const [n, reps] of [[15, 100], [60, 10], [300, 1]]) {
  let rate = 0;
  const t = Date.now();
  for (let k = 0; k < reps; k++) {
    const list = [...Array(n)].map((_, i) => P(`u${i}`, Math.random() < 0.75 ? "남자" : "여자", {
      ageGroup: pick(["20대", "20대", "30대", "40대"]), days: sub(D, 1 + Math.floor(Math.random() * 3)),
      resorts: sub(R, 1 + Math.floor(Math.random() * 3)), pref: Math.random() < 0.72 ? "opposite" : pick(["any", "any", "same"]),
      flexible: Math.random() < 0.6, timeSlot: pick(["any", "morning", "night"]),
    }));
    const res = run(list);
    const seen = new Set();
    for (const g of res.groups) {
      assert(g.members.length >= 2 && g.members.length <= 4);
      for (const m of g.members) {
        assert(!seen.has(m.uid));
        seen.add(m.uid);
        assert(m.days.includes(g.day) && m.resorts.includes(g.resortId) && m.ageGroup === g.members[0].ageGroup);
        if (!m.flexible) assert(g.members.length === 2 && g.members.every((o) => o === m || prefAccepts(m, o)));
      }
    }
    assert.equal(seen.size + res.unmatched.length, n);
    rate += seen.size / n;
  }
  console.log(`${n}명: 평균 매칭률 ${Math.round((rate / reps) * 100)}%, 회당 ${Math.round((Date.now() - t) / reps)}ms`);
}
console.log("ok");
