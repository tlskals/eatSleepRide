import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:project_t/core/theme/app_theme.dart';
import 'package:project_t/main.dart';
import 'package:project_t/screens/event_match_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeBackend extends EventMatchBackend {
  DateTime time = DateTime(2026, 12, 24, 12);
  final status = StreamController<Map<String, dynamic>?>.broadcast();
  Map<String, dynamic>? serverStatus;
  int joins = 0;
  int leaves = 0;
  final loaded = <String>[];

  @override
  DateTime now() => time;
  @override
  Stream<Map<String, dynamic>?> statusStream(String uid) => status.stream;
  @override
  Future<Map<String, dynamic>?> fetchStatus(String uid) async => serverStatus;
  @override
  Future<void> join(EventMatchSession s) async => joins++;
  @override
  Future<void> leave(String queueId, String uid) async => leaves++;
  @override
  Future<void> stat(EventMatchSession s, List<String> fields) async {}
  @override
  Future<RidePost?> loadPost(String postId) async {
    loaded.add(postId);
    return RidePost(
      id: postId,
      authorUid: 'u_other',
      title: '매칭',
      content: '',
      resortName: '지산',
      slopes: const [],
      discipline: '',
      style: '',
      skillLevel: '',
      purpose: '',
      dateText: '',
      timeSlot: '',
      maxMembers: 1,
      currentMembers: 2,
      authorName: '눈사람',
      participantNames: ['눈사람', '나'],
      participantUids: ['u_other', 'u_me'],
      isJoined: true,
      isAuthor: false,
      chatMessages: [],
    );
  }
}

void main() {
  final session = EventMatchSession.instance;
  late _FakeBackend backend;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    backend = _FakeBackend();
    session.backend = backend;
    gCurrentUser = UserProfile(
      id: 'u_me',
      provider: SocialAuthProvider.kakao,
      email: 'test@eatsleepride.app',
      nickname: '나',
      preferredDiscipline: '스노보드',
      level: '중급',
      homeResort: '지산',
      joinedAt: DateTime(2026, 1, 1),
    );
  });
  tearDown(() => gCurrentUser = null);

  Future<void> openAndLeave(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        navigatorKey: gRootNavigatorKey,
        navigatorObservers: [gRouteDepthObserver],
        builder: (_, child) => MatchProgressOverlay(child: child!),
        home: const Scaffold(body: Text('다른 화면')),
      ),
    );
    unawaited(
      session.start(
        event: kDefaultMatchEvent,
        resort: kSkiResorts.first,
        profile: const EventProfile(nickname: '나', gender: '남자', ageGroup: '20대'),
        pref: const EventPref('any', '', '누구든', 'prefAny'),
      ),
    );
    session.openWaitingScreen();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(EventMatchWaitingScreen), findsOneWidget);
    expect(find.byKey(const ValueKey('match_progress_bar')), findsNothing);

    gRootNavigatorKey.currentState!.pop();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(EventMatchWaitingScreen), findsNothing);
  }

  testWidgets('대기 화면을 닫아도 매칭이 유지되고 상단 띠로 돌아올 수 있다', (tester) async {
    await openAndLeave(tester);
    expect(session.isWaiting, isTrue);
    expect(backend.joins, 1);
    expect(backend.leaves, 0);
    expect(find.byKey(const ValueKey('match_progress_bar')), findsOneWidget);

    await tester.tap(find.textContaining('크리스마스 매칭 중'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(EventMatchWaitingScreen), findsOneWidget);
    expect(find.byKey(const ValueKey('match_progress_bar')), findsNothing);

    await tester.ensureVisible(find.text('매칭 취소하기'));
    await tester.tap(find.text('매칭 취소하기'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(session.isWaiting, isFalse);
    expect(backend.leaves, 1);
    expect(find.byType(EventMatchWaitingScreen), findsNothing);
  });

  testWidgets('다른 화면에서도 매칭 완료 창이 뜬다', (tester) async {
    await openAndLeave(tester);
    backend.status.add({'mode': 'event', 'status': 'matched', 'matchedPostId': 'm1'});
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('크리스마스 매칭 완료!'), findsOneWidget);
    expect(find.text('눈사람'), findsOneWidget);
    expect(session.isWaiting, isFalse);
    expect(backend.leaves, 0);
    expect(find.byKey(const ValueKey('match_progress_bar')), findsNothing);
  });

  testWidgets('앱을 내려 둔 사이 15분이 지나도 이미 성사된 매칭은 살린다', (tester) async {
    await openAndLeave(tester);
    backend.serverStatus = {'mode': 'event', 'status': 'matched', 'matchedPostId': 'm2'};
    backend.time = backend.time.add(const Duration(minutes: 20));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(backend.loaded, ['m2']);
    expect(backend.leaves, 0);
    expect(find.text('크리스마스 매칭 완료!'), findsOneWidget);
  });

  testWidgets('15분 동안 못 찾으면 대기를 끝내고 안내한다', (tester) async {
    await openAndLeave(tester);
    backend.time = backend.time.add(const Duration(minutes: 15));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(session.isWaiting, isFalse);
    expect(backend.leaves, 1);
    expect(find.textContaining('15분 동안'), findsOneWidget);
  });
}
