import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:project_t/main.dart';
import 'package:project_t/screens/newbie_zone_screen.dart';

void main() {
  setUp(() {
    gCurrentUser = UserProfile(
      id: 'qa_author_uid',
      provider: SocialAuthProvider.kakao,
      email: 'qa@test.com',
      nickname: 'QA테스터',
      homeResort: '비발디파크 (홍천)',
      preferredDiscipline: '스노보드',
      level: '초급',
      joinedAt: DateTime.now(),
    );
    gRidePosts = [];
    gRidePostsNotifier.value = [];
  });

  tearDown(() {
    gRidePosts = [];
    gRidePostsNotifier.value = [];
    gCurrentUser = null;
  });

  List<RidePost> buildSampleNewbiePosts() {
    final today = DateTime.now();
    final in3Days = today.add(const Duration(days: 3));
    return [
      RidePost(
        id: 'nb_1',
        authorUid: 'qa_author_uid',
        title: '비발디 보드 낙엽 탈출 도와주실 일일스승님 구해요',
        content: '힐사이드만 겨우 돼요!',
        resortName: '비발디파크 (홍천)',
        slopes: const ['초급 슬로프 위주'],
        discipline: '스노보드',
        style: '일일제자 입문',
        skillLevel: '입문/초급',
        purpose: '일일제자 (도움 요청)',
        dateText: '오늘 ${today.month}월 ${today.day}일',
        timeSlot: '주간 (09~17)',
        maxMembers: 1,
        currentMembers: 1,
        authorName: '익명의라이더 A',
        isAuthor: true,
        isJoined: true,
        chatMessages: [],
        isNewbiePost: true,
        newbieMode: 'mentee',
        currentAbility: '낙엽(힐·토) 가능',
        growthGoal: '낙엽 탈출 & 첫 S턴 연결',
        targetDate: today,
        createdAt: today,
        pendingApplicationCount: 2,
      ),
      RidePost(
        id: 'nb_2',
        authorUid: 'other_mentor_uid',
        title: '지산 스노보드 기본기 무료로 봐드릴 일일제자 1분!',
        content: '혼자 타기 심심해서 초보분 격려해드릴게요',
        resortName: '지산포레스트 (이천)',
        slopes: const ['초급 슬로프 위주'],
        discipline: '스노보드',
        style: '일일스승 조언',
        skillLevel: '중·상급',
        purpose: '일일스승 (알려줄게요)',
        dateText: '${in3Days.month}월 ${in3Days.day}일',
        timeSlot: '야간 (18:30~23:00)',
        maxMembers: 1,
        currentMembers: 1,
        authorName: '익명의라이더 A',
        isAuthor: false,
        isJoined: false,
        chatMessages: [],
        isNewbiePost: true,
        newbieMode: 'mentor',
        currentAbility: '상급 (6년차+)',
        growthGoal: '낙엽(힐·토) 마스터 돕기 · 초급 S턴 연결 코칭',
        targetDate: in3Days,
        createdAt: today.subtract(const Duration(minutes: 5)),
      ),
      RidePost(
        id: 'nb_3',
        authorUid: 'other_buddy_uid',
        title: '곤지암 스키 생초보끼리 으쌰으쌰 연습해요',
        content: '넘어져도 웃으면서 같이 타요',
        resortName: '곤지암리조트 (광주)',
        slopes: const ['초급 슬로프 위주'],
        discipline: '스키',
        style: '뉴비 연습',
        skillLevel: '입문/초급',
        purpose: '뉴비끼리 으쌰으쌰',
        dateText: '오늘 ${today.month}월 ${today.day}일',
        timeSlot: '주간 (09~17)',
        maxMembers: 2,
        currentMembers: 3, // 마감 상태
        authorName: '익명의라이더 A',
        isAuthor: false,
        isJoined: false,
        chatMessages: [],
        isNewbiePost: true,
        newbieMode: 'buddy',
        currentAbility: '생초보 (첫 방문)',
        growthGoal: '장비 적응 & 안전하게 멈추기',
        targetDate: today,
        createdAt: today.subtract(const Duration(minutes: 10)),
      ),
    ];
  }

  testWidgets('1. 뉴비존 빈 화면이 iPhone SE 소형 화면(375x667)에서도 오버플로우 없이 렌더링된다', (tester) async {
    tester.view.physicalSize = const Size(375, 667);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(const MaterialApp(home: NewbieZoneScreen()));
    await tester.pumpAndSettle();

    expect(find.text('뉴비존'), findsOneWidget);
    expect(find.text('일일스승·제자'), findsOneWidget);
    expect(find.text('아직 등록된 뉴비존 글이 없어요'), findsOneWidget);
    expect(find.text('뉴비존 글쓰기'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('2. 뉴비존 3모드 카드, 대기 신청 뱃지, 모드/종목/모집중 필터가 정확히 동작한다', (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final samples = buildSampleNewbiePosts();
    gRidePosts = samples;
    gRidePostsNotifier.value = List.from(samples);

    await tester.pumpWidget(const MaterialApp(home: NewbieZoneScreen()));
    await tester.pumpAndSettle();

    // 3건 모두 노출 & 내 글에 신청 대기 뱃지 노출 확인
    expect(find.text('신청 2건'), findsOneWidget);
    expect(find.textContaining('비발디 보드 낙엽 탈출 도와주실 일일스승님 구해요'), findsOneWidget);
    expect(find.textContaining('지산 스노보드 기본기 무료로 봐드릴 일일제자 1분!'), findsOneWidget);

    // '일일스승' 필터 탭 클릭 -> 일일스승 글만 노출
    final mentorTab = find.text('일일스승').first;
    await tester.ensureVisible(mentorTab);
    await tester.tap(mentorTab);
    await tester.pumpAndSettle();
    expect(find.textContaining('지산 스노보드 기본기 무료로 봐드릴 일일제자 1분!'), findsOneWidget);
    expect(find.textContaining('비발디 보드 낙엽 탈출 도와주실 일일스승님 구해요'), findsNothing);

    // '전체' 복귀 후 '모집 중만' 필터 클릭 -> 마감된 nb_3(곤지암) 제외 확인
    final allTab = find.text('전체').first;
    await tester.ensureVisible(allTab);
    await tester.tap(allTab);
    await tester.pumpAndSettle();
    final recruitingChip = find.text('모집 중만');
    await tester.ensureVisible(recruitingChip);
    await tester.tap(recruitingChip);
    await tester.pumpAndSettle();
    expect(find.textContaining('곤지암 스키 생초보끼리 으쌰으쌰 연습해요'), findsNothing);
    expect(find.textContaining('지산 스노보드 기본기 무료로 봐드릴 일일제자 1분!'), findsOneWidget);

    expect(tester.takeException(), isNull);
  });

  testWidgets('3. 뉴비존 글쓰기 화면: 3모드 전환, 7일 일정, 성별/유료강습 단어 실시간 차단 검증', (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(const MaterialApp(home: WriteNewbiePostScreen(initialMode: 'mentee')));
    await tester.pumpAndSettle();

    // 7일 일정 칩('오늘', '내일') 존재 확인
    expect(find.text('오늘'), findsOneWidget);
    expect(find.text('내일'), findsOneWidget);

    // 일일제자 모드에서는 1:1 고정 문구 노출
    expect(find.textContaining('일일스승 1분과 1:1로 편안하게'), findsOneWidget);

    // 일일스승 모드로 전환 시 라벨 변경 확인
    await tester.tap(find.text('일일스승'));
    await tester.pumpAndSettle();
    expect(find.textContaining('종목 · 스승 경력'), findsOneWidget);
    expect(find.textContaining('조언 가능한 포인트'), findsOneWidget);

    // 조언 포인트 1개 선택 (스크롤 후 탭)
    final goalChip = find.text('낙엽(힐·토) 마스터 돕기');
    await tester.ensureVisible(goalChip);
    await tester.tap(goalChip);
    await tester.pumpAndSettle();

    // 제목에 성별 금지어 입력 후 필수 동의 체크 & 등록 클릭 -> 성별 차단 SnackBar 검증
    final titleField = find.widgetWithText(TextField, '제목을 입력해 주세요 (성별 언급 금지)');
    await tester.ensureVisible(titleField);
    await tester.enterText(titleField, '비발디 여성분 무료로 봐드려요');

    final agreeTile = find.textContaining('[필수] 100% 무료 순수 동행');
    await tester.ensureVisible(agreeTile);
    await tester.tap(agreeTile);
    await tester.pumpAndSettle();

    await tester.tap(find.text('등록'));
    await tester.pumpAndSettle();

    expect(find.textContaining('건전한 라이딩 커뮤니티 운영을 위해 성별 언급'), findsOneWidget);

    // 이전 SnackBar 닫기 후 유료 강습 금지어 입력 -> 유료 강습 차단 SnackBar 검증
    ScaffoldMessenger.of(tester.element(find.byType(Scaffold))).hideCurrentSnackBar();
    await tester.pumpAndSettle();
    await tester.ensureVisible(titleField);
    await tester.enterText(titleField, '비발디 강습비 3만원에 봐드려요');
    await tester.tap(find.text('등록'));
    await tester.pumpAndSettle();

    expect(find.textContaining('유료 강습 및 금전 유도'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('4. 뉴비존 글쓰기 화면이 iPhone SE 소형 화면(375x667)에서도 3모드 모두 오버플로우 0건', (tester) async {
    tester.view.physicalSize = const Size(375, 667);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    for (final mode in ['buddy', 'mentee', 'mentor']) {
      await tester.pumpWidget(MaterialApp(home: WriteNewbiePostScreen(initialMode: mode)));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'mode=$mode 에서 레이아웃 예외 발생');
    }
  });
}
