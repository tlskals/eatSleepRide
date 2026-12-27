// 실행: node functions/store_version.test.js (--live 를 붙이면 실제 스토어도 읽음)
const assert = require("node:assert");
const s = require("./store_version");

for (const [cur, found, want] of [
  ["2.1.5", "2.2.0", true], ["2.1.2", "2.1.5", true], ["2.9.9", "3.0.0", true], ["2.9.0", "2.10.0", true], ["", "2.2.0", true],
  ["2.2.0", "2.2.0", false], ["2.2.0", "2.1.5", false], ["2.10.0", "2.9.0", false],
  ["2.2.0", "16.0.1", false], ["2.2.0", null, false], ["2.2.0", "기기에 따라 다름", false],
]) assert.strictEqual(s.shouldRaise(cur, found), want, `${cur} -> ${found}`);

assert.strictEqual(s.parseIos('{"results":[{"version":"2.2.0"}]}'), "2.2.0");
assert.strictEqual(s.parseIos('{"results":[]}'), null);
assert.strictEqual(s.parsePlay('x[[["2.2.0"]],y'), "2.2.0");
assert.strictEqual(s.parsePlay('[[["2.2.0"]] [[["9.0.1"]]'), null);
assert.strictEqual(s.parsePlay("<html>"), null);

const run = async (stored, ios, play) => {
  let saved = null;
  const db = {
    collection: () => ({ doc: () => "ref" }),
    runTransaction: (f) => f({ get: async () => ({ data: () => stored }), set: (_, d) => { saved = d; } }),
  };
  const readStore = async (url) => {
    const v = url === s.IOS_URL ? ios : play;
    if (!v) throw new Error("down");
    return v;
  };
  await s.checkStores({ db, FieldValue: { serverTimestamp: () => "t" }, logger: { info() {}, warn() {} }, readStore });
  return saved;
};

(async () => {
  const now = { ios_latest: "2.1.5", android_latest: "2.1.5", ios_min: "" };
  assert.deepStrictEqual(await run(now, "2.2.0", "2.1.5"), { ios_latest: "2.2.0", updatedAt: "t" });
  assert.deepStrictEqual(await run(now, null, "2.2.0"), { android_latest: "2.2.0", updatedAt: "t" });
  assert.strictEqual(await run(now, "2.1.5", "2.1.5"), null);
  assert.strictEqual(await run(now, null, null), null);
  if (process.argv.includes("--live")) {
    console.log("ios", await s.read(s.IOS_URL, s.parseIos), "android", await s.read(s.PLAY_URL, s.parsePlay));
  }
  console.log("ok");
})();
