import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:project_t/core/theme/app_theme.dart';
import 'package:project_t/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<void> open(WidgetTester t, {String? last, bool dark = false}) async {
    SharedPreferences.setMockInitialValues({kLastLoginProviderKey: ?last});
    t.view.physicalSize = const Size(420, 860);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(theme: dark ? AppTheme.dark() : AppTheme.light(), home: const LoginScreen()));
    await t.pumpAndSettle();
  }

  testWidgets('처음 쓰는 폰에는 최근 로그인 표시가 없음', (t) async {
    await open(t);
    expect(find.text('최근 로그인'), findsNothing);
  });

  for (final dark in [false, true]) {
    testWidgets('최근 방법에만 표시하고, 다른 방법을 고르면 한 번 확인 (다크: $dark)', (t) async {
      await open(t, last: 'google', dark: dark);
      expect(find.text('최근 로그인'), findsOneWidget);
      final badge = t.getCenter(find.byKey(const ValueKey('last_login_badge')));
      final google = t.getRect(find.widgetWithText(ElevatedButton, 'Google로 시작하기'));
      expect((badge.dy - google.top).abs(), lessThan(12));

      await t.tap(find.text('카카오로 3초 만에 시작하기'));
      await t.pumpAndSettle();
      expect(find.text('최근에 Google로 로그인했어요'), findsOneWidget);
      expect(find.text('카카오로 계속'), findsOneWidget);
      expect(find.text('Google로 로그인'), findsOneWidget);
      // 바깥을 눌러 닫으면 로그인을 시작하지 않음
      await t.tapAt(const Offset(5, 5));
      await t.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
