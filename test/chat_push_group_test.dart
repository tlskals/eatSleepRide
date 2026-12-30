import 'package:project_t/services/notification_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  String? key(String postId, String type) =>
      NotificationService.chatGroupKey(NotificationService.encodeTapPayload(postId: postId, type: type));

  test('같은 대화방 알림만 같은 이름으로 합쳐진다', () {
    expect(key('room1', 'chat_message'), 'chat_room1'); // functions/chat_push.js와 같은 이름
    expect(key('room2', 'chat_message'), isNot(key('room1', 'chat_message')));
    expect(key('room1', 'ride_join'), isNull);
    expect(key('', 'chat_message'), isNull);
    expect(NotificationService.chatGroupKey(null), isNull);
  });
}
