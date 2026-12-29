import 'package:flutter_test/flutter_test.dart';
import 'package:project_t/main.dart';
import 'package:project_t/services/notification_service.dart';

void main() {
  setUp(() => gCurrentUser = UserProfile(
        id: 'me',
        provider: SocialAuthProvider.kakao,
        email: 'test@eatsleepride.app',
        nickname: '눈사람',
        joinedAt: DateTime(2026, 1, 1),
      ));
  tearDown(() => gCurrentUser = null);

  test('닉네임이 같아도 계정이 다르면 내 글이 아님', () {
    expect(isMineByAccount(ownerUid: 'other', ownerName: '눈사람'), isFalse);
    expect(isMineByAccount(ownerUid: 'me', ownerName: '예전닉네임'), isTrue);
  });

  test('작성자 UID가 없는 옛 데이터만 닉네임으로 판별', () {
    expect(isMineByAccount(ownerUid: '', ownerName: '눈사람'), isTrue);
    expect(isMineByAccount(ownerUid: null, ownerName: '다른사람'), isFalse);
  });

  test('대화방 참여 여부는 계정으로 판별', () {
    expect(isMemberByAccount(participantUids: ['a', 'other'], participantNames: ['방장', '눈사람']), isFalse);
    expect(isMemberByAccount(participantUids: ['a', 'me'], participantNames: ['방장', '예전닉네임']), isTrue);
    expect(isMemberByAccount(participantUids: [], participantNames: ['눈사람']), isTrue);
  });

  test('로그아웃 상태에서는 내 것이 없음', () {
    gCurrentUser = null;
    expect(isMineByAccount(ownerUid: '', ownerName: ''), isFalse);
    expect(isMemberByAccount(participantUids: ['me'], participantNames: ['눈사람']), isFalse);
  });

  test('닉네임이 같은 다른 사람이 보낸 알림도 받음', () {
    bool deliver(String senderUid) => NotificationService.shouldDeliverForegroundNotification(
          notifType: 'chat_message',
          myUid: 'me',
          myNick: '눈사람',
          senderUid: senderUid,
          sender: '눈사람',
          targetUids: ['me'],
          targetParticipants: const [],
          targetAuthor: '',
          postId: 'p',
          joinedPostIds: const [],
        );
    expect(deliver('other'), isTrue);
    expect(deliver('me'), isFalse);
    expect(deliver(''), isFalse);
  });
}
