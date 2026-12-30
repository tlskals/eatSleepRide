// 동행 횟수·탈퇴 방 유지를 메모리 DB로 검증: node functions/ride_counts.test.js
const assert = require("assert");
const lib = require("./ride_counts");
const { fakeDb } = require("./fake_db");

const Timestamp = { fromMillis: (ms) => new Date(ms) };
const FieldValue = { increment: (n) => ({ inc: n }) };
const at = (s) => Date.parse(`${s}+09:00`);
const d = (s) => new Date(at(s));

(async () => {
  const db = fakeDb();
  const svc = lib.create({ db, FieldValue, Timestamp });
  const count = (u) => db.store.get(`ride_counts/${u}`)?.count || 0;
  for (const u of ["a", "b", "c", "x", "k", "l"]) await db.collection("users").doc(u).set({ nickname: u });
  const room = async (id, day, uids, talk, o = {}) => {
    const ref = db.collection("gatherings").doc(id);
    await ref.set({ createdAt: d(`${day}T09:00:00`), targetDate: d(`${day}T00:00:00`), participantUids: uids, participantNames: uids.map((u) => `닉${u}`), purpose: "같이타요", ...o });
    let i = 0;
    for (const u of talk) await ref.collection("messages").doc(`m${i++}`).set({ sender: `닉${u}`, senderUid: u, realSenderName: u, text: `안녕 ${u}`, isSystem: false });
    await ref.collection("messages").doc("sys").set({ sender: "시스템", senderUid: "x", text: "닉a님이 개설", isSystem: true });
    return ref;
  };

  // 뉴비존·일반·매칭 구분 없이 셈, 말이 없던 사람(c)은 제외
  await room("newbie", "2026-12-30", ["a", "b", "c"], ["a", "b", "a"], { isNewbiePost: true });
  await room("early", "2026-12-30", ["a", "x"], ["a", "x"], { closedAt: d("2026-12-30T15:50:00") }); // 타기 전에 종료
  await room("alone", "2026-12-30", ["x"], ["x"]);
  await room("oper", "2026-12-30", ["a", "x"], ["a", "x"], { purpose: "운영자 메시지" });
  await room("before", "2026-12-29", ["a", "x"], ["a", "x"]);
  await room("later", "2026-12-31", ["c", "x"], ["c", "x"]);
  const far = d("2099-12-31T00:00:00");
  await room("forever", "2026-12-30", ["k", "l"], ["k", "l"], { targetDate: far, createdAt: far, rideDate: d("2026-12-30T00:00:00") });

  await svc.countFinishedRides(at("2026-12-30T23:00:00"));
  assert.strictEqual(count("a"), 0, "타는 날이 끝나기 전에는 세지 않음");
  await svc.countFinishedRides(at("2026-12-31T03:30:00"));
  await svc.countFinishedRides(at("2026-12-31T03:40:00")); // 다시 돌아도 그대로
  assert.deepStrictEqual(["a", "b", "c", "x"].map(count), [1, 1, 0, 0]);
  assert.deepStrictEqual(["k", "l"].map(count), [1, 1], "기간 없이 열어둔 방도 탄 날 기준으로 셈");
  assert.strictEqual(db.store.get("users/a").completedRidesCount, 1);
  assert.strictEqual(db.store.get("users/a").nickname, "a");
  assert.strictEqual(db.store.get("users/a").snowPoints, 50, "동행 1회에 50P, 다시 돌아도 한 번만");

  // 같은 두 사람은 30일에 한 번, 새로운 사람이 있으면 셈
  await room("again", "2027-01-05", ["a", "b"], ["a", "b"]);
  await room("mixed", "2027-01-06", ["a", "b", "c"], ["a", "b", "c"]);
  await svc.countFinishedRides(at("2027-01-07T03:30:00"));
  assert.deepStrictEqual(["a", "b", "c", "x"].map(count), [2, 2, 2, 1]); // c: later(12/31) + mixed
  await room("month", "2027-01-29", ["a", "b"], ["a", "b"]);
  await svc.countFinishedRides(at("2027-01-30T03:30:00"));
  assert.strictEqual(count("a"), 3, "30일이 지나면 다시 셈");

  // 배지: 모집글 / 뉴비존 스승 / 스키장 수를 따로 셈
  const stat = (u) => { const s = db.store.get(`ride_counts/${u}`) || {}; return [s.count || 0, s.postCount || 0, s.teachCount || 0, s.resortCount || 0]; };
  for (const u of ["t", "s1", "s2", "m", "p", "q"]) await db.collection("users").doc(u).set({ nickname: u });
  const nb = (mode, authorUid, resortName) => ({ isNewbiePost: true, newbieMode: mode, authorUid, resortName });
  await room("mentor", "2027-02-01", ["t", "s1", "s2"], ["t", "s1", "s2"], nb("mentor", "t", "하이원리조트 (정선)"));
  await room("mentee", "2027-02-01", ["m", "p"], ["m", "p"], nb("mentee", "m", "지산리조트 (이천)"));
  await room("buddy", "2027-02-01", ["t", "p"], ["t", "p"], nb("buddy", "t", "하이원 리조트"));
  await room("post", "2027-02-02", ["t", "q"], ["t", "q"], { authorUid: "q", resortName: "지산포레스트 (이천)" });
  await room("event_match_daily_r1_x", "2027-02-02", ["s1", "q"], ["s1", "q"], { purpose: "이벤트 랜덤 2인 매칭", resortName: "하이원" });
  await room("notmatch", "2027-02-02", ["s2", "m"], ["s2", "m"], { purpose: "같이타요 (랜덤 매칭 아님)" });
  await svc.countFinishedRides(at("2027-02-03T03:30:00"));
  const match = (u) => db.store.get(`ride_counts/${u}`).matchCount || 0;
  assert.deepStrictEqual(["s1", "q", "s2", "m", "t"].map(match), [1, 1, 0, 0, 0], "매칭방만 매칭으로 셈");
  assert.deepStrictEqual(stat("t"), [3, 1, 1, 2], "하이원 두 번은 한 곳, 뉴비끼리는 스승 아님");
  assert.deepStrictEqual(stat("s1"), [2, 1, 0, 1]);
  assert.deepStrictEqual(stat("m"), [2, 1, 0, 1], "일일제자 글쓴이는 스승이 아님");
  assert.deepStrictEqual(stat("p"), [2, 0, 1, 2]);
  assert.deepStrictEqual(stat("q"), [2, 2, 0, 2]);
  assert.deepStrictEqual(db.store.get("ride_resorts/t").resorts.sort(), ["high1", "jisan"]);
  assert.deepStrictEqual(lib.teachersOf({ ...nb("mentee", "m"), participantUids: ["m", "p", "q"] }), []);

  // 스키장 이름 표기가 달라도 같은 곳, 13곳을 모두 앎
  const { resortKey, RESORTS } = require("./resort_key");
  assert.strictEqual(RESORTS.length, 13);
  assert.deepStrictEqual(["모나용평 (평창)", "지산리조트 (이천)", "지산포레스트 (이천)", "O2", "휘닉스파크 (평창)", "같이타요", ""].map(resortKey), ["yongpyong", "jisan", "jisan", "o2", "phoenix", "", ""]);

  // 방장 탈퇴: 남은 사람은 24시간 볼 수 있고, 방장 정보는 남지 않음
  const now = at("2027-02-01T12:00:00");
  const kept = await room("kept", "2027-02-01", ["a", "b"], ["a", "b"], { authorUid: "a", authorName: "닉a", content: "소개" });
  await kept.collection("messages").doc("pic").set({ sender: "닉a", senderUid: "a", mediaUrl: "u", isSystem: false });
  assert.strictEqual(await svc.closeRoomForWithdrawal("a", await kept.get(), now), true);
  const g = db.store.get("gatherings/kept");
  assert.deepStrictEqual([g.participantUids, g.participantNames, g.authorUid, g.authorName, g.isBlinded], [["b"], ["닉b"], "", lib.LEFT_NAME, true]);
  assert.strictEqual(+g.closedAt, now);
  const rest = [...db.store].filter(([k]) => k.startsWith("gatherings/kept"));
  assert(!JSON.stringify(rest).includes("닉a"), "방장 닉네임이 남지 않음");
  assert(rest.every(([, v]) => v.senderUid !== "a"));
  assert(!db.store.has("gatherings/kept/messages/pic"));
  assert.strictEqual(db.store.get("gatherings/kept/messages/m0").text, "안녕 a");
  assert.strictEqual(db.store.get("gatherings/kept/messages/m1").senderUid, "b");

  // 이미 종료한 방은 종료 시각과 안내를 그대로 둠 / 혼자였거나 오래된 방은 바로 삭제 대상
  const ended = await room("ended", "2027-02-01", ["a", "b"], ["a"], { authorUid: "a", authorName: "익명의라이더 A", isAnonymous: true, closedAt: new Date(now - 6e5) });
  assert.strictEqual(await svc.closeRoomForWithdrawal("a", await ended.get(), now), true);
  assert.strictEqual(+db.store.get("gatherings/ended").closedAt, now - 6e5);
  assert(!db.store.has("gatherings/ended/messages/host_left"));
  for (const [id, uids, o] of [["solo", ["a"], {}], ["old", ["a", "b"], { closedAt: new Date(now - 25 * 36e5) }]]) {
    assert.strictEqual(await svc.closeRoomForWithdrawal("a", await (await room(id, "2027-02-01", uids, [], o)).get(), now), false);
  }
  await svc.deleteRideRecords("a");
  assert(!db.store.has("ride_counts/a"));
  await svc.deleteRideRecords("t");
  assert(!db.store.has("ride_resorts/t"), "탈퇴하면 스키장 기록도 삭제");
  assert(![...db.store.values()].some((v) => (v.uids || []).includes("a")));
  console.log("ride_counts ok");
})().catch((e) => { console.error(e); process.exit(1); });
