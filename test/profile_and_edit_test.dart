// ignore_for_file: depend_on_referenced_packages
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/firebase_core_platform_interface.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:project_t/core/theme/app_theme.dart';
import 'package:project_t/main.dart';
import 'package:project_t/screens/newbie_zone_screen.dart';
import 'package:project_t/services/notification_service.dart';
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
  String growthGoal = '',
  String content = '같이 타요',
  List<ChatMessage>? messages,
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
      growthGoal: growthGoal,
      createdAt: createdAt,
      targetDate: targetDate,
      chatMessages: messages ?? [],
    );

RidePostEdit _editOf(RidePost p, {String? resort, DateTime? date, String? slot}) => RidePostEdit(
      title: '바뀐 제목',
      content: p.content,
      resortName: resort ?? p.resortName,
      slopes: p.slopes,
      discipline: p.discipline,
      style: p.style,
      skillLevel: p.skillLevel,
      purpose: p.purpose,
      dateText: date == null ? p.dateText : '${date.month}월 ${date.day}일',
      timeSlot: slot ?? p.timeSlot,
      maxMembers: p.maxMembers,
      targetDate: date ?? p.targetDate,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  TestFirebaseCoreHostApi.setUp(_FakeFirebase());
  setUpAll(() async => Firebase.initializeApp());

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    gFeedFiltersCollapsed.value = false;
    gCurrentUser = UserProfile(
      id: 'u_me',
      provider: SocialAuthProvider.kakao,
      email: 'test@eatsleepride.app',
      nickname: '나',
      joinedAt: DateTime(2026, 1, 1),
    );
  });
  tearDown(() {
    gCurrentUser = null;
    gRidePosts = [];
  });

  test('카드 문구: NEW 24시간, 타는 날, 남은 날, 등록 시각', () {
    final now = DateTime(2026, 12, 28, 23, 0);
    RidePost at(DateTime created, [DateTime? ride]) => _post(createdAt: created, targetDate: ride, dateText: '오늘12월 28일(월)');
    expect(isNewRidePost(at(now.subtract(const Duration(hours: 23, minutes: 59))), now: now), isTrue);
    expect(isNewRidePost(at(now.subtract(const Duration(hours: 24))), now: now), isFalse);
    expect(ridePostedLabel(at(now.subtract(const Duration(hours: 3))), now: now), '3시간 전 등록');
    expect(ridePostedLabel(at(DateTime(2026, 12, 25, 9)), now: now), '12/25 등록');
    expect(rideDayLabel(at(now, DateTime(2026, 12, 31))), '12월 31일(목)');
    expect(rideDayLabel(at(now)), '12월 28일(월)');
    expect(rideDdayLabel(at(now, DateTime(2026, 12, 28)), now: now), '오늘');
    expect(rideDdayLabel(at(now, DateTime(2026, 12, 29)), now: now), '내일');
    expect(rideDdayLabel(at(now, DateTime(2026, 12, 31)), now: now), 'D-3');
  });

  test('수정: 내 글만, 장소·날짜·시간이 바뀔 때만 참여자 안내, 인원은 현재보다 적게 못 줄임', () {
    final mine = _post(targetDate: _day(2));
    expect(canEditRidePost(mine), isTrue);
    expect(canEditRidePost(_post(authorUid: 'u_other', targetDate: _day(2))), isFalse);
    expect(canEditRidePost(_post(targetDate: _day(-3))), isFalse);

    expect(_editOf(mine).scheduleChangeNotice(mine), isNull);
    expect(_editOf(mine, slot: '심야 (22~02)').scheduleChangeNotice(mine), contains('시간대: 주간 (09~17) → 심야 (22~02)'));
    expect(_editOf(mine, date: _day(3)).scheduleChangeNotice(mine), contains('타는 날:'));

    expect(memberCountOptions(const [1, 2, 3], null), [1, 2, 3]);
    expect(memberCountOptions(const [1, 2, 3], _post(maxMembers: 3, currentMembers: 3)), [2, 3]);
    expect(memberCountOptions(const [1, 2], _post(maxMembers: 9, currentMembers: 2)), [1, 2, 9]);
  });

  test('공개 프로필: 비공개면 라이딩 정보가 저장 값에 아예 없다', () {
    expect(UserProfile.fromJson({'id': 'x'}).profilePublic, isFalse); // 직접 켜기 전에는 비공개
    expect(PublicProfile.of(gCurrentUser!).toMap(), {'isPublic': false});
    final u = gCurrentUser!
      ..profilePublic = true
      ..photoUrl = 'https://firebasestorage.googleapis.com/a.jpg';
    expect(PublicProfile.of(u).toMap().keys, containsAll(['homeResort', 'level', 'ageGroup', 'preferredDiscipline']));
    u.profilePublic = false;
    expect(PublicProfile.of(u).toMap(), {'isPublic': false, 'photoUrl': u.photoUrl});
    expect(PublicProfile.fromMap({'isPublic': false, 'ageGroup': '30대'}).ageGroup, '');
    final restored = UserProfile.fromJson(u.toJson());
    expect((restored.photoUrl, restored.profilePublic), (u.photoUrl, false));
  });

  testWidgets('일반 동행 글 수정 화면에 기존 내용이 채워진다', (tester) async {
    await tester.pumpWidget(MaterialApp(home: WriteRidePostScreen(editing: _post(targetDate: _day(2), maxMembers: 2))));
    await tester.pumpAndSettle();
    expect(find.text('모집글 수정'), findsOneWidget);
    expect(find.text('야간에 같이 타실 분'), findsOneWidget);
    expect(find.text('같이 타요'), findsOneWidget);
    expect(find.text('1개 선택됨'), findsOneWidget);
    expect(tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '2명')).selected, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('뉴비존 글 수정: 목표는 다시 선택되고 직접 쓴 목표와 큰 인원도 유지된다', (tester) async {
    const goals = '낙엽(힐·토) 마스터 돕기·리프트 동승 & 겁 없애기·커피 한잔';
    final info = getNewbieModeInfo('mentor');
    final post = _post(
      newbie: true,
      targetDate: _day(3),
      maxMembers: 9,
      growthGoal: goals,
      content: '${info.emoji} ${info.label}\n• 스승 실력: 중급 (3~5년차)\n• 조언 가능: 낙엽(힐·토) 마스터 돕기, 리프트 동승 & 겁 없애기, 커피 한잔',
    );
    await tester.pumpWidget(MaterialApp(home: WriteNewbiePostScreen(editing: post)));
    await tester.pumpAndSettle();
    bool chosen(String t) => tester.widget<FilterChip>(find.widgetWithText(FilterChip, t)).selected;
    expect(chosen('낙엽(힐·토) 마스터 돕기'), isTrue);
    expect(chosen('리프트 동승 & 겁 없애기'), isTrue);
    expect(chosen('초급 S턴 연결 코칭'), isFalse);
    expect(find.text('커피 한잔'), findsOneWidget);
    expect(find.text('9명 (총 10명)'), findsOneWidget);
    // 자동으로 채워졌던 소개는 빈칸으로
    expect(find.textContaining('• 스승 실력'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('종목 필터: 스노보드를 고르면 일반 동행의 보드 글도 나온다', (tester) async {
    gRidePosts = [_post(targetDate: _day(1), authorUid: 'u_other')];
    await tester.pumpWidget(const MaterialApp(home: RidePostListView()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('종목 전체'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('스노보드 (라이딩, 트릭, 파크)'));
    await tester.pumpAndSettle();
    expect(find.byType(RidePostCardHeader), findsOneWidget);
  });

  testWidgets('대화방: 이어 보낸 메시지는 사진·이름·시각이 한 번만, 사진을 누르면 프로필', (tester) async {
    ChatMessage m(String text, int minute) =>
        ChatMessage(sender: '파이팅해야지', senderUid: 'u_other', text: text, time: DateTime(2026, 12, 28, 23, minute));
    final post = _post(
      id: '',
      authorUid: 'u_other',
      targetDate: _day(1),
      currentMembers: 2,
      messages: [m('5만원까지 주셔도', 51), m('저 밤에 거의 안자서', 51), m('편하실때', 53)],
    )..participantNames = ['파이팅해야지'];
    await tester.pumpWidget(MaterialApp(home: ChatRoomScreen(post: post)));
    await tester.pump();
    expect(find.byKey(const ValueKey('chat_sender_avatar')), findsNWidgets(2));
    expect(find.text('파이팅해야지'), findsNWidgets(2));
    expect(find.text('오후 11:51'), findsOneWidget);
    expect(find.text('오후 11:53'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('chat_sender_avatar')).first);
    await tester.pumpAndSettle();
    expect(find.text('아직 등록된 프로필 정보가 없어요'), findsOneWidget);
    expect(find.text('신고'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('대화방: 닉네임을 바꾸면 예전 메시지도 현재 이름, 나간 사람은 그때 이름, 매칭방은 별명 그대로', (tester) async {
    Future<void> open(String purpose) async {
      final post = _post(id: '', authorUid: 'u_me', targetDate: _day(1), messages: [
        ChatMessage(sender: '한결', senderUid: 'u_other', text: 'ㅋㅋ', time: DateTime(2026, 12, 28, 23, 1)),
        ChatMessage(sender: '나간이', senderUid: 'u_gone', text: '안녕', time: DateTime(2026, 12, 28, 23, 2)),
      ])
        ..participantUids = ['u_me', 'u_other']
        ..participantNames = ['나', '나도타자']
        ..purpose = purpose;
      await tester.pumpWidget(MaterialApp(key: UniqueKey(), home: ChatRoomScreen(post: post)));
      await tester.pump();
    }

    await open('같이타요');
    expect([find.text('나도타자').evaluate().length, find.text('한결').evaluate().length], [1, 0]);
    expect(find.text('나간이'), findsOneWidget);
    await open('이벤트 랜덤 2인 매칭');
    expect(find.text('한결'), findsOneWidget);
  });

  for (final dark in [false, true]) {
    testWidgets('대화 입력창: 5줄까지 늘어나고 엔터는 줄바꿈 (다크: $dark)', (tester) async {
      tester.view.physicalSize = const Size(375, 667);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        theme: dark ? AppTheme.dark() : AppTheme.light(),
        home: ChatRoomScreen(post: _post(id: '', targetDate: _day(1))),
      ));
      await tester.pump();
      final field = find.byType(TextField);
      double h() => tester.getSize(field).height;
      final one = h();
      await tester.enterText(field, '가나다\n라마바\n사아자');
      await tester.pump();
      final three = h();
      expect(three, greaterThan(one + 30));
      await tester.enterText(field, List.filled(5, '줄').join('\n'));
      await tester.pump();
      final five = h();
      await tester.enterText(field, List.filled(20, '줄').join('\n'));
      await tester.pump();
      expect(h(), five);
      await tester.testTextInput.receiveAction(TextInputAction.newline);
      await tester.pump();
      expect(tester.widget<TextField>(field).controller!.text, isNotEmpty); // 보내지 않음
      expect(tester.takeException(), isNull);
    });
  }

  test('보고 있는 대화방의 메시지·참가 알림만 띄우지 않는다', () {
    bool quiet(String type, String post, String? open) =>
        NotificationService.isForOpenRoom(type: type, postId: post, openRoomId: open);
    expect(quiet('chat_message', 'a', 'a'), isTrue);
    expect(quiet('chat_message', 'b', 'a'), isFalse);
    expect(quiet('chat_message', 'a', null), isFalse);
    expect(quiet('chat_message', '', ''), isFalse);
    expect(quiet('newbie_application', 'a', 'a'), isFalse);
    // 다른 방이 겹쳐 열렸다 닫히면 원래 방으로 돌아옴
    gOpenChatPostIds.addAll(['a', 'b']);
    expect(gActiveChatPostId, 'b');
    gOpenChatPostIds.remove('b');
    expect(gActiveChatPostId, 'a');
    gOpenChatPostIds.clear();
  });

  testWidgets('프로필 창: 공개는 네 가지 정보, 비공개는 안내만', (tester) async {
    late BuildContext ctx;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (c) {
      ctx = c;
      return const SizedBox();
    }))));
    showPublicProfileSheet(ctx, name: '콩이', profile: PublicProfile.of(gCurrentUser!..profilePublic = true), hidePhoto: true);
    await tester.pumpAndSettle();
    for (final t in ['홈 스키장', '주 종목', '라이딩 레벨', '연령대', '스노보드']) {
      expect(find.text(t), findsOneWidget);
    }
    Navigator.pop(ctx);
    await tester.pumpAndSettle();
    showPublicProfileSheet(ctx, name: '콩이', profile: const PublicProfile(), hidePhoto: false);
    await tester.pumpAndSettle();
    expect(find.text('비공개 프로필이에요'), findsOneWidget);
    expect(find.text('홈 스키장'), findsNothing);
  });

  for (final width in [402.0, 360.0]) {
    testWidgets('모집글 카드: 폭 $width에서 소개글이 두 줄이어도 낮고, 정보가 모두 보인다', (tester) async {
      tester.view.physicalSize = Size(width, 874);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      gRidePosts = [
        for (var i = 0; i < 4; i++)
          _post(
            id: 'p$i',
            targetDate: _day(1),
            authorUid: 'u_other',
            content: '한7시쯤들어갈거같은데 혼자타시는분 같이타요~ 가르쳐주실분도 좋고 너비스까진 알려드릴수 있어요',
          ),
      ];
      await tester.pumpWidget(const MaterialApp(home: RidePostListView()));
      await tester.pumpAndSettle();
      final tops = [
        for (var i = 0; i < 2; i++) tester.getTopLeft(find.byType(RidePostCardHeader).at(i)).dy,
      ];
      expect(tops[1] - tops[0], lessThanOrEqualTo(216));
      expect(find.byType(RidePostCardFooter), findsAtLeastNWidgets(2));
      expect(tester.takeException(), isNull);
    });
  }

  // 이벤트 카드의 실시간 구독이 시작되므로 맨 마지막에 실행
  testWidgets('모집글 목록: 작은 화면에서도 넘치지 않고, 필터를 접으면 요약만 남는다', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    gRidePosts = [_post(targetDate: _day(1), authorUid: 'u_other')];
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: RideFeedView(initialType: RideFeedType.ride))));
    await tester.pumpAndSettle();
    expect(find.textContaining('NEW', findRichText: true), findsWidgets);
    expect(find.text('내일'), findsOneWidget);
    final cardTop = tester.getTopLeft(find.byType(RidePostCardHeader)).dy;

    await tester.tap(find.text('모집 중만'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('feed_filter_toggle')));
    await tester.pumpAndSettle();
    expect(find.text('모집 중만'), findsNothing);
    expect(find.text('필터: 모집 중만'), findsOneWidget);
    expect(tester.getTopLeft(find.byType(RidePostCardHeader)).dy, lessThan(cardTop));
    expect((await SharedPreferences.getInstance()).getBool('feed_filters_collapsed'), isTrue);

    await tester.tap(find.text('초기화'));
    await tester.pumpAndSettle();
    expect(find.textContaining('필터: '), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
