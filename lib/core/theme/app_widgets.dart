// 같이타요 2.0 공용 위젯
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'app_theme.dart';

/// 앱 심볼(종점 스타버스트). 원하는 색으로 칠해서 사용.
class AppLogoMark extends StatelessWidget {
  final double size;
  final Color? color;
  const AppLogoMark({super.key, this.size = 24, this.color});

  /// 앱 아이콘과 같은 조합: 검은 배경 + 네온 라임 별
  static const Color tileBg = Color(0xFF0F1012);
  static const Color neon = Color(0xFFC6F432);

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size + 8,
      height: size + 8,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: tileBg,
        borderRadius: BorderRadius.circular((size + 8) * 0.28),
      ),
      child: Image.asset(
        'assets/brand/logo_mark.png',
        width: size,
        height: size,
        // 라이트: 앱 아이콘과 같은 네온 라임 · 다크: 테마 강조색(하늘색)
        color: color ?? (Theme.of(context).brightness == Brightness.dark ? context.pal.acc : neon),
        filterQuality: FilterQuality.medium,
      ),
    );
  }
}

/// 설정 > 화면 모드: 시스템 설정 / 라이트 / 다크
class ThemeModePicker extends StatelessWidget {
  final ValueChanged<ThemeMode>? onSelected;
  const ThemeModePicker({super.key, this.onSelected});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: ThemeModeController.instance.mode,
      builder: (context, mode, _) {
        Widget option(ThemeMode m, String label) {
          final on = mode == m;
          return Expanded(
            child: Semantics(
              button: true,
              selected: on,
              label: '화면 모드 $label',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  HapticFeedback.selectionClick();
                  ThemeModeController.instance.set(m);
                  onSelected?.call(m);
                },
                child: Column(
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      height: 68,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: on ? pal.acct : pal.line, width: on ? 2.5 : 1),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(on ? 9.5 : 11),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            _ModePreview(mode: m),
                            if (on)
                              Positioned(
                                right: 5,
                                bottom: 5,
                                child: Container(
                                  width: 18,
                                  height: 18,
                                  decoration: BoxDecoration(color: pal.acct, shape: BoxShape.circle),
                                  child: Icon(Icons.check_rounded, size: 13, color: pal.bg),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: on ? FontWeight.w800 : FontWeight.w500,
                        color: on ? pal.text : pal.sub,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        return Container(
          padding: const EdgeInsets.fromLTRB(12, 13, 12, 11),
          decoration: BoxDecoration(
            color: pal.card,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: pal.line),
          ),
          child: Row(
            children: [
              option(ThemeMode.system, '시스템 설정'),
              const SizedBox(width: 10),
              option(ThemeMode.light, '라이트'),
              const SizedBox(width: 10),
              option(ThemeMode.dark, '다크'),
            ],
          ),
        );
      },
    );
  }
}

class _ModePreview extends StatelessWidget {
  final ThemeMode mode;
  const _ModePreview({required this.mode});

  @override
  Widget build(BuildContext context) {
    if (mode == ThemeMode.system) {
      return CustomPaint(painter: _DiagonalSplit(AppPalette.light.bg, AppPalette.dark.bg));
    }
    final p = mode == ThemeMode.light ? AppPalette.light : AppPalette.dark;
    Widget bar(double w, double h, Color c) =>
        Container(width: w, height: h, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(h / 2)));
    return Container(
      color: p.bg,
      padding: const EdgeInsets.fromLTRB(8, 10, 8, 0),
      child: LayoutBuilder(
        builder: (context, c) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            bar(c.maxWidth, 8, mode == ThemeMode.light ? p.acc : p.acct),
            const SizedBox(height: 6),
            bar(c.maxWidth * 0.6, 6, p.line),
            const SizedBox(height: 5),
            bar(c.maxWidth * 0.4, 6, p.line),
          ],
        ),
      ),
    );
  }
}

class _DiagonalSplit extends CustomPainter {
  final Color a;
  final Color b;
  _DiagonalSplit(this.a, this.b);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = a);
    final path = Path()
      ..moveTo(size.width, 0)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = b);
  }

  @override
  bool shouldRepaint(_DiagonalSplit old) => old.a != a || old.b != b;
}

/// 2.0 카드 컨테이너
class AppCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final Color? borderColor;
  final double radius;
  final VoidCallback? onTap;
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.color,
    this.borderColor,
    this.radius = 16,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final box = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? pal.card,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: borderColor ?? pal.line),
      ),
      child: child,
    );
    if (onTap == null) return box;
    return Material(
      color: Colors.transparent,
      child: InkWell(borderRadius: BorderRadius.circular(radius), onTap: onTap, child: box),
    );
  }
}

/// 선택 칩 (라이트: 블랙/라임, 다크: 하늘색). accent 를 주면 뉴비존 민트 등으로 바꿀 수 있음.
class AppChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final Color? accent;
  final Color? onAccent;
  final Widget? leading;
  const AppChip({
    super.key,
    required this.label,
    this.selected = false,
    this.onTap,
    this.accent,
    this.onAccent,
    this.leading,
  });

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final bg = selected ? (accent ?? pal.acc) : pal.card;
    final fg = selected ? (onAccent ?? pal.on) : pal.text;
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: selected ? bg : pal.line),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (leading != null) ...[
                IconTheme(data: IconThemeData(size: 15, color: fg), child: leading!),
                const SizedBox(width: 4),
              ],
              Text(
                label,
                style: TextStyle(fontSize: 13, fontWeight: selected ? FontWeight.w800 : FontWeight.w600, color: fg),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 글쓰기 폼 섹션 제목: "3. 종목 · 스타일 (여러 개 선택)" → 번호는 흐리게, 괄호는 작은 안내로
class AppFormSectionTitle extends StatelessWidget {
  final String text;
  const AppFormSectionTitle(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final m = RegExp(r'^(\d+)\.\s*([^(]*?)\s*(?:\((.*)\))?$').firstMatch(text.trim());
    final num = m?.group(1);
    final title = m?.group(2) ?? text;
    final hint = m?.group(3);
    return Text.rich(
      TextSpan(children: [
        if (num != null)
          TextSpan(text: '$num  ', style: TextStyle(color: pal.sub, fontWeight: FontWeight.w800)),
        TextSpan(text: title),
        if (hint != null && hint.isNotEmpty)
          TextSpan(
            text: '  $hint',
            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500, color: pal.sub),
          ),
      ]),
      style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: pal.text),
    );
  }
}

/// 글쓰기 화면 하단 고정 등록 버튼
class AppBottomActionBar extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final Color? color;
  final Color? onColor;
  const AppBottomActionBar({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.color,
    this.onColor,
  });

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Container(
      decoration: BoxDecoration(color: pal.bg, border: Border(top: BorderSide(color: pal.line))),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: SafeArea(
        top: false,
        child: SizedBox(
          width: double.infinity,
          height: 52,
          child: FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: color ?? pal.acc,
              foregroundColor: onColor ?? pal.on,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            onPressed: loading ? null : onPressed,
            child: loading
                ? SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.2, color: onColor ?? pal.on))
                : Text(label, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800)),
          ),
        ),
      ),
    );
  }
}


String themeModeLabel(ThemeMode m) => switch (m) {
      ThemeMode.light => '라이트',
      ThemeMode.dark => '다크',
      ThemeMode.system => '시스템 설정',
    };

/// 설정 메뉴의 '화면 모드' 항목: 누르면 선택 시트가 열리고 고르면 바로 적용
class ThemeModeMenuTile extends StatelessWidget {
  const ThemeModeMenuTile({super.key});

  void _openSheet(BuildContext context) {
    final pal = context.pal;
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('화면 모드', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: pal.text)),
              const SizedBox(height: 4),
              Text('시스템 설정을 고르면 기기의 라이트/다크 설정을 따라가요.', style: TextStyle(fontSize: 13, color: pal.sub)),
              const SizedBox(height: 16),
              ThemeModePicker(
                onSelected: (_) => Future.delayed(
                  const Duration(milliseconds: 180),
                  () {
                    if (sheetContext.mounted) Navigator.of(sheetContext).pop();
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: ThemeModeController.instance.mode,
      builder: (context, mode, _) => ListTile(
        key: const ValueKey('settings_theme_mode_tile'),
        leading: Icon(Icons.contrast_rounded, color: pal.acct),
        title: const Text('화면 모드', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(themeModeLabel(mode), style: TextStyle(fontSize: 13, color: pal.sub, fontWeight: FontWeight.bold)),
            Icon(Icons.chevron_right, size: 18, color: pal.sub),
          ],
        ),
        onTap: () => _openSheet(context),
      ),
    );
  }
}

/// 하단 안내창. 누르면 바로 닫히고, [aboveKey]를 주면 그 입력창을 가리지 않게 바로 위에 뜬다.
void showTapNotice(BuildContext context, String message, {GlobalKey? aboveKey, bool danger = false}) {
  final messenger = ScaffoldMessenger.of(context);
  // 전송을 여러 번 눌러도 안내가 줄줄이 쌓이지 않게 앞의 것은 지움
  messenger.clearSnackBars();
  messenger.removeCurrentSnackBar();

  EdgeInsets? margin;
  final box = aboveKey?.currentContext?.findRenderObject();
  if (box is RenderBox && box.hasSize) {
    // 안내창 기준선은 키보드 위, 키보드가 없으면 하단 안전영역 위라서 입력창 높이에 든 안전영역만큼 뺌
    final safeBottom = MediaQuery.viewInsetsOf(context).bottom > 0 ? 0.0 : MediaQuery.viewPaddingOf(context).bottom;
    final bottom = box.size.height - safeBottom + 8;
    margin = EdgeInsets.fromLTRB(12, 0, 12, bottom < 8 ? 8 : bottom);
  }

  final pal = context.pal;
  messenger.showSnackBar(
    SnackBar(
      key: const ValueKey('tap_notice'),
      behavior: SnackBarBehavior.floating,
      backgroundColor: danger ? pal.danger : null,
      margin: margin,
      padding: EdgeInsets.zero,
      content: Semantics(
        button: true,
        hint: '누르면 닫혀요',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: messenger.hideCurrentSnackBar,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
            child: Row(
              children: [
                Expanded(child: Text(message)),
                const SizedBox(width: 10),
                Icon(Icons.close_rounded, size: 18, color: pal.bg),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
