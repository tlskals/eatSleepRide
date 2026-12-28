// 상시 매칭(매칭 탭) 일정·저장 형식·화면 검증
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:project_t/core/theme/app_theme.dart';
import 'package:project_t/screens/match_apply_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

DateTime kst(String s) => DateTime.parse('$s+09:00');

const app = MatchApplication(
  nickname: '눈꽃', ageGroup: '30대', days: ['2027-01-11'], resorts: ['jisan', 'vivaldi', 'gonjiam'],
  timeSlot: 'any', flexible: true, daily: true, discipline: '스노보드', level: '중급',
  wantLevels: ['초급', '초중급', '중급'], wantAges: ['20대', '30대'], partySize: 3,
);

void main() {
  test('내일부터 3일 뒤까지 신청', () {
    List<String> open(String at) => MatchApplyEvent.dailyAt(kst(at)).openDays(kst(at));
    expect(open('2027-01-10T12:00:00'), ['2027-01-11', '2027-01-12', '2027-01-13']);
    expect(open('2027-01-10T22:59:00').first, '2027-01-11');
    expect(open('2027-01-10T23:01:00'), ['2027-01-12', '2027-01-13'], reason: '밤 11시 이후 내일은 마감');
    expect(open('2027-01-11T00:01:00'), ['2027-01-12', '2027-01-13', '2027-01-14']);
    expect(open('2027-02-27T12:00:00'), ['2027-02-28', '2027-03-01', '2027-03-02']);
    final e = MatchApplyEvent.dailyAt(kst('2027-01-10T21:30:00'));
    expect(e.nextRoundFor('2027-01-11', kst('2027-01-10T21:30:00'))!.isAtSameMomentAs(kst('2027-01-10T23:00:00')), true);
    // 새벽 2시까지는 어제 결과도 보임
    expect(MatchApplyEvent.dailyAt(kst('2027-01-12T01:30:00')).days.first, '2027-01-11');
    expect(MatchApplyEvent.dailyAt(kst('2027-01-12T02:30:00')).days.first, '2027-01-12');
  });

  test('저장 형식: 상시 매칭에는 성별이 없음', () {
    final m = app.toMap('u');
    expect(m.keys.toSet(), {
      'uid', 'nickname', 'discipline', 'level', 'ageGroup', 'days', 'resorts', 'timeSlot',
      'wantDiscipline', 'wantLevels', 'wantAges', 'partySize', 'flexible', 'rematch',
    });
    final back = MatchApplication.fromMap(m);
    expect(back.toMap('u'), m);
    expect(back.copyWith(days: ['2027-01-12']).toMap('u'), {...m, 'days': ['2027-01-12']});
    expect(app.dailyConditions, '종목 상관없음 · 초급, 초중급, 중급 · 20대, 30대 · 3명');
  });

  test('기간 이벤트 날짜는 상시 매칭에서 고르지 않음', () {
    final c = MatchApplyController.daily;
    addTearDown(() => c.previewNow = null);
    c.previewNow = MatchApplyController.instance.previewNow = kst('2026-12-30T12:00:00');
    expect(c.event!.days.where(c.selectable), isEmpty);
    c.previewNow = kst('2026-12-31T12:00:00');
    expect(c.event!.days.where(c.selectable), ['2027-01-03']);
  });

  for (final dark in [false, true]) {
    testWidgets('작은 화면에서 넘치지 않음 (${dark ? '다크' : '라이트'})', (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(360, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final c = MatchApplyController.daily;
      c.setPreview(null, at: kst('2027-01-10T12:00:00'), results: {});
      MatchApplyController.instance.previewNow = kst('2027-01-10T12:00:00');
      var toFeed = 0;
      await tester.pumpWidget(MaterialApp(
        theme: dark ? AppTheme.dark() : AppTheme.light(),
        home: Scaffold(body: MatchApplyScreen(daily: true, onOpenFeed: () => toFeed++)),
      ));
      await tester.pump();
      expect(find.text('매칭 신청하기'), findsOneWidget);
      expect(find.text('함께 탈 인원'), findsOneWidget);
      expect(find.text('메이트 연령대'), findsOneWidget);
      expect(find.text('누구와 타고 싶어요?'), findsNothing);
      expect(find.byType(ChoiceChip), findsWidgets);
      // 인원수는 하나만, 연령대는 여러 개
      bool on(String t) => tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, t)).selected;
      for (final t in ['3명', '4명', '20대', '30대']) {
        await tester.ensureVisible(find.widgetWithText(ChoiceChip, t));
        await tester.tap(find.widgetWithText(ChoiceChip, t));
        await tester.pump();
      }
      expect([on('3명'), on('4명'), on('20대'), on('30대'), on('40대')], [false, true, true, true, false]);
      expect(tester.takeException(), isNull);

      await tester.ensureVisible(find.text('다른 사람 찾기 · 취소 방법 보기'));
      await tester.tap(find.text('다른 사람 찾기 · 취소 방법 보기'));
      await tester.pumpAndSettle();
      expect(find.text('매칭 가이드'), findsOneWidget);
      expect(find.text('오늘 바로 타고 싶어요'), findsOneWidget);
      await tester.tap(find.text('확인했어요'));
      await tester.pumpAndSettle();

      c.setPreview(app);
      await tester.pump();
      expect(find.text('신청 완료'), findsOneWidget);
      expect(find.textContaining('20대, 30대 · 3명 (못 찾으면 조건 상관없이)'), findsOneWidget);
      // 9시가 지나 처음 신청하면 '한 번 더'가 아니라 11시 매칭 안내, 9시에 못 찾았을 때만 '아직 찾는 중'
      c.setPreview(app, at: kst('2027-01-10T21:40:00'));
      await tester.pump();
      expect(find.text('신청 완료'), findsOneWidget);
      expect(find.text('1월 10일 (일) 밤 11시에 매칭'), findsOneWidget);
      c.setPreview(app, results: {'2027-01-11': const MatchDayResult(matched: false)});
      await tester.pump();
      expect(find.text('아직 찾는 중'), findsOneWidget);
      c.setPreview(app, at: kst('2027-01-10T23:05:00'), results: {'2027-01-11': const MatchDayResult(matched: false)});
      await tester.pump();
      expect(find.text('짝을 찾지 못했어요'), findsOneWidget);
      await tester.tap(find.text('모집글 보기'));
      await tester.pump();
      expect(toFeed, 1);
      // 지난 결과만 남으면 다시 신청 화면
      c.setPreview(null, at: kst('2027-01-12T12:00:00'));
      await tester.pump();
      expect(find.text('매칭 신청하기'), findsOneWidget);
      expect(tester.takeException(), isNull);
      c.previewNow = MatchApplyController.instance.previewNow = null;
    });
  }
}
