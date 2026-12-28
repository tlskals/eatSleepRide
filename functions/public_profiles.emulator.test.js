// 로컬 에뮬레이터에서만 실행 (firebase emulators:exec --only firestore --project demo-profile "node functions/public_profiles.emulator.test.js")
if (!process.env.FIRESTORE_EMULATOR_HOST) throw new Error("에뮬레이터에서만 실행할 수 있어요");
const assert = require("assert");
const PID = process.env.GCLOUD_PROJECT;
const b64 = (o) => Buffer.from(JSON.stringify(o)).toString("base64url");
const token = (uid) => `${b64({ alg: "none" })}.${b64({ sub: uid, user_id: uid, iss: `https://securetoken.google.com/${PID}`, aud: PID, iat: 1, exp: 9999999999 })}.`;
const enc = (v) => typeof v === "boolean" ? { booleanValue: v } : { stringValue: v };
const url = `http://${process.env.FIRESTORE_EMULATOR_HOST}/v1/projects/${PID}/databases/(default)/documents/public_profiles`;
const call = async (uid, path, method = "GET", data) => (await fetch(url + path, {
  method,
  headers: uid ? { Authorization: `Bearer ${token(uid)}` } : {},
  body: data && JSON.stringify({ fields: Object.fromEntries(Object.entries(data).map(([k, v]) => [k, enc(v)])) }),
})).status;
const PHOTO = "https://firebasestorage.googleapis.com/v0/b/x/o/profile_photos%2Fa%2F1.jpg?alt=media";
const open = { isPublic: true, photoUrl: PHOTO, homeResort: "곤지암", preferredDiscipline: "스키/보드 혼합", level: "중급", ageGroup: "30대" };

(async () => {
  assert.equal(await call("a", "/a", "PATCH", open), 200, "본인 저장");
  assert.equal(await call("b", "/a"), 200, "다른 회원 읽기");
  assert.equal(await call(null, "/a"), 403, "비로그인 읽기");
  assert.equal(await call("b", ""), 403, "전체 목록 읽기");
  assert.equal(await call("b", "/a", "PATCH", open), 403, "남의 프로필 수정");
  assert.equal(await call("a", "/a", "PATCH", { ...open, email: "x" }), 403, "허용 안 된 항목");
  assert.equal(await call("a", "/a", "PATCH", { ...open, photoUrl: "https://evil.example/a.jpg" }), 403, "외부 사진 주소");
  assert.equal(await call("a", "/a", "PATCH", { ...open, isPublic: false }), 403, "비공개인데 정보 포함");
  assert.equal(await call("a", "/a", "PATCH", { isPublic: false }), 200, "비공개 저장(사진 없음)");
  assert.equal(await call("b", "/a", "DELETE"), 403, "남의 프로필 삭제");
  assert.equal(await call("a", "/a", "DELETE"), 200, "본인 삭제");
  console.log("✅ public_profiles 규칙 통과");
})().catch((e) => { console.error(e); process.exit(1); });
