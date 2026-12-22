import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:project_t/main.dart';
import 'package:project_t/screens/operator_inbox_screen.dart';

RidePost _room() {
  final now = DateTime.now();
  return RidePost(
    id: 'operator_1', authorUid: kOperatorUid, title: '같이타요 운영자', content: '', resortName: '같이타요',
    slopes: const [], discipline: '무관', style: '무관', skillLevel: '무관', purpose: kOperatorRoomPurpose,
    dateText: '1:1 대화', timeSlot: '', maxMembers: 1, currentMembers: 2, authorName: '같이타요',
    participantNames: ['같이타요', '리프'], participantUids: [kOperatorUid, 'kakao_1'], isJoined: true,
    isAnonymous: false, chatMessages: [], targetDate: DateTime(now.year, now.month, now.day + 6),
  );
}

void main() {
  test('운영자 방은 모집글 목록에서 제외되고, 구버전에서도 퇴장 페널티 대상이 아니다', () {
    expect(countVisibleFeedPosts([_room()], newbie: false), 0);
    expect(kOperatorRoomPurpose.contains('랜덤'), isTrue);
    expect(kOperatorRoomPurpose.contains('2인 매칭'), isTrue);
  });

  test('운영자 방은 6일 넘게 열려 있다', () {
    expect(_room().isRoomEnded, isFalse);
    expect(_room().expiresAt.difference(DateTime.now()).inDays, greaterThanOrEqualTo(6));
  });

  test('로그인하지 않았거나 운영자가 아니면 운영자 메뉴가 열리지 않고, 규칙의 계정과 앱의 계정이 같다', () {
    expect(isOperatorAccount, isFalse);
    expect(_room().displayTitle, '같이타요 운영자');
    expect(File('firestore.rules').readAsStringSync(), contains("me() == '$kOperatorUid'"));
  });

  test('서버 함수·앱·규칙의 운영자 계정이 같다', () {
    expect(File('functions/index.js').readAsStringSync(), contains('OPERATOR_UID = "$kOperatorUid"'));
  });

  testWidgets('문의 카드: 375px에서 넘치지 않고, 비회원 문의에는 답장 버튼이 없다', (tester) async {
    tester.view.physicalSize = const Size(375, 667);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var replied = 0;
    Future<void> show(String uid) => tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: OperatorInquiryCard(
                inquiry: OperatorInquiry.fromMap('q1', {
                  'category': '버그 제보', 'title': '웹캠이 안 나와요' * 5, 'content': '내용입니다 ' * 60,
                  'senderUid': uid, 'senderNickname': '리프', 'appVersion': '2.0.0', 'status': 'pending',
                }),
                onReply: () => replied++,
                onToggleDone: () {},
              ),
            ),
          ),
        ));
    await show('kakao_5253017523');
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('답장하기'));
    await tester.tap(find.text('답장하기'));
    expect(replied, 1);
    await show('guest_user');
    expect(find.text('답장하기'), findsNothing);
    expect(find.text('처리 완료'), findsOneWidget);
  });
}
