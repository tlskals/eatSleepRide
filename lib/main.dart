import 'dart:async';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:kakao_flutter_sdk_user/kakao_flutter_sdk_user.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'firebase_options.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/app_widgets.dart';
import 'services/firebase_service.dart';
import 'services/notification_service.dart';
import 'services/slope_live_service.dart';
import 'services/webcam_live_service.dart';
import 'services/app_update_service.dart';
import 'screens/newbie_zone_screen.dart';
import 'screens/event_match_screen.dart';
import 'screens/match_apply_screen.dart';
import 'screens/free_board_screen.dart';
import 'screens/chat_room_list_screen.dart';
import 'screens/operator_message_screen.dart';
import 'screens/operator_inbox_screen.dart';
import 'widgets/chat_media_widgets.dart';

part 'main_parts/models.dart';
part 'main_parts/user_state.dart';
part 'main_parts/reviews_and_reports.dart';
part 'main_parts/resorts_and_weather.dart';
part 'main_parts/main_screen.dart';
part 'main_parts/ride_post_list.dart';
part 'main_parts/random_matching.dart';
part 'main_parts/ride_reviews.dart';
part 'main_parts/resort_info.dart';
part 'main_parts/settings_screen.dart';
part 'main_parts/login_screen.dart';
part 'main_parts/ride_post_detail.dart';
part 'main_parts/chat_room.dart';
part 'main_parts/write_ride_post.dart';
part 'main_parts/match_progress.dart';

/// 🏔️ 스키장 이름 정규화 비교 (예: "비발디파크 (홍천)" ⇔ "비발디", "하이원리조트 (정선)" ⇔ "하이원")
bool isSameSkiResortName(String a, String b) {
  String norm(String s) => s
      .replaceAll(RegExp(r'\([^)]*\)'), '')
      .replaceAll(RegExp(r'\s+'), '')
      .replaceAll(RegExp(r'(리조트|파크|스키장)'), '')
      .trim()
      .toLowerCase();
  final na = norm(a);
  final nb = norm(b);
  if (na.length < 2 || nb.length < 2) return false;
  return na == nb || na.contains(nb) || nb.contains(na);
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } catch (e) {
    debugPrint('Firebase init error: $e');
  }

  // 🧯 앱 오류 수집 (Crashlytics): 출시 빌드에서만 수집, 개발 중 오류는 보내지 않음
  try {
    await FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(!kDebugMode);
    FlutterError.onError = FirebaseCrashlytics.instance.recordFlutterFatalError;
    PlatformDispatcher.instance.onError = (error, stack) {
      FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
      return true;
    };
  } catch (e) {
    debugPrint('Crashlytics init error: $e');
  }

  unawaited(loadAppVersion());

  // 🟡 카카오 SDK 초기화
  KakaoSdk.init(
    nativeAppKey: 'c6a747117409de895acefc4b77fa969c',
  );

  // 🛡️ Apple Guideline 1.2 & 매칭 페널티 로컬 캐시 즉시 복원 (앱 재실행 악용 원천 차단)
  unawaited(loadHiddenContentIds());
  await loadMatchPenaltyState();
  await loadDailyMatchCount();
  await ThemeModeController.instance.load();

  // 🚀 앱 UI를 먼저 즉시 띄워 아이폰 실기기 스플래시 화면 멈춤 현상 원천 차단
  runApp(const MyApp());

  // 백그라운드에서 유저 세션 복원 및 푸시 알림 비동기 초기화 (블로킹 방지)
  unawaited(AppFirebaseService.instance.initUserAuthAndProfile());
  unawaited(NotificationService.instance.initialize());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: ThemeModeController.instance.mode,
      builder: (context, mode, _) => MaterialApp(
        title: '같이타요',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: mode,
        navigatorKey: gRootNavigatorKey,
        navigatorObservers: [gRouteDepthObserver],
        // 4인 파티 매칭 중이면 어느 화면에서든 맨 위에 진행 띠 표시
        builder: (context, child) => MatchProgressOverlay(child: child ?? const SizedBox.shrink()),
        home: const MainScreen(),
      ),
    );
  }
}

// -------------------------------------------------------------
// 데이터 모델
// -------------------------------------------------------------

final ValueNotifier<int> gUnreadChatCountNotifier = ValueNotifier<int>(0);
final Map<String, int> gUnreadCountByPostId = <String, int>{};
String? gActiveChatPostId;
