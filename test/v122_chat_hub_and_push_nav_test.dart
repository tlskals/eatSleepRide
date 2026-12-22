import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:project_t/main.dart';
import 'package:project_t/screens/chat_room_list_screen.dart';
import 'package:project_t/screens/newbie_zone_screen.dart';
import 'package:project_t/services/notification_service.dart';

RidePost _makePost({
  required String id,
  required String title,
  String resortName = '비발디파크 (홍천)',
  String purpose = '동행/원정',
  bool isNewbiePost = false,
  String newbieMode = '',
  bool isJoined = true,
  bool isAuthor = false,
  int currentMembers = 2,
  int maxMembers = 3,
  int unreadCount = 0,
  String? lastMessageText,
  String? lastMessageSender,
  DateTime? lastMessageAt,
  DateTime? createdAt,
}) {
  return RidePost(
    id: id,
    authorUid: isAuthor ? 'u_me' : 'u_other',
    title: title,
    content: '테스트 내용',
    resortName: resortName,
    slopes: const ['발라드'],
    discipline: '스노보드',
    style: '프리라이딩',
    skillLevel: '초급',
    purpose: purpose,
    dateText: '오늘',
    timeSlot: '주간',
    maxMembers: maxMembers,
    currentMembers: currentMembers,
    authorName: isAuthor ? '테스트라이더' : '상대방',
    participantNames: isJoined ? ['상대방', '테스트라이더'] : ['상대방'],
    participantUids: isJoined ? ['u_other', 'u_me'] : ['u_other'],
    isJoined: isJoined,
    isAuthor: isAuthor,
    chatMessages: [],
    unreadCount: unreadCount,
    createdAt: createdAt ?? DateTime.now(),
    isNewbiePost: isNewbiePost,
    newbieMode: newbieMode,
    lastMessageText: lastMessageText,
    lastMessageSender: lastMessageSender,
    lastMessageAt: lastMessageAt,
  );
}

void main() {
  setUp(() {
    gCurrentUser = UserProfile(
      id: 'u_me',
      provider: SocialAuthProvider.kakao,
      email: 'test@eatsleepride.app',
      nickname: '테스트라이더',
      preferredDiscipline: '스노보드',
      level: '중급',
      homeResort: '비발디파크 (홍천)',
      joinedAt: DateTime(2026, 1, 1),
    );
    gRidePosts = [];
    gUnreadCountByPostId.clear();
    gActiveChatPostId = null;
  });

  tearDown(() {
    gRidePosts = [];
    gUnreadCountByPostId.clear();
    gActiveChatPostId = null;
  });

  group('1. 푸시 알림 페이로드 직렬화·파싱·라우팅 검증', () {
    test('JSON 페이로드 인코딩/디코딩 및 레거시 postId 문자열 호환', () {
      final encoded = NotificationService.encodeTapPayload(
        postId: 'post_123',
        type: 'chat_message',
      );
      final parsed = NotificationService.parseTapPayload(encoded);
      expect(parsed, isNotNull);
      expect(parsed!.postId, 'post_123');
      expect(parsed.type, 'chat_message');

      // 레거시 단순 postId 호환
      final legacy = NotificationService.parseTapPayload('legacy_post_99');
      expect(legacy, isNotNull);
      expect(legacy!.postId, 'legacy_post_99');
      expect(legacy.type, '');

      // 빈 값 방어
      expect(NotificationService.parseTapPayload(''), isNull);
      expect(NotificationService.parseTapPayload(null), isNull);

      // Firestore 리스너(JSON payload)와 FCM onMessage의 중복 제거 키가 완전히 일치해야 함
      final keyFromJson = NotificationService.buildDedupeKey(
        title: '💬 새 메시지',
        body: '안녕하세요',
        payload: encoded,
      );
      final keyFromRaw = NotificationService.buildDedupeKey(
        title: '💬 새 메시지',
        body: '안녕하세요',
        payload: 'post_123',
      );
      expect(keyFromJson, keyFromRaw);
    });

    test('알림 유형별 다이렉트 이동 화면 결정 로직', () {
      // 채팅/매칭/수락 알림 ➔ 대화방 직행
      expect(
        NotificationService.resolveTargetRouteType('chat_message', canAccessChat: true),
        'chat_room',
      );
      expect(
        NotificationService.resolveTargetRouteType('newbie_accepted', canAccessChat: true),
        'chat_room',
      );
      expect(
        NotificationService.resolveTargetRouteType('ride_join', canAccessChat: true),
        'chat_room',
      );
      expect(
        NotificationService.resolveTargetRouteType('party_match', canAccessChat: true),
        'chat_room',
      );

      // 신청서/베이스 스키장 새 글 알림 ➔ 게시글 상세 직행
      expect(
        NotificationService.resolveTargetRouteType('newbie_application', canAccessChat: true),
        'post_detail',
      );
      expect(
        NotificationService.resolveTargetRouteType('base_resort_post', canAccessChat: false),
        'post_detail',
      );

      // 자유게시판 댓글 ➔ 자유게시판 상세 직행
      expect(
        NotificationService.resolveTargetRouteType('free_comment', canAccessChat: false),
        'free_detail',
      );

      // 타입 미상 시 canAccessChat 기반 자동 판별
      expect(
        NotificationService.resolveTargetRouteType('', canAccessChat: true),
        'chat_room',
      );
      expect(
        NotificationService.resolveTargetRouteType('', canAccessChat: false),
        'post_detail',
      );
    });

    test('타인 혼자 있는 방(빈 수신자) 또는 타인의 익명 대화방 알림은 절대 수신되지 않는다', () {
      // 케이스 1: 오상원처럼 혼자 있는 방에서 메시지 전송 ➔ targetUids=[], targetParticipants=[]
      expect(
        NotificationService.shouldDeliverForegroundNotification(
          notifType: 'chat_message',
          myUid: 'nvh8H0dTi6cCp4pqoVH6K5PqVnh1',
          myNick: '익명의라이더',
          senderUid: 'kakao_5247407448',
          sender: '오상원',
          targetUids: const [],
          targetParticipants: const [],
          targetAuthor: '오상원',
          postId: 'RO2MZ95o08NKGEYiTLre',
          joinedPostIds: const ['XtDpwhbd7MEbVCSlnzkY'],
        ),
        isFalse,
      );

      // 케이스 2: 남의 익명 방('익명의라이더 A') 메시지 ➔ 내가 참여 중이지 않으면 차단
      expect(
        NotificationService.shouldDeliverForegroundNotification(
          notifType: 'chat_message',
          myUid: 'nvh8H0dTi6cCp4pqoVH6K5PqVnh1',
          myNick: '익명의라이더',
          senderUid: 'other_sender',
          sender: '익명의라이더 B',
          targetUids: const ['other_author'],
          targetParticipants: const ['익명의라이더 A'],
          targetAuthor: '익명의라이더 A',
          postId: 'stranger_anon_room',
          joinedPostIds: const ['XtDpwhbd7MEbVCSlnzkY'],
        ),
        isFalse,
      );

      // 케이스 3: 내가 실제 참여 중인 방(또는 내 UID 명시) ➔ 정상 수신
      expect(
        NotificationService.shouldDeliverForegroundNotification(
          notifType: 'chat_message',
          myUid: 'nvh8H0dTi6cCp4pqoVH6K5PqVnh1',
          myNick: '익명의라이더',
          senderUid: 'test_mate_bot_uid',
          sender: '테스트메이트',
          targetUids: const ['nvh8H0dTi6cCp4pqoVH6K5PqVnh1'],
          targetParticipants: const ['익명의라이더'],
          targetAuthor: '익명의라이더',
          postId: 'XtDpwhbd7MEbVCSlnzkY',
          joinedPostIds: const ['XtDpwhbd7MEbVCSlnzkY'],
        ),
        isTrue,
      );
    });
  });

  group('2. 대화방 목록(ChatRoomListScreen) UI 및 정렬/오버플로우 검증', () {
    testWidgets('참여 중인 대화방만 최신 활동순으로 렌더링하고 뒤로가기 버튼 제공 (iPhone SE 375px 무오버플로우)', (tester) async {
      tester.view.physicalSize = const Size(375, 667);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final now = DateTime.now();
      gRidePosts = [
        _makePost(
          id: 'r_old',
          title: '오래된 같이타요 방',
          lastMessageText: '리프트 앞에서 봬요!',
          lastMessageSender: '라이더A',
          lastMessageAt: now.subtract(const Duration(hours: 2)),
          unreadCount: 0,
        ),
        _makePost(
          id: 'r_newbie',
          title: '아주 긴 제목의 뉴비존 일일스승 제자 슬로프 같이 연습해요 방',
          isNewbiePost: true,
          newbieMode: 'mentor',
          lastMessageText: '초급 슬로프에서 기본 자세부터 같이 봐드릴게요!',
          lastMessageSender: '일일스승',
          lastMessageAt: now.subtract(const Duration(minutes: 3)),
          unreadCount: 4,
          currentMembers: 3,
        ),
        _makePost(
          id: 'r_not_joined',
          title: '참여 안 한 방 (미노출 대상)',
          isJoined: false,
          isAuthor: false,
        ),
      ];

      bool popped = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const ChatRoomListScreen()),
                  ).then((_) => popped = true);
                },
                child: const Text('열기'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();

      // 참여 중인 2개 방만 표시, 미참여 방 미노출
      expect(find.text('대화방'), findsOneWidget);
      expect(find.descendant(of: find.byType(AppBar), matching: find.text('2')), findsOneWidget);
      expect(find.text('안 읽음 4'), findsOneWidget);
      expect(find.byKey(const ValueKey('chat_room_tile_r_newbie')), findsOneWidget);
      expect(find.byKey(const ValueKey('chat_room_tile_r_old')), findsOneWidget);
      expect(find.byKey(const ValueKey('chat_room_tile_r_not_joined')), findsNothing);

      // 최신 활동 방(r_newbie)이 r_old 보다 위에 배치됨
      final newbieTop = tester.getTopLeft(find.byKey(const ValueKey('chat_room_tile_r_newbie'))).dy;
      final oldTop = tester.getTopLeft(find.byKey(const ValueKey('chat_room_tile_r_old'))).dy;
      expect(newbieTop, lessThan(oldTop));

      // 마지막 메시지 미리보기 & 안 읽음 배지 확인
      expect(find.text('일일스승: 초급 슬로프에서 기본 자세부터 같이 봐드릴게요!'), findsOneWidget);
      expect(find.text('4'), findsOneWidget);

      // 뒤로가기 버튼 클릭 시 원래 화면 복귀
      await tester.tap(find.byIcon(Icons.arrow_back_ios_new_rounded));
      await tester.pumpAndSettle();
      expect(popped, isTrue);
      expect(find.text('열기'), findsOneWidget);
    });
  });

  group('3. 뉴비존 우측 상단 대화방 버튼 제거 확인', () {
    testWidgets('NewbieZoneScreen AppBar에 기존 forum_outlined 버튼이 존재하지 않음', (tester) async {
      gRidePosts = [
        _makePost(
          id: 'n1',
          title: '뉴비존 테스트 방',
          isNewbiePost: true,
          newbieMode: 'buddy',
          isJoined: true,
        ),
      ];

      await tester.pumpWidget(
        const MaterialApp(
          home: NewbieZoneScreen(),
        ),
      );
      await tester.pump();

      expect(find.byIcon(Icons.forum_outlined), findsNothing);
      expect(find.byTooltip('내 뉴비존 대화방'), findsNothing);
    });
  });

  group('푸시와 로컬 알림 중복 방지', () {
    final resumed = DateTime(2026, 12, 22, 12);
    bool shown(AppLifecycleState? state, DateTime? created, [DateTime? last]) =>
        NotificationService.isAlreadyShownByPush(lifecycle: state, createdAt: created, lastResumedAt: last);

    test('앱이 화면에 없으면 로컬 배너를 생략', () {
      expect(shown(AppLifecycleState.paused, resumed), isTrue);
      expect(shown(AppLifecycleState.hidden, resumed), isTrue);
    });

    test('복귀 전에 온 알림은 생략, 복귀 후 알림은 표시', () {
      expect(shown(AppLifecycleState.resumed, resumed.subtract(const Duration(minutes: 1)), resumed), isTrue);
      expect(shown(AppLifecycleState.resumed, resumed.add(const Duration(seconds: 1)), resumed), isFalse);
      expect(shown(AppLifecycleState.resumed, resumed), isFalse);
    });
  });
}
