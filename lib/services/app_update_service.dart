import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/theme/app_theme.dart';

enum AppUpdateKind { none, optional, required }

/// 🆕 새 버전 안내
/// 설정: Firestore app_config/app_update (콘솔에서만 수정, 모두 문자열)
///  - ios_latest / android_latest : 스토어에 실제로 올라간 최신 버전 → 낮으면 '나중에' 가능한 안내
///  - ios_min / android_min       : 이 버전보다 낮으면 닫을 수 없는 필수 업데이트 (비워두면 사용 안 함)
///  - message                     : 안내 문구 (비워두면 기본 문구)
class AppUpdateService {
  static const Duration snoozeDuration = Duration(hours: 24);
  static const String _snoozeUntilKey = 'app_update_snooze_until_ms';
  static const String _snoozeVersionKey = 'app_update_snooze_version';

  /// a가 b보다 낮은 버전이면 true. 형식이 잘못된 값은 안내하지 않도록 false
  static bool isLower(String a, String b) {
    List<int>? parse(String v) {
      final parts = v.trim().split('+').first.split('.').map(int.tryParse).toList();
      return parts.contains(null) ? null : parts.cast<int>();
    }

    final x = parse(a);
    final y = parse(b);
    if (x == null || y == null) return false;
    for (var i = 0; i < x.length || i < y.length; i++) {
      final l = i < x.length ? x[i] : 0;
      final r = i < y.length ? y[i] : 0;
      if (l != r) return l < r;
    }
    return false;
  }

  static AppUpdateKind decide({
    required String current,
    required String latest,
    required String min,
    required bool snoozed,
  }) {
    if (isLower(current, min)) return AppUpdateKind.required;
    if (isLower(current, latest) && !snoozed) return AppUpdateKind.optional;
    return AppUpdateKind.none;
  }

  /// 스토어에 올라간 최신 버전 (아직 못 읽었으면 빈 문자열)
  static final ValueNotifier<String> latestVersion = ValueNotifier<String>('');

  static bool get _isIos => defaultTargetPlatform == TargetPlatform.iOS;
  static bool get _isSupported => !kIsWeb && (_isIos || defaultTargetPlatform == TargetPlatform.android);

  static Future<Map<String, dynamic>?> _fetchConfig() async {
    final doc = await FirebaseFirestore.instance
        .collection('app_config')
        .doc('app_update')
        .get()
        .timeout(const Duration(seconds: 8));
    final data = doc.data();
    final latest = (data?[_isIos ? 'ios_latest' : 'android_latest'] ?? '').toString().trim();
    if (latest.isNotEmpty) latestVersion.value = latest;
    return data;
  }

  /// 설정 화면의 최신 버전 표시를 새로 읽음. 못 읽으면 이전 값을 그대로 둠
  static Future<void> refreshLatestVersion() async {
    if (!_isSupported) return;
    try {
      await _fetchConfig();
    } catch (e) {
      debugPrint('Latest version load skipped: $e');
    }
  }

  /// 앱 시작 시 1회 확인. 설정을 못 읽으면(오프라인 등) 아무것도 하지 않음
  static Future<void> checkAndPrompt(BuildContext context) async {
    if (!_isSupported) return;
    try {
      final platform = _isIos ? 'ios' : 'android';
      final data = await _fetchConfig();
      if (data == null) return;
      String field(String key) => (data[key] ?? '').toString().trim();
      final latest = field('${platform}_latest');

      final info = await PackageInfo.fromPlatform();
      final prefs = await SharedPreferences.getInstance();
      // '나중에'를 눌러도 그 사이 더 새로운 버전이 나오면 다시 안내
      final snoozed = prefs.getString(_snoozeVersionKey) == latest &&
          DateTime.now().millisecondsSinceEpoch < (prefs.getInt(_snoozeUntilKey) ?? 0);
      final kind = decide(current: info.version, latest: latest, min: field('${platform}_min'), snoozed: snoozed);
      if (kind == AppUpdateKind.none || !context.mounted) return;

      final later = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => AppUpdateDialog(
          required: kind == AppUpdateKind.required,
          message: field('message'),
          onUpdate: openStore,
        ),
      );
      if (later == true) {
        await prefs.setString(_snoozeVersionKey, latest);
        await prefs.setInt(_snoozeUntilKey, DateTime.now().add(snoozeDuration).millisecondsSinceEpoch);
      }
    } catch (e) {
      debugPrint('App update check skipped: $e');
    }
  }

  static Future<bool> openStore() async {
    final urls = _isIos
        ? ['https://apps.apple.com/kr/app/id6808945020']
        : [
            'market://details?id=com.tlskals.eatsleepride',
            'https://play.google.com/store/apps/details?id=com.tlskals.eatsleepride',
          ];
    for (final url in urls) {
      try {
        if (await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication)) return true;
      } catch (e) {
        debugPrint('Open store failed ($url): $e');
      }
    }
    return false;
  }
}

/// 설정 화면 맨 아래 버전 표시. 최신 버전을 아직 모르면 현재 버전만 적음
String appVersionLabel(String current, String latest) {
  if (current.isEmpty) return '같이타요';
  if (latest.isEmpty) return '같이타요 v$current';
  return AppUpdateService.isLower(current, latest)
      ? '현재 버전 $current · 최신 버전 $latest'
      : '같이타요 v$current · 최신 버전이에요';
}

/// 설정 화면 맨 위: 새 버전이 있을 때만 현재·최신 버전과 업데이트 버튼을 보여줌
class AppVersionBanner extends StatelessWidget {
  final ValueListenable<String> current;
  final Future<bool> Function() onUpdate;

  const AppVersionBanner({super.key, required this.current, this.onUpdate = AppUpdateService.openStore});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return ListenableBuilder(
      listenable: Listenable.merge([current, AppUpdateService.latestVersion]),
      builder: (context, _) {
        final latest = AppUpdateService.latestVersion.value;
        if (!AppUpdateService.isLower(current.value, latest)) return const SizedBox.shrink();
        return Container(
          key: const ValueKey('settings_update_banner'),
          margin: const EdgeInsets.only(bottom: 16),
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
          decoration: BoxDecoration(
            color: pal.card,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: pal.acct, width: 1.2),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('새 버전이 나왔어요', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: pal.text)),
                    const SizedBox(height: 4),
                    Text(
                      '현재 버전은 ${current.value}이고\n최신 버전은 $latest입니다.',
                      style: TextStyle(fontSize: 13, height: 1.4, color: pal.sub),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              ElevatedButton(
                onPressed: () async {
                  final messenger = ScaffoldMessenger.maybeOf(context);
                  if (await onUpdate()) return;
                  messenger?.showSnackBar(const SnackBar(content: Text('스토어를 열지 못했어요. 스토어에서 같이타요를 검색해 주세요.')));
                },
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size(0, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  elevation: 0,
                  backgroundColor: pal.acc,
                  foregroundColor: pal.on,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: const Text('업데이트', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        );
      },
    );
  }
}

class AppUpdateDialog extends StatelessWidget {
  final bool required;
  final String message;
  final Future<bool> Function() onUpdate;

  const AppUpdateDialog({super.key, required this.required, required this.message, required this.onUpdate});

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false, // 안드로이드 뒤로가기로 닫히지 않게
      child: AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          required ? '업데이트가 필요해요' : '새 버전이 나왔어요',
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
        content: Text(
          message.isNotEmpty
              ? message
              : required
                  ? '지금 버전에서는 일부 기능을 쓸 수 없어요. 업데이트한 뒤 이용해 주세요.'
                  : '더 편해진 같이타요를 만나보세요.',
          style: TextStyle(fontSize: 14, height: 1.5, color: context.pal.sub),
        ),
        actions: [
          if (!required)
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text('나중에', style: TextStyle(color: context.pal.sub)),
            ),
          ElevatedButton(
            onPressed: () async {
              final messenger = ScaffoldMessenger.maybeOf(context);
              final opened = await onUpdate();
              if (!opened) {
                messenger?.showSnackBar(const SnackBar(content: Text('스토어를 열지 못했어요. 스토어에서 같이타요를 검색해 주세요.')));
              } else if (!required && context.mounted) {
                Navigator.pop(context, false);
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: context.pal.acc,
              foregroundColor: context.pal.on,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: const Text('업데이트', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }
}
