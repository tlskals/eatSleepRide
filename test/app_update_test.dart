import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:project_t/core/theme/app_theme.dart';
import 'package:project_t/services/app_update_service.dart';

void main() {
  test('버전 비교: 자리수가 달라도 숫자로 비교하고, 잘못된 값은 무시한다', () {
    expect(AppUpdateService.isLower('2.1.0', '2.1.1'), isTrue);
    expect(AppUpdateService.isLower('2.9.0', '2.10.0'), isTrue);
    expect(AppUpdateService.isLower('2.1.1', '2.1.1'), isFalse);
    expect(AppUpdateService.isLower('2.1', '2.1.0'), isFalse);
    expect(AppUpdateService.isLower('2.2.0', '2.1.1'), isFalse);
    expect(AppUpdateService.isLower('2.1.0', ''), isFalse);
    expect(AppUpdateService.isLower('2.1.0', '곧출시'), isFalse);
  });

  test('나중에를 누르면 선택 안내는 쉬지만 필수 업데이트는 계속 뜬다', () {
    AppUpdateKind d(String min, {bool snoozed = false}) =>
        AppUpdateService.decide(current: '2.1.1', latest: '2.2.0', min: min, snoozed: snoozed);
    expect(d(''), AppUpdateKind.optional);
    expect(d('', snoozed: true), AppUpdateKind.none);
    expect(d('2.2.0', snoozed: true), AppUpdateKind.required);
    expect(d('2.1.1'), AppUpdateKind.optional);
  });

  for (final required in [false, true]) {
    testWidgets(required ? '필수 업데이트 창은 닫을 수 없다' : '선택 안내 창은 나중에로 닫힌다', (tester) async {
      var opened = 0;
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showDialog<bool>(
              context: context,
              barrierDismissible: false,
              builder: (_) => AppUpdateDialog(required: required, message: '', onUpdate: () async { opened++; return true; }),
            ),
            child: const Text('open'),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute(); // 뒤로가기
      await tester.pumpAndSettle();
      expect(find.byType(AppUpdateDialog), findsOneWidget);
      if (required) {
        expect(find.text('나중에'), findsNothing);
        await tester.tap(find.text('업데이트'));
        await tester.pumpAndSettle();
        expect(opened, 1);
        expect(find.byType(AppUpdateDialog), findsOneWidget);
      } else {
        await tester.tap(find.text('나중에'));
        await tester.pumpAndSettle();
        expect(find.byType(AppUpdateDialog), findsNothing);
      }
    });
  }

  for (final dark in [false, true]) {
    testWidgets('설정 버전 안내는 구버전에만 보이고 버튼으로 스토어를 연다 (다크 $dark)', (tester) async {
      addTearDown(() => AppUpdateService.latestVersion.value = '');
      final current = ValueNotifier('2.3.4');
      var opened = 0;
      await tester.pumpWidget(MaterialApp(
        theme: dark ? AppTheme.dark() : AppTheme.light(),
        home: Scaffold(body: AppVersionBanner(current: current, onUpdate: () async { opened++; return true; })),
      ));
      final banner = find.byKey(const ValueKey('settings_update_banner'));
      expect(banner, findsNothing); // 최신 버전을 아직 모름

      AppUpdateService.latestVersion.value = '2.3.4';
      await tester.pump();
      expect(banner, findsNothing);

      AppUpdateService.latestVersion.value = '2.3.5';
      await tester.pump();
      expect(find.textContaining('현재 버전은 2.3.4이고'), findsOneWidget);
      expect(find.textContaining('최신 버전은 2.3.5입니다'), findsOneWidget);
      await tester.tap(find.text('업데이트'));
      expect(opened, 1);
    });
  }

  test('설정 맨 아래 버전 문구', () {
    expect(appVersionLabel('', '2.3.5'), '같이타요');
    expect(appVersionLabel('2.3.4', ''), '같이타요 v2.3.4');
    expect(appVersionLabel('2.3.4', '2.3.4'), '같이타요 v2.3.4 · 최신 버전이에요');
    expect(appVersionLabel('2.3.5', '2.3.4'), '같이타요 v2.3.5 · 최신 버전이에요');
    expect(appVersionLabel('2.3.4', '2.3.5'), '현재 버전 2.3.4 · 최신 버전 2.3.5');
  });
}
