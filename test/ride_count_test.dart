// ignore_for_file: depend_on_referenced_packages
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/firebase_core_platform_interface.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:project_t/core/theme/app_theme.dart';
import 'package:project_t/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

RidePost _room({DateTime? closedAt, List<String> uids = const ['host', 'me']}) {
  final now = DateTime.now();
  return RidePost(
    id: '',
    authorUid: uids.first == 'host' ? 'host' : '',
    title: '남은 주간 같이 탈 분!',
    content: '같이 타요',
    resortName: '비발디파크 (홍천)',
    slopes: const ['발라드'],
    discipline: '스노보드',
    style: '무관',
    skillLevel: '무관',
    purpose: '같이타요',
    dateText: '${now.month}월 ${now.day}일',
    timeSlot: '주간 (09~17)',
    maxMembers: 1,
    currentMembers: 2,
    authorName: uids.first == 'host' ? '익명의라이더 A' : '탈퇴한 라이더',
    isAnonymous: true,
    participantNames: [for (final u in uids) u == 'host' ? '익명의라이더 A' : '익명의라이더 B'],
    participantUids: uids,
    createdAt: now,
    closedAt: closedAt,
    chatMessages: [
      ChatMessage(sender: '익명의라이더 A (방장)', senderUid: 'host', text: '곤돌라 앞에서 봬요', time: now),
      ChatMessage(sender: '익명의라이더 B', senderUid: 'me', text: '넵!', time: now, isMe: true),
    ],
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  TestFirebaseCoreHostApi.setUp(_FakeFirebase());
  setUpAll(() async => Firebase.initializeApp());
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    gCurrentUser = UserProfile(
      id: 'me',
      provider: SocialAuthProvider.kakao,
      email: 'test@eatsleepride.app',
      nickname: '눈사람',
      joinedAt: DateTime(2026, 1, 1),
    );
  });
  tearDown(() {
    gCurrentUser = null;
    RideCountText.debugFetch = null;
  });

  for (final dark in [false, true]) {
    Future<void> open(WidgetTester t, RidePost post) async {
      await t.pumpWidget(MaterialApp(theme: dark ? AppTheme.dark() : AppTheme.light(), home: ChatRoomScreen(post: post)));
      await t.pump(const Duration(milliseconds: 100));
    }

    testWidgets('익명방에서도 동행 횟수가 보이고 0회도 숨기지 않음 (다크: $dark)', (t) async {
      RideCountText.debugFetch = (uid) async => RideStats(count: uid == 'host' ? 3 : 0);
      await open(t, _room());
      expect(find.text(' · 동행 3회'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('chat_sender_avatar')));
      await t.pumpAndSettle();
      expect(find.text('동행 3회'), findsOneWidget);
      expect(t.takeException(), isNull);

      await t.pumpWidget(const SizedBox());
      RideCountText.debugFetch = (_) async => const RideStats();
      await open(t, _room());
      expect(find.text(' · 동행 0회'), findsOneWidget);
    });

    testWidgets('모집글 상세: 방장 이름 바로 옆에 동행 횟수 (다크: $dark)', (t) async {
      t.view.physicalSize = const Size(1125, 2436); // 폭 375
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      RideCountText.debugFetch = (_) async => const RideStats(count: 12);
      for (final name in ['익명의라이더 A', '열글자를꽉채운닉네임']) {
        await t.pumpWidget(MaterialApp(
          key: UniqueKey(),
          theme: dark ? AppTheme.dark() : AppTheme.light(),
          home: RidePostDetailScreen(post: _room()..authorName = name),
        ));
        await t.pump(const Duration(milliseconds: 100));
        final host = t.getRect(find.text(name).first), count = t.getRect(find.text(' · 동행 12회'));
        expect((count.center.dy - host.center.dy).abs(), lessThan(4)); // 같은 줄
        expect(count.left - host.right, inInclusiveRange(-1, 1));
        expect(t.takeException(), isNull);
      }
    });

    testWidgets('종료된 방에서 바로 차단·신고 (다크: $dark)', (t) async {
      t.view.physicalSize = const Size(1125, 2436); // 폭 375
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      RideCountText.debugFetch = (_) async => null;
      await open(t, _room());
      expect(find.text('차단·신고'), findsNothing);
      expect(find.textContaining('동행'), findsNothing); // 못 읽으면 표시하지 않음

      await t.pumpWidget(const SizedBox());
      await open(t, _room(closedAt: DateTime.now()));
      await t.tap(find.text('차단·신고'));
      await t.pumpAndSettle();
      expect(find.text('비매너 참가자 차단 및 신고'), findsOneWidget);
      expect(find.text('익명의라이더 A'), findsWidgets);
      expect(find.text('차단'), findsOneWidget);
      final name = t.renderObject<RenderParagraph>(find.descendant(of: find.byType(ListTile), matching: find.text('익명의라이더 A')));
      expect(name.didExceedMaxLines, isFalse); // A·B 구분이 잘리면 안 됨
      await t.tap(find.text('신고'));
      await t.pumpAndSettle();
      expect(find.text('참가자 신고하기'), findsOneWidget);
      expect(find.text('대상: 익명의라이더 A'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('방장이 탈퇴한 방에는 차단할 상대가 없음', (t) async {
    RideCountText.debugFetch = (_) async => null;
    await t.pumpWidget(MaterialApp(home: ChatRoomScreen(post: _room(closedAt: DateTime.now(), uids: ['me']))));
    await t.pump();
    expect(find.textContaining('방장이 모임을 종료했습니다'), findsOneWidget);
    expect(find.text('차단·신고'), findsNothing);
  });
}
