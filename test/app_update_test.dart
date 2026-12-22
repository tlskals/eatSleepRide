import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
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
}
