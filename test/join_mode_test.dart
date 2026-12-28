// ignore_for_file: depend_on_referenced_packages
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/firebase_core_platform_interface.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:project_t/core/theme/app_theme.dart';
import 'package:project_t/main.dart';
import 'package:project_t/screens/newbie_zone_screen.dart';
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

DateTime _day(int offset) {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day + offset);
}

RidePost _post({
  String id = 'p1',
  String authorUid = 'u_me',
  DateTime? createdAt,
  DateTime? targetDate,
  String dateText = '12월 31일(목)',
  int maxMembers = 1,
  int currentMembers = 1,
  bool isAnonymous = false,
  bool newbie = false,
  String content = '같이 타요',
  List<ChatMessage>? messages,
  bool? requiresApproval,
}) =>
    RidePost(
      id: id,
      authorUid: authorUid,
      title: '야간에 같이 타실 분',
      content: content,
      resortName: kSkiResorts.first.name,
      slopes: [kSkiResorts.first.detailedSlopes.first.displayName],
      discipline: newbie ? '스노보드' : '보드',
      style: '덕스탠스',
      skillLevel: '중급',
      purpose: newbie ? getNewbieModeInfo('mentor').label : '같이타요',
      dateText: dateText,
      timeSlot: '주간 (09~17)',
      maxMembers: maxMembers,
      currentMembers: currentMembers,
      authorName: isAnonymous ? '익명의라이더 A' : '아주아주긴닉네임을쓰는라이더입니다',
      isAuthor: authorUid == 'u_me',
      isAnonymous: isAnonymous,
      isNewbiePost: newbie,
      newbieMode: newbie ? 'mentor' : '',
      currentAbility: newbie ? '중급 (3~5년차)' : '',
      growthGoal: '',
      createdAt: createdAt,
      targetDate: targetDate,
      chatMessages: messages ?? [],
      requiresApproval: requiresApproval,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  TestFirebaseCoreHostApi.setUp(_FakeFirebase());
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Firebase.initializeApp();
  });

  test('참여 방식 기본값: 일반 동행은 바로 참여, 뉴비존은 승인 (예전 글 포함)', () {
    expect(_post().requiresApproval, isFalse);
    expect(_post(newbie: true).requiresApproval, isTrue);
    expect(_post(newbie: true, requiresApproval: false).requiresApproval, isFalse);
    expect(gatheringRequiresApproval({}), isFalse);
    expect(gatheringRequiresApproval({'isNewbiePost': true}), isTrue);
    expect(gatheringRequiresApproval({'isNewbiePost': true, 'requiresApproval': false}), isFalse);
    expect(gatheringRequiresApproval({'requiresApproval': true}), isTrue);
  });

  test('바로 참여 차단: 승인제이거나 거절된 적이 있을 때만', () {
    expect(directJoinBlockReason({}, null), isNull);
    expect(directJoinBlockReason({}, 'pending'), isNull);
    expect(directJoinBlockReason({}, 'left'), isNull);
    expect(directJoinBlockReason({}, 'rejected'), isNotNull);
    expect(directJoinBlockReason({'requiresApproval': true}, null), isNotNull);
    expect(directJoinBlockReason({'isNewbiePost': true}, null), isNotNull);
  });

  test('수정: 참여 방식을 정하지 않으면 그대로 두고 서버에도 보내지 않음', () {
    RidePostEdit edit(bool? v) => RidePostEdit(
        title: 't', content: 'c', resortName: 'r', slopes: const [], discipline: '보드', style: '', skillLevel: '',
        purpose: '', dateText: '', timeSlot: '', maxMembers: 1, targetDate: _day(1), requiresApproval: v);
    final p = _post(requiresApproval: true);
    edit(null).applyTo(p);
    expect(p.requiresApproval, isTrue);
    expect(edit(null).toFirestore().containsKey('requiresApproval'), isFalse);
    edit(false).applyTo(p);
    expect(p.requiresApproval, isFalse);
    expect(edit(false).toFirestore()['requiresApproval'], isFalse);
  });

  test('슬로프 한 줄: 넘치면 외 n', () {
    const s = ['레드', '블루', '핑크', '옐로우'];
    expect(RideSlopeLine.labelFor(s, (_) => true), '슬로프: 레드, 블루, 핑크, 옐로우');
    expect(RideSlopeLine.labelFor(s, (v) => v.length <= 15), '슬로프: 레드, 블루 외 2');
    expect(RideSlopeLine.labelFor(s, (_) => false), '슬로프: 레드 외 3');
    expect(RideSlopeLine.labelFor(const ['레드'], (_) => false), '슬로프: 레드');
  });

  for (final dark in [false, true]) {
    testWidgets('등록·수정 화면에서 참여 방식을 고를 수 있음 (${dark ? '다크' : '라이트'})', (tester) async {
      tester.view.physicalSize = const Size(1080, 7000);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      Widget app(Widget home) => MaterialApp(theme: dark ? AppTheme.dark() : AppTheme.light(), home: home);
      bool mode() => tester.widget<JoinModePicker>(find.byType(JoinModePicker)).requiresApproval;

      await tester.pumpWidget(app(const WriteRidePostScreen(key: ValueKey('new'))));
      expect(mode(), isFalse);
      await tester.tap(find.byKey(const ValueKey('join_mode_approval')));
      await tester.pump();
      expect(mode(), isTrue);

      await tester.pumpWidget(app(WriteRidePostScreen(key: const ValueKey('edit'), editing: _post(requiresApproval: true))));
      expect(mode(), isTrue);

      await tester.pumpWidget(app(const WriteNewbiePostScreen(key: ValueKey('nnew'))));
      expect(mode(), isTrue);
      await tester.pumpWidget(app(WriteNewbiePostScreen(key: const ValueKey('nedit'), editing: _post(newbie: true, requiresApproval: false))));
      expect(mode(), isFalse);
      expect(tester.takeException(), isNull);
    });
  }

  for (final dark in [false, true]) {
    testWidgets('일반 동행 신청서: 뉴비 문구 없이 열리고 짧은 글은 막음 (${dark ? '다크' : '라이트'})', (tester) async {
      tester.view.physicalSize = const Size(375 * 3, 667 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      gCurrentUser = UserProfile(
          id: 'u_other', provider: SocialAuthProvider.kakao, email: 'a@b.c', nickname: '나', joinedAt: DateTime(2026));
      addTearDown(() => gCurrentUser = null);
      await tester.pumpWidget(MaterialApp(
        theme: dark ? AppTheme.dark() : AppTheme.light(),
        home: Builder(
          builder: (c) => TextButton(
              onPressed: () => showNewbieApplicationSheet(context: c, post: _post(requiresApproval: true)),
              child: const Text('열기')),
        ),
      ));
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
      expect(find.text('참여 신청서'), findsOneWidget);
      expect(find.text('중급 (3~5년차)'), findsOneWidget);
      expect(find.textContaining('생초보'), findsNothing);
      await tester.ensureVisible(find.text('신청서 보내기'));
      await tester.tap(find.text('신청서 보내기'));
      await tester.pump();
      expect(find.textContaining('5자 이상'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('슬로프가 많아도 좁은 폭에서 한 줄이고 외 n이 보임', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: Center(child: SizedBox(width: 300, child: RideSlopeLine(slopes: List.generate(9, (i) => '레드파라다이스$i (중급)')))),
    ));
    final text = tester.widget<Text>(find.byType(Text));
    expect(text.data, contains(' 외 '));
    expect(text.maxLines, 1);
  });
}
