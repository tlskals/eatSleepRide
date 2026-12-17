import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:project_t/main.dart';

// 한글 글리프 폭 측정용 시스템 폰트를 테스트 시작 전에 한 번만 등록
// (위젯이 그려진 뒤 등록하면 '시스템 폰트 변경' 프레임이 남아 Flutter 3.50에서 테스트 실패)
String? _testFontFamily;
Future<void> _loadTestFont() async {
  final fontFile = File('/System/Library/Fonts/AppleSDGothicNeo.ttc');
  if (!fontFile.existsSync()) return;
  final fontLoader = FontLoader('AppleSDGothicNeo');
  fontLoader.addFont(Future.value(ByteData.view(fontFile.readAsBytesSync().buffer)));
  await fontLoader.load();
  _testFontFamily = 'AppleSDGothicNeo';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadTestFont);

  testWidgets('홈 화면에 뉴비존 히어로·실시간 뉴비존 모집글·3모드 퀵 진입이 오버플로우 없이 표시된다', (tester) async {
    tester.view.physicalSize = const Size(390 * 2, 844 * 2);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final fontFamily = _testFontFamily;

    final sampleMentorPost = RidePost(
      id: 'nb_mentor_high1',
      authorUid: 'mentor_uid_1',
      title: '원포인트 해드립미다',
      content: '하이원 초급 슬로프에서 기본 턴 자세 같이 봐드려요.',
      resortName: '하이원리조트 (정선)',
      slopes: const ['아테나'],
      discipline: '스노보드',
      style: '프리라이딩',
      skillLevel: '상급',
      purpose: '뉴비존 일일스승',
      dateText: '오늘',
      timeSlot: '주간',
      maxMembers: 2,
      currentMembers: 1,
      authorName: '일일스승',
      chatMessages: const [],
      isNewbiePost: true,
      newbieMode: 'mentor',
      currentAbility: '스노보드 5년차',
      growthGoal: '낙엽에서 S턴 전환 원포인트 조언',
      targetDate: DateTime.now().add(const Duration(days: 1)),
    );

    gRidePosts = [sampleMentorPost];
    addTearDown(() {
      gRidePosts = [];
    });

    int? navigatedTab;
    String? navigatedMode;

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(fontFamily: fontFamily),
        home: HomeScreen(
          onNavigateToTab: (tabIndex, {int subTabIndex = 0, String? newbieMode}) {
            navigatedTab = tabIndex;
            navigatedMode = newbieMode;
          },
        ),
      ),
    );
    await tester.pump();

    // 1. 뉴비존 히어로 및 모집 중 카운트 노출 확인
    expect(find.text('뉴비존 · 입문/초보 전용'), findsOneWidget);
    expect(find.text('모집 중 1건'), findsOneWidget);
    expect(find.text('뉴비존 바로가기 →'), findsOneWidget);

    // 2. 홈 화면에 실제 뉴비존 모집글(하이원 일일스승) 직접 노출 확인
    expect(find.text('실시간 뉴비존 모집 🌱'), findsOneWidget);
    expect(find.text('원포인트 해드립미다'), findsOneWidget);
    expect(find.text('하이원리조트'), findsOneWidget);

    // 3. 4인 슬로프 파티 컴팩트 배너 노출 확인
    expect(find.text('실시간 4인 슬로프 파티'), findsOneWidget);

    // 4. '🎓 일일스승' 퀵 칩 탭 시 뉴비존 탭(2) + 'mentor' 모드로 이동 콜백 확인
    await tester.ensureVisible(find.text('🎓 일일스승').first);
    await tester.tap(find.text('🎓 일일스승').first);
    await tester.pump();
    expect(navigatedTab, 2);
    expect(navigatedMode, 'mentor');
  });
}
