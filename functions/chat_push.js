/**
 * 💬 같은 대화방의 푸시를 기기에서 한 묶음으로 정리
 * - iOS: thread-id가 같으면 한 묶음으로 접히고, 누르면 펼쳐져 메시지를 모두 볼 수 있음
 * - Android: tag가 같으면 이전 알림을 교체 (방마다 1개). 새 버전 앱은 여러 줄로 덮어씀 (android_chat_notification.dart)
 * 대화 메시지가 아니거나 방을 모르는 알림은 그대로 둠
 */
function groupChatPush(message, { type, postId }) {
  const id = String(postId || "").trim();
  if (type !== "chat_message" || !id) return message;
  const key = `chat_${id}`;
  message.android.notification.tag = key;
  message.apns.payload.aps["thread-id"] = key;
  return message;
}

module.exports = { groupChatPush };
