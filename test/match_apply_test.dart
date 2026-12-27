// 화면 검증 실행: flutter test --dart-define=MATCH_APPLY_PREVIEW=true test/match_apply_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:project_t/core/theme/app_theme.dart';
import 'package:project_t/screens/match_apply_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

DateTime kst(String s) => DateTime.parse('$s+09:00');

void main() {
  final e = kDefaultMatchApplyEvent;

  test('날짜별 매칭 시각과 마감', () {
    expect(e.openDays(kst('2026-12-30T20:59:00')), e.days);
    expect(e.nextRoundFor('2026-12-31', kst('2026-12-30T21:30:00'))!.isAtSameMomentAs(kst('2026-12-30T23:00:00')), true);
    expect(e.openDays(kst('2026-12-30T23:01:00')), ['2027-01-01', '2027-01-02']);
    expect(e.nextRoundFor('2027-01-02', kst('2026-12-30T12:00:00'))!.isAtSameMomentAs(kst('2027-01-01T21:00:00')), true);
    expect(e.isAccepting(kst('2027-01-01T23:00:01')), false);
    expect(MatchApplyEvent.roundLabel(e.rounds[1]), '12월 30일 (수) 밤 11시');
    expect(e.isOver(kst('2027-01-03T01:59:00')), false);
    expect(e.isOver(kst('2027-01-03T02:01:00')), true);
  });

  testWidgets('작은 화면에서 상태별 화면이 넘치지 않음', skip: !kMatchApplyPreview, (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final c = MatchApplyController.instance;
    final app = MatchApplication(
      nickname: '눈꽃', gender: '남자', ageGroup: '20대', days: e.days,
      resorts: const ['jisan', 'vivaldi', 'gonjiam'], timeSlot: 'any', pref: 'opposite', flexible: true,
    );
    const hit = MatchDayResult(matched: true, resortId: 'jisan');
    const miss = MatchDayResult(matched: false);
    await tester.pumpWidget(MaterialApp(theme: AppTheme.light(), home: const MatchApplyScreen()));
    await tester.pump();
    expect(find.text('매칭 신청하기'), findsOneWidget);
    expect(find.text('전날 밤 11시'), findsOneWidget);
    await tester.tap(find.text('다른 사람 찾기 · 취소 방법 보기'));
    await tester.pumpAndSettle();
    expect(find.text('다른 사람을 찾고 싶어요'), findsOneWidget);
    expect(find.textContaining('1월 3일 새벽 2시'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('확인했어요'));
    await tester.pumpAndSettle();
    expect(find.text('확인했어요'), findsNothing);
    Future<void> show(String at, Map<String, MatchDayResult> r) async {
      c.setPreview(app, at: kst(at), results: r);
      await tester.pump();
      expect(tester.takeException(), isNull);
    }

    await show('2026-12-29T12:00:00', {});
    expect(find.text('신청 완료'), findsNWidgets(3));
    await show('2026-12-30T21:05:00', {e.days[0]: hit});
    expect(find.text('다른 사람 찾기'), findsOneWidget);
    expect(find.text('신청 완료'), findsNWidgets(2));
    await show('2026-12-30T21:05:00', {e.days[0]: miss});
    expect(find.text('아직 찾는 중'), findsOneWidget);
    await show('2026-12-30T23:05:00', {e.days[0]: miss});
    expect(find.text('짝을 찾지 못했어요'), findsOneWidget);
    expect(find.text('모집글 보기'), findsOneWidget);
    await show('2026-12-31T11:00:00', {e.days[0]: hit});
    expect(find.text('다른 사람 찾기'), findsNothing);
    expect(find.text('메이트가 안 왔어요'), findsOneWidget);
  });
}
