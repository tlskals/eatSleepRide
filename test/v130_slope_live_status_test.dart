import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:project_t/main.dart';
import 'package:project_t/services/slope_live_service.dart';

void main() {
  tearDown(() {
    SlopeLiveService.instance.setSnapshotForTest(null);
  });

  group('1. 실시간 슬로프 JSON 파싱 및 한국어 슬로프명 매칭 검증', () {
    test('실제 수집된 docs/live_slopes.json 파싱 및 스키장별 슬로프 매칭 검증', () {
      final file = File('docs/live_slopes.json');
      expect(file.existsSync(), isTrue);

      final decoded = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      final snapshot = SlopeLiveSnapshot.fromJson(decoded);

      expect(snapshot.updatedAt, isNotNull);
      expect(snapshot.resorts.containsKey('yongpyong'), isTrue);
      expect(snapshot.resorts.containsKey('phoenix'), isTrue);
      expect(snapshot.resorts.containsKey('high1'), isTrue);

      // 용평 슬로프 매칭 검증
      final yp = snapshot.resorts['yongpyong']!;
      expect(yp.isOk, isTrue);
      expect(yp.findSlopeStatus('옐로우'), isNotNull);
      expect(yp.findSlopeStatus('골드 환타스틱'), isNotNull);

      // 비발디파크 개별 11개 슬로프 매칭 검증
      final vv = snapshot.resorts['vivaldi']!;
      expect(vv.isOk, isTrue);
      expect(vv.totalCount, 11);
      expect(vv.findSlopeStatus('발라드'), isNotNull);
      expect(vv.findSlopeStatus('테크노 1'), isNotNull);
      expect(vv.findSlopeStatus('힙합 2'), isNotNull);

      // 하이원 로마자/숫자 정규화 매칭 검증
      final h1 = snapshot.resorts['high1']!;
      expect(h1.findSlopeStatus('제우스3-1'), isNotNull);
      expect(h1.findSlopeStatus('제우스 Ⅲ-1'), isNotNull);
      expect(h1.findSlopeStatus('아테나3'), isNotNull);

      // 오투 챌린지/첼린지 표기 정규화 매칭 검증
      final o2 = snapshot.resorts['o2']!;
      expect(o2.findSlopeStatus('챌린지1'), isNotNull);
      expect(o2.findSlopeStatus('드림1'), isNotNull);

      // 웰리힐리 & 오크밸리 보강 스키장 매칭 검증
      // 실제 수집 데이터라 그 시각 리조트 서버 응답 실패(타임아웃)·개장 전일 수 있음 → 정상 수집된 경우에만 매칭 검증
      final wh = snapshot.resorts['wellihilli']!;
      if (wh.isOk) {
        expect(wh.findSlopeStatus('D1'), isNotNull);
        expect(wh.findSlopeStatus('A1'), isNotNull);
      }

      final oak = snapshot.resorts['oakvalley']!;
      if (oak.isOk) {
        expect(oak.findSlopeStatus('I'), isNotNull);
        expect(oak.findSlopeStatus('G'), isNotNull);
        expect(oak.findSlopeStatus('F'), isNotNull);
      }

      // 엘리시안, 알펜시아, 무주 3곳 추가 검증
      final ely = snapshot.resorts['elysian']!;
      expect(ely.isOk, isTrue);
      expect(ely.findSlopeStatus('래빗'), isNotNull);

      final alp = snapshot.resorts['alpensia']!;
      expect(alp.isOk, isTrue);
      expect(alp.findSlopeStatus('알파'), isNotNull);

      final mj = snapshot.resorts['muju']!;
      expect(mj.isOk, isTrue);
      expect(mj.findSlopeStatus('서역기행'), isNotNull);
    });

    test('서로 다른 숫자 번호 슬로프가 오매칭되지 않는다', () {
      final resort = ResortLiveSlopeData(
        resortId: 'high1',
        status: 'ok',
        sourceUrl: '',
        openCount: 1,
        totalCount: 2,
        dayOpen: true,
        nightOpen: false,
        lateOpen: false,
        dayHours: '09:00~16:00',
        nightHours: '',
        slopes: const [
          LiveSlopeStatus(name: '아테나1', day: false, night: false, late: false),
          LiveSlopeStatus(name: '아테나3', day: true, night: true, late: false),
        ],
      );

      expect(resort.findSlopeStatus('아테나1')?.isOpen, isFalse);
      expect(resort.findSlopeStatus('아테나3')?.isOpen, isTrue);
      expect(resort.findSlopeStatus('아테나2'), isNull);
    });
  });

  group('2. DetailedSlopeStatusWidget 실시간 배지 및 필터링 UI 검증', () {
    testWidgets('오픈 슬로프 배지(주간/야간), 운영중만 필터, iPhone SE 375px 오버플로우 0건', (tester) async {
      tester.view.physicalSize = const Size(375, 667);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final ypResort = kSkiResorts.firstWhere((r) => r.id == 'yongpyong');

      SlopeLiveService.instance.setSnapshotForTest(
        SlopeLiveSnapshot(
          updatedAt: DateTime(2026, 12, 15, 23, 55),
          resorts: const {
            'yongpyong': ResortLiveSlopeData(
              resortId: 'yongpyong',
              status: 'ok',
              sourceUrl: 'https://www.yongpyong.co.kr',
              openCount: 2,
              totalCount: 20,
              dayOpen: true,
              nightOpen: true,
              lateOpen: false,
              dayHours: '08:30~16:30',
              nightHours: '18:00~22:00',
              slopes: [
                LiveSlopeStatus(name: '옐로우', day: true, night: true, late: false),
                LiveSlopeStatus(name: '핑크', day: true, night: false, late: false),
                LiveSlopeStatus(name: '뉴옐로우', day: false, night: false, late: false),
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
              child: DetailedSlopeStatusWidget(resort: ypResort),
            ),
          ),
        ),
      );
      await tester.pump();

      // 처음에는 운영 중인 슬로프만 주간/야간 표시와 함께 보임
      expect(tester.takeException(), isNull);
      expect(find.text('운영 중 2'), findsOneWidget);
      expect(find.text('옐로우'), findsOneWidget);
      expect(find.text('핑크'), findsOneWidget);
      expect(find.text('주간'), findsNWidgets(2));
      expect(find.text('야간'), findsOneWidget);
      expect(find.text('미운영'), findsNothing);
      expect(find.text('뉴옐로우'), findsNothing);

      // '전체'를 누르면 미운영 슬로프도 보임
      await tester.tap(find.textContaining('전체 '));
      await tester.pumpAndSettle();
      expect(find.text('뉴옐로우'), findsOneWidget);
      expect(find.text('미운영'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  });
}
