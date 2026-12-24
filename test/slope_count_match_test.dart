import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:project_t/main.dart';
import 'package:project_t/services/slope_live_service.dart';

ResortLiveSlopeData _jisan(List<String> names) => ResortLiveSlopeData.fromJson('jisan', {
      'status': 'ok',
      'openCount': 3,
      'totalCount': 8,
      'slopes': [
        for (final n in names) {'name': n, 'day': ['1', '2', '뉴 오렌지'].contains(n.replaceAll('번 슬로프', ''))},
      ],
    });

void main() {
  tearDown(() => SlopeLiveService.instance.setSnapshotForTest(null));

  test('모든 스키장: 상세 목록의 오픈/전체 수가 카드 숫자와 같다', () {
    final snap = SlopeLiveSnapshot.fromJson(jsonDecode(File('docs/live_slopes.json').readAsStringSync()));
    for (final r in kSkiResorts) {
      final live = snap.resorts[r.id];
      final rows = buildSlopeRows(r, live);
      if (live == null || !live.hasLiveSlopes) {
        expect(rows.length, r.detailedSlopes.length, reason: r.id);
        continue;
      }
      expect(rows.where((e) => e.isOpen).length, live.openCount, reason: r.id);
      expect(rows.length, live.totalCount, reason: r.id);
    }
  });

  test('지산: 공식 표기가 숫자든 \'n번 슬로프\'든 8개 모두 앱 제원과 연결된다', () {
    final jisan = kSkiResorts.firstWhere((r) => r.id == 'jisan');
    for (final names in [
      ['1-1', '1', '2', '뉴 오렌지', '3', '5', '6', '7'],
      ['1-1번 슬로프', '1번 슬로프', '2번 슬로프', '뉴 오렌지', '3번 슬로프', '5번 슬로프', '6번 슬로프', '7번 슬로프'],
    ]) {
      final rows = buildSlopeRows(jisan, _jisan(names));
      expect(rows.every((e) => e.slope != null), isTrue);
      expect(rows.where((e) => e.isOpen).map((e) => e.name), ['1번 슬로프', '2번 슬로프', '뉴 오렌지']);
    }
  });

  test('개장 전이면 공식 안내의 개장일을 보여준다', () {
    ResortLiveSlopeData make(String note, {bool open = false}) => ResortLiveSlopeData.fromJson('gonjiam', {
          'status': 'ok',
          'note': note,
          'slopes': [
            {'name': '익시오', 'day': open},
          ],
        });
    expect(make('오픈 준비중 · 12/26 개장').isPreSeason, isTrue);
    expect(make('오픈 준비중 · 12/26 개장').preSeasonLabel, '12/26 개장');
    expect(make('오픈 준비중').preSeasonLabel, '오픈 준비중');
    expect(make('오픈 준비중 · 12/26 개장', open: true).isPreSeason, isFalse);
  });

  testWidgets('지산 상세 화면: 운영 중 3, 전체 8 / 375px 오버플로우 없음', (tester) async {
    tester.view.physicalSize = const Size(375, 667);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final jisan = kSkiResorts.firstWhere((r) => r.id == 'jisan');
    SlopeLiveService.instance.setSnapshotForTest(SlopeLiveSnapshot(
      updatedAt: DateTime.now(),
      resorts: {'jisan': _jisan(['1-1', '1', '2', '뉴 오렌지', '3', '5', '6', '7'])},
    ));
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: DetailedSlopeStatusWidget(resort: jisan))),
    ));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('운영 중 3'), findsOneWidget);
    expect(find.text('전체 8'), findsOneWidget);
  });
}
