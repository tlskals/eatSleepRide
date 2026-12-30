import 'dart:async';
import 'dart:convert';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'android_chat_notification.dart';
import 'firebase_service.dart';

/// 🎯 푸시 알림 클릭 시 이동 대상 메타데이터
class NotificationTapTarget {
  final String postId;
  final String type;

  const NotificationTapTarget({
    required this.postId,
    required this.type,
  });
}

// 백그라운드 메시지 핸들러 (최상위 함수여야 함)
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
  debugPrint('🔔 [FCM Background] 수신: ${message.messageId} / ${message.notification?.title}');
  if (!AndroidChatNotification.isSupported) return;
  final payload = NotificationService.encodeTapPayload(
    postId: message.data['postId']?.toString() ?? '',
    type: message.data['type']?.toString() ?? '',
  );
  final chatKey = NotificationService.chatGroupKey(payload);
  if (chatKey == null) return;
  try {
    // 시스템이 서버 푸시를 먼저 띄운 뒤에 덮어쓰도록 잠깐 기다림
    await Future.delayed(const Duration(milliseconds: 700));
    await AndroidChatNotification.show(
      FlutterLocalNotificationsPlugin(),
      chatKey: chatKey,
      title: message.notification?.title ?? message.data['title']?.toString() ?? '같이타요 알림',
      body: message.notification?.body ?? message.data['body']?.toString() ?? '',
      payload: payload,
      quiet: true,
    );
  } catch (e) {
    debugPrint('🔔 [FCM Background] 대화 알림 묶기 실패: $e');
  }
}

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  static NotificationService get instance => _instance;

  final FirebaseMessaging _fcm = FirebaseMessaging.instance;
  final FlutterLocalNotificationsPlugin _localNotifications = FlutterLocalNotificationsPlugin();

  String? _fcmToken;
  String? get fcmToken => _fcmToken;

  bool _isInitialized = false;

  // 알림 클릭 시 콜백 등록용 + 앱 종료 상태(Cold Start) 대기 페이로드 큐
  Function(String? payload)? onNotificationTap;
  String? _pendingNotificationPayload;

  /// 📦 알림 탭 페이로드 직렬화 (`{"postId":"...","type":"..."}`)
  static String encodeTapPayload({required String postId, String type = ''}) {
    final trimmedId = postId.trim();
    if (trimmedId.isEmpty) return '';
    return jsonEncode({
      'postId': trimmedId,
      'type': type.trim(),
    });
  }

  /// 📦 알림 탭 페이로드 파싱 (JSON 및 레거시 단순 postId 문자열 모두 호환)
  static NotificationTapTarget? parseTapPayload(String? rawPayload) {
    final raw = (rawPayload ?? '').trim();
    if (raw.isEmpty) return null;
    if (raw.startsWith('{')) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          final postId = (decoded['postId'] ?? '').toString().trim();
          final type = (decoded['type'] ?? '').toString().trim();
          if (postId.isEmpty) return null;
          return NotificationTapTarget(postId: postId, type: type);
        }
      } catch (_) {}
    }
    return NotificationTapTarget(postId: raw, type: '');
  }

  /// 🛡️ 포그라운드 실시간 알림 수신 대상 엄격 검증
  /// - targetUids/targetParticipants가 비어있거나 타인의 익명 대화방인 경우 절대 전체 브로드캐스트하지 않음
  static bool shouldDeliverForegroundNotification({
    required String notifType,
    required String myUid,
    required String myNick,
    required String senderUid,
    required String sender,
    required List<String> targetUids,
    required List<String> targetParticipants,
    required String targetAuthor,
    required String postId,
    required List<String> joinedPostIds,
  }) {
    // 1. 내가 보낸 알림은 절대 내 기기에 노출 금지
    if (myUid.isNotEmpty && senderUid == myUid) return false;
    // 발신자 UID가 없는 옛 알림만 닉네임으로 판별 (닉네임이 같은 다른 사람의 알림을 버리지 않게)
    if (senderUid.isEmpty && myNick.isNotEmpty && sender == myNick && !myNick.startsWith('익명의라이더')) {
      return false;
    }

    // 2. 전체 공지/이벤트 타입만 브로드캐스트 허용
    if (notifType == 'event') return true;

    // 3. 명시적 UID 일치 (가장 신뢰도 높은 식별자)
    if (myUid.isNotEmpty && targetUids.contains(myUid)) return true;

    // 4. 내가 실제 참여 중인 대화방(postId) 알림
    if (postId.isNotEmpty && joinedPostIds.contains(postId)) return true;

    // 5. 레거시 닉네임 매칭 (targetUids가 없는 경우 & 익명 닉네임 충돌 방어)
    if (targetUids.isEmpty && myNick.isNotEmpty && !myNick.startsWith('익명의라이더')) {
      if (targetParticipants.contains(myNick)) return true;
      if (targetAuthor.isNotEmpty && targetAuthor == myNick) return true;
    }

    return false;
  }

  /// 🧭 알림 유형에 따른 다이렉트 라우팅 결정 ('chat_room' | 'post_detail' | 'free_detail')
  static String resolveTargetRouteType(String type, {required bool canAccessChat}) {
    switch (type) {
      case 'free_comment':
        return 'free_detail';
      case 'newbie_application':
      case 'newbie_rejected':
      case 'base_resort_post':
        return 'post_detail';
      case 'chat_message':
      case 'newbie_accepted':
      case 'ride_join':
      case 'party_match':
        return 'chat_room';
      default:
        return canAccessChat ? 'chat_room' : 'post_detail';
    }
  }

  /// 지금 화면에 열려 있는 대화방 ID
  String? Function()? getActiveChatRoomId;

  /// 지금 보고 있는 대화방 안에서 이미 보이는 소식인지 (메시지·참가). 이런 알림은 띄우지 않음
  /// 앱을 내려둔 동안에는 OS가 푸시를 그대로 보여줌
  static bool isForOpenRoom({required String type, required String postId, required String? openRoomId}) =>
      postId.isNotEmpty &&
      postId == openRoomId &&
      const {'chat_message', 'ride_join', 'newbie_accepted', 'random_match_success', 'party_match'}.contains(type);

  void _emitNotificationTap(String? payload) {
    final normalized = (payload ?? '').trim();
    if (normalized.isEmpty) return;
    final handler = onNotificationTap;
    if (handler != null) {
      handler(normalized);
    } else {
      _pendingNotificationPayload = normalized;
    }
  }

  /// 🎯 UI(MainScreen) 마운트 완료 시 알림 클릭 핸들러 등록 & 대기 중이던 콜드스타트 알림 즉시 처리
  void registerNotificationTapHandler(void Function(String? payload) handler) {
    onNotificationTap = handler;
    final pending = _pendingNotificationPayload;
    if (pending != null && pending.isNotEmpty) {
      _pendingNotificationPayload = null;
      handler(pending);
    }
  }

  void unregisterNotificationTapHandler(void Function(String? payload) handler) {
    if (onNotificationTap == handler) {
      onNotificationTap = null;
    }
  }

  /// 🚀 알림 서비스 초기화
  Future<void> initialize() async {
    if (_isInitialized) return;
    _isInitialized = true;

    try {
      // 1. 백그라운드 핸들러 등록
      try {
        FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
      } catch (e) {
        debugPrint('🔔 [FCM] onBackgroundMessage skip: $e');
      }

      // 2. 로컬 알림 플러그인 초기화
      const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
      const darwinSettings = DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
        defaultPresentAlert: true,
        defaultPresentBadge: true,
        defaultPresentSound: true,
      );
      const initSettings = InitializationSettings(
        android: androidSettings,
        iOS: darwinSettings,
      );

      await _localNotifications.initialize(
        initSettings,
        onDidReceiveNotificationResponse: (NotificationResponse response) {
          debugPrint('🔔 [LocalNotification] 터치됨: ${response.payload}');
          _emitNotificationTap(response.payload);
        },
      );

      // 🚀 로컬 알림 클릭으로 앱이 종료 상태에서 실행된 경우 처리
      try {
        final launchDetails = await _localNotifications.getNotificationAppLaunchDetails();
        if (launchDetails?.didNotificationLaunchApp == true) {
          final launchPayload = launchDetails?.notificationResponse?.payload;
          if (launchPayload != null && launchPayload.isNotEmpty) {
            debugPrint('🔔 [LocalNotification Launch] 앱 실행 페이로드: $launchPayload');
            _emitNotificationTap(launchPayload);
          }
        }
      } catch (e) {
        debugPrint('🔔 [LocalNotification Launch Details Error]: $e');
      }

      // 🍎 iOS 명시적 알림 권한 획득
      try {
        final iosPlugin = _localNotifications.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
        if (iosPlugin != null) {
          await iosPlugin.requestPermissions(alert: true, badge: true, sound: true);
        }
      } catch (e) {
        debugPrint('🔔 [iOS Permissions Error]: $e');
      }

      // 3. Android 고우선순위 알림 채널 생성
      const androidChannel = AndroidNotificationChannel(
        'eatsleepride_high_channel',
        '같이타요 실시간 알림',
        description: '동행 참여 신청 및 채팅 메시지 실시간 알림을 제공합니다.',
        importance: Importance.max,
        playSound: true,
        enableVibration: true,
      );

      final androidPlugin = _localNotifications
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      if (androidPlugin != null) {
        await androidPlugin.createNotificationChannel(androidChannel);
      }

      // 4. 비동기로 푸시 권한 및 FCM 토큰 획득 (앱 실행 블로킹 방지)
      unawaited(() async {
        try {
          final settings = await _fcm.requestPermission(
            alert: true,
            announcement: false,
            badge: true,
            carPlay: false,
            criticalAlert: false,
            provisional: false,
            sound: true,
          ).timeout(const Duration(seconds: 4));

          debugPrint('🔔 [FCM] 권한 상태: ${settings.authorizationStatus}');

          // 🍎 포그라운드에서는 OS 자체 배너를 끄고 flutter_local_notifications 단일 채널로만 1회 표시
          // (백그라운드/종료 상태에서는 APNs 네이티브 배너가 정상 노출됨)
          await _fcm.setForegroundNotificationPresentationOptions(
            alert: false,
            badge: true,
            sound: false,
          );

          if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
            String? apnsToken = await _fcm.getAPNSToken();
            int retry = 0;
            while (apnsToken == null && retry < 10) {
              await Future.delayed(const Duration(milliseconds: 500));
              apnsToken = await _fcm.getAPNSToken();
              retry++;
            }
            debugPrint('🍎 [FCM APNs Token]: $apnsToken (after $retry retries)');
          }

          _fcmToken = await _fcm.getToken().timeout(const Duration(seconds: 5));
          debugPrint('🔔 [FCM Token Initialized]: $_fcmToken');
          if (_fcmToken != null) {
            _syncTokenToFirestore(_fcmToken!);
          }

          _fcm.onTokenRefresh.listen((newToken) {
            _fcmToken = newToken;
            _syncTokenToFirestore(newToken);
          });
        } catch (e) {
          debugPrint('🔔 [FCM Init Async] Note: $e');
        }
      }());

      // 5. 포그라운드 메시지 수신 리스너
      FirebaseMessaging.onMessage.listen((RemoteMessage message) {
        debugPrint('🔔 [FCM Foreground] 수신: ${message.notification?.title} - ${message.notification?.body}');
        final senderUid = message.data['senderUid']?.toString() ?? '';
        final myUid = AppFirebaseService.instance.currentUid;
        if (senderUid.isNotEmpty && myUid.isNotEmpty && senderUid == myUid) {
          return; // 내가 보낸 토픽/알림은 포그라운드 미노출
        }

        final notification = message.notification;
        if (notification != null) {
          final title = notification.title ?? '같이타요 알림';
          final body = notification.body ?? '';
          final postId = message.data['postId']?.toString() ?? '';
          final type = message.data['type']?.toString() ?? '';
          if (isForOpenRoom(type: type, postId: postId, openRoomId: getActiveChatRoomId?.call())) return;
          showLocalNotification(
            title: title,
            body: body,
            payload: encodeTapPayload(
              postId: postId,
              type: type,
            ),
          );
        }
      });

      // 8. 백그라운드에서 알림 클릭하여 앱을 열었을 때
      FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
        debugPrint('🔔 [FCM OpenApp] 알림 클릭으로 앱 오픈: ${message.data}');
        _emitNotificationTap(
          encodeTapPayload(
            postId: message.data['postId']?.toString() ?? '',
            type: message.data['type']?.toString() ?? '',
          ),
        );
      });

      // 9. 앱 종료 상태에서 알림 클릭으로 최초 실행되었을 때 & 10. 전체 공지 토픽 구독 (비동기 처리로 스플래시 지연 방지)
      unawaited(() async {
        try {
          final initialMessage = await _fcm.getInitialMessage().timeout(const Duration(seconds: 3));
          if (initialMessage != null) {
            debugPrint('🔔 [FCM InitialMessage] 앱 실행: ${initialMessage.data}');
            _emitNotificationTap(
              encodeTapPayload(
                postId: initialMessage.data['postId']?.toString() ?? '',
                type: initialMessage.data['type']?.toString() ?? '',
              ),
            );
          }
        } catch (_) {}

        try {
          await _fcm.subscribeToTopic('all_users').timeout(const Duration(seconds: 3));
          debugPrint('🔔 [FCM Topic] \'all_users\' 토픽 구독 완료');
          await _fcm.subscribeToTopic('events').timeout(const Duration(seconds: 3));
          debugPrint('🔔 [FCM Topic] \'events\' 이벤트 토픽 구독 완료');
        } catch (e) {
          debugPrint('🔔 [FCM Topic Init Error]: $e');
        }
      }());

      _isInitialized = true;
    } catch (e) {
      debugPrint('🔔 [FCM Init Error]: $e');
    }
  }

  /// 🔔 현재 OS 알림 권한 상태 조회 ('authorized' | 'denied' | 'notDetermined' | 'provisional')
  Future<String> getNotificationPermissionStatus() async {
    try {
      if (Firebase.apps.isEmpty) return 'authorized';
      final settings = await _fcm.getNotificationSettings().timeout(const Duration(seconds: 3));
      switch (settings.authorizationStatus) {
        case AuthorizationStatus.authorized:
          return 'authorized';
        case AuthorizationStatus.provisional:
          return 'provisional';
        case AuthorizationStatus.denied:
        case AuthorizationStatus.deniedPermanently:
          return 'denied';
        case AuthorizationStatus.notDetermined:
          return 'notDetermined';
      }
    } catch (e) {
      debugPrint('🔔 [FCM Permission Status Error]: $e');
      return 'authorized';
    }
  }

  /// 🔔 OS 알림 권한 명시적 요청 (최초 미결정 시 iOS/Android 시스템 팝업 노출 + 허용 시 토큰 동기화)
  Future<String> requestNotificationPermission({String? userId}) async {
    try {
      if (Firebase.apps.isEmpty) return 'authorized';
      final settings = await _fcm.requestPermission(
        alert: true,
        badge: true,
        sound: true,
        provisional: false,
      ).timeout(const Duration(seconds: 5));

      final status = settings.authorizationStatus;
      if (status == AuthorizationStatus.authorized || status == AuthorizationStatus.provisional) {
        await syncTokenForUser(userId);
        return status == AuthorizationStatus.authorized ? 'authorized' : 'provisional';
      }
      if (status == AuthorizationStatus.denied || status == AuthorizationStatus.deniedPermanently) {
        return 'denied';
      }
      return 'notDetermined';
    } catch (e) {
      debugPrint('🔔 [FCM Request Permission Error]: $e');
      return 'denied';
    }
  }

  /// 🏔️ 스키장명 ➔ FCM 토픽명 매핑 (예: "비발디파크 (홍천)" / "비발디" ➔ "resort_vivaldi")
  static String? resolveBaseResortTopic(String resortName) {
    final norm = resortName
        .replaceAll(RegExp(r'\([^)]*\)'), '')
        .replaceAll(RegExp(r'\s+'), '')
        .replaceAll(RegExp(r'(리조트|파크|스키장)'), '')
        .trim()
        .toLowerCase();
    if (norm.isEmpty) return null;
    if (norm.contains('곤지암') || norm == 'gonjiam') return 'resort_gonjiam';
    if (norm.contains('비발디') || norm == 'vivaldi') return 'resort_vivaldi';
    if (norm.contains('용평') || norm == 'yongpyong') return 'resort_yongpyong';
    if (norm.contains('휘닉스') || norm == 'phoenix') return 'resort_phoenix';
    if (norm.contains('하이원') || norm == 'high1') return 'resort_high1';
    if (norm.contains('웰리힐리') || norm == 'wellihilli') return 'resort_wellihilli';
    if (norm.contains('지산') || norm == 'jisan') return 'resort_jisan';
    if (norm.contains('오투') || norm == 'o2') return 'resort_o2';
    if (norm.contains('엘리시안') || norm == 'elysian') return 'resort_elysian';
    if (norm.contains('무주') || norm == 'muju') return 'resort_muju';
    if (norm.contains('알펜시아') || norm == 'alpensia') return 'resort_alpensia';
    if (norm.contains('오크밸리') || norm == 'oakvalley') return 'resort_oakvalley';
    if (norm.contains('에덴밸리') || norm == 'edenvalley') return 'resort_edenvalley';
    return null;
  }

  static const String _prefSubscribedBaseTopicKey = 'subscribed_base_resort_topic';

  /// 🏔️ 내 베이스 스키장 새 글 FCM 토픽 구독 동기화 (Firestore 읽기 0건 · 완전 무료 $0)
  /// 기본값 OFF(enabled=false)일 때는 기존 구독 토픽을 즉시 해제합니다.
  Future<void> syncBaseResortTopicSubscription({
    required bool enabled,
    required String resortName,
  }) async {
    try {
      if (Firebase.apps.isEmpty) return;
      final prefs = await SharedPreferences.getInstance();
      final prevTopic = prefs.getString(_prefSubscribedBaseTopicKey);
      final targetTopic = enabled ? resolveBaseResortTopic(resortName) : null;

      if (prevTopic != null && prevTopic.isNotEmpty && prevTopic != targetTopic) {
        await _fcm.unsubscribeFromTopic(prevTopic);
        debugPrint('🔔 [BaseResort Topic] 이전 토픽 구독 해제: $prevTopic');
      }

      if (targetTopic != null && targetTopic.isNotEmpty) {
        await _fcm.subscribeToTopic(targetTopic);
        await prefs.setString(_prefSubscribedBaseTopicKey, targetTopic);
        debugPrint('🔔 [BaseResort Topic] 구독 활성화: $targetTopic');
      } else {
        await prefs.remove(_prefSubscribedBaseTopicKey);
        debugPrint('🔔 [BaseResort Topic] 구독 OFF 상태 유지');
      }
    } catch (e) {
      debugPrint('🔔 [BaseResort Topic Sync Error]: $e');
    }
  }

  /// 🚪 로그아웃/탈퇴 시 구독 중인 베이스 스키장 토픽 즉시 해제
  Future<void> clearBaseResortTopicSubscription() async {
    await syncBaseResortTopicSubscription(enabled: false, resortName: '');
  }

  /// 🎁 이벤트 및 혜택 알림 토픽 구독/해제 토글
  Future<void> setEventNotificationEnabled(bool enabled) async {
    try {
      if (enabled) {
        await _fcm.subscribeToTopic('events');
        debugPrint('🔔 [FCM Topic] \'events\' 구독 활성화');
      } else {
        await _fcm.unsubscribeFromTopic('events');
        debugPrint('🔔 [FCM Topic] \'events\' 구독 해제');
      }
    } catch (e) {
      debugPrint('🔔 [FCM Topic Toggle Error]: $e');
    }
  }

  /// 📢 특정 토픽 직접 구독
  Future<void> subscribeToTopic(String topic) async {
    try {
      await _fcm.subscribeToTopic(topic);
      debugPrint('🔔 [FCM Topic] \'$topic\' 구독 완료');
    } catch (e) {
      debugPrint('🔔 [FCM Topic Subscribe Error]: $e');
    }
  }

  /// 📢 특정 토픽 구독 해제
  Future<void> unsubscribeFromTopic(String topic) async {
    try {
      await _fcm.unsubscribeFromTopic(topic);
      debugPrint('🔔 [FCM Topic] \'$topic\' 구독 해제 완료');
    } catch (e) {
      debugPrint('🔔 [FCM Topic Unsubscribe Error]: $e');
    }
  }

  /// Firestore에 유저 FCM 토큰 저장
  void _syncTokenToFirestore(String token) {
    try {
      final uid = AppFirebaseService.instance.currentUid;
      if (uid.isNotEmpty && uid != 'guest_user') {
        FirebaseFirestore.instance.collection('users').doc(uid).set({
          'fcmToken': token,
          'lastTokenUpdated': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
        debugPrint('🔔 [FCM Token Synced to Firestore for $uid]: $token');
      }
    } catch (e) {
      debugPrint('🔔 토큰 Firestore 저장 실패: $e');
    }
  }

  /// 📲 로그인 완료 시 특정 UID로 FCM 토큰 강제 동기화
  Future<void> syncTokenForUser(String? uid) async {
    final targetUid = (uid != null && uid.isNotEmpty)
        ? uid
        : AppFirebaseService.instance.currentUid;
    if (targetUid.isEmpty || targetUid == 'guest_user') return;

    try {
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
        String? apnsToken = await _fcm.getAPNSToken();
        int retry = 0;
        while (apnsToken == null && retry < 10) {
          await Future.delayed(const Duration(milliseconds: 500));
          apnsToken = await _fcm.getAPNSToken();
          retry++;
        }
        debugPrint('🍎 [APNs Token for sync]: $apnsToken (after $retry retries)');
      }

      _fcmToken = await _fcm.getToken().timeout(const Duration(seconds: 5));
      if (_fcmToken != null && _fcmToken!.isNotEmpty) {
        await FirebaseFirestore.instance.collection('users').doc(targetUid).set({
          'fcmToken': _fcmToken,
          'lastTokenUpdated': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
        debugPrint('🔔 [FCM Token Synced] 유저($targetUid)의 FCM 토큰 동기화 성공: $_fcmToken');
      }
    } catch (e) {
      debugPrint('🔔 [FCM Sync Error]: $e');
    }
  }

  /// 🛡️ 동일 알림 10초 중복 차단 키 통일 (Firestore 리스너 + FCM onMessage 이중 수신 방지)
  static String buildDedupeKey({
    required String title,
    required String body,
    String? payload,
  }) {
    final parsed = parseTapPayload(payload);
    final postKey = parsed?.postId ?? (payload ?? '').trim();
    return '${title.trim()}|${body.trim()}|$postKey';
  }

  /// 💬 대화 알림이면 방별 묶음 이름, 그 밖의 알림이면 null
  static String? chatGroupKey(String? payload) {
    final target = parseTapPayload(payload);
    if (target == null || target.type != 'chat_message' || target.postId.isEmpty) return null;
    return 'chat_${target.postId}';
  }

  bool _shouldSkipDuplicateNotification(String dedupeKey, {int windowMs = 10000}) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    _recentShownKeys.removeWhere((_, ts) => (nowMs - ts) >= windowMs);
    final prev = _recentShownKeys[dedupeKey];
    if (prev != null && (nowMs - prev) < windowMs) {
      return true;
    }
    _recentShownKeys[dedupeKey] = nowMs;
    return false;
  }

  /// 📲 화면 상단에 로컬 알림 배너 즉시 띄우기 & 햅틱 진동 & iOS 홈 화면 배지 숫자 반영
  Future<void> showLocalNotification({
    required String title,
    required String body,
    String? payload,
    int? badgeCount,
  }) async {
    // 🛡️ 10초 이내 동일 알림 중복 노출 및 다중 진동 원천 차단 (Firestore + FCM 이중 수신 방어)
    final dedupeKey = buildDedupeKey(title: title, body: body, payload: payload);
    if (_shouldSkipDuplicateNotification(dedupeKey)) {
      debugPrint('🔔 [Dedupe] 중복 로컬 알림 차단: $dedupeKey');
      return;
    }

    // 💬 같은 대화방 알림은 한 묶음으로 정리: iOS는 접힘·펼침, 안드로이드는 여러 줄 알림 1개 (서버 푸시와 같은 이름: functions/chat_push.js)
    final chatKey = chatGroupKey(payload);
    if (chatKey != null && AndroidChatNotification.isSupported) {
      try {
        HapticFeedback.lightImpact();
      } catch (_) {}
      await AndroidChatNotification.show(
        _localNotifications,
        chatKey: chatKey,
        title: title,
        body: body,
        payload: payload,
      );
      return;
    }

    const androidDetails = AndroidNotificationDetails(
      'eatsleepride_high_channel',
      '같이타요 실시간 알림',
      channelDescription: '동행 참여 신청 및 채팅 메시지 실시간 알림',
      importance: Importance.max,
      priority: Priority.high,
      showWhen: true,
      enableVibration: true,
      playSound: true,
    );

    final darwinDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
      badgeNumber: badgeCount,
      interruptionLevel: InterruptionLevel.timeSensitive,
      sound: 'default',
      threadIdentifier: chatKey,
    );

    final notificationDetails = NotificationDetails(
      android: androidDetails,
      iOS: darwinDetails,
    );

    // 📳 깔끔하고 부드러운 단일 햅틱 진동 발생
    try {
      HapticFeedback.lightImpact();
    } catch (_) {}

    final id = (title.hashCode ^ body.hashCode) & 0x7FFFFFFF;
    await _localNotifications.show(
      id,
      title,
      body,
      notificationDetails,
      payload: payload,
    );
  }

  /// 🔴 iOS 앱 아이콘 숫자를 직접 바꾸는 채널 (ios/Runner/AppDelegate.swift)
  static const MethodChannel _badgeChannel = MethodChannel('eatsleepride/badge');
  AppLifecycleListener? _badgeLifecycleListener;

  /// 앱 아이콘 숫자를 '안 읽은 대화 수'로 맞춤
  /// - 서버 푸시는 종류와 상관없이 숫자 1을 붙이므로, 대화방이 없는 알림(스키장 새 글 등)은 앱이 직접 지워야 함
  /// - 안드로이드는 알림창에 남은 알림을 기준으로 시스템이 표시하므로 대상 아님
  Future<void> syncAppIconBadge([int? count]) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) return;
    try {
      await _badgeChannel.invokeMethod<void>('set', count ?? getUnreadBadgeCount?.call() ?? 0);
    } catch (e) {
      debugPrint('🔔 [Badge Error]: $e');
    }
  }

  /// 앱을 켤 때·돌아올 때·나갈 때 아이콘 숫자를 맞춤 (앱을 보는 중에 온 푸시가 붙인 숫자는 나갈 때 정리)
  void startBadgeSync(int Function() getUnreadCount) {
    getUnreadBadgeCount = getUnreadCount;
    _badgeLifecycleListener ??= AppLifecycleListener(
      onResume: () => unawaited(syncAppIconBadge()),
      onHide: () => unawaited(syncAppIconBadge()),
    );
    unawaited(syncAppIconBadge());
  }

  /// 🧹 대화방을 열었을 때 그 방의 알림만 제거 (안드로이드)
  Future<void> clearChatRoomNotification(String postId) async {
    if (postId.isEmpty || !AndroidChatNotification.isSupported) return;
    try {
      await AndroidChatNotification.clearRoom(_localNotifications, 'chat_$postId');
    } catch (e) {
      debugPrint('🔔 [Chat Notification Clear Error]: $e');
    }
  }

  /// 🧹 모든 알림 내역 제거 및 앱 아이콘 빨간 배지 숫자 0으로 초기화
  Future<void> clearAllNotificationsAndBadge() async {
    try {
      await _localNotifications.cancelAll();
      if (AndroidChatNotification.isSupported) await AndroidChatNotification.clearAll();
    } catch (e) {
      debugPrint('🔔 [Badge Error]: $e');
    }
    await syncAppIconBadge(0);
  }

  final Set<String> _processedNotificationDocIds = {};
  final Map<String, int> _recentShownKeys = {};
  bool _isInitialSnapshot = true;
  AppLifecycleListener? _lifecycleListener;
  DateTime? _lastResumedAt;

  /// 🛡️ 앱이 화면에 없을 때 온 알림은 서버 푸시(OS 배너)가 이미 표시하므로 로컬 배너를 띄우지 않음
  /// - 백그라운드 진입 직후 아직 살아있는 Firestore 구독이 받은 알림
  /// - 백그라운드 동안 쌓였다가 앱 복귀 순간 한꺼번에 도착한 알림
  static bool isAlreadyShownByPush({
    required AppLifecycleState? lifecycle,
    required DateTime? createdAt,
    required DateTime? lastResumedAt,
  }) {
    if (lifecycle == AppLifecycleState.paused ||
        lifecycle == AppLifecycleState.hidden ||
        lifecycle == AppLifecycleState.detached) {
      return true;
    }
    return createdAt != null && lastResumedAt != null && createdAt.isBefore(lastResumedAt);
  }

  StreamSubscription<QuerySnapshot>? _realtimeNotificationSub;
  Timer? _realtimeRetryTimer;
  Function(String postId, String title, String body)? onChatMessageReceived;
  int Function()? getUnreadBadgeCount;

  /// 📲 실시간 기기 간 알림 리스너 (상대방이 보낸 알림만 내 기기에 수신)
  void startRealtimeNotificationListener({
    String? currentNickname,
    String? currentUid,
    List<String> Function()? getJoinedPostIds,
    int Function()? getBadgeCount,
    bool Function()? isMatchNotificationEnabled,
    bool Function()? isChatNotificationEnabled,
    bool Function()? isBaseResortNotificationEnabled,
    String Function()? getHomeResortName,
  }) {
    _realtimeNotificationSub?.cancel();
    _realtimeRetryTimer?.cancel();
    if (getBadgeCount != null) {
      getUnreadBadgeCount = getBadgeCount;
    }
    final myNick = currentNickname ?? '';
    final myUid = currentUid ?? '';
    if (myNick.isEmpty && myUid.isEmpty) return;

    debugPrint('🔔 [NotificationListener] 실시간 알림 수신 대기 시작: $myNick ($myUid)');
    _isInitialSnapshot = true;
    // onRestart: 백그라운드에서 돌아올 때만 호출 (제어센터 등 잠깐 가려진 경우는 제외)
    _lifecycleListener ??= AppLifecycleListener(onRestart: () => _lastResumedAt = DateTime.now());

    // 💸 읽기 절감: 기존에는 모든 사용자의 과거 알림 전체를 매 실행마다 읽은 뒤 '처리됨'으로만 표시했음.
    //    수신 시작 시각(기기 시계 오차 2분 여유) 이후에 생성된 알림만 구독해 같은 동작을 훨씬 적은 읽기로 유지
    //    🔐 보안 규칙상 '나를 수신 대상으로 지정한 알림'만 읽을 수 있으므로 targetUids로 한정
    //    (베이스 스키장 새 글 알림은 FCM 토픽 푸시로 수신)
    final listenSince = DateTime.now().subtract(const Duration(minutes: 2));
    if (myUid.isEmpty) return;
    _realtimeNotificationSub = FirebaseFirestore.instance
        .collection('notifications')
        .where('targetUids', arrayContains: myUid)
        .where('createdAt', isGreaterThan: Timestamp.fromDate(listenSince))
        .snapshots()
        .listen((snapshot) {
      if (_isInitialSnapshot) {
        _isInitialSnapshot = false;
        // 🚀 초기 로드 시 기존 과거 알림들은 처리 완료로 마킹만 하고 알림 팝업/진동 버스트는 발생시키지 않음
        for (final doc in snapshot.docs) {
          _processedNotificationDocIds.add(doc.id);
        }
        return;
      }

      for (final change in snapshot.docChanges) {
        if (change.type == DocumentChangeType.added || change.type == DocumentChangeType.modified) {
          final docId = change.doc.id;
          if (_processedNotificationDocIds.contains(docId)) {
            continue;
          }
          _processedNotificationDocIds.add(docId);

          final data = change.doc.data();
          if (data == null) continue;

          final sender = data['sender'] as String? ?? '';
          final senderUid = data['senderUid'] as String? ?? '';

          // 🛡️ 내가 보낸 알림은 내 기기에 절대 띄우지 않음!
          if ((myUid.isNotEmpty && senderUid == myUid) ||
              (senderUid.isEmpty && myNick.isNotEmpty && sender == myNick)) {
            continue;
          }

          final targetAuthor = data['targetAuthor'] as String? ?? '';
          final targetParticipants = (data['targetParticipants'] as List<dynamic>?)
                  ?.map((e) => e.toString())
                  .toList() ??
              [targetAuthor];
          final targetUids = (data['targetUids'] as List<dynamic>?)
                  ?.map((e) => e.toString())
                  .toList() ??
              [];
          final postId = data['postId'] as String? ?? '';
          final notifType = data['type'] as String? ?? 'notification';

          // 🏔️ 내 베이스 스키장 새 글 알림: 반드시 알림 설정이 ON이고 베이스 스키장이 일치할 때만 수신
          if (notifType == 'base_resort_post') {
            if (isBaseResortNotificationEnabled == null || !isBaseResortNotificationEnabled()) {
              continue;
            }
            final postResort = data['resortName'] as String? ?? '';
            final myBaseResort = getHomeResortName?.call() ?? '';
            String normResort(String s) => s
                .replaceAll(RegExp(r'\([^)]*\)'), '')
                .replaceAll(RegExp(r'\s+'), '')
                .replaceAll(RegExp(r'(리조트|파크|스키장)'), '')
                .trim()
                .toLowerCase();
            final na = normResort(postResort);
            final nb = normResort(myBaseResort);
            if (na.length < 2 || nb.length < 2 || !(na == nb || na.contains(nb) || nb.contains(na))) {
              continue;
            }
          } else {
            // 🎯 수신 대상 엄격 검증 (빈 수신자·타인 익명방 오발송 원천 차단)
            final joinedIds = getJoinedPostIds?.call() ?? const <String>[];
            final isTarget = shouldDeliverForegroundNotification(
              notifType: notifType,
              myUid: myUid,
              myNick: myNick,
              senderUid: senderUid,
              sender: sender,
              targetUids: targetUids,
              targetParticipants: targetParticipants,
              targetAuthor: targetAuthor,
              postId: postId,
              joinedPostIds: joinedIds,
            );

            if (!isTarget) continue;

            // 🔕 사용자 개인설정 알림 토글(매칭/채팅) OFF 시 포그라운드 로컬 알림 차단
            if (notifType == 'chat_message' || notifType == 'free_comment') {
              if (isChatNotificationEnabled != null && !isChatNotificationEnabled()) {
                continue;
              }
            } else if (notifType != 'event' && notifType != 'healthcheck' && notifType != 'operator_inquiry') {
              if (isMatchNotificationEnabled != null && !isMatchNotificationEnabled()) {
                continue;
              }
            }
          }

          final title = data['title'] as String? ?? '같이타요 알림';
          final body = data['body'] as String? ?? '';

          debugPrint('🔔 [Cross-Device Notification] 수신 알림 트리거: $title - $body');

          final createdAt = data['createdAt'];
          final shownByPush = isAlreadyShownByPush(
            lifecycle: WidgetsBinding.instance.lifecycleState,
            createdAt: createdAt is Timestamp ? createdAt.toDate() : null,
            lastResumedAt: _lastResumedAt,
          );
          final inOpenRoom = isForOpenRoom(type: notifType, postId: postId, openRoomId: getActiveChatRoomId?.call());
          if (!shownByPush && !inOpenRoom) {
            final currentBadge = getUnreadBadgeCount?.call();
            showLocalNotification(
              title: title,
              body: body,
              payload: encodeTapPayload(postId: postId, type: notifType),
              badgeCount: currentBadge,
            );
          }

          if (postId.isNotEmpty && notifType == 'chat_message') {
            onChatMessageReceived?.call(postId, title, body);
          }
        }
      }
    }, onError: (Object e) {
      // 🔐 로그인 세션 연결 전 등 권한 오류가 나면 잠시 뒤 같은 조건으로 다시 구독
      debugPrint('🔔 [NotificationListener] 구독 오류, 20초 후 재시도: $e');
      _realtimeRetryTimer?.cancel();
      _realtimeRetryTimer = Timer(const Duration(seconds: 20), () {
        startRealtimeNotificationListener(
          currentNickname: currentNickname,
          currentUid: currentUid,
          getJoinedPostIds: getJoinedPostIds,
          getBadgeCount: getBadgeCount,
          isMatchNotificationEnabled: isMatchNotificationEnabled,
          isChatNotificationEnabled: isChatNotificationEnabled,
          isBaseResortNotificationEnabled: isBaseResortNotificationEnabled,
          getHomeResortName: getHomeResortName,
        );
      });
    });
  }

  /// 🚀 실시간 알림 전송 (상대방 기기에 푸시 전송, 발신자 기기에는 미노출)
  Future<void> notifyRider({
    required String senderNickname,
    String? senderUid,
    required String targetAuthorName,
    required String title,
    required String body,
    String type = 'ride_join',
    String? postId,
    List<String>? targetParticipants,
    List<String>? targetUids,
  }) async {
    try {
      final participants = targetParticipants ?? [targetAuthorName];
      final uids = targetUids ?? [];
      final safeSenderUid = senderUid ?? AppFirebaseService.instance.currentUid;

      // 1. Firestore notifications 컬렉션에 기록 (수신 대상 기기들이 실시간으로 수신)
      await FirebaseFirestore.instance.collection('notifications').add({
        'sender': senderNickname,
        'senderUid': safeSenderUid,
        'targetAuthor': targetAuthorName,
        'targetParticipants': participants,
        'targetUids': uids,
        'title': title,
        'body': body,
        'type': type,
        'postId': postId ?? '',
        'createdAt': FieldValue.serverTimestamp(),
        'isRead': false,
      });

      // ⚠️ 발신자(Sender) 본인 기기에서는 showLocalNotification을 호출하지 않습니다.
    } catch (e) {
      debugPrint('알림 전송 오류: $e');
    }
  }
}
