part of '../main.dart';

// -------------------------------------------------------------
// 탭 1: 홈 화면 (뉴비존 메인 + 최신 같이타요 목록 + 4인 랜덤매칭 + 날씨)
// -------------------------------------------------------------
class HomeScreen extends StatefulWidget {
  final void Function(int tabIndex, {int subTabIndex, String? newbieMode}) onNavigateToTab;
  final Stream<List<FreePost>>? customFreePostsStream;

  const HomeScreen({
    super.key,
    required this.onNavigateToTab,
    this.customFreePostsStream,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Map<String, ResortWeather> get _weathers => WeatherService.weathersNotifier.value;
  SkiResort _selectedSnowResort = kSkiResorts.first;
  Stream<List<FreePost>>? _freePostsStream;

  @override
  void initState() {
    super.initState();
    WeatherService.weathersNotifier.addListener(_onWeatherUpdated);
    _freePostsStream = widget.customFreePostsStream ??
        (Firebase.apps.isNotEmpty
            ? AppFirebaseService.instance.streamFreePosts(limit: 8)
            : const Stream<List<FreePost>>.empty());
    _loadWeathers();
  }

  @override
  void dispose() {
    WeatherService.weathersNotifier.removeListener(_onWeatherUpdated);
    super.dispose();
  }

  void _onWeatherUpdated() {
    if (mounted) setState(() {});
  }

  Future<void> _loadWeathers({bool forceRefresh = false}) async {
    await Future.wait(kSkiResorts.map((resort) async {
      await WeatherService.fetchWeather(resort, forceRefresh: forceRefresh);
    }));
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<RidePost>>(
      valueListenable: gRidePostsNotifier,
      builder: (context, currentPosts, _) {
        bool isNotBlocked(RidePost post) {
          // 내 글은 절대 차단되지 않음
          if (post.isAuthor || (gCurrentUser != null && post.authorUid == gCurrentUser!.id)) return true;
          if (post.authorUid != null && post.authorUid!.isNotEmpty &&
              (gCurrentUser?.isUserBlocked(post.authorUid!, uid: post.authorUid) ?? false)) {
            return false;
          }
          if (!post.isAnonymous && (gCurrentUser?.isUserBlocked(post.authorName) ?? false)) {
            return false;
          }
          return true;
        }

        // 🌱 실시간 뉴비존 최신 모집글 (모집 중 우선 + 최신순)
        final newbiePosts = currentPosts.where((post) {
          if (!post.isNewbiePost) return false;
          if (post.purpose.contains('랜덤')) return false;
          if (post.shouldHide) return false;
          return isNotBlocked(post);
        }).toList();

        newbiePosts.sort((a, b) {
          if (a.isFull != b.isFull) return a.isFull ? 1 : -1;
          final aTime = a.bumpedAt ?? a.createdAt;
          final bTime = b.bumpedAt ?? b.createdAt;
          return bTime.compareTo(aTime);
        });

        final displayedNewbiePosts = newbiePosts.take(4).toList();

        // 🏂 일반 같이타요 최신 모집글
        final recentPosts = currentPosts.where((post) {
          if (post.purpose.contains('랜덤')) return false;
          if (post.isNewbiePost) return false;
          if (post.shouldHide) return false;
          return isNotBlocked(post);
        }).toList();

        recentPosts.sort((a, b) {
          final aTime = a.bumpedAt ?? a.createdAt;
          final bTime = b.bumpedAt ?? b.createdAt;
          return bTime.compareTo(aTime);
        });

        final displayedRecentPosts = recentPosts.take(4).toList();

        return Scaffold(
          backgroundColor: const Color(0xFFF8FAFC),
          appBar: AppBar(
            backgroundColor: Colors.white,
            elevation: 0,
            scrolledUnderElevation: 1,
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: const Color(0xFF2563EB).withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Image.asset(
                    'assets/logos/penguin_board.png',
                    width: 24,
                    height: 24,
                    fit: BoxFit.contain,
                  ),
                ),
                const SizedBox(width: 8),
                const Text(
                  '같이타요',
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 20,
                    letterSpacing: -0.5,
                    color: Colors.black87,
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                  decoration: BoxDecoration(
                    color: const Color(0xFF2563EB),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text(
                    '26/27 시즌',
                    style: TextStyle(fontSize: 10.5, color: Colors.white, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          ),
          body: CustomScrollView(
            physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
            slivers: [
              CupertinoSliverRefreshControl(
                refreshTriggerPullDistance: 60.0,
                refreshIndicatorExtent: 45.0,
                onRefresh: () async {
                  unawaited(HapticFeedback.mediumImpact());
                  await _loadWeathers(forceRefresh: true);
                  if (mounted) setState(() {});
                },
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // -------------------------------------------------------
                      // 0. ❄️ 실시간 설질 • LIVE 피드 카드
                      // -------------------------------------------------------
                      _buildLiveSnowConditionCard(),

                      const SizedBox(height: 20),

                      // -------------------------------------------------------
                      // 1. 🌱 뉴비존 메인 히어로 카드 (초보끼리 · 일일제자 · 일일스승)
                      // -------------------------------------------------------
                      _buildNewbieZoneHeroCard(newbiePosts),

                      const SizedBox(height: 22),

                      // -------------------------------------------------------
                      // 1-2. 🌱 실시간 뉴비존 최신 모집글 (홈 화면 직접 노출)
                      // -------------------------------------------------------
                      _buildRecentNewbiePostsSection(displayedNewbiePosts, newbiePosts.length),

                      const SizedBox(height: 20),

                      // -------------------------------------------------------
                      // 2. ⚡️ 4인 슬로프 파티 매칭 컴팩트 배너
                      // -------------------------------------------------------
                      _buildRandomMatchingCompactCard(),

                      const SizedBox(height: 24),

                      // -------------------------------------------------------
                      // 3. 🏂 실시간 같이 타요 최신 등록 항목들
                      // -------------------------------------------------------
                      _buildRecentPostsSection(displayedRecentPosts),

                      const SizedBox(height: 24),

                      // -------------------------------------------------------
                      // 3-2. 💬 자유게시판 최신글 컴팩트 목록
                      // -------------------------------------------------------
                      _buildCompactFreeBoardSection(),

                      const SizedBox(height: 24),

                      // -------------------------------------------------------
                      // 4. ✍️ 원터치 모집글 등록 배너
                      // -------------------------------------------------------
                      _buildWritePostBanner(),

                      const SizedBox(height: 20),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // -------------------------------------------------------------
  // 위젯 0: ❄️ 실시간 설질 • LIVE 피드 카드
  // -------------------------------------------------------------
  Widget _buildLiveSnowConditionCard() {
    final weather = _weathers[_selectedSnowResort.id];
    final bool hasEarnedToday = gCurrentUser?.hasEarnedSnowPointToday ?? false;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.grey.shade200, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. 상단 헤더 (실시간 설질 배지 + LIVE + 한줄평 작성 버튼)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: const Color(0xFF2563EB),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.ac_unit_rounded, size: 14, color: Colors.white),
                        SizedBox(width: 4),
                        Text(
                          '실시간 설질',
                          style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFFCA5A5), width: 0.8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: const BoxDecoration(
                            color: Colors.red,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 3),
                        const Text(
                          '• LIVE',
                          style: TextStyle(color: Colors.red, fontSize: 11, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              FilledButton.tonal(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFEFF6FF),
                  foregroundColor: const Color(0xFF2563EB),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: () {
                  if (!AppFirebaseService.isSnowCommentWritable()) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        backgroundColor: Color(0xFF1E293B),
                        content: Row(
                          children: [
                            Icon(Icons.schedule_rounded, color: Colors.amberAccent, size: 20),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text('새벽 슬로프 정비 시간(03:00~08:00)에는 작성이 제한됩니다. 오전 08:00 이후에 이용해주세요! ❄️'),
                            ),
                          ],
                        ),
                      ),
                    );
                    return;
                  }
                  _showWriteLiveSnowCommentDialog();
                },
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.edit_note_rounded, size: 16),
                    const SizedBox(width: 4),
                    Text(
                      !AppFirebaseService.isSnowCommentWritable()
                          ? '정비중 (03~08시)'
                          : (hasEarnedToday ? '한줄평 작성 (완료)' : '한줄평 작성'),
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // 2. 스키장 수평 선택 칩 목록
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: kSkiResorts.map((resort) {
                final isSelected = _selectedSnowResort.id == resort.id;
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () {
                      setState(() {
                        _selectedSnowResort = resort;
                      });
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                      decoration: BoxDecoration(
                        color: isSelected ? const Color(0xFF2563EB) : const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        resort.shortName,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                          color: isSelected ? Colors.white : Colors.black87,
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 12),

          // 3. 선택된 스키장 정보 바 (날씨 + 스키장 정보 링크)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${_selectedSnowResort.name} (${_selectedSnowResort.region}) ${weather != null ? '${weather.iconEmoji} ${weather.temp > 0 ? '+' : ''}${weather.temp.toStringAsFixed(1)}°C (${weather.weatherDesc})' : '❄️ 날씨 정보를 불러올 수 없습니다'}',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.black87),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                InkWell(
                  onTap: () => widget.onNavigateToTab(3),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '스키장 정보',
                        style: TextStyle(fontSize: 11.5, color: Color(0xFF2563EB), fontWeight: FontWeight.bold),
                      ),
                      Icon(Icons.chevron_right_rounded, size: 16, color: Color(0xFF2563EB)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // 4. 실시간 한줄평 피드 스트림 목록
          StreamBuilder<List<LiveSnowComment>>(
            stream: Firebase.apps.isNotEmpty
                ? AppFirebaseService.instance.streamLiveSnowComments(resortId: _selectedSnowResort.id)
                : const Stream<List<LiveSnowComment>>.empty(),
            builder: (context, snapshot) {
              final comments = snapshot.data ?? [];

              if (comments.isEmpty) {
                return Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: Column(
                    children: [
                      Icon(Icons.ac_unit_rounded, size: 26, color: Colors.blue.shade300),
                      const SizedBox(height: 6),
                      Text(
                        '아직 오늘 등록된 ${_selectedSnowResort.shortName}의 실시간 설질 한줄평이 없습니다.\n첫 한줄평을 남기고 50P를 획득해보세요! ❄️',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, color: Colors.grey.shade600, height: 1.4),
                      ),
                    ],
                  ),
                );
              }

              final visibleComments = comments.where((c) {
                if (c.shouldHide) return false;
                if (gCurrentUser != null && gCurrentUser!.isUserBlocked(c.authorUid ?? c.authorName)) return false;
                return true;
              }).toList();

              if (visibleComments.isEmpty) {
                return Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: Column(
                    children: [
                      Icon(Icons.ac_unit_rounded, size: 26, color: Colors.blue.shade300),
                      const SizedBox(height: 6),
                      Text(
                        '아직 오늘 등록된 ${_selectedSnowResort.shortName}의 실시간 설질 한줄평이 없습니다.\n첫 한줄평을 남기고 50P를 획득해보세요! ❄️',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, color: Colors.grey.shade600, height: 1.4),
                      ),
                    ],
                  ),
                );
              }

              final displayed = visibleComments.take(3).toList();

              return Column(
                children: displayed.map((comment) {
                  final diff = DateTime.now().difference(comment.createdAt);
                  final timeAgo = diff.inMinutes < 1
                      ? '방금 전'
                      : diff.inMinutes < 60
                          ? '${diff.inMinutes}분 전'
                          : diff.inHours < 24
                              ? '${diff.inHours}시간 전'
                              : '${diff.inDays}일 전';

                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.grey.shade200),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFFEFF6FF),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: const Color(0xFFBFDBFE)),
                              ),
                              child: Text(
                                '${comment.snowConditionEmoji} ${comment.snowCondition}',
                                style: const TextStyle(fontSize: 10.5, color: Color(0xFF1D4ED8), fontWeight: FontWeight.bold),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              comment.authorName,
                              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Colors.black87),
                            ),
                            const Spacer(),
                            Text(
                              timeAgo,
                              style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
                            ),
                            const SizedBox(width: 4),
                            if (comment.isMyComment)
                              IconButton(
                                icon: const Icon(Icons.delete_outline_rounded, size: 16, color: Colors.grey),
                                tooltip: '한줄평 삭제',
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(),
                                onPressed: () {
                                  showDialog(
                                    context: context,
                                    builder: (ctx) => AlertDialog(
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                                      title: const Row(
                                        children: [
                                          Icon(Icons.delete_outline_rounded, color: Colors.red, size: 22),
                                          SizedBox(width: 8),
                                          Text('설질 한줄평 삭제', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
                                        ],
                                      ),
                                      content: const Text(
                                        '작성하신 실시간 설질 한줄평을 삭제하시겠습니까?\n삭제된 한줄평은 복구할 수 없습니다.',
                                        style: TextStyle(fontSize: 13.5, height: 1.45),
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed: () => Navigator.pop(ctx),
                                          child: const Text('취소', style: TextStyle(color: Colors.grey)),
                                        ),
                                        ElevatedButton(
                                          onPressed: () async {
                                            Navigator.pop(ctx);
                                            if (comment.id.isNotEmpty) {
                                              await AppFirebaseService.instance.deleteLiveSnowComment(comment.id);
                                            }
                                            if (!mounted) return;
                                            ScaffoldMessenger.of(context).showSnackBar(
                                              const SnackBar(content: Text('설질 한줄평이 삭제되었습니다.'), backgroundColor: Colors.black87),
                                            );
                                          },
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: Colors.red.shade600,
                                            foregroundColor: Colors.white,
                                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                          ),
                                          child: const Text('삭제하기'),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              )
                            else
                              PopupMenuButton<String>(
                                icon: const Icon(Icons.more_vert, size: 16, color: Colors.grey),
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(),
                                itemBuilder: (ctx) => [
                                  const PopupMenuItem(
                                    value: 'hide',
                                    child: Row(
                                      children: [
                                        Icon(Icons.visibility_off_outlined, size: 15, color: Colors.black87),
                                        SizedBox(width: 6),
                                        Text('이 한줄평 피드에서 즉시 숨기기', style: TextStyle(fontSize: 12.5)),
                                      ],
                                    ),
                                  ),
                                  const PopupMenuItem(
                                    value: 'report',
                                    child: Row(
                                      children: [
                                        Icon(Icons.flag_outlined, size: 15, color: Colors.orange),
                                        SizedBox(width: 6),
                                        Text('한줄평 신고하기 (24h 검토)', style: TextStyle(fontSize: 12.5)),
                                      ],
                                    ),
                                  ),
                                  const PopupMenuItem(
                                    value: 'block',
                                    child: Row(
                                      children: [
                                        Icon(Icons.block_rounded, size: 15, color: Colors.red),
                                        SizedBox(width: 6),
                                        Text('작성자 차단하기', style: TextStyle(fontSize: 12.5, color: Colors.red)),
                                      ],
                                    ),
                                  ),
                                ],
                                onSelected: (action) {
                                if (action == 'hide') {
                                  setState(() {
                                    hideContentPermanently(comment.id);
                                  });
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      backgroundColor: Color(0xFF1E3A8A),
                                      content: Text('한줄평이 회원님의 피드에서 즉시 숨김(삭제) 처리되었습니다.'),
                                    ),
                                  );
                                } else if (action == 'block') {
                                  _showBlockUserDialog(comment.authorName, targetUid: comment.authorUid);
                                } else if (action == 'report') {
                                  final currentUserId = gCurrentUser?.id ?? 'me';
                                  showReportContentDialog(
                                    context: context,
                                    targetType: '설질 한줄평',
                                    targetAuthor: comment.authorName,
                                    targetUid: comment.authorUid,
                                    targetId: comment.id,
                                    contentSnippet: comment.content,
                                    currentReportCount: comment.reportCount,
                                    onReportSuccess: (catId, catName, details) {
                                      setState(() {
                                        hideContentPermanently(comment.id);
                                        comment.reportedUserIds.add(currentUserId);
                                        comment.reportCount += 1;
                                        if (comment.reportCount >= 3) {
                                          comment.isBlinded = true;
                                        }
                                      });
                                      AppFirebaseService.instance.submitReport(
                                        reporterUid: currentUserId,
                                        reporterNickname: gCurrentUser?.nickname ?? '익명',
                                        targetUid: comment.authorUid,
                                        targetNickname: comment.authorName,
                                        targetType: 'snow_comment',
                                        targetId: comment.id,
                                        category: catId,
                                        categoryName: catName,
                                        contentSnippet: comment.content,
                                        additionalDetails: details,
                                      );
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(
                                          backgroundColor: Color(0xFF1E3A8A),
                                          content: Text('🚨 신고가 접수되어 피드에서 즉시 숨김 처리되었습니다. 공정 검증을 거쳐 이용 제한 조치가 적용됩니다.'),
                                        ),
                                      );
                                    },
                                  );
                                }
                              },
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          comment.content,
                          style: const TextStyle(fontSize: 13, color: Colors.black87, height: 1.3),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              );
            },
          ),
        ],
      ),
    );
  }

  void _showWriteLiveSnowCommentDialog() {
    if (!ensureUserLoggedIn(context, actionName: '설질 한줄평을 작성')) return;
    if (checkUserSanctionAndAlert(context)) return;

    if (!AppFirebaseService.isSnowCommentWritable()) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: Color(0xFF1E293B),
          content: Row(
            children: [
              Icon(Icons.schedule_rounded, color: Colors.amberAccent, size: 20),
              SizedBox(width: 8),
              Expanded(
                child: Text('새벽 슬로프 정비 시간(03:00~08:00)에는 설질 한줄평을 작성할 수 없습니다. 오전 08:00 이후에 이용해주세요! ❄️'),
              ),
            ],
          ),
        ),
      );
      return;
    }

    final controller = TextEditingController();
    String selectedCondition = '양호/양설';
    String selectedEmoji = '✨';

    final conditions = [
      {'label': '양호/양설', 'emoji': '✨'},
      {'label': '강설/아이스', 'emoji': '🧊'},
      {'label': '습설/파우더', 'emoji': '❄️'},
      {'label': '슬러시/봄눈', 'emoji': '☀️'},
    ];

    showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: Row(
              children: [
                const Icon(Icons.ac_unit_rounded, color: Color(0xFF2563EB), size: 22),
                const SizedBox(width: 8),
                Text(
                  '${_selectedSnowResort.shortName} 설질 한줄평',
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF3C7),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFFDE68A)),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.bolt_rounded, size: 16, color: Color(0xFFD97706)),
                        SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            '설질 한줄평 등록 시 50P가 즉시 적립됩니다! ⚡',
                            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF92400E)),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  // 🛡️ Apple Guideline 1.2: 클린 커뮤니티 EULA 고지 배너
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFFCA5A5)),
                    ),
                    child: const Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.shield_outlined, size: 14, color: Color(0xFFDC2626)),
                        SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            '욕설, 비방, 허위 설질 작성 시 24시간 이내 즉시 삭제 및 계정 이용에 제한이 있을 수 있습니다.',
                            style: TextStyle(fontSize: 10.5, color: Color(0xFF991B1B), height: 1.35),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text('설질 상태 선택', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: conditions.map((item) {
                      final isSel = selectedCondition == item['label'];
                      return ChoiceChip(
                        label: Text('${item['emoji']} ${item['label']}'),
                        selected: isSel,
                        selectedColor: const Color(0xFF2563EB),
                        labelStyle: TextStyle(
                          fontSize: 12,
                          fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
                          color: isSel ? Colors.white : Colors.black87,
                        ),
                        visualDensity: VisualDensity.compact,
                        onSelected: (val) {
                          if (val) {
                            setDialogState(() {
                              selectedCondition = item['label']!;
                              selectedEmoji = item['emoji']!;
                            });
                          }
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 14),
                  const Text('한줄평 내용', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  TextField(
                    controller: controller,
                    maxLines: 2,
                    decoration: InputDecoration(
                      hintText: '오늘의 ${_selectedSnowResort.shortName} 설질을 한 줄로 공유해주세요 (예: 아이스 살짝 있으나 탈만함)',
                      hintStyle: TextStyle(fontSize: 12, color: Colors.grey.shade400),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: Colors.grey.shade300)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogCtx),
                child: const Text('취소', style: TextStyle(color: Colors.grey)),
              ),
              ElevatedButton(
                onPressed: () async {
                  final text = controller.text.trim();
                  if (text.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('한줄평 내용을 입력해주세요.')),
                    );
                    return;
                  }

                  // 🛡️ 실시간 비속어/유해 콘텐츠 자동 필터링 (Apple Guideline 1.2)
                  final filterError = ContentFilterService.validate(text);
                  if (filterError != null) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        backgroundColor: Colors.red.shade800,
                        content: Text('⚠️ $filterError'),
                      ),
                    );
                    return;
                  }

                  final newComment = LiveSnowComment(
                    id: '',
                    resortId: _selectedSnowResort.id,
                    resortName: _selectedSnowResort.name,
                    authorName: gCurrentUser?.nickname ?? '익명의 라이더',
                    authorUid: gCurrentUser?.id,
                    content: text,
                    snowCondition: selectedCondition,
                    snowConditionEmoji: selectedEmoji,
                    createdAt: DateTime.now(),
                  );

                  final messenger = ScaffoldMessenger.of(context);
                  Navigator.pop(dialogCtx);
                  final awarded = await AppFirebaseService.instance.addLiveSnowComment(newComment);

                  if (!mounted) return;
                  if (awarded) {
                    messenger.showSnackBar(
                      SnackBar(
                        backgroundColor: const Color(0xFF1E3A8A),
                        content: Row(
                          children: [
                            const Icon(Icons.bolt_rounded, color: Colors.amber, size: 20),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text('🎉 [${_selectedSnowResort.shortName}] 설질 한줄평이 등록되고 50P가 적립되었습니다!'),
                            ),
                          ],
                        ),
                      ),
                    );
                  } else {
                    messenger.showSnackBar(
                      SnackBar(
                        backgroundColor: const Color(0xFF1E293B),
                        content: Row(
                          children: [
                            const Icon(Icons.check_circle_rounded, color: Colors.greenAccent, size: 20),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text('✅ [${_selectedSnowResort.shortName}] 설질 한줄평이 등록되었습니다. (오늘 설질 포인트는 이미 적립되었습니다)'),
                            ),
                          ],
                        ),
                      ),
                    );
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF2563EB),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                child: const Text('등록'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showBlockUserDialog(String nickname, {String? targetUid}) {
    final blockTarget = (targetUid != null && targetUid.isNotEmpty) ? targetUid : nickname;
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('사용자 차단', style: TextStyle(fontWeight: FontWeight.bold)),
        content: Text('\'$nickname\' 님을 차단하시겠습니까?\n\n차단 시 해당 사용자가 작성한 모든 글과 한줄평이 목록에서 즉시 숨김 처리됩니다.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('취소', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            onPressed: () {
              setState(() {
                if (gCurrentUser != null) {
                  gCurrentUser!.blockUser(blockTarget);
                  AppFirebaseService.instance.saveUserProfile(gCurrentUser!);
                }
              });
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  backgroundColor: const Color(0xFF1E3A8A),
                  content: Text('\'$nickname\' 님을 차단했습니다. 목록에서 즉시 숨김 처리되었습니다.'),
                ),
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade600,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text('차단하기'),
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------
  // 위젯 1: 🌱 뉴비존 메인 히어로 카드 (홈 화면 메인)
  // -------------------------------------------------------------
  Widget _buildNewbieZoneHeroCard(List<RidePost> newbiePosts) {
    final recruitingCount = newbiePosts.where((p) => !p.isFull).length;
    int countForMode(String modeKey) =>
        newbiePosts.where((p) => p.newbieMode == modeKey).length;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF064E3B), Color(0xFF047857), Color(0xFF059669)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF065F46).withValues(alpha: 0.32),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 상단 뱃지 행 (뉴비존 메인 + LIVE 모집 건수)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.35), width: 1),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.eco_rounded, color: Color(0xFFA7F3D0), size: 15),
                      SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          '뉴비존 · 입문/초보 전용',
                          style: TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.bold),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (recruitingCount > 0) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFD9F99D),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 6.5,
                        height: 6.5,
                        decoration: const BoxDecoration(
                          color: Color(0xFF059669),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        '모집 중 $recruitingCount건',
                        style: const TextStyle(
                          color: Color(0xFF064E3B),
                          fontSize: 11,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),
          const Text(
            '혼자 타기 막막하다면?\n뉴비끼리 · 일일스승과 함께!',
            style: TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.bold,
              color: Colors.white,
              height: 1.3,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 7),
          const Text(
            '초보끼리 부담 없이 적응하거나, 숙련자에게 무료 1:1 동행 원포인트 조언을 받아보세요.',
            style: TextStyle(fontSize: 13, color: Color(0xFFD1FAE5), height: 1.4),
          ),
          const SizedBox(height: 16),

          // 3가지 모드 퀵 진입 칩 (뉴비끼리 / 일일제자 / 일일스승)
          Row(
            children: List.generate(kNewbieModes.length, (i) {
              final mode = kNewbieModes[i];
              final cnt = countForMode(mode.key);
              return Expanded(
                child: Padding(
                  padding: EdgeInsets.only(right: i < kNewbieModes.length - 1 ? 8 : 0),
                  child: Material(
                    color: Colors.white.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => widget.onNavigateToTab(2, newbieMode: mode.key),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: cnt > 0
                                ? const Color(0xFFA7F3D0).withValues(alpha: 0.65)
                                : Colors.white.withValues(alpha: 0.2),
                          ),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${mode.emoji} ${mode.shortLabel}',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              cnt > 0 ? '$cnt건 모집' : '둘러보기',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: cnt > 0 ? FontWeight.w800 : FontWeight.w500,
                                color: cnt > 0 ? const Color(0xFFD9F99D) : const Color(0xFFA7F3D0),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 14),

          // 메인 CTA 버튼 (뉴비존 전체 둘러보기)
          SizedBox(
            width: double.infinity,
            height: 46,
            child: ElevatedButton(
              onPressed: () => widget.onNavigateToTab(2, newbieMode: 'all'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: const Color(0xFF065F46),
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.eco_rounded, size: 19, color: Color(0xFF059669)),
                  SizedBox(width: 7),
                  Text(
                    '뉴비존 바로가기 →',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF065F46)),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------
  // 위젯 1-2: 🌱 실시간 뉴비존 모집글 섹션 (홈 화면 직접 노출)
  // -------------------------------------------------------------
  Widget _buildRecentNewbiePostsSection(List<RidePost> posts, int totalCount) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Text(
                      '실시간 뉴비존 모집 🌱',
                      style: TextStyle(fontSize: 17.5, fontWeight: FontWeight.bold, color: Colors.black87),
                    ),
                    if (totalCount > 0) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFFECFDF5),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFF059669).withValues(alpha: 0.3)),
                        ),
                        child: Text(
                          '$totalCount',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF059669),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  '초보 동행 · 일일스승/제자 원포인트 모집글',
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
                ),
              ],
            ),
            TextButton(
              onPressed: () => widget.onNavigateToTab(2, newbieMode: 'all'),
              child: const Row(
                children: [
                  Text('전체보기', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF059669))),
                  Icon(Icons.chevron_right, size: 18, color: Color(0xFF059669)),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (posts.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFF059669).withValues(alpha: 0.25)),
            ),
            child: Column(
              children: [
                Text(
                  '아직 등록된 뉴비존 글이 없어요.\n뉴비끼리 동행이나 일일스승/제자 글을 먼저 올려보세요!',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: Colors.grey.shade600, height: 1.45),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => widget.onNavigateToTab(2, newbieMode: 'all'),
                  icon: const Icon(Icons.edit_rounded, size: 16, color: Color(0xFF059669)),
                  label: const Text(
                    '뉴비존 글 올리러 가기',
                    style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF059669)),
                  ),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Color(0xFF059669)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ],
            ),
          )
        else
          Column(
            children: posts.map((post) => _buildNewbieHomePostCard(post)).toList(),
          ),
      ],
    );
  }

  String _formatNewbieDday(RidePost post) {
    final target = post.targetDate;
    if (target == null) return post.dateText;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final tgt = DateTime(target.year, target.month, target.day);
    final diff = tgt.difference(today).inDays;
    if (diff <= 0) return '오늘';
    if (diff == 1) return '내일';
    return 'D-$diff';
  }

  Widget _buildNewbieHomePostCard(RidePost post) {
    final modeInfo = getNewbieModeInfo(post.newbieMode);
    final ddayLabel = _formatNewbieDday(post);
    final previewText = post.growthGoal.trim().isNotEmpty
        ? post.growthGoal.trim()
        : post.content.trim();

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: modeInfo.color.withValues(alpha: 0.35), width: 1.2),
      ),
      color: Colors.white,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => RidePostDetailScreen(post: post)),
          ).then((_) {
            if (mounted) setState(() {});
          });
        },
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 상단 메타: 모드 뱃지 + 스키장 + 일정 + 인원
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: modeInfo.bgColor,
                      borderRadius: BorderRadius.circular(7),
                      border: Border.all(color: modeInfo.color.withValues(alpha: 0.35)),
                    ),
                    child: Text(
                      '${modeInfo.emoji} ${modeInfo.shortLabel}',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: modeInfo.color,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade100,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      post.resortName.split(' ')[0],
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        color: Colors.grey.shade800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      '$ddayLabel · ${post.timeSlot}',
                      style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                    decoration: BoxDecoration(
                      color: post.isFull ? Colors.grey.shade100 : const Color(0xFFECFDF5),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      post.isFull ? '마감' : '${post.currentMembers}/${post.maxMembers + 1}명',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: post.isFull ? Colors.grey.shade600 : const Color(0xFF059669),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              // 제목
              Text(
                post.title,
                style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                  color: Colors.black87,
                  height: 1.3,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              if (previewText.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  previewText,
                  style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600, height: 1.35),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
              const SizedBox(height: 8),
              // 하단 태그
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  _buildTag('${post.discipline} • ${post.style}', modeInfo.bgColor, modeInfo.color),
                  if (post.currentAbility.trim().isNotEmpty)
                    _buildTag(post.currentAbility.trim(), Colors.grey.shade100, Colors.grey.shade700)
                  else
                    _buildTag(post.skillLevel, Colors.grey.shade100, Colors.grey.shade700),
                  _buildTag('승인제', Colors.teal.shade50, Colors.teal.shade800),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // -------------------------------------------------------------
  // 위젯 2: ⚡️ 4인 슬로프 파티 매칭 컴팩트 배너
  // -------------------------------------------------------------
  Widget _buildRandomMatchingCompactCard() {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () {
          if (!ensureUserLoggedIn(context, actionName: '4인 슬로프 파티')) return;
          widget.onNavigateToTab(1, subTabIndex: 1); // 같이 타요 > 파티 매칭 탭으로 이동
        },
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF0F172A), Color(0xFF1E3A8A)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(18),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF1E3A8A).withValues(alpha: 0.2),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: Colors.amber.shade400.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(color: Colors.amber.shade300.withValues(alpha: 0.45)),
                ),
                child: const Icon(Icons.bolt_rounded, color: Colors.amber, size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Text(
                          '실시간 4인 슬로프 파티',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFF2563EB),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            '빠른 매칭',
                            style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.white),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '같은 스키장 라이더들과 성향별 4인 파티 합류',
                      style: TextStyle(fontSize: 12, color: Colors.blue.shade100, fontWeight: FontWeight.w500),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.arrow_forward_ios_rounded, size: 15, color: Colors.white70),
            ],
          ),
        ),
      ),
    );
  }

  // -------------------------------------------------------------
  // 위젯 2: 같이 타요 최신 등록 항목 섹션
  // -------------------------------------------------------------
  Widget _buildRecentPostsSection(List<RidePost> posts) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '실시간 같이타요 모집 🏂',
                  style: TextStyle(fontSize: 17.5, fontWeight: FontWeight.bold, color: Colors.black87),
                ),
                const SizedBox(height: 2),
                Text(
                  '새로 올라온 슬로프 메이트 모집글',
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
                ),
              ],
            ),
            TextButton(
              onPressed: () {
                widget.onNavigateToTab(1, subTabIndex: 0); // 같이 타요 목록 탭으로 이동
              },
              child: const Row(
                children: [
                  Text('전체보기', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF2563EB))),
                  Icon(Icons.chevron_right, size: 18, color: Color(0xFF2563EB)),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        if (posts.isEmpty)
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: const Center(
              child: Text('현재 등록된 모집글이 없습니다.\n첫 번째 메이트 모집글을 올려보세요!', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey)),
            ),
          )
        else
          Column(
            children: posts.map((post) => _buildPostCard(post)).toList(),
          ),
      ],
    );
  }

  // -------------------------------------------------------------
  // 위젯 2-2: 💬 자유게시판 최신글 컴팩트 미리보기 목록
  // -------------------------------------------------------------
  bool _isVisibleFreePost(FreePost post) {
    if (post.shouldHide) return false;
    if (post.isMine) return true;
    if (post.authorUid.isNotEmpty &&
        (gCurrentUser?.isUserBlocked(post.authorUid, uid: post.authorUid) ?? false)) {
      return false;
    }
    if (!post.isAnonymous && (gCurrentUser?.isUserBlocked(post.authorName) ?? false)) {
      return false;
    }
    return true;
  }

  Widget _buildCompactFreeBoardSection() {
    return Column(
      key: const ValueKey('home_free_board_section'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '자유게시판 최신글 💬',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 17.5, fontWeight: FontWeight.bold, color: Colors.black87),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '슬로프 인증샷 · 장비 이야기 · 시즌 잡담',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
                  ),
                ],
              ),
            ),
            TextButton(
              key: const ValueKey('home_free_board_more_btn'),
              onPressed: () {
                widget.onNavigateToTab(3, subTabIndex: kLoungeTabFreeBoard); // 라운지 > 자유게시판 탭으로 이동
              },
              child: const Row(
                children: [
                  Text('전체보기', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF2563EB))),
                  Icon(Icons.chevron_right, size: 18, color: Color(0xFF2563EB)),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        StreamBuilder<List<FreePost>>(
          stream: _freePostsStream,
          builder: (context, snapshot) {
            final posts = (snapshot.data ?? const <FreePost>[])
                .where(_isVisibleFreePost)
                .take(4)
                .toList();

            if (posts.isEmpty) {
              return Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.grey.shade200, width: 1.1),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => widget.onNavigateToTab(3, subTabIndex: kLoungeTabFreeBoard),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(7),
                          decoration: BoxDecoration(
                            color: const Color(0xFF2563EB).withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(Icons.forum_outlined, size: 17, color: Color(0xFF2563EB)),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            '아직 등록된 자유게시판 글이 없어요 · 첫 글 남기기',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600, fontWeight: FontWeight.w600),
                          ),
                        ),
                        Icon(Icons.chevron_right_rounded, size: 18, color: Colors.grey.shade400),
                      ],
                    ),
                  ),
                ),
              );
            }

            return Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.grey.shade200, width: 1.1),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Column(
                  children: List.generate(posts.length, (idx) {
                    final post = posts[idx];
                    return Column(
                      children: [
                        InkWell(
                          key: ValueKey('home_free_post_${post.id}'),
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => FreePostDetailScreen(post: post)),
                            ).then((_) {
                              if (mounted) setState(() {});
                            });
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        post.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w700,
                                          color: Colors.black87,
                                          height: 1.25,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              post.displayAuthorName,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                color: Colors.grey.shade600,
                                                fontWeight: FontWeight.w500,
                                              ),
                                            ),
                                          ),
                                          Text(
                                            ' · ${formatFreeBoardTimeAgo(post.createdAt)}',
                                            style: TextStyle(fontSize: 11, color: Colors.grey.shade400),
                                          ),
                                          if (post.imageUrls.isNotEmpty) ...[
                                            const SizedBox(width: 6),
                                            Icon(Icons.photo_outlined, size: 12.5, color: Colors.grey.shade400),
                                            const SizedBox(width: 2),
                                            Text(
                                              '${post.imageUrls.length}',
                                              style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                if (post.imageUrls.isNotEmpty) ...[
                                  const SizedBox(width: 8),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(8),
                                    child: Image.network(
                                      post.imageUrls.first,
                                      width: 36,
                                      height: 36,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, _, _) => Container(
                                        width: 36,
                                        height: 36,
                                        color: Colors.grey.shade100,
                                        child: Icon(Icons.photo_outlined, size: 16, color: Colors.grey.shade400),
                                      ),
                                    ),
                                  ),
                                ],
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: post.commentCount > 0
                                        ? const Color(0xFFEFF6FF)
                                        : const Color(0xFFF1F5F9),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.chat_bubble_outline_rounded,
                                        size: 11.5,
                                        color: post.commentCount > 0
                                            ? const Color(0xFF2563EB)
                                            : Colors.grey.shade500,
                                      ),
                                      const SizedBox(width: 3),
                                      Text(
                                        '${post.commentCount}',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: post.commentCount > 0
                                              ? const Color(0xFF2563EB)
                                              : Colors.grey.shade600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (idx < posts.length - 1)
                          Divider(height: 1, indent: 14, endIndent: 14, color: Colors.grey.shade100),
                      ],
                    );
                  }),
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildPostCard(RidePost post) {
    final isRandom = post.purpose.contains('랜덤');

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Colors.grey.shade200, width: 1.2),
      ),
      color: Colors.white,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => isRandom ? ChatRoomScreen(post: post) : RidePostDetailScreen(post: post),
            ),
          ).then((_) {
            if (mounted) setState(() {});
          });
        },
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 상단 메타 행 (스키장 배지, 일시, 인원)
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: isRandom ? Colors.purple.shade50 : const Color(0xFF2563EB).withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      post.resortName.split(' ')[0],
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: isRandom ? Colors.purple.shade700 : const Color(0xFF2563EB),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${post.dateText} • ${post.timeSlot}',
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                  ),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                    decoration: BoxDecoration(
                      color: post.isFull ? Colors.grey.shade100 : Colors.green.shade50,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '${post.currentMembers}/${post.maxMembers + 1}명',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: post.isFull ? Colors.grey.shade600 : Colors.green.shade700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // 제목
              Text(
                post.title,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: Colors.black87,
                  height: 1.3,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 8),

              // 태그들 (종목, 스타일, 레벨)
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  _buildTag('${post.discipline} • ${post.style}', Colors.blue.shade50, Colors.blue.shade800),
                  _buildTag(post.skillLevel, Colors.grey.shade100, Colors.grey.shade700),
                  if (post.slopes.isNotEmpty)
                    _buildTag(post.slopes.first, Colors.grey.shade100, Colors.grey.shade700),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTag(String text, Color bg, Color textColor) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: textColor),
      ),
    );
  }

  // -------------------------------------------------------------
  // 위젯 4: 모집글 올리기 빠른 배너
  // -------------------------------------------------------------
  Widget _buildWritePostBanner() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.grey.shade200, width: 1.2),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFF2563EB).withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.edit_note_rounded, color: Color(0xFF2563EB), size: 24),
          ),
          const SizedBox(width: 14),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '내 일정에 맞는 메이트 구하기',
                  style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold, color: Colors.black87),
                ),
                SizedBox(height: 2),
                Text(
                  '원하는 스키장/시간대로 직접 글을 올려보세요',
                  style: TextStyle(fontSize: 11.5, color: Colors.grey),
                ),
              ],
            ),
          ),
          ElevatedButton(
            onPressed: () {
              tryOpenWriteRidePostScreen(context, onPostCreated: () {
                if (mounted) setState(() {});
              });
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2563EB),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              elevation: 0,
            ),
            child: const Text('글쓰기', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }
}
