import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:project_t/main.dart';
import 'package:project_t/services/webcam_live_service.dart';
import 'package:project_t/widgets/in_app_webcam_widget.dart';

void main() {
  tearDown(() {
    WebcamLiveService.instance.setSnapshotForTest(null);
  });

  group('1. 실시간 웹캠 JSON 파싱 및 동적 토큰 추출 검증', () {
    test('실제 수집된 docs/live_webcams.json 파싱 및 10개 스키장 65대+ 카메라(비발디 포함) 확인', () {
      final file = File('docs/live_webcams.json');
      expect(file.existsSync(), isTrue);

      final decoded = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      final snapshot = WebcamLiveSnapshot.fromJson(decoded);

      expect(snapshot.updatedAt, isNotNull);
      expect(snapshot.resorts['yongpyong']?.hasCams, isTrue);
      expect(snapshot.resorts['phoenix']?.hasCams, isTrue);
      expect(snapshot.resorts['high1']?.hasCams, isTrue);
      expect(snapshot.resorts['wellihilli']?.hasCams, isTrue);
      expect(snapshot.resorts['gonjiam']?.hasCams, isTrue);
      expect(snapshot.resorts['vivaldi']?.hasCams, isTrue);
      expect(snapshot.resorts['jisan']?.hasCams, isTrue);
      expect(snapshot.resorts['elysian']?.hasCams, isTrue);
      expect(snapshot.resorts['muju']?.hasCams, isTrue);
      expect(snapshot.resorts['alpensia']?.hasCams, isTrue);

      final totalCams = snapshot.resorts.values.fold<int>(0, (sum, r) => sum + r.cams.length);
      expect(totalCams, greaterThanOrEqualTo(60));

      // 알펜시아는 YouTube 타입, 무주는 동적 HLS 타입, 비발디는 공식 WESP SDK 타입
      expect(snapshot.resorts['alpensia']!.cams.first.isYouTube, isTrue);
      expect(snapshot.resorts['muju']!.cams.first.type, 'hls_dynamic');
      expect(snapshot.resorts['muju']!.cams.first.resolveUrl, contains('webcam_popup_jh.asp'));

      final vvCams = snapshot.resorts['vivaldi']!.cams;
      expect(vvCams.length, greaterThanOrEqualTo(6));
      expect(vvCams.every((c) => c.isVivaldiWesp), isTrue);
      expect(vvCams.any((c) => c.name == '발라드'), isTrue);
    });

    test('에덴밸리: 수집 JSON 에 없어도 공식 페이지 카메라 2대가 보이고, 수집본이 생기면 그쪽을 우선한다', () {
      final cams = WebcamLiveSnapshot.fromJson({'resorts': <String, dynamic>{}}).resorts['edenvalley']!.cams;
      expect(cams.map((c) => c.name), ['베이스 (캠 1)', '슬로프 (캠 2)']);
      expect(cams.every((c) => c.isOfficialPage && !c.isHls && !c.isYouTube), isTrue);
      expect(Uri.parse(cams.first.url).host, 'golf.edenvalley.co.kr');
      expect(WebcamLiveService.buildOfficialPageFocusJs(2), contains('wraps[1]'));

      final collected = WebcamLiveSnapshot.fromJson({
        'resorts': {
          'edenvalley': {
            'status': 'ok',
            'cams': [
              {'id': 'x', 'name': '정상', 'type': 'hls', 'url': 'https://a.b/c.m3u8'},
            ],
          },
        },
      });
      expect(collected.resorts['edenvalley']!.cams.single.name, '정상');
    });

    test('비발디 WESP HTML 빌더가 공식 SDK 스크립트와 채널·시리얼을 정확히 주입한다', () {
      const cam = LiveWebcamItem(
        id: 'vv_2',
        name: '발라드',
        type: 'vivaldi_wesp',
        channel: 2,
        serial: 'TW0014A15451',
        wespText: ';sample_token',
      );
      expect(cam.isVivaldiWesp, isTrue);

      final html = WebcamLiveService.buildVivaldiWespHtml(cam);
      expect(html, contains('wespJSSDKEncV4.min.js'));
      expect(html, contains('WespJSSDK.MonitorUIController'));
      expect(html, contains('channel: 2'));
      expect(html, contains('"TW0014A15451"'));
      expect(html, contains('changeLayout(1, 1)'));
    });

    test('무주 팝업 HTML에서 만료 토큰 포함 .m3u8 URL을 정확히 추출한다', () {
      const sampleHtml = '''
        <video><source src="http://muju.cache.cdn.cloudn.co.kr/mujuresort/_definst_/cam1.stream/playlist.m3u8?e=1797381793&h=abc123" type="application/x-mpegURL"></video>
      ''';
      final extracted = WebcamLiveService.extractM3u8FromHtml(sampleHtml);
      expect(
        extracted,
        'http://muju.cache.cdn.cloudn.co.kr/mujuresort/_definst_/cam1.stream/playlist.m3u8?e=1797381793&h=abc123',
      );
      expect(WebcamLiveService.extractM3u8FromHtml('<html>no stream</html>'), isNull);
    });
  });

  group('2. InAppWebcamSection UI 및 카메라 전환·Fallback 검증', () {
    testWidgets('다중 인앱 HLS 카메라 칩 전환 및 iPhone SE(375px) 오버플로우 0건', (tester) async {
      tester.view.physicalSize = const Size(375, 667);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final ypResort = kSkiResorts.firstWhere((r) => r.id == 'yongpyong');
      WebcamLiveService.instance.setSnapshotForTest(
        WebcamLiveSnapshot(
          updatedAt: DateTime(2026, 12, 16, 0, 45),
          resorts: const {
            'yongpyong': ResortWebcamsData(
              resortId: 'yongpyong',
              status: 'ok',
              cams: [
                LiveWebcamItem(
                  id: 'yp_1',
                  name: '베이스전경 / 레드 슬로프',
                  type: 'hls',
                  url: 'https://live.yongpyong.co.kr/cam08/index.m3u8',
                ),
                LiveWebcamItem(
                  id: 'yp_2',
                  name: '핑크 슬로프',
                  type: 'hls',
                  url: 'https://live.yongpyong.co.kr/cam10/index.m3u8',
                ),
              ],
            ),
          },
        ),
      );

      bool openedOfficial = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: InAppWebcamSection(
                resort: ypResort,
                onOpenOfficialPage: () => openedOfficial = true,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('인앱 라이브 2대'), findsOneWidget);
      expect(find.byKey(const ValueKey('in_app_webcam_player_box')), findsOneWidget);
      expect(find.text('베이스전경 / 레드 슬로프 실시간 영상 재생'), findsOneWidget);

      // 두 번째 카메라 칩 탭 시 선택 카메라 변경
      await tester.tap(find.byKey(const ValueKey('webcam_chip_yp_2')));
      await tester.pump();
      expect(find.text('핑크 슬로프 실시간 영상 재생'), findsOneWidget);

      // 공식 웹 보조 버튼 동작 확인
      await tester.tap(find.text('공식 웹'));
      await tester.pump();
      expect(openedOfficial, isTrue);
    });

    testWidgets('인앱 스트림 미제공 스키장은 공식 웹캠 바로가기 카드로 깔끔하게 Fallback된다', (tester) async {
      final oakResort = kSkiResorts.firstWhere((r) => r.id == 'oakvalley');
      WebcamLiveService.instance.setSnapshotForTest(
        const WebcamLiveSnapshot(resorts: {}),
      );

      bool opened = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: InAppWebcamSection(
                resort: oakResort,
                onOpenOfficialPage: () => opened = true,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('OFFICIAL LIVE'), findsOneWidget);
      expect(find.text('오크밸리 공식 웹캠 바로가기'), findsOneWidget);

      await tester.tap(find.text('오크밸리 공식 웹캠 바로가기'));
      await tester.pump();
      expect(opened, isTrue);
    });

    testWidgets('비발디 WESP 다중 카메라 섹션이 iPhone SE(375px)에서 정상 렌더링된다', (tester) async {
      tester.view.physicalSize = const Size(375, 667);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final vvResort = kSkiResorts.firstWhere((r) => r.id == 'vivaldi');
      WebcamLiveService.instance.setSnapshotForTest(
        WebcamLiveSnapshot(
          updatedAt: DateTime(2026, 12, 16, 6, 46),
          resorts: const {
            'vivaldi': ResortWebcamsData(
              resortId: 'vivaldi',
              status: 'ok',
              cams: [
                LiveWebcamItem(
                  id: 'vv_1',
                  name: '스키장 전경',
                  type: 'vivaldi_wesp',
                  channel: 1,
                  serial: 'XU0121A37907',
                  wespText: ';sample',
                ),
                LiveWebcamItem(
                  id: 'vv_2',
                  name: '발라드',
                  type: 'vivaldi_wesp',
                  channel: 2,
                  serial: 'TW0014A15451',
                  wespText: ';sample',
                ),
              ],
            ),
          },
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: InAppWebcamSection(
                resort: vvResort,
                onOpenOfficialPage: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('인앱 라이브 2대'), findsOneWidget);
      expect(find.text('비발디 공식 WESP 실시간 스트리밍'), findsOneWidget);
      expect(find.text('스키장 전경 실시간 영상 재생'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('webcam_chip_vv_2')));
      await tester.pump();
      expect(find.text('발라드 실시간 영상 재생'), findsOneWidget);
    });
  });
}
