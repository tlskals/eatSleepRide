import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:project_t/core/theme/app_theme.dart';
import 'package:project_t/main.dart';
import 'package:project_t/services/firebase_service.dart';

LiveSnowComment c(String uid, String cond, DateTime t, {String resort = 'gonjiam', String text = ''}) => LiveSnowComment(
  id: '$uid$t', resortId: resort, resortName: resort, authorName: uid, authorUid: uid,
  content: text, snowCondition: cond, snowConditionEmoji: '✨', createdAt: t,
);

void main() {
  final now = DateTime(2026, 12, 27, 15);

  test('한 사람은 마지막 의견 한 번만, 가장 많은 의견이 대표', () {
    final s = SnowSummary.of([
      c('a', '빙판/아이스', DateTime(2026, 12, 27, 14)),
      c('b', '양호/양설', DateTime(2026, 12, 27, 13), text: '좋아요'),
      c('d', '양호/양설', DateTime(2026, 12, 27, 12)),
      c('a', '양호/양설', DateTime(2026, 12, 27, 11)),
      c('e', '감자/강설', DateTime(2026, 12, 26, 11)),
    ], now)!;
    expect((s.top.short, s.topVotes, s.voters, s.isToday, s.latestText!.content), ('좋아요', 2, 3, true, '좋아요'));
  });

  test('새벽 3시 기준으로 오늘·어제 구분', () {
    int ago(DateTime t) => SnowSummary.of([c('a', '양호/양설', t)], now)!.daysAgo;
    expect(ago(DateTime(2026, 12, 27, 3)), 0);
    expect(ago(DateTime(2026, 12, 27, 2, 59)), 1);
    expect(ago(DateTime(2026, 12, 24, 20)), 3);
  });

  testWidgets('서로 다르게 누르면 버튼마다 인원이 보이고 동점은 의견 갈림', (tester) async {
    tester.view.physicalSize = const Size(340, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final t = DateTime.now();
    Future<void> show(List<LiveSnowComment> list, Key key) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(body: LoungeSnowTodayCard(key: key, customStream: Stream.value(list))),
      ));
      await tester.pump();
      expect(tester.takeException(), isNull);
    }

    final three = [c('a', '파우더/건설', t), c('b', '빙판/아이스', t), c('d', '감자/강설', t)];
    await show(three, const ValueKey(1));
    expect(find.textContaining('의견이 갈려요  3명 참여', findRichText: true), findsOneWidget);
    for (final label in ['❄️ 1\n파우더', '🧊 1\n빙판', '🥔 1\n감자', '✨\n좋아요']) {
      expect(find.text(label), findsOneWidget);
    }
    await show([...three, c('e', '빙판/아이스', t)], const ValueKey(2));
    expect(find.textContaining('빙판이에요  4명 중 2명', findRichText: true), findsOneWidget);
    expect(find.text('🧊 2\n빙판'), findsOneWidget);
  });

  group('내가 남긴 설질 고치기', () {
    final saved = <String>[];
    setUp(() {
      saved.clear();
      gCurrentUser = UserProfile(
        id: 'me', provider: SocialAuthProvider.kakao, email: 'test@eatsleepride.app', nickname: '나',
        preferredDiscipline: '스노보드', level: '중급', homeResort: '곤지암', joinedAt: DateTime(2026, 1, 1),
      );
    });
    tearDown(() => gCurrentUser = null);

    LiveSnowComment my(String id, String cond, String text, {int min = 0}) => LiveSnowComment(
      id: id, resortId: 'gonjiam', resortName: '곤지암', authorName: '나', authorUid: 'me', content: text,
      snowCondition: cond, snowConditionEmoji: '✨', createdAt: DateTime.now().subtract(Duration(minutes: min)),
    );
    Future<void> show(WidgetTester tester, List<LiveSnowComment> list) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(body: LoungeSnowTodayCard(customStream: Stream.value(list), customSave: (a) async => saved.add(a))),
      ));
      await tester.pump();
    }
    Future<void> tap(WidgetTester tester, Finder f) async {
      await tester.tap(f);
      await tester.pumpAndSettle();
    }
    final ice = find.textContaining('\n빙판'), powder = find.textContaining('\n파우더');

    testWidgets('처음 누르기, 글 없이 바꾸기, 글 없이 취소는 바로 처리', (tester) async {
      await show(tester, []);
      await tap(tester, ice);
      await tester.pumpWidget(const SizedBox());
      await show(tester, [my('m1', '파우더/건설', '')]);
      await tap(tester, ice);
      await tap(tester, powder);
      expect(saved, ['add 빙판/아이스', 'update m1 빙판/아이스 null', 'delete m1']);
    }, skip: !AppFirebaseService.isSnowCommentWritable());

    testWidgets('글이 있을 때 바꾸면 글을 확인하고, 취소하면 아무것도 안 바뀜', (tester) async {
      await show(tester, [my('m1', '파우더/건설', '눈이 폭신해요')]);
      await tap(tester, ice);
      expect(find.text('🧊 빙판으로 바꿀까요?'), findsOneWidget);
      await tap(tester, find.text('취소'));
      expect(saved, isEmpty);
      await tap(tester, ice);
      await tester.enterText(find.byType(TextField), '이제 얼었어요');
      await tap(tester, find.text('바꾸기'));
      await tap(tester, ice);
      await tap(tester, find.byTooltip('한마디 비우기'));
      await tap(tester, find.text('바꾸기'));
      expect(saved, ['update m1 빙판/아이스 이제 얼었어요', 'update m1 빙판/아이스 ']);
    }, skip: !AppFirebaseService.isSnowCommentWritable());

    testWidgets('글이 있을 때 취소하면 확인 후 예전 글까지 함께 삭제', (tester) async {
      await show(tester, [my('m2', '파우더/건설', '둘째'), my('m1', '빙판/아이스', '첫째', min: 1)]);
      await tap(tester, powder);
      expect(find.textContaining('한마디 2개도 함께'), findsOneWidget);
      await tap(tester, find.text('그대로 두기'));
      expect(saved, isEmpty);
      await tap(tester, powder);
      await tap(tester, find.text('모두 지우기'));
      expect(saved, ['delete m2,m1']);
    }, skip: !AppFirebaseService.isSnowCommentWritable());

    testWidgets('한줄평 목록에서도 새 글 대신 고치기로 열림', (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(body: SingleChildScrollView(child: ResortLiveSnowReviewSection(
          resort: kSkiResorts.first, customStream: Stream.value([my('m1', '빙판/아이스', '얼었어요')])))),
      ));
      await tester.pumpAndSettle();
      expect(find.text('내가 남긴 설질 고치기'), findsOneWidget);
      expect(find.text('수정'), findsOneWidget);
      expect(find.widgetWithText(TextField, '얼었어요'), findsOneWidget);
    }, skip: !AppFirebaseService.isSnowCommentWritable());
  });

  testWidgets('한줄평 목록에는 글 쓴 사람만, 버튼만 누른 사람은 인원수로', (tester) async {
    final t = DateTime.now();
    Future<void> show(List<LiveSnowComment> list, Key key) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(body: SingleChildScrollView(child: ResortLiveSnowReviewSection(
          key: key, resort: kSkiResorts.first, customStream: Stream.value(list)))),
      ));
      await tester.pump();
    }

    await show([c('글쓴이', '빙판/아이스', t, text: '얼었어요'), c('누른이', '빙판/아이스', t)], const ValueKey(1));
    expect(find.text('글쓴이'), findsOneWidget);
    expect(find.text('누른이'), findsNothing);
    expect(find.text('오늘 2명이 설질을 남겼어요'), findsOneWidget);
    await show([c('누른이', '빙판/아이스', t)], const ValueKey(2));
    expect(find.textContaining('아직 한마디를 쓴 사람은 없어요'), findsOneWidget);
  });

  testWidgets('작은 화면에서 비어 있을 때와 소식이 있을 때 넘치지 않음', (tester) async {
    tester.view.physicalSize = const Size(340, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final t = DateTime.now();
    Future<void> show(List<LiveSnowComment> list, Key key) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(body: SingleChildScrollView(child: LoungeSnowTodayCard(key: key, customStream: Stream.value(list)))),
      ));
      await tester.pump();
      expect(tester.takeException(), isNull);
    }

    await show([], const ValueKey(1));
    expect(find.textContaining('첫 소식을 남겨주세요', findRichText: true), findsOneWidget);
    await show([
      c('b', '양호/양설', t, text: '상단은 조금 얼었고 하단은 아주 좋아요 사람도 별로 없어요'),
      c('a', '파우더/건설', t.subtract(const Duration(days: 2)), resort: 'jisan'),
    ], const ValueKey(2));
    expect(find.textContaining('눈이 좋아요', findRichText: true), findsOneWidget);
    expect(tester.getSize(find.byType(LoungeSnowTodayCard)).height, lessThan(225));
    expect(find.textContaining('b  상단은 조금 얼었고', findRichText: true), findsOneWidget);
    expect(find.textContaining('외 '), findsNothing);
    await tester.drag(find.byType(ListView), const Offset(-250, 0));
    await tester.pump();
    await tester.tap(find.text('지산'));
    await tester.pump();
    expect(find.textContaining('2일 전 파우더', findRichText: true), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
