// ignore_for_file: depend_on_referenced_packages
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/firebase_core_platform_interface.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:project_t/main.dart';

/// 저장소 주소까지 갖춘 가짜 Firebase (대화 전송 코드가 저장소도 함께 초기화함)
class _FakeFirebase extends MockFirebaseApp {
  @override
  Future<List<CoreInitializeResponse>> initializeCore() async => [
        CoreInitializeResponse(
          name: defaultFirebaseAppName,
          options: CoreFirebaseOptions(
            apiKey: '123',
            projectId: '123',
            appId: '123',
            messagingSenderId: '123',
            storageBucket: 'test-bucket',
          ),
          pluginConstants: {},
        ),
      ];
}

RidePost _room(int count) => RidePost(
      id: '',
      authorUid: 'u_other',
      title: '스크롤 테스트',
      content: '내용',
      resortName: '비발디파크 (홍천)',
      slopes: const ['발라드'],
      discipline: '스노보드',
      style: '프리라이딩',
      skillLevel: '초급',
      purpose: '동행/원정',
      dateText: '오늘',
      timeSlot: '주간',
      maxMembers: 3,
      currentMembers: 2,
      authorName: '상대방',
      participantNames: ['상대방', '나'],
      participantUids: ['u_other', 'u_me'],
      isJoined: true,
      isAuthor: false,
      createdAt: DateTime.now(),
      chatMessages: [
        for (var i = 0; i < count; i++)
          ChatMessage(
            sender: '상대방',
            text: i.isEven ? '메시지 $i' : '메시지 $i\n두 줄\n세 줄',
            time: DateTime(2026, 12, 24, 10, i % 60),
            isMe: false,
          ),
      ],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  TestFirebaseCoreHostApi.setUp(_FakeFirebase());
  setUpAll(() async => Firebase.initializeApp());

  setUp(() {
    gCurrentUser = UserProfile(
      id: 'u_me',
      provider: SocialAuthProvider.kakao,
      email: 'test@eatsleepride.app',
      nickname: '나',
      preferredDiscipline: '스노보드',
      level: '중급',
      homeResort: '비발디파크 (홍천)',
      joinedAt: DateTime(2026, 1, 1),
    );
  });
  tearDown(() => gCurrentUser = null);

  final list = find.byKey(const ValueKey('chat_message_list'));

  testWidgets('입장하면 마지막 메시지가 맨 아래에 보인다', (tester) async {
    await tester.pumpWidget(MaterialApp(home: ChatRoomScreen(post: _room(60))));
    await tester.pump();
    final last = find.textContaining('메시지 59');
    expect(last, findsOneWidget);
    final gap = tester.getBottomLeft(list).dy - tester.getBottomLeft(last).dy;
    expect(gap, inInclusiveRange(0, 40));
  });

  testWidgets('위를 보다가 메시지를 보내면 맨 아래로 이동한다', (tester) async {
    await tester.pumpWidget(MaterialApp(home: ChatRoomScreen(post: _room(60))));
    await tester.pump();
    await tester.drag(list, const Offset(0, 900));
    await tester.pumpAndSettle();
    expect(find.textContaining('메시지 59'), findsNothing);

    await tester.enterText(find.byType(TextField), '새로 보낸 말');
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pumpAndSettle();
    final sent = find.descendant(of: list, matching: find.text('새로 보낸 말'));
    expect(sent, findsOneWidget);
    expect(tester.getBottomLeft(list).dy - tester.getBottomLeft(sent).dy, inInclusiveRange(0, 40));
  });

  testWidgets('위를 보는 중 새 메시지가 오면 위치는 고정되고 아래에 알림만 뜬다', (tester) async {
    final banner = find.byKey(const ValueKey('chat_new_message_banner'));
    final post = _room(60);
    await tester.pumpWidget(MaterialApp(home: ChatRoomScreen(post: post)));
    await tester.pump();
    await tester.drag(list, const Offset(0, 900));
    await tester.pumpAndSettle();
    expect(banner, findsNothing);
    final seen = find.descendant(of: list, matching: find.textContaining('메시지 4')).first;
    final before = tester.getTopLeft(seen).dy;

    post.chatMessages.add(ChatMessage(sender: '상대방', text: '지금 도착했어요', time: DateTime(2026, 12, 24, 12)));
    await tester.pumpWidget(MaterialApp(home: ChatRoomScreen(post: post)));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(seen).dy, before);
    expect(find.descendant(of: banner, matching: find.text('지금 도착했어요')), findsOneWidget);

    // 알림을 누르면 맨 아래의 새 메시지로 이동하고 알림은 사라진다
    await tester.tap(banner);
    await tester.pumpAndSettle();
    expect(banner, findsNothing);
    final arrived = find.descendant(of: list, matching: find.text('지금 도착했어요'));
    expect(tester.getBottomLeft(list).dy - tester.getBottomLeft(arrived).dy, inInclusiveRange(0, 40));
  });

  testWidgets('직접 맨 아래로 내려도 새 메시지가 나타나고 알림이 사라진다', (tester) async {
    final post = _room(60);
    await tester.pumpWidget(MaterialApp(home: ChatRoomScreen(post: post)));
    await tester.pump();
    await tester.drag(list, const Offset(0, 400));
    await tester.pumpAndSettle();
    post.chatMessages.add(ChatMessage(sender: '상대방', text: '지금 도착했어요', time: DateTime(2026, 12, 24, 12)));
    await tester.pumpWidget(MaterialApp(home: ChatRoomScreen(post: post)));
    await tester.pumpAndSettle();
    await tester.drag(list, const Offset(0, -900));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('chat_new_message_banner')), findsNothing);
    expect(find.descendant(of: list, matching: find.text('지금 도착했어요')), findsOneWidget);
  });

  testWidgets('메시지가 적으면 위에서부터 순서대로 보인다', (tester) async {
    await tester.pumpWidget(MaterialApp(home: ChatRoomScreen(post: _room(3))));
    await tester.pump();
    final first = tester.getTopLeft(find.textContaining('메시지 0')).dy;
    expect(first, lessThan(tester.getTopLeft(find.textContaining('메시지 2')).dy));
    expect(first, lessThan(300));
  });

  testWidgets('금칙어 안내는 입력창 위에 뜨고 누르면 사라진다', (tester) async {
    await tester.pumpWidget(MaterialApp(home: ChatRoomScreen(post: _room(5))));
    await tester.pump();
    await tester.enterText(find.byType(TextField), '야 이 씨발');
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    final notice = find.textContaining('부적절한 단어');
    expect(notice, findsOneWidget);
    expect(tester.getBottomLeft(notice).dy, lessThan(tester.getTopLeft(find.byType(TextField)).dy));
    expect(find.text('야 이 씨발'), findsOneWidget);

    await tester.tap(notice);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(notice, findsNothing);
  });
}
