import 'package:project_t/services/android_chat_notification.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('안 읽은 메시지가 순서대로 쌓이고 최근 것만 남는다', () {
    var s = <String>[];
    for (var i = 1; i <= 10; i++) {
      s = AndroidChatNotification.append(s, '테스트: $i');
    }
    expect(s.first, '10');
    expect(s.sublist(1), [for (var i = 4; i <= 10; i++) '테스트: $i']);
  });

  test('줄바꿈은 한 줄로, 처음 온 메시지는 1개로 센다', () {
    expect(AndroidChatNotification.append(const [], 'A: 안녕\n하세요'), ['1', 'A: 안녕 하세요']);
  });
}
