import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:project_t/main.dart';
import 'package:project_t/screens/free_board_screen.dart';
import 'package:project_t/services/notification_service.dart';

void main() {
  group('v1.2.2 내 베이스 스키장 정규화 매칭 및 기본값 검증', () {
    test('UserProfile.baseResortNotification 기본값은 반드시 false이며 직렬화가 유지된다', () {
      final profile = UserProfile(
        id: 'u1',
        provider: SocialAuthProvider.kakao,
        email: 'test@example.com',
        nickname: '테스터',
        homeResort: '비발디',
        joinedAt: DateTime(2026, 12, 15),
      );
      expect(profile.baseResortNotification, isFalse);

      profile.baseResortNotification = true;
      final restored = UserProfile.fromJson(profile.toJson());
      expect(restored.baseResortNotification, isTrue);
    });

    test('전국 13개 스키장 전체가 shortName과 공식 name 간 오탐 없이 1:1 정확히 매칭된다', () {
      for (final r in kSkiResorts) {
        expect(isSameSkiResortName(r.shortName, r.name), isTrue, reason: '${r.shortName} vs ${r.name}');
        expect(isSameSkiResortName(r.name, r.shortName), isTrue, reason: '${r.name} vs ${r.shortName}');
        for (final other in kSkiResorts) {
          if (other.id == r.id) continue;
          expect(
            isSameSkiResortName(r.shortName, other.name),
            isFalse,
            reason: '서로 다른 스키장이 오탐 매칭됨: ${r.shortName} vs ${other.name}',
          );
        }
      }
      expect(isSameSkiResortName('비발디파크', '비발디파크 (홍천)'), isTrue);
      expect(isSameSkiResortName('하이원리조트', '하이원'), isTrue);
      expect(isSameSkiResortName('', '하이원리조트 (정선)'), isFalse);
    });

    test('전국 13개 스키장 전체가 정확한 resort_<id> FCM 토픽명으로 매핑된다', () {
      for (final r in kSkiResorts) {
        expect(
          NotificationService.resolveBaseResortTopic(r.name),
          'resort_${r.id}',
          reason: '${r.name} -> resort_${r.id}',
        );
        expect(
          NotificationService.resolveBaseResortTopic(r.shortName),
          'resort_${r.id}',
          reason: '${r.shortName} -> resort_${r.id}',
        );
      }
      expect(NotificationService.resolveBaseResortTopic('비발디파크'), 'resort_vivaldi');
      expect(NotificationService.resolveBaseResortTopic(''), isNull);
    });
  });

  group('v1.2.2 자유게시판 UI 및 UGC 안전 필터 검증', () {
    testWidgets('자유게시판 목록은 익명/실명 표시와 3회 신고 블라인드 자동 숨김을 정확히 처리한다', (tester) async {
      tester.view.physicalSize = const Size(375 * 2, 667 * 2);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final fontFile = File('/System/Library/Fonts/AppleSDGothicNeo.ttc');
      String? fontFamily;
      if (fontFile.existsSync()) {
        final fontLoader = FontLoader('AppleSDGothicNeo');
        fontLoader.addFont(Future.value(ByteData.view(fontFile.readAsBytesSync().buffer)));
        await fontLoader.load();
        fontFamily = 'AppleSDGothicNeo';
      }

      final mockPosts = [
        FreePost(
          id: 'fp_1',
          authorUid: 'user_a',
          authorName: '보더A',
          isAnonymous: false,
          title: '오늘 하이원 설질 미쳤네요',
          content: '아침 첫 리프트 탔는데 완전 파우더입니다!',
          commentCount: 3,
          createdAt: DateTime.now().subtract(const Duration(minutes: 5)),
        ),
        FreePost(
          id: 'fp_2',
          authorUid: 'user_b',
          authorName: '비공개유저',
          isAnonymous: true,
          title: '초보 보드 부츠 추천 부탁드려요',
          content: '발볼 넓은 편인데 편한 부츠 있을까요?',
          commentCount: 1,
          createdAt: DateTime.now().subtract(const Duration(minutes: 10)),
        ),
        FreePost(
          id: 'fp_blinded',
          authorUid: 'user_bad',
          authorName: '악성유저',
          title: '블라인드된 스팸글',
          content: '보이면 안 됩니다',
          reportCount: 3,
          isBlinded: true,
          createdAt: DateTime.now().subtract(const Duration(minutes: 15)),
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(fontFamily: fontFamily),
          home: FreeBoardTabView(
            customPostsStream: Stream.value(mockPosts),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('오늘 하이원 설질 미쳤네요'), findsOneWidget);
      expect(find.text('보더A'), findsOneWidget);
      expect(find.text('초보 보드 부츠 추천 부탁드려요'), findsOneWidget);
      expect(find.text('익명의라이더'), findsOneWidget);
      expect(find.text('비공개유저'), findsNothing);
      expect(find.text('블라인드된 스팸글'), findsNothing);
    });

    testWidgets('자유게시판 글쓰기 화면이 iPhone SE(375x667)에서 오버플로우 없이 렌더링된다', (tester) async {
      tester.view.physicalSize = const Size(375 * 2, 667 * 2);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final fontFile = File('/System/Library/Fonts/AppleSDGothicNeo.ttc');
      String? fontFamily;
      if (fontFile.existsSync()) {
        final fontLoader = FontLoader('AppleSDGothicNeo');
        fontLoader.addFont(Future.value(ByteData.view(fontFile.readAsBytesSync().buffer)));
        await fontLoader.load();
        fontFamily = 'AppleSDGothicNeo';
      }

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(fontFamily: fontFamily),
          home: const WriteFreePostScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('자유게시판 글쓰기'), findsOneWidget);
      expect(find.text('사진 첨부 (0/3)'), findsOneWidget);
      expect(find.text('익명으로 작성하기'), findsOneWidget);
    });
  });

  group('v1.3.0 자유게시판 대댓글(답글) & 메인화면 컴팩트 자유게시판 검증', () {
    test('groupFreeComments가 원댓글-대댓글 스레드 정렬 및 삭제된 원댓글 보존/생략을 정확히 처리한다', () {
      final base = DateTime(2026, 12, 17, 0, 10);
      final comments = [
        FreeComment(
          id: 'c1',
          authorUid: 'u1',
          authorName: '보더1',
          content: '첫 댓글',
          createdAt: base,
        ),
        FreeComment(
          id: 'c2',
          authorUid: 'u2',
          authorName: '스키2',
          content: '삭제된 댓글입니다.',
          isDeleted: true,
          createdAt: base.add(const Duration(minutes: 1)),
        ),
        FreeComment(
          id: 'c3',
          authorUid: 'u3',
          authorName: '삭제단독',
          content: '삭제된 댓글입니다.',
          isDeleted: true,
          createdAt: base.add(const Duration(minutes: 2)),
        ),
        FreeComment(
          id: 'r1',
          authorUid: 'u4',
          authorName: '답글러',
          content: '첫 댓글에 대한 대댓글',
          parentCommentId: 'c1',
          createdAt: base.add(const Duration(minutes: 3)),
        ),
        FreeComment(
          id: 'r2',
          authorUid: 'u5',
          authorName: '답글러2',
          content: '삭제된 댓글의 대댓글',
          parentCommentId: 'c2',
          createdAt: base.add(const Duration(minutes: 4)),
        ),
        FreeComment(
          id: 'r_orphan',
          authorUid: 'u6',
          authorName: '고아답글',
          content: '원댓글이 없어진 대댓글',
          parentCommentId: 'missing_parent',
          createdAt: base.add(const Duration(minutes: 5)),
        ),
      ];

      final threads = groupFreeComments(comments);
      // c3(대댓글 없는 삭제 댓글)은 생략되고, c1 / c2 / missing_parent 3개 스레드만 남는다
      expect(threads.length, 3);
      expect(threads[0].parent?.id, 'c1');
      expect(threads[0].replies.map((e) => e.id).toList(), ['r1']);
      expect(threads[1].parent?.id, 'c2');
      expect(threads[1].parent?.isDeleted, isTrue);
      expect(threads[1].replies.map((e) => e.id).toList(), ['r2']);
      expect(threads[2].parent, isNull);
      expect(threads[2].replies.map((e) => e.id).toList(), ['r_orphan']);
    });

    testWidgets('자유게시판 상세 화면에서 대댓글 스레드 표시, 답글 대상 배너 토글, iPhone SE 무오버플로우 검증', (tester) async {
      tester.view.physicalSize = const Size(375 * 2, 667 * 2);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final post = FreePost(
        id: 'fp_reply_test',
        authorUid: 'author_1',
        authorName: '글쓴이',
        title: '오늘 비발디 발라드 설질 어때요?',
        content: '야간 타러 갈지 고민 중입니다!',
        commentCount: 3,
        createdAt: DateTime.now().subtract(const Duration(minutes: 10)),
      );

      final now = DateTime.now();
      final mockComments = [
        FreeComment(
          id: 'c1',
          authorUid: 'u_a',
          authorName: '보더A',
          content: '방금 내려왔는데 눈 좋아요!',
          createdAt: now.subtract(const Duration(minutes: 5)),
        ),
        FreeComment(
          id: 'r1',
          authorUid: 'author_1',
          authorName: '글쓴이',
          content: '정보 감사합니다 바로 출발할게요',
          parentCommentId: 'c1',
          createdAt: now.subtract(const Duration(minutes: 4)),
        ),
        FreeComment(
          id: 'r2',
          authorUid: 'u_b',
          authorName: '숨김닉네임',
          isAnonymous: true,
          content: '저도 지금 가는 중이에요',
          parentCommentId: 'c1',
          replyToAuthorName: '글쓴이',
          createdAt: now.subtract(const Duration(minutes: 3)),
        ),
        FreeComment(
          id: 'c_del',
          authorUid: 'u_c',
          authorName: '삭제유저',
          content: '삭제된 댓글입니다.',
          isDeleted: true,
          createdAt: now.subtract(const Duration(minutes: 2)),
        ),
        FreeComment(
          id: 'r_del_child',
          authorUid: 'u_d',
          authorName: '라이더D',
          content: '삭제된 댓글 아래 답글도 유지됩니다',
          parentCommentId: 'c_del',
          createdAt: now.subtract(const Duration(minutes: 1)),
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: FreePostDetailScreen(
            post: post,
            customCommentsStream: Stream.value(mockComments),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 삭제된 원댓글 1개 제외, 활성 댓글/대댓글 총 4건 카운트
      expect(find.text('댓글 4'), findsOneWidget);
      expect(find.text('방금 내려왔는데 눈 좋아요!'), findsOneWidget);
      expect(find.text('정보 감사합니다 바로 출발할게요'), findsOneWidget);
      expect(find.text('삭제된 댓글입니다.'), findsOneWidget);
      expect(find.text('삭제된 댓글 아래 답글도 유지됩니다'), findsOneWidget);
      expect(find.text('숨김닉네임'), findsNothing);

      // c1의 '답글' 버튼 탭 시 답글 대상 배너 노출
      await tester.ensureVisible(find.byKey(const ValueKey('reply_btn_c1')));
      await tester.tap(find.byKey(const ValueKey('reply_btn_c1')));
      await tester.pump();

      expect(find.byKey(const ValueKey('reply_target_banner')), findsOneWidget);
      expect(find.text('보더A님에게 답글 작성 중'), findsOneWidget);
      expect(find.text('답글을 입력하세요...'), findsOneWidget);

      // 취소 버튼 탭 시 원복
      await tester.tap(find.byKey(const ValueKey('cancel_reply_btn')));
      await tester.pump();
      expect(find.byKey(const ValueKey('reply_target_banner')), findsNothing);
      expect(find.text('댓글을 입력하세요...'), findsOneWidget);
    });

    testWidgets('짧은 닉네임 댓글에서도 답글·차단 버튼이 카드 오른쪽 끝에 붙는다 (우측 빈 여백 0)', (tester) async {
      tester.view.physicalSize = const Size(402 * 3, 874 * 3);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final post = FreePost(
        id: 'fp_align',
        authorUid: 'author_1',
        authorName: '글쓴이',
        title: '정렬 테스트',
        content: '본문',
        commentCount: 2,
        createdAt: DateTime.now(),
      );
      final comments = [
        FreeComment(id: 'short', authorUid: 'u_x', authorName: 'A', content: '짧은 닉네임', createdAt: DateTime.now()),
        FreeComment(id: 'long', authorUid: 'u_y', authorName: 'High1_koh', content: '긴 닉네임', createdAt: DateTime.now()),
      ];

      await tester.pumpWidget(
        MaterialApp(home: FreePostDetailScreen(post: post, customCommentsStream: Stream.value(comments))),
      );
      await tester.pumpAndSettle();

      for (final id in ['short', 'long']) {
        final card = tester.getRect(find.byKey(ValueKey('free_comment_$id')));
        final block = tester.getRect(
          find.descendant(of: find.byKey(ValueKey('free_comment_$id')), matching: find.text('차단')),
        );
        // 카드 padding(12) + border(1) 만큼만 떨어져 있어야 한다
        expect(card.right - block.right, closeTo(13, 0.5), reason: 'comment $id');
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('홈 화면에 컴팩트 자유게시판 최신글 최대 4건이 표시되고 전체보기가 자유게시판 탭으로 이동한다', (tester) async {
      tester.view.physicalSize = const Size(390 * 2, 844 * 2);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final fontFile = File('/System/Library/Fonts/AppleSDGothicNeo.ttc');
      String? fontFamily;
      if (fontFile.existsSync()) {
        final fontLoader = FontLoader('AppleSDGothicNeo');
        fontLoader.addFont(Future.value(ByteData.view(fontFile.readAsBytesSync().buffer)));
        await fontLoader.load();
        fontFamily = 'AppleSDGothicNeo';
      }

      final now = DateTime.now();
      final mockFreePosts = [
        FreePost(
          id: 'hfp_1',
          authorUid: 'u1',
          authorName: '파우더헌터',
          title: '하이원 아테나 실시간 후기',
          content: '설질 최고입니다',
          commentCount: 5,
          createdAt: now.subtract(const Duration(minutes: 2)),
        ),
        FreePost(
          id: 'hfp_2',
          authorUid: 'u2',
          authorName: '익명유저실명',
          isAnonymous: true,
          title: '데크 왁싱 주기 질문드려요',
          content: '며칠마다 하시나요',
          commentCount: 2,
          createdAt: now.subtract(const Duration(minutes: 5)),
        ),
        FreePost(
          id: 'hfp_blind',
          authorUid: 'u_bad',
          authorName: '스팸',
          title: '숨겨져야 하는 블라인드 글',
          content: '숨김',
          isBlinded: true,
          reportCount: 3,
          createdAt: now.subtract(const Duration(minutes: 6)),
        ),
        FreePost(
          id: 'hfp_3',
          authorUid: 'u3',
          authorName: '보더3',
          title: '용평 레드 오픈 소식',
          content: '열렸대요',
          commentCount: 0,
          createdAt: now.subtract(const Duration(minutes: 10)),
        ),
        FreePost(
          id: 'hfp_4',
          authorUid: 'u4',
          authorName: '스키4',
          title: '고글 김서림 방지 팁',
          content: '공유합니다',
          commentCount: 1,
          createdAt: now.subtract(const Duration(minutes: 20)),
        ),
        FreePost(
          id: 'hfp_5',
          authorUid: 'u5',
          authorName: '보더5',
          title: '다섯 번째 글은 홈에서 생략',
          content: '전체보기에서 확인',
          commentCount: 0,
          createdAt: now.subtract(const Duration(minutes: 30)),
        ),
      ];

      int? navTab;
      int? navSubTab;

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(fontFamily: fontFamily),
          home: HomeScreen(
            customFreePostsStream: Stream.value(mockFreePosts),
            onNavigateToTab: (tabIndex, {int subTabIndex = 0, String? newbieMode}) {
              navTab = tabIndex;
              navSubTab = subTabIndex;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('home_free_board_section')), findsOneWidget);
      expect(find.text('자유게시판 최신글 💬'), findsOneWidget);
      expect(find.text('하이원 아테나 실시간 후기'), findsOneWidget);
      expect(find.text('데크 왁싱 주기 질문드려요'), findsOneWidget);
      expect(find.text('용평 레드 오픈 소식'), findsOneWidget);
      expect(find.text('고글 김서림 방지 팁'), findsOneWidget);
      expect(find.text('익명유저실명'), findsNothing);
      expect(find.text('숨겨져야 하는 블라인드 글'), findsNothing);
      expect(find.text('다섯 번째 글은 홈에서 생략'), findsNothing);

      // '전체보기' 탭 시 라운지(Tab 3) > 자유게시판(subTab 1) 이동 확인
      await tester.ensureVisible(find.byKey(const ValueKey('home_free_board_more_btn')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('home_free_board_more_btn')));
      await tester.pump();
      expect(navTab, 3);
      expect(navSubTab, 1);
    });
  });
}
