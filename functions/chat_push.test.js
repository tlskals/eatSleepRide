const assert = require("node:assert");
const { groupChatPush } = require("./chat_push");

const base = () => ({ android: { notification: { sound: "default" } }, apns: { headers: { "apns-priority": "10" }, payload: { aps: { badge: 1 } } } });

const a = groupChatPush(base(), { type: "chat_message", postId: "room1" });
assert.equal(a.android.notification.tag, "chat_room1");
assert.equal(a.android.notification.sound, "default");
// 교체하면 지난 메시지를 펼쳐 볼 수 없으므로 iOS는 묶기만 함
assert.equal(a.apns.headers["apns-collapse-id"], undefined);
assert.equal(a.apns.headers["apns-priority"], "10");
assert.equal(a.apns.payload.aps["thread-id"], "chat_room1");

// 다른 방은 섞이지 않음
assert.notEqual(groupChatPush(base(), { type: "chat_message", postId: "room2" }).android.notification.tag, "chat_room1");
// 대화가 아니거나 방을 모르면 그대로
assert.deepEqual(groupChatPush(base(), { type: "ride_join", postId: "room1" }), base());
assert.deepEqual(groupChatPush(base(), { type: "chat_message", postId: "" }), base());
console.log("chat_push ok");
