// ignore_for_file: depend_on_referenced_packages
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:project_t/services/notification_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupFirebaseCoreMocks();
  setUpAll(() async => Firebase.initializeApp());

  testWidgets('대화방 없는 알림이 남긴 아이콘 숫자를 앱을 켜고·나가고·돌아올 때 맞춘다', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final sent = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('eatsleepride/badge'),
      (call) async => sent.add(call.arguments),
    );
    var unread = 0;
    NotificationService.instance.startBadgeSync(() => unread);
    await tester.pump();
    expect(sent, [0]);

    sent.clear();
    for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await tester.pump();
    expect(sent, [0]);

    sent.clear();
    unread = 2; // 안 읽은 대화가 있으면 0이 아니라 그 수를 보여줌
    for (final s in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await tester.pump();
    expect(sent, [2]);
    debugDefaultTargetPlatformOverride = null;
  });
}
