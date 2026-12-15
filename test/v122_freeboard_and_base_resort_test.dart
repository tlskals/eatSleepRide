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
}
