import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:project_t/core/theme/app_theme.dart';
import 'package:project_t/core/theme/app_widgets.dart';

/// 대화방과 같은 배치: 목록 아래에 안전영역을 포함한 입력창
class _Page extends StatelessWidget {
  final GlobalKey barKey;
  const _Page(this.barKey);

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(
      children: [
        const Expanded(child: SizedBox.expand()),
        Container(
          key: barKey,
          color: context.pal.card,
          padding: const EdgeInsets.all(8),
          child: SafeArea(
            child: Row(
              children: [
                const Expanded(child: TextField(minLines: 1, maxLines: 5)),
                IconButton(
                  icon: const Icon(Icons.send_rounded),
                  onPressed: () => showTapNotice(context, '부적절한 단어가 포함되어 있어요.', aboveKey: barKey, danger: true),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

void main() {
  for (final dark in [false, true]) {
    for (final keyboard in [0.0, 300.0]) {
      testWidgets('안내창은 입력창 위에 뜨고 누르면 닫힌다 (다크 $dark, 키보드 $keyboard)', (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        tester.view.viewPadding = const FakeViewPadding(top: 47, bottom: 34);
        tester.view.padding = FakeViewPadding(top: 47, bottom: keyboard > 0 ? 0 : 34);
        tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
        addTearDown(tester.view.reset);

        final barKey = GlobalKey();
        await tester.pumpWidget(MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: dark ? AppTheme.dark() : AppTheme.light(),
          home: _Page(barKey),
        ));

        // 여러 번 눌러도 안내는 하나만 (한 번 닫으면 끝)
        for (var i = 0; i < 3; i++) {
          await tester.tap(find.byIcon(Icons.send_rounded));
          await tester.pump();
        }
        await tester.pumpAndSettle();

        final text = find.text('부적절한 단어가 포함되어 있어요.');
        expect(text, findsOneWidget);
        final noticeBottom = tester
            .getBottomLeft(find.descendant(of: find.byType(SnackBar), matching: find.byType(Material)).first)
            .dy;
        final barTop = tester.getTopLeft(find.byKey(barKey)).dy;
        expect(barTop - noticeBottom, closeTo(8, 0.5));

        // 안내가 떠 있어도 입력창을 쓸 수 있음
        await tester.tap(find.byType(TextField));
        await tester.pump();
        expect(tester.testTextInput.hasAnyClients, isTrue);

        await tester.tap(text);
        await tester.pumpAndSettle();
        expect(text, findsNothing);
      });
    }
  }
}
