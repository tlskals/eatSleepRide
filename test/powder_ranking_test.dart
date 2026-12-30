// ignore_for_file: depend_on_referenced_packages
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/firebase_core_platform_interface.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:project_t/core/theme/app_theme.dart';
import 'package:project_t/main.dart';

class _FakeFirebase extends MockFirebaseApp {
  @override
  Future<List<CoreInitializeResponse>> initializeCore() async => [
        CoreInitializeResponse(
          name: defaultFirebaseAppName,
          options: CoreFirebaseOptions(
            apiKey: '123',
            projectId: '123',
            appId: '123',
            messagingSenderId: '123',
            storageBucket: 'test-bucket',
          ),
          pluginConstants: {},
        ),
      ];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  TestFirebaseCoreHostApi.setUp(_FakeFirebase());
  setUpAll(() async => Firebase.initializeApp());
  tearDown(() => gCurrentUser = null);

  UserProfile me() => UserProfile(id: 'me', provider: SocialAuthProvider.kakao, email: 't@t', nickname: '눈사람', snowPoints: 120, joinedAt: DateTime(2026, 1, 1));

  test('순위 이름은 기본으로 숨기고, 저장했다 읽어도 유지된다', () {
    final u = me();
    expect(u.rankingNamePublic, isFalse);
    expect(UserProfile.fromJson(u.toJson()).rankingNamePublic, isFalse);
    expect(UserProfile.fromJson((u..rankingNamePublic = true).toJson()).rankingNamePublic, isTrue);
  });

  test('활동 횟수는 0회를 빼고 보여주고, 예전 형식도 읽는다', () {
    final top = PowderRanking.parse({
      'top': [
        {'rank': 1, 'points': 9, 'name': '', 'post': 3, 'newbie': 1, 'match': 2, 'snow': 12},
        {'rank': 2, 'points': 8, 'name': '', 'post': 0, 'snow': 4},
        {'rank': 3, 'points': 7, 'name': ''},
      ],
    });
    expect([for (final e in top) e.activity.replaceAll('\u00A0', ' ')], ['모집 3 · 뉴비존 1 · 매칭 2 · 설질 12', '설질 4', '']);
  });

  test('모집글 작성 포인트는 하루 한 번', () {
    final u = me();
    expect(u.hasEarnedPostPointToday, isFalse);
    u.lastPostPointDate = DateTime.now();
    expect(UserProfile.fromJson(u.toJson()).hasEarnedPostPointToday, isTrue);
    u.lastPostPointDate = DateTime.now().subtract(const Duration(days: 1));
    expect(u.hasEarnedPostPointToday, isFalse);
  });

  for (final dark in [false, true]) {
    testWidgets('순위 팝업: 내 순위, 숨긴 이름, 50위까지 (다크: $dark)', (t) async {
      gCurrentUser = me();
      final top = PowderRanking.parse({
        'top': [
          for (var i = 1; i <= 50; i++) {'rank': i, 'points': 2000 - i, 'name': i == 2 ? '공개한사람' : ''},
        ],
      });
      Future<void> open(Future<PowderRanking> f) async {
        await t.pumpWidget(MaterialApp(
          key: UniqueKey(),
          theme: dark ? AppTheme.dark() : AppTheme.light(),
          home: Builder(builder: (c) => TextButton(onPressed: () => showPowderRankingDialog(c, ranking: f), child: const Text('열기'))),
        ));
        await t.tap(find.text('열기'));
        await t.pumpAndSettle();
      }

      await open(Future.value(PowderRanking(top: top, myRank: 77)));
      expect(find.text('내 순위 77위'), findsOneWidget);
      expect(find.text('120P'), findsOneWidget);
      expect(find.text('공개한사람'), findsOneWidget);
      expect(find.text('이름을 숨긴 라이더'), findsWidgets);
      await t.scrollUntilVisible(find.text('1950P'), 300, scrollable: find.byType(Scrollable).last);
      expect(find.text('50'), findsOneWidget);
      expect(t.takeException(), isNull);

      await open(Future.value(const PowderRanking(top: [])));
      expect(find.text('아직 집계된 순위가 없어요.'), findsOneWidget);
    });
  }
}
