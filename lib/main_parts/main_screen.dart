part of '../main.dart';

class MainScreen extends StatefulWidget {
  final int initialIndex;
  final int initialHubSubTab;
  const MainScreen({super.key, this.initialIndex = 0, this.initialHubSubTab = 0});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  late int _currentIndex;
  late int _hubSubTabIndex;
  String _newbieInitialMode = 'all';
  int _newbieModeTick = 0;
  int _loungeSubTabIndex = 0;
  int _loungeSubTabTick = 0;
  StreamSubscription<List<RidePost>>? _postsSubscription;
  StreamSubscription<List<RideReview>>? _reviewsSubscription;
  String? _lastHandledNotifPostId;
  int _lastHandledNotifMs = 0;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _hubSubTabIndex = widget.initialHubSubTab;
    // 🌐 실시간 모집글 스트림 구독 (실제 Firestore 데이터만 연동)
    _postsSubscription = AppFirebaseService.instance.streamRidePosts().listen((posts) {
      if (mounted) {
        setState(() {
          gRidePosts = posts;
        });
      }
    });

    // 🌐 실시간 설질 후기 피드 스트림 구독 (실제 Firestore 데이터만 연동)
    _reviewsSubscription = AppFirebaseService.instance.streamReviews().listen((reviews) {
      if (mounted) {
        setState(() {
          gRideReviews = reviews;
        });
      }
    });

    // 🔔 기기 간 실시간 푸시 알림 리스너 시작 (상대방 알림만 수신)
    _startOrUpdateNotificationListener();
    NotificationService.instance.onChatMessageReceived = _handleIncomingChatUnread;
    gCurrentUserNotifier.addListener(_startOrUpdateNotificationListener);

    // 🛡️ Apple Guideline 1.2: 앱 최초 실행 시 EULA 및 커뮤니티 클린 가이드라인 명시적 동의 모달
    // 🎯 푸시 알림 클릭 핸들러 등록 (앱 종료 상태 콜드스타트 대기 페이로드 즉시 처리 포함)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      NotificationService.instance.registerNotificationTapHandler(_handleNotificationTap);
      _checkFirstLaunchEulaConsent();
      _checkDailyAttendance();
    });
  }

  void _handleIncomingChatUnread(String postId, String title, String body) {
    if (postId.isEmpty || gActiveChatPostId == postId) return;
    final nextCount = (gUnreadCountByPostId[postId] ?? 0) + 1;
    gUnreadCountByPostId[postId] = nextCount;
    bool updated = false;
    for (final p in gRidePosts) {
      if (p.id == postId) {
        p.unreadCount = nextCount;
        updated = true;
        break;
      }
    }
    if (updated) {
      gRidePostsNotifier.value = List<RidePost>.from(gRidePosts);
      gUnreadChatCountNotifier.value =
          gRidePosts.where((p) => p.canAccessChat).fold<int>(0, (acc, p) => acc + p.unreadCount);
    }
  }

  /// 🔔 푸시 알림 클릭 시 해당 대화방(또는 게시글 상세)으로 다이렉트 이동
  Future<void> _handleNotificationTap(String? rawPayload) async {
    final target = NotificationService.parseTapPayload(rawPayload);
    if (target == null || target.postId.isEmpty || !mounted) return;

    // 1.5초 이내 동일 대상 중복 네비게이션 방지
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (_lastHandledNotifPostId == target.postId && (nowMs - _lastHandledNotifMs) < 1500) {
      return;
    }
    _lastHandledNotifPostId = target.postId;
    _lastHandledNotifMs = nowMs;

    // 콜드스타트 직후 유저 세션 복원 대기 (최대 1.5초)
    int waitRetry = 0;
    while (gCurrentUser == null && waitRetry < 10) {
      await Future.delayed(const Duration(milliseconds: 150));
      waitRetry++;
      if (!mounted) return;
    }

    // 1) 자유게시판 댓글 알림 ➔ 자유게시판 상세 화면 직행
    if (target.type == 'free_comment') {
      final freePost = await AppFirebaseService.instance.getFreePostById(target.postId);
      if (!mounted) return;
      if (freePost == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('삭제되었거나 찾을 수 없는 게시글입니다.')),
        );
        return;
      }
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => FreePostDetailScreen(post: freePost)),
      );
      return;
    }

    // 2) 같이타요 / 뉴비존 / 4인 파티 알림 ➔ 캐시 우선 조회 후 Firestore 단건 조회
    RidePost? post;
    for (final p in gRidePosts) {
      if (p.id == target.postId) {
        post = p;
        break;
      }
    }
    post ??= await AppFirebaseService.instance.getRidePostById(target.postId);
    if (!mounted) return;

    if (post == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('종료되었거나 삭제된 대화방입니다.')),
      );
      return;
    }

    final routeType = NotificationService.resolveTargetRouteType(
      target.type,
      canAccessChat: post.canAccessChat,
    );

    if (routeType == 'chat_room') {
      if (gActiveChatPostId == post.id) return;
      final chatPost = post;
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => ChatRoomScreen(post: chatPost)),
      ).then((_) {
        if (mounted) setState(() {});
      });
    } else {
      final detailPost = post;
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => RidePostDetailScreen(post: detailPost)),
      ).then((_) {
        if (mounted) setState(() {});
      });
    }
  }

  Future<void> _checkFirstLaunchEulaConsent() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final hasAgreed = prefs.getBool('has_agreed_to_eula_v1') ?? false;
      if (!hasAgreed && mounted) {
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (ctx) => AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            title: const Row(
              children: [
                Icon(Icons.shield_rounded, color: Color(0xFF2563EB), size: 24),
                SizedBox(width: 8),
                Expanded(
                  child: Text('커뮤니티 안전 정책 & EULA 동의', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFFCA5A5)),
                    ),
                    child: const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.warning_amber_rounded, color: Color(0xFFDC2626), size: 18),
                            SizedBox(width: 6),
                            Text(
                              '커뮤니티 클린 이용 수칙',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF991B1B)),
                            ),
                          ],
                        ),
                        SizedBox(height: 6),
                        Text(
                          '같이타요는 만 19세(18+) 성인 라이더 전용 커뮤니티입니다. 타인에 대한 욕설, 비방, 음란물, 불법 정보 게시 시 즉각 삭제되며 공정 검증을 거쳐 계정 이용에 제한이 있을 수 있습니다.',
                          style: TextStyle(fontSize: 11.5, color: Color(0xFF7F1D1D), height: 1.4),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    '1. 1터치 즉시 신고 및 차단 시스템 운영\n'
                    '2. 실시간 비속어 및 유해 링크 자동 필터링\n'
                    '3. 접수된 모든 신고는 24시간 이내 관리자 신속 검토 및 조치\n'
                    '4. 차단한 사용자의 모든 콘텐츠는 화면에서 즉시 영구 배제',
                    style: TextStyle(fontSize: 12, height: 1.5, color: Colors.black87),
                  ),
                  const SizedBox(height: 12),
                  InkWell(
                    onTap: () => showAppTermsDialog(context),
                    child: const Text(
                      '📜 서비스 이용약관(EULA) 전문 확인하기 >',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF2563EB), decoration: TextDecoration.underline),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              SizedBox(
                width: double.infinity,
                height: 46,
                child: ElevatedButton(
                  onPressed: () async {
                    await prefs.setBool('has_agreed_to_eula_v1', true);
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF2563EB),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: const Text('동의하고 시작하기', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                ),
              ),
            ],
          ),
        );
      }
    } catch (e) {
      debugPrint('Error checking EULA consent: $e');
    }
  }

  Future<void> _checkDailyAttendance() async {
    final awarded = await AppFirebaseService.instance.checkAndAwardDailyAttendance();
    if (awarded && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          backgroundColor: const Color(0xFF1E3A8A),
          content: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text('📅', style: TextStyle(fontSize: 18)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '오늘 첫 접속 출석체크 완료!',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5, color: Colors.white),
                    ),
                    Text(
                      '설질 파우더 포인트 +10P 적립 (현재 보유: ${gCurrentUser?.snowPoints ?? 0}P)',
                      style: const TextStyle(fontSize: 11.5, color: Color(0xFFBFDBFE)),
                    ),
                  ],
                ),
              ),
            ],
          ),
          duration: const Duration(seconds: 4),
        ),
      );
    }
  }

  void _startOrUpdateNotificationListener() {
    NotificationService.instance.startRealtimeNotificationListener(
      currentNickname: gCurrentUser?.nickname ?? '',
      currentUid: gCurrentUser?.id ?? '',
      getJoinedPostIds: () => gRidePosts.where((p) => p.canAccessChat).map((p) => p.id).toList(),
      getBadgeCount: () => gRidePosts.where((p) => p.canAccessChat).fold<int>(0, (acc, p) => acc + p.unreadCount),
      isMatchNotificationEnabled: () => gCurrentUser?.matchNotification ?? true,
      isChatNotificationEnabled: () => gCurrentUser?.chatNotification ?? true,
      isBaseResortNotificationEnabled: () => gCurrentUser?.baseResortNotification ?? false,
      getHomeResortName: () => gCurrentUser?.homeResort ?? '',
    );
    NotificationService.instance.syncTokenForUser(gCurrentUser?.id);
    unawaited(NotificationService.instance.syncBaseResortTopicSubscription(
      enabled: gCurrentUser?.baseResortNotification ?? false,
      resortName: gCurrentUser?.homeResort ?? '',
    ));
  }

  @override
  void dispose() {
    NotificationService.instance.unregisterNotificationTapHandler(_handleNotificationTap);
    if (NotificationService.instance.onChatMessageReceived == _handleIncomingChatUnread) {
      NotificationService.instance.onChatMessageReceived = null;
    }
    gCurrentUserNotifier.removeListener(_startOrUpdateNotificationListener);
    _postsSubscription?.cancel();
    _reviewsSubscription?.cancel();
    super.dispose();
  }

  void _navigateToTab(int tabIndex, {int subTabIndex = 0, String? newbieMode}) {
    setState(() {
      _currentIndex = tabIndex;
      if (tabIndex == 1) {
        _hubSubTabIndex = subTabIndex;
      } else if (tabIndex == 3) {
        _loungeSubTabIndex = subTabIndex;
        _loungeSubTabTick++;
      }
      if (newbieMode != null) {
        _newbieInitialMode = newbieMode;
        _newbieModeTick++;
      }
    });
  }

  int _countActiveNewbiePosts(List<RidePost> posts) => _countActiveTabPosts(posts, newbie: true);

  /// 🔢 하단 탭 배지용 진행 중 모집글 수 (같이타요: 일반 모집글 / 뉴비존: 뉴비 글)
  int _countActiveTabPosts(List<RidePost> posts, {required bool newbie}) {
    return posts.where((post) {
      if (post.isNewbiePost != newbie) return false;
      if (post.purpose.contains('랜덤')) return false;
      if (post.shouldHide) return false;
      if (post.isAuthor || (gCurrentUser != null && post.authorUid == gCurrentUser!.id)) {
        return true;
      }
      if (post.authorUid != null &&
          post.authorUid!.isNotEmpty &&
          (gCurrentUser?.isUserBlocked(post.authorUid!, uid: post.authorUid) ?? false)) {
        return false;
      }
      if (!post.isAnonymous && (gCurrentUser?.isUserBlocked(post.authorName) ?? false)) {
        return false;
      }
      return true;
    }).length;
  }

  bool get _hasBottomRightWriteFab {
    if (_currentIndex == 1 && _hubSubTabIndex == 0) return true;
    if (_currentIndex == 2) return true;
    if (_currentIndex == 3 && _loungeSubTabIndex == kLoungeTabFreeBoard) return true;
    return false;
  }

  void _openChatRoomListScreen() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ChatRoomListScreen()),
    ).then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final screens = [
      HomeScreen(
        onNavigateToTab: _navigateToTab,
      ),
      RideTogetherHubScreen(
        initialSubTabIndex: _hubSubTabIndex,
        onSubTabChanged: (idx) {
          if (mounted && _hubSubTabIndex != idx) {
            setState(() => _hubSubTabIndex = idx);
          }
        },
      ),
      NewbieZoneScreen(
        initialMode: _newbieInitialMode,
        modeChangeTick: _newbieModeTick,
      ),
      LoungeHubScreen(
        initialSubTabIndex: _loungeSubTabIndex,
        subTabTick: _loungeSubTabTick,
        onSubTabChanged: (idx) {
          if (mounted && _loungeSubTabIndex != idx) {
            setState(() => _loungeSubTabIndex = idx);
          }
        },
      ),
      const SettingsScreen(),
    ];

    return Scaffold(
      body: Stack(
        children: [
          IndexedStack(
            index: _currentIndex,
            children: screens,
          ),
          // 💬 참여 중인 대화방이 있을 경우 설정화면(Tab 4)을 제외한 모든 화면 우측 하단에 고정 플로팅 버튼 노출
          if (_currentIndex != 4)
            ValueListenableBuilder<List<RidePost>>(
              valueListenable: gRidePostsNotifier,
              builder: (context, currentPosts, _) {
                final joinedPosts = currentPosts.where((p) => p.canAccessChat).toList();
                if (joinedPosts.isEmpty) return const SizedBox.shrink();
                final totalUnreadCount = joinedPosts.fold<int>(0, (sum, p) => sum + p.unreadCount);
                final bottomOffset = _hasBottomRightWriteFab ? 84.0 : 16.0;

                final fab = FloatingActionButton(
                  key: const ValueKey('global_floating_chat_button'),
                  heroTag: 'global_floating_chat_button',
                  backgroundColor: Colors.white,
                  foregroundColor: const Color(0xFF2563EB),
                  elevation: 4,
                  shape: const CircleBorder(side: BorderSide(color: Color(0xFF2563EB), width: 1.5)),
                  onPressed: _openChatRoomListScreen,
                  tooltip: '참여 중인 대화방 목록',
                  child: const Icon(Icons.chat_bubble_rounded),
                );

                return AnimatedPositioned(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  right: 16,
                  bottom: bottomOffset,
                  child: totalUnreadCount > 0
                      ? Badge(
                          label: Text(
                            totalUnreadCount > 99 ? '99+' : '$totalUnreadCount',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          backgroundColor: Colors.redAccent,
                          child: fab,
                        )
                      : fab,
                );
              },
            ),
        ],
      ),
      bottomNavigationBar: ValueListenableBuilder<List<RidePost>>(
        valueListenable: gRidePostsNotifier,
        builder: (context, currentPosts, _) {
          final activeNewbieCount = _countActiveNewbiePosts(currentPosts);
          final activeRideCount = _countActiveTabPosts(currentPosts, newbie: false);
          Widget rideIcon(IconData iconData) {
            if (activeRideCount <= 0) return Icon(iconData);
            return Badge.count(
              key: const ValueKey('ride_tab_post_count_badge'),
              count: activeRideCount,
              backgroundColor: const Color(0xFF2563EB),
              textColor: Colors.white,
              child: Icon(iconData),
            );
          }

          Widget newbieIcon(IconData iconData) {
            if (activeNewbieCount <= 0) return Icon(iconData);
            return Badge.count(
              count: activeNewbieCount,
              backgroundColor: const Color(0xFF059669),
              textColor: Colors.white,
              child: Icon(iconData),
            );
          }

          return NavigationBar(
            selectedIndex: _currentIndex,
            onDestinationSelected: (index) {
              if (index == 4 && gCurrentUser != null) {
                unawaited(AppFirebaseService.instance.refreshUserProfile(gCurrentUser!.id));
              }
              setState(() {
                _currentIndex = index;
              });
            },
            destinations: [
              const NavigationDestination(
                icon: Icon(Icons.home_outlined),
                selectedIcon: Icon(Icons.home_rounded),
                label: '홈',
              ),
              NavigationDestination(
                icon: rideIcon(Icons.snowboarding_outlined),
                selectedIcon: rideIcon(Icons.snowboarding_rounded),
                label: '같이타요',
              ),
              NavigationDestination(
                icon: newbieIcon(Icons.eco_outlined),
                selectedIcon: newbieIcon(Icons.eco_rounded),
                label: '뉴비존',
              ),
              const NavigationDestination(
                icon: Icon(Icons.landscape_outlined),
                selectedIcon: Icon(Icons.landscape_rounded),
                label: '라운지',
              ),
              const NavigationDestination(
                icon: Icon(Icons.person_outline),
                selectedIcon: Icon(Icons.person_rounded),
                label: '개인설정',
              ),
            ],
          );
        },
      ),
    );
  }
}
