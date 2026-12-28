// 같이타요 2.0 테마
// 라이트 = D안(화이트 라임), 다크 = B안(아이스 블루). 뉴비존은 두 모드 모두 민트 계열(acc2).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  /// 화면 배경
  final Color bg;
  /// 카드 배경
  final Color card;
  /// 칩·입력칸 등 한 단계 낮은 면
  final Color card2;
  /// 구분선·테두리
  final Color line;
  /// 본문 글자
  final Color text;
  /// 보조 글자
  final Color sub;
  /// 주 버튼 배경 (라이트: 블랙, 다크: 하늘색)
  final Color acc;
  /// 주 버튼 위 글자 (라이트: 라임, 다크: 남색)
  final Color on;
  /// 강조 글자·아이콘 (라이트: 진한 라임, 다크: 하늘색)
  final Color acct;
  /// 강조 옅은 배경
  final Color soft;
  /// 뉴비존 색
  final Color acc2;
  final Color on2;
  final Color soft2;
  /// 하단 메뉴 배경과 선택 표시
  final Color nav;
  final Color navSel;
  final Color danger;
  final Color warn;

  const AppPalette({
    required this.bg,
    required this.card,
    required this.card2,
    required this.line,
    required this.text,
    required this.sub,
    required this.acc,
    required this.on,
    required this.acct,
    required this.soft,
    required this.acc2,
    required this.on2,
    required this.soft2,
    required this.nav,
    required this.navSel,
    required this.danger,
    required this.warn,
  });

  static const light = AppPalette(
    bg: Color(0xFFF7F7F5), // 배경: 칙칙하지 않게 밝은 오프화이트
    card: Color(0xFFFFFFFF),
    card2: Color(0xFFF0F0ED),
    line: Color(0xFFE6E6E2),
    text: Color(0xFF111214),
    sub: Color(0xFF6A6D73),
    acc: Color(0xFF111214), // 강조 바탕: 검정 (라이트 모드엔 라임 바탕 없음)
    on: Color(0xFFC6F432), // 강조 바탕 위 글자: 라임 (앱 아이콘과 같은 단 하나의 라임)
    acct: Color(0xFF111214), // 라이트 강조 글자색: 올리브 대신 블랙 (라임은 배경 강조에만)
    soft: Color(0xFFEDEDEA), // 연한 강조 바탕: 라임 대신 중립 회색
    acc2: Color(0xFF0E8F63),
    on2: Color(0xFFFFFFFF),
    soft2: Color(0xFFDDF5EA),
    nav: Color(0xFFFFFFFF),
    navSel: Color(0xFFEDEDEA),
    danger: Color(0xFFE5484D),
    warn: Color(0xFFD97706),
  );

  static const dark = AppPalette(
    bg: Color(0xFF0D1117),
    card: Color(0xFF171C24),
    card2: Color(0xFF222935),
    line: Color(0xFF2A313D),
    text: Color(0xFFEEF2F7),
    sub: Color(0xFF8D97A8),
    acc: Color(0xFF7CD4FF),
    on: Color(0xFF061A26),
    acct: Color(0xFF7CD4FF),
    soft: Color(0x247CD4FF),
    acc2: Color(0xFF5FE3B3),
    on2: Color(0xFF06231A),
    soft2: Color(0x245FE3B3),
    nav: Color(0xFF11161D),
    navSel: Color(0x297CD4FF),
    danger: Color(0xFFFF6B6B),
    warn: Color(0xFFF59E0B),
  );

  /// 대화방 내 말풍선: 두 모드 모두 밝은 바탕에 어두운 글자 (라이트: 라임+블랙, 다크: 하늘색+남색)
  Color get myBubble => _accIsBright ? acc : on;
  Color get onMyBubble => _accIsBright ? on : acc;
  /// 대화방 상대 말풍선: 바탕보다 한 단계 진한 회색 (다크에서는 한 단계 밝게)
  Color get otherBubble => _accIsBright ? card2 : const Color(0xFFEAEBEE);
  bool get _accIsBright => acc.computeLuminance() > on.computeLuminance();

  /// 경고·오류 박스 배경과 테두리
  Color get dangerSoft => danger.withValues(alpha: 0.10);
  Color get dangerLine => danger.withValues(alpha: 0.35);
  Color get warnSoft => warn.withValues(alpha: 0.12);

  @override
  AppPalette copyWith() => this;

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppPalette(
      bg: l(bg, other.bg),
      card: l(card, other.card),
      card2: l(card2, other.card2),
      line: l(line, other.line),
      text: l(text, other.text),
      sub: l(sub, other.sub),
      acc: l(acc, other.acc),
      on: l(on, other.on),
      acct: l(acct, other.acct),
      soft: l(soft, other.soft),
      acc2: l(acc2, other.acc2),
      on2: l(on2, other.on2),
      soft2: l(soft2, other.soft2),
      nav: l(nav, other.nav),
      navSel: l(navSel, other.navSel),
      danger: l(danger, other.danger),
      warn: l(warn, other.warn),
    );
  }
}

extension AppPaletteX on BuildContext {
  AppPalette get pal => Theme.of(this).extension<AppPalette>() ?? AppPalette.light;
  bool get isDark => Theme.of(this).brightness == Brightness.dark;
}

class AppTheme {
  static ThemeData light() => _build(AppPalette.light, Brightness.light);
  static ThemeData dark() => _build(AppPalette.dark, Brightness.dark);

  static ThemeData _build(AppPalette p, Brightness b) {
    final scheme = ColorScheme(
      brightness: b,
      primary: p.acc,
      onPrimary: p.on,
      secondary: p.acc2,
      onSecondary: p.on2,
      tertiary: p.acct,
      onTertiary: p.bg,
      error: p.danger,
      onError: Colors.white,
      surface: p.card,
      onSurface: p.text,
      onSurfaceVariant: p.sub,
      surfaceContainerLowest: p.bg,
      surfaceContainerLow: p.bg,
      surfaceContainer: p.card,
      surfaceContainerHigh: p.card,
      surfaceContainerHighest: p.card2,
      outline: p.line,
      outlineVariant: p.line,
      primaryContainer: p.soft,
      onPrimaryContainer: p.acct,
      secondaryContainer: p.soft2,
      onSecondaryContainer: p.acc2,
      inverseSurface: p.text,
      onInverseSurface: p.bg,
    );
    final radius12 = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
    final radius14 = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
    final overlay = b == Brightness.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark;

    return ThemeData(
      useMaterial3: true,
      brightness: b,
      colorScheme: scheme,
      extensions: [p],
      scaffoldBackgroundColor: p.bg,
      canvasColor: p.bg,
      dividerColor: p.line,
      splashFactory: InkSparkle.splashFactory,
      dividerTheme: DividerThemeData(color: p.line, thickness: 1, space: 1),
      appBarTheme: AppBarTheme(
        backgroundColor: p.bg,
        foregroundColor: p.text,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        systemOverlayStyle: overlay,
        titleTextStyle: TextStyle(color: p.text, fontSize: 19, fontWeight: FontWeight.w800, letterSpacing: -0.4),
      ),
      cardTheme: CardThemeData(
        color: p.card,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: p.line)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: p.nav,
        surfaceTintColor: Colors.transparent,
        indicatorColor: p.navSel,
        elevation: 0,
        height: 66,
        labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
              fontSize: 11.5,
              fontWeight: s.contains(WidgetState.selected) ? FontWeight.w800 : FontWeight.w500,
              color: s.contains(WidgetState.selected) ? p.text : p.sub,
            )),
        iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(
              size: 24,
              color: s.contains(WidgetState.selected) ? p.acct : p.sub,
            )),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: p.text,
        unselectedLabelColor: p.sub,
        indicatorColor: p.acct,
        dividerColor: p.line,
        indicatorSize: TabBarIndicatorSize.tab,
        labelStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
        unselectedLabelStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: p.card,
        selectedColor: p.acc,
        disabledColor: p.card2,
        side: BorderSide(color: p.line),
        labelStyle: TextStyle(color: p.text, fontSize: 13, fontWeight: FontWeight.w600),
        secondaryLabelStyle: TextStyle(color: p.on, fontSize: 13, fontWeight: FontWeight.w700),
        checkmarkColor: p.on,
        shape: const StadiumBorder(),
        showCheckmark: false,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: p.acc,
          foregroundColor: p.on,
          minimumSize: const Size(48, 48),
          shape: radius14,
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: p.acc,
          foregroundColor: p.on,
          elevation: 0,
          shape: radius14,
          textStyle: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: p.text,
          side: BorderSide(color: p.line),
          shape: radius14,
        ),
      ),
      textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: p.acct)),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: p.acc,
        foregroundColor: p.on,
        elevation: 2,
        shape: const StadiumBorder(),
        extendedTextStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.card,
        hintStyle: TextStyle(color: p.sub),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: p.line)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: p.line)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: p.acct, width: 1.5)),
      ),
      // 토글: 앱 전체 한 가지 색. 켜짐=강조 트랙+네온 손잡이 / 꺼짐=회색 트랙+흰 손잡이.
      // thumbIcon을 항상 주면 Material 3에서도 켜짐/꺼짐 손잡이 크기가 같아짐.
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.on : (b == Brightness.dark ? p.sub : Colors.white)),
        trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.acc : p.line),
        trackOutlineColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.acc : p.line),
        thumbIcon: const WidgetStatePropertyAll(Icon(Icons.circle, color: Colors.transparent)),
      ),
      checkboxTheme: CheckboxThemeData(
        // 체크박스·라디오 선택색은 라임(배경용)이 아니라 글자 강조색(라이트=검정, 다크=하늘색)
        fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.acct : Colors.transparent),
        checkColor: WidgetStateProperty.all(b == Brightness.dark ? p.bg : p.on),
        side: BorderSide(color: p.sub, width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.acct : p.sub),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.card,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: p.card,
        showDragHandle: false,
        dragHandleColor: p.line,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: p.card,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: p.text,
        contentTextStyle: TextStyle(color: p.bg, fontWeight: FontWeight.w600),
        shape: radius12,
      ),
      listTileTheme: ListTileThemeData(iconColor: p.sub, textColor: p.text),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: p.acct, linearTrackColor: p.card2),
    );
  }
}

/// 화면 모드: 시스템 설정 / 라이트 / 다크 (기기에 저장)
class ThemeModeController {
  ThemeModeController._();
  static final ThemeModeController instance = ThemeModeController._();
  static const _key = 'app_theme_mode_v2';

  final ValueNotifier<ThemeMode> mode = ValueNotifier<ThemeMode>(ThemeMode.system);

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      mode.value = _decode(prefs.getString(_key));
    } catch (_) {}
  }

  Future<void> set(ThemeMode m) async {
    mode.value = m;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, m.name);
    } catch (_) {}
  }

  static ThemeMode _decode(String? v) {
    switch (v) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      default:
        return ThemeMode.system;
    }
  }
}
