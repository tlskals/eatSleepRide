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
  for (const u of ["a", "b", "c", "x"]) await db.collection("users").doc(u).set({ nickname: u });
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

  await svc.countFinishedRides(at("2026-12-30T23:00:00"));
  assert.strictEqual(count("a"), 0, "타는 날이 끝나기 전에는 세지 않음");
  await svc.countFinishedRides(at("2026-12-31T03:30:00"));
  await svc.countFinishedRides(at("2026-12-31T03:40:00")); // 다시 돌아도 그대로
  assert.deepStrictEqual(["a", "b", "c", "x"].map(count), [1, 1, 0, 0]);
  assert.strictEqual(db.store.get("users/a").completedRidesCount, 1);
  assert.strictEqual(db.store.get("users/a").nickname, "a");

  // 같은 두 사람은 30일에 한 번, 새로운 사람이 있으면 셈
  await room("again", "2027-01-05", ["a", "b"], ["a", "b"]);
  await room("mixed", "2027-01-06", ["a", "b", "c"], ["a", "b", "c"]);
  await svc.countFinishedRides(at("2027-01-07T03:30:00"));
  assert.deepStrictEqual(["a", "b", "c", "x"].map(count), [2, 2, 2, 1]); // c: later(12/31) + mixed
  await room("month", "2027-01-29", ["a", "b"], ["a", "b"]);
  await svc.countFinishedRides(at("2027-01-30T03:30:00"));
  assert.strictEqual(count("a"), 3, "30일이 지나면 다시 셈");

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
  assert(![...db.store.values()].some((v) => (v.uids || []).includes("a")));
  console.log("ride_counts ok");
})().catch((e) => { console.error(e); process.exit(1); });
