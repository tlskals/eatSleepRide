import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 💬 안드로이드 대화 알림: 방마다 알림 1개, 펼치면 안 읽은 메시지가 줄줄이 보임
///
/// 서버 푸시(functions/chat_push.js)는 번호 0 + tag 'chat_방번호'로 최신 메시지 1개만 표시하므로,
/// 앱이 같은 번호와 tag로 여러 줄짜리 알림을 덮어씀. 실패하면 서버가 띄운 알림이 그대로 남음
class AndroidChatNotification {
  static const int _id = 0;

  /// 안드로이드가 펼친 알림에 보여주는 줄 수
  static const int maxLines = 7;
  static const String _prefix = 'chat_noti_';

  static bool get isSupported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// 저장된 목록([안 읽은 개수, ...최근 메시지])에 새 메시지를 더함
  static List<String> append(List<String> stored, String body) {
    final count = (stored.isEmpty ? 0 : int.tryParse(stored.first) ?? 0) + 1;
    final lines = [...stored.skip(1), body.replaceAll('\n', ' ')];
    return ['$count', ...lines.skip(lines.length > maxLines ? lines.length - maxLines : 0)];
  }

  /// [quiet]: 이미 울린 서버 푸시를 덮어쓰는 것이라 다시 울리지 않음
  static Future<void> show(
    FlutterLocalNotificationsPlugin plugin, {
    required String chatKey,
    required String title,
    required String body,
    required String? payload,
    bool quiet = false,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload(); // 백그라운드 처리와 앱 화면이 서로 다른 메모리를 쓰므로 디스크에서 다시 읽음
    final next = append(prefs.getStringList('$_prefix$chatKey') ?? const [], body);
    await prefs.setStringList('$_prefix$chatKey', next);
    final count = next.first;
    final lines = next.sublist(1);
    await plugin.show(
      _id,
      title,
      body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          'eatsleepride_high_channel',
          '같이타요 실시간 알림',
          channelDescription: '동행 참여 신청 및 채팅 메시지 실시간 알림',
          icon: '@mipmap/ic_launcher',
          importance: Importance.max,
          priority: Priority.high,
          tag: chatKey,
          onlyAlertOnce: quiet,
          styleInformation: lines.length > 1
              ? InboxStyleInformation(lines, contentTitle: title, summaryText: '메시지 $count개')
              : null,
        ),
      ),
      payload: payload,
    );
  }

  /// 대화방을 열면 그 방의 알림과 모아 둔 메시지를 지움
  static Future<void> clearRoom(FlutterLocalNotificationsPlugin plugin, String chatKey) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('$_prefix$chatKey');
    await plugin.cancel(_id, tag: chatKey);
  }

  static Future<void> clearAll() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    for (final key in prefs.getKeys().where((k) => k.startsWith(_prefix)).toList()) {
      await prefs.remove(key);
    }
  }
}
