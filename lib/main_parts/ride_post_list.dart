part of '../main.dart';

// -------------------------------------------------------------
// 탭 2: 같이 타요 (대묶음 Hub)
// -------------------------------------------------------------
class RideTogetherHubScreen extends StatefulWidget {
  final int initialSubTabIndex;
  final ValueChanged<int>? onSubTabChanged;
  final RideFeedType initialFeedType;
  final int feedTypeTick;

  const RideTogetherHubScreen({
    super.key,
    this.initialSubTabIndex = 0,
    this.onSubTabChanged,
    this.initialFeedType = RideFeedType.all,
    this.feedTypeTick = 0,
  });

  @override
  State<RideTogetherHubScreen> createState() => _RideTogetherHubScreenState();
}

class _RideTogetherHubScreenState extends State<RideTogetherHubScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialSubTabIndex.clamp(0, 1),
    );
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging) {
        widget.onSubTabChanged?.call(_tabController.index);
      }
      if (mounted) setState(() {});
    });
  }

  @override
  void didUpdateWidget(covariant RideTogetherHubScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialSubTabIndex != widget.initialSubTabIndex) {
      _tabController.animateTo(widget.initialSubTabIndex.clamp(0, 1));
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Scaffold(
      backgroundColor: pal.bg,
      appBar: AppBar(
        titleSpacing: 18,
        title: Row(
          children: [
            AppLogoMark(size: 24, color: pal.acct),
            const SizedBox(width: 9),
            const Text('같이타요'),
          ],
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(46),
          child: TabBar(
            controller: _tabController,
            tabs: const [
              Tab(
                height: 46,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.group_rounded, size: 17),
                    SizedBox(width: 5),
                    Text('모집글'),
                  ],
                ),
              ),
              Tab(
                height: 46,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.groups_rounded, size: 17),
                    SizedBox(width: 5),
                    Text('4인 파티 매칭'),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          RideFeedView(typeTick: widget.feedTypeTick, initialType: widget.initialFeedType),
          const RandomMatchingView(),
        ],
      ),
    );
  }
}

// -------------------------------------------------------------
// 2.0 같이타요 > 모집글: 전체 / 뉴비존 / 일반 동행
// -------------------------------------------------------------
enum RideFeedType { all, newbie, ride }

class RideFeedView extends StatefulWidget {
  final RideFeedType initialType;
  final int typeTick;
  const RideFeedView({super.key, this.initialType = RideFeedType.all, this.typeTick = 0});

  @override
  State<RideFeedView> createState() => _RideFeedViewState();
}

class _RideFeedViewState extends State<RideFeedView> {
  late RideFeedType _type;

  @override
  void initState() {
    super.initState();
    _type = widget.initialType;
  }

  @override
  void didUpdateWidget(covariant RideFeedView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.typeTick != widget.typeTick) {
      _type = widget.initialType;
    }
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return ValueListenableBuilder<List<RidePost>>(
      valueListenable: gRidePostsNotifier,
      builder: (context, posts, _) {
        final newbieCount = countVisibleFeedPosts(posts, newbie: true);
        final rideCount = countVisibleFeedPosts(posts, newbie: false);
        Widget chip(RideFeedType t, String label, int count) {
          final selected = _type == t;
          final isNewbie = t == RideFeedType.newbie;
          return Padding(
            padding: const EdgeInsets.only(right: 7),
            child: AppChip(
              label: count > 0 ? '$label $count' : label,
              selected: selected,
              accent: isNewbie ? pal.acc2 : null,
              onAccent: isNewbie ? pal.on2 : null,
              leading: isNewbie ? const Icon(Icons.eco_rounded) : null,
              onTap: () {
                if (_type == t) return;
                HapticFeedback.selectionClick();
                setState(() => _type = t);
              },
            ),
          );
        }

        return Column(
          children: [
            Container(
              color: pal.bg,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Row(
                children: [
                  chip(RideFeedType.all, '전체', newbieCount + rideCount),
                  chip(RideFeedType.newbie, '뉴비존', newbieCount),
                  chip(RideFeedType.ride, '일반 동행', rideCount),
                ],
              ),
            ),
            Expanded(
              child: IndexedStack(
                index: _type.index,
                children: const [
                  RidePostListView(includeNewbie: true),
                  NewbieZoneScreen(embedded: true),
                  RidePostListView(),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// 하단 탭 배지·필터 칩용: 지금 보이는 모집글 수 (랜덤 매칭·숨김·차단 제외)
int countVisibleFeedPosts(List<RidePost> posts, {required bool newbie}) {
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

/// 2.0: 모집글 쓰기 → 종류 선택 시트 (뉴비존 / 일반 동행)
void showWriteTypeSheet(BuildContext context, {String? initialResortName, VoidCallback? onPostCreated}) {
  final pal = context.pal;
  showModalBottomSheet(
    context: context,
    builder: (ctx) {
      Widget option({
        required IconData icon,
        required Color color,
        required Color soft,
        required String title,
        required String desc,
        required VoidCallback onTap,
      }) {
        return AppCard(
          padding: const EdgeInsets.all(14),
          color: pal.card2,
          borderColor: Colors.transparent,
          onTap: onTap,
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: soft, borderRadius: BorderRadius.circular(12)),
                child: Icon(icon, color: color, size: 24),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: pal.text)),
                    const SizedBox(height: 2),
                    Text(desc, style: TextStyle(fontSize: 12.5, color: pal.sub)),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: pal.sub),
            ],
          ),
        );
      }

      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('어떤 모집글을 쓸까요?', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: pal.text)),
              const SizedBox(height: 4),
              Text('고르면 해당 글쓰기 화면으로 바로 이동해요', style: TextStyle(fontSize: 13, color: pal.sub)),
              const SizedBox(height: 16),
              option(
                icon: Icons.eco_rounded,
                color: pal.acc2,
                soft: pal.soft2,
                title: '뉴비존',
                desc: '입문자 동행 · 일일스승에게 배우기',
                onTap: () {
                  Navigator.pop(ctx);
                  openWriteNewbiePostFlow(context, initialResortName: initialResortName);
                },
              ),
              const SizedBox(height: 9),
              option(
                icon: Icons.group_rounded,
                color: pal.acct,
                soft: pal.soft,
                title: '일반 동행',
                desc: '스키장 · 날짜 · 시간대를 정해 같이 타기',
                onTap: () {
                  Navigator.pop(ctx);
                  tryOpenWriteRidePostScreen(context, initialResortName: initialResortName, onPostCreated: onPostCreated);
                },
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: TextButton.styleFrom(foregroundColor: pal.sub, minimumSize: const Size.fromHeight(46)),
                  child: const Text('취소', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

// -------------------------------------------------------------
// 소묶음 1: 같이 타요 모집글 목록
// -------------------------------------------------------------
class RidePostListView extends StatefulWidget {
  /// true: 전체 보기 (뉴비존 글도 민트 태그로 함께 표시)
  final bool includeNewbie;
  const RidePostListView({super.key, this.includeNewbie = false});

  @override
  State<RidePostListView> createState() => _RidePostListViewState();
}

class _RidePostListViewState extends State<RidePostListView> {
  String _selectedResort = '전체';
  String _selectedDiscipline = '전체'; // 전체, 스키, 스노보드
  String _selectedTimeSlot = '전체'; // 전체, 주간, 야간, 심야
  bool _onlyRecruiting = false; // 모집 중만 보기 (정원 마감 제외)
  bool _isSearchOpen = false;
  final TextEditingController _searchController = TextEditingController();
  String _searchKeyword = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool get _hasActiveFilter =>
      _selectedResort != '전체' ||
      _selectedDiscipline != '전체' ||
      _selectedTimeSlot != '전체' ||
      _onlyRecruiting ||
      _searchKeyword.isNotEmpty;

  void _resetFilters() {
    setState(() {
      _selectedResort = '전체';
      _selectedDiscipline = '전체';
      _selectedTimeSlot = '전체';
      _onlyRecruiting = false;
      _searchKeyword = '';
      _searchController.clear();
      _isSearchOpen = false;
    });
  }

  int _getPostCountForResort(String resortShortName) {
    return gRidePosts.where((post) {
      if (post.purpose.contains('랜덤')) return false;
      if (post.isNewbiePost && !widget.includeNewbie) return false;
      if (post.shouldHide) return false;
      if (post.isAuthor || (gCurrentUser != null && post.authorUid == gCurrentUser!.id)) {
        // 내 글은 항상 카운트
      } else {
        if (post.authorUid != null && post.authorUid!.isNotEmpty &&
            (gCurrentUser?.isUserBlocked(post.authorUid!, uid: post.authorUid) ?? false)) {
          return false;
        }
        if (!post.isAnonymous && (gCurrentUser?.isUserBlocked(post.authorName) ?? false)) {
          return false;
        }
      }
      if (resortShortName == '전체') return true;
      return post.resortName.contains(resortShortName);
    }).length;
  }

  void _showBlockUserDialog(String nickname, {String? targetUid}) {
    final blockTarget = (targetUid != null && targetUid.isNotEmpty) ? targetUid : nickname;
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('사용자 차단', style: TextStyle(fontWeight: FontWeight.bold)),
        content: Text('\'$nickname\' 님을 차단하시겠습니까?\n\n차단 시 해당 사용자가 작성한 모든 모집글과 후기가 목록에서 즉시 숨김 처리됩니다.'),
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

  void _showDisciplineFilterDialog() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('종목 선택', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              ListTile(
                title: const Text('전체 종목 보기'),
                trailing: _selectedDiscipline == '전체' ? const Icon(Icons.check_rounded, color: Color(0xFF2563EB)) : null,
                onTap: () {
                  setState(() => _selectedDiscipline = '전체');
                  Navigator.pop(context);
                },
              ),
              ListTile(
                leading: const Text('🎿', style: TextStyle(fontSize: 22)),
                title: const Text('스키 (인터스키, 프리스키)'),
                trailing: _selectedDiscipline == '스키' ? const Icon(Icons.check_rounded, color: Color(0xFF2563EB)) : null,
                onTap: () {
                  setState(() => _selectedDiscipline = '스키');
                  Navigator.pop(context);
                },
              ),
              ListTile(
                leading: const Text('🏂', style: TextStyle(fontSize: 22)),
                title: const Text('스노보드 (라이딩, 트릭, 파크)'),
                trailing: _selectedDiscipline == '스노보드' ? const Icon(Icons.check_rounded, color: Color(0xFF2563EB)) : null,
                onTap: () {
                  setState(() => _selectedDiscipline = '스노보드');
                  Navigator.pop(context);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showTimeSlotFilterDialog() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('시간대 선택', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              ...['전체', '주간', '야간', '심야'].map((slot) {
                final isSelected = _selectedTimeSlot == slot;
                return ListTile(
                  title: Text(slot == '전체' ? '전체 시간대' : slot),
                  trailing: isSelected ? const Icon(Icons.check_rounded, color: Color(0xFF2563EB)) : null,
                  onTap: () {
                    setState(() => _selectedTimeSlot = slot);
                    Navigator.pop(context);
                  },
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildResortChip(String shortName, {bool isHomeBadge = false}) {
    final isSelected = _selectedResort == shortName;
    final count = _getPostCountForResort(shortName);

    return FilterChip(
      selected: isSelected,
      showCheckmark: false,
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isHomeBadge) ...[
            const Icon(Icons.star_rounded, size: 14, color: Colors.amber),
            const SizedBox(width: 2),
          ],
          Text(
            isHomeBadge ? '내 베이스 ($shortName)' : shortName,
            style: TextStyle(
              fontSize: 12,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
              color: isSelected ? Colors.white : Colors.black87,
            ),
          ),
          if (count > 0) ...[
            const SizedBox(width: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: isSelected ? Colors.white.withValues(alpha: 0.25) : const Color(0xFF2563EB).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '$count',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: isSelected ? Colors.white : const Color(0xFF2563EB),
                ),
              ),
            ),
          ],
        ],
      ),
      backgroundColor: Colors.grey.shade100,
      selectedColor: const Color(0xFF2563EB),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: isSelected ? const Color(0xFF2563EB) : Colors.grey.shade300,
          width: isSelected ? 1.5 : 1,
        ),
      ),
      onSelected: (_) {
        setState(() {
          _selectedResort = shortName;
        });
      },
    );
  }

  Widget _buildSubFilterChip({
    required String label,
    required bool isSelected,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF2563EB).withValues(alpha: 0.12) : Colors.grey.shade100,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? const Color(0xFF2563EB) : Colors.grey.shade300,
            width: isSelected ? 1.4 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: isSelected ? const Color(0xFF2563EB) : Colors.grey.shade700),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                color: isSelected ? const Color(0xFF2563EB) : Colors.grey.shade800,
              ),
            ),
            const SizedBox(width: 2),
            Icon(Icons.keyboard_arrow_down_rounded, size: 14, color: isSelected ? const Color(0xFF2563EB) : Colors.grey.shade600),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterHeader() {
    final homeResort = gCurrentUser?.homeResort.split(' ')[0] ?? '';
    final hasHomeResort = homeResort.isNotEmpty && kSkiResorts.any((r) => r.shortName == homeResort || r.name.contains(homeResort));

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1행: 검색창이 열려있으면 검색 입력 필드 표시
          if (_isSearchOpen)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
              child: Container(
                height: 40,
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFF2563EB).withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    const SizedBox(width: 10),
                    const Icon(Icons.search_rounded, size: 18, color: Color(0xFF2563EB)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _searchController,
                        autofocus: true,
                        style: const TextStyle(fontSize: 13),
                        decoration: const InputDecoration(
                          hintText: '슬로프(5번, 레인보우), 스타일, 닉네임 검색',
                          hintStyle: TextStyle(fontSize: 12.5, color: Colors.grey),
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: EdgeInsets.symmetric(vertical: 10),
                        ),
                        onChanged: (val) {
                          setState(() {
                            _searchKeyword = val.trim();
                          });
                        },
                      ),
                    ),
                    if (_searchKeyword.isNotEmpty)
                      IconButton(
                        icon: const Icon(Icons.close_rounded, size: 16, color: Colors.grey),
                        onPressed: () {
                          _searchController.clear();
                          setState(() {
                            _searchKeyword = '';
                          });
                        },
                      ),
                    IconButton(
                      icon: const Icon(Icons.arrow_upward_rounded, size: 16, color: Colors.grey),
                      onPressed: () {
                        setState(() {
                          _isSearchOpen = false;
                        });
                      },
                    ),
                  ],
                ),
              ),
            ),

          // 2행: 스키장(베이스) 탭바 가로 스크롤
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              children: [
                _buildResortChip('전체'),
                if (hasHomeResort) ...[
                  const SizedBox(width: 6),
                  _buildResortChip(homeResort, isHomeBadge: true),
                ],
                const SizedBox(width: 6),
                ...kSkiResorts.where((r) => r.shortName != homeResort).map((resort) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: _buildResortChip(resort.shortName),
                  );
                }),
              ],
            ),
          ),

          // 3행: 2차 빠른 필터 옵션 바 (종목 / 모집상태 / 시간대 / 검색버튼 / 초기화버튼)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  // 종목 필터 (전체 / 🎿 스키 / 🏂 스노보드)
                  _buildSubFilterChip(
                    label: _selectedDiscipline == '전체' ? '종목 전체' : _selectedDiscipline == '스키' ? '🎿 스키' : '🏂 스노보드',
                    isSelected: _selectedDiscipline != '전체',
                    icon: Icons.snowboarding_rounded,
                    onTap: _showDisciplineFilterDialog,
                  ),
                  const SizedBox(width: 6),

                  // 모집 중만 보기 토글 칩
                  FilterChip(
                    selected: _onlyRecruiting,
                    showCheckmark: false,
                    avatar: Icon(
                      _onlyRecruiting ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                      size: 14,
                      color: _onlyRecruiting ? Colors.white : Colors.grey.shade600,
                    ),
                    label: const Text('모집 중만', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold)),
                    labelStyle: TextStyle(
                      color: _onlyRecruiting ? Colors.white : Colors.grey.shade800,
                    ),
                    backgroundColor: Colors.grey.shade100,
                    selectedColor: const Color(0xFF16A34A),
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                      side: BorderSide(
                        color: _onlyRecruiting ? Colors.transparent : Colors.grey.shade300,
                      ),
                    ),
                    onSelected: (val) {
                      setState(() {
                        _onlyRecruiting = val;
                      });
                    },
                  ),
                  const SizedBox(width: 6),

                  // 시간대 필터 (전체 / 주간 / 야간 / 심야)
                  _buildSubFilterChip(
                    label: _selectedTimeSlot == '전체' ? '시간대' : _selectedTimeSlot,
                    isSelected: _selectedTimeSlot != '전체',
                    icon: Icons.access_time_rounded,
                    onTap: _showTimeSlotFilterDialog,
                  ),
                  const SizedBox(width: 6),

                  // 검색창 토글 버튼
                  GestureDetector(
                    onTap: () {
                      setState(() {
                        _isSearchOpen = !_isSearchOpen;
                      });
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                      decoration: BoxDecoration(
                        color: _isSearchOpen || _searchKeyword.isNotEmpty
                            ? const Color(0xFF2563EB).withValues(alpha: 0.12)
                            : Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: _isSearchOpen || _searchKeyword.isNotEmpty
                              ? const Color(0xFF2563EB)
                              : Colors.grey.shade300,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.search_rounded,
                            size: 14,
                            color: _isSearchOpen || _searchKeyword.isNotEmpty
                                ? const Color(0xFF2563EB)
                                : Colors.grey.shade700,
                          ),
                          if (_searchKeyword.isNotEmpty) ...[
                            const SizedBox(width: 4),
                            Text(
                              '\'$_searchKeyword\'',
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF2563EB)),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),

                  // 활성 필터 초기화 버튼
                  if (_hasActiveFilter) ...[
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: _resetFilters,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                        decoration: BoxDecoration(
                          color: Colors.red.shade50,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: Colors.red.shade200),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.refresh_rounded, size: 13, color: Colors.red),
                            SizedBox(width: 2),
                            Text('초기화', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.red)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    final hasFilter = _hasActiveFilter;
    final resortName = _selectedResort;

    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      child: Container(
        height: MediaQuery.of(context).size.height * 0.55,
        alignment: Alignment.center,
        padding: const EdgeInsets.all(32.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: const Color(0xFF2563EB).withValues(alpha: 0.08),
                shape: BoxShape.circle,
              ),
              child: Icon(
                hasFilter ? Icons.filter_list_off_rounded : Icons.snowboarding_rounded,
                size: 48,
                color: const Color(0xFF2563EB),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              hasFilter
                  ? (resortName != '전체' ? '\'$resortName\'에 등록된 모집글이 없습니다' : '선택한 조건의 모집글이 없습니다')
                  : '등록된 같이타요 모집글이 없습니다',
              style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold, color: Colors.black87),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              hasFilter
                  ? (resortName != '전체'
                      ? '내가 먼저 \'$resortName\' 슬로프 메이트를 모집해보세요!'
                      : '필터를 변경하거나 첫 번째 모집글을 올려보세요!')
                  : '내가 원하는 스키장과 시간대를 정해\n첫 번째 슬로프 메이트 모집글을 올려보세요!',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: Colors.grey, height: 1.4),
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (hasFilter) ...[
                  OutlinedButton.icon(
                    onPressed: _resetFilters,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.grey.shade800,
                      side: BorderSide(color: Colors.grey.shade400),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    icon: const Icon(Icons.refresh_rounded, size: 16),
                    label: const Text('필터 초기화', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                  ),
                  const SizedBox(width: 8),
                ],
                ElevatedButton.icon(
                  onPressed: () => tryOpenWriteRidePostScreen(
                    context,
                    initialResortName: resortName != '전체' ? resortName : null,
                    onPostCreated: () => setState(() {}),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF2563EB),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(
                    resortName != '전체' ? '\'$resortName\' 첫 글 작성' : '첫 모집글 작성하기',
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<RidePost>>(
      valueListenable: gRidePostsNotifier,
      builder: (context, currentPosts, _) {
        final visiblePosts = currentPosts.where((post) {
          if (post.purpose.contains('랜덤')) return false; // 🚫 4인 랜덤매칭 대화방은 일반 모집글 피드에서 제외
          if (post.isNewbiePost && !widget.includeNewbie) return false; // 뉴비존 글은 '전체'에서만 함께 표시
          if (post.shouldHide) return false;
          if (post.isAuthor || (gCurrentUser != null && post.authorUid == gCurrentUser!.id)) {
            // 내 글은 항상 표시
          } else {
            if (post.authorUid != null && post.authorUid!.isNotEmpty &&
                (gCurrentUser?.isUserBlocked(post.authorUid!, uid: post.authorUid) ?? false)) {
              return false;
            }
            if (!post.isAnonymous && (gCurrentUser?.isUserBlocked(post.authorName) ?? false)) {
              return false;
            }
          }

          // 1. 스키장(베이스) 필터
          if (_selectedResort != '전체') {
            if (!post.resortName.contains(_selectedResort)) {
              return false;
            }
          }

          // 2. 종목 필터 (스키 / 스노보드)
          if (_selectedDiscipline != '전체') {
            if (post.discipline != _selectedDiscipline) {
              return false;
            }
          }

          // 3. 모집 상태 필터 (모집 중만 보기)
          if (_onlyRecruiting && post.isFull) {
            return false;
          }

          // 4. 시간대 필터 (주간, 야간, 심야)
          if (_selectedTimeSlot != '전체') {
            if (!post.timeSlot.contains(_selectedTimeSlot)) {
              return false;
            }
          }

          // 5. 검색어 필터 (제목, 슬로프, 본문, 작성자)
          if (_searchKeyword.isNotEmpty) {
            final q = _searchKeyword.toLowerCase();
            final matchTitle = post.title.toLowerCase().contains(q);
            final matchSlopes = post.slopes.any((s) => s.toLowerCase().contains(q));
            final matchContent = post.content.toLowerCase().contains(q);
            final matchAuthor = post.authorName.toLowerCase().contains(q);
            if (!matchTitle && !matchSlopes && !matchContent && !matchAuthor) {
              return false;
            }
          }

          return true;
        }).toList();

        visiblePosts.sort((a, b) {
          final aTime = a.bumpedAt ?? a.createdAt;
          final bTime = b.bumpedAt ?? b.createdAt;
          return bTime.compareTo(aTime);
        });

        return Scaffold(
          body: Column(
            children: [
              _buildFilterHeader(),
              Expanded(
                child: CustomScrollView(
                  physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
                  slivers: [
                    CupertinoSliverRefreshControl(
                      refreshTriggerPullDistance: 60.0,
                      refreshIndicatorExtent: 45.0,
                      onRefresh: () async {
                        unawaited(HapticFeedback.mediumImpact());
                        final refreshed = await AppFirebaseService.instance.getRidePostsOnce();
                        if (refreshed.isNotEmpty) {
                          gRidePosts = refreshed;
                        }
                        await Future.delayed(const Duration(milliseconds: 300));
                      },
                    ),
                    if (visiblePosts.isEmpty)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: _buildEmptyState(),
                      )
                    else
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        sliver: SliverList(
                          delegate: SliverChildBuilderDelegate(
                            (context, index) {
                              final post = visiblePosts[index];
                              return _buildPostCard(post);
                            },
                            childCount: visiblePosts.length,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            heroTag: widget.includeNewbie ? 'floating_write_button_all' : 'floating_write_button_hub',
            onPressed: () {
              final resort = _selectedResort != '전체' ? _selectedResort : null;
              if (widget.includeNewbie) {
                showWriteTypeSheet(context, initialResortName: resort, onPostCreated: () => setState(() {}));
              } else {
                tryOpenWriteRidePostScreen(context, initialResortName: resort, onPostCreated: () => setState(() {}));
              }
            },
            icon: const Icon(Icons.edit_rounded, size: 19),
            label: Text(widget.includeNewbie ? '모집글 쓰기' : '일반 동행 글쓰기'),
          ),
        );
      },
    );
  }

  Widget _buildPostCard(RidePost post) {
    final pal = context.pal;
    final isNewbie = post.isNewbiePost;
    final card = Card(
      margin: EdgeInsets.only(bottom: isNewbie ? 0 : 12),
      elevation: 0,
      color: pal.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: isNewbie ? pal.acc2 : pal.line, width: isNewbie ? 1.4 : 1),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => RidePostDetailScreen(post: post)),
          ).then((_) => setState(() {}));
        },
        child: Padding(
          padding: const EdgeInsets.all(14.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFF2563EB).withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      post.resortName.split(' ')[0],
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF2563EB)),
                    ),
                  ),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '${post.discipline}(${post.style}) • ${post.skillLevel}',
                        style: TextStyle(fontSize: 11, color: Colors.grey.shade800, fontWeight: FontWeight.w500),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  const SizedBox(width: 5),
                  if (post.isMyPost)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFF2563EB).withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text('내가 쓴 글', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF2563EB))),
                    )
                  else if (post.isJoined)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.green.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text('참여 중', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.green)),
                    ),
                  const SizedBox(width: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                    decoration: BoxDecoration(
                      color: post.isFull ? Colors.red.shade50 : Colors.green.shade50,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: post.isFull ? Colors.red.shade200 : Colors.green.shade200),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.person, size: 10.5, color: post.isFull ? Colors.red.shade700 : Colors.green.shade700),
                        const SizedBox(width: 1.5),
                        Text(
                          '${post.currentMembers}/${post.maxMembers + 1}명',
                          style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: post.isFull ? Colors.red.shade800 : Colors.green.shade800),
                        ),
                      ],
                    ),
                  ),
                  if (!post.isMyPost) ...[
                    const SizedBox(width: 1),
                    PopupMenuButton<String>(
                      icon: const Icon(Icons.more_vert, size: 18, color: Colors.grey),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      itemBuilder: (context) => [
                        const PopupMenuItem(
                          value: 'hide',
                          child: Row(
                            children: [
                              Icon(Icons.visibility_off_outlined, size: 16, color: Colors.black87),
                              SizedBox(width: 8),
                              Text('이 글 피드에서 즉시 숨기기', style: TextStyle(fontSize: 13)),
                            ],
                          ),
                        ),
                        const PopupMenuItem(
                          value: 'report',
                          child: Row(
                            children: [
                              Icon(Icons.flag_outlined, size: 16, color: Colors.orange),
                              SizedBox(width: 8),
                              Text('모집글 신고하기 (24h 검토)', style: TextStyle(fontSize: 13)),
                            ],
                          ),
                        ),
                        const PopupMenuItem(
                          value: 'block',
                          child: Row(
                            children: [
                              Icon(Icons.block_rounded, size: 16, color: Colors.red),
                              SizedBox(width: 8),
                              Text('작성자 차단하기', style: TextStyle(fontSize: 13, color: Colors.red)),
                            ],
                          ),
                        ),
                      ],
                      onSelected: (val) {
                        if (val == 'hide') {
                          setState(() {
                            hideContentPermanently(post.id);
                          });
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              backgroundColor: Color(0xFF1E3A8A),
                              content: Text('게시글이 회원님의 피드에서 즉시 숨김(삭제) 처리되었습니다.'),
                            ),
                          );
                        } else if (val == 'block') {
                          _showBlockUserDialog(post.authorName, targetUid: post.authorUid);
                        } else if (val == 'report') {
                          final currentUserId = gCurrentUser?.id ?? 'me';
                          if (post.reportedUserIds.contains(currentUserId)) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('이미 신고하신 모집글입니다.')),
                            );
                            return;
                          }
                          showReportContentDialog(
                            context: context,
                            targetType: '모집글',
                            targetAuthor: post.authorName,
                            targetUid: post.authorUid,
                            targetId: post.id,
                            contentSnippet: '${post.title}\n${post.content}',
                            currentReportCount: post.reportCount,
                            onReportSuccess: (catId, catName, details) {
                              setState(() {
                                hideContentPermanently(post.id);
                                post.reportCount += 1;
                                post.reportedUserIds.add(currentUserId);
                                if (post.reportCount >= 3) {
                                  post.isBlinded = true;
                                }
                              });
                              AppFirebaseService.instance.submitReport(
                                reporterUid: currentUserId,
                                reporterNickname: gCurrentUser?.nickname ?? '익명',
                                targetUid: post.authorUid,
                                targetNickname: post.authorName,
                                targetType: 'gathering',
                                targetId: post.id,
                                category: catId,
                                categoryName: catName,
                                contentSnippet: '${post.title}\n${post.content}',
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
                ],
              ),
              const SizedBox(height: 10),
              Text(
                post.title,
                style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Text(
                '슬로프: ${post.slopes.join(', ')}',
                style: TextStyle(fontSize: 12.5, color: Colors.blue.shade700, fontWeight: FontWeight.w500),
              ),
              const SizedBox(height: 8),
              if (post.content.isNotEmpty)
                Text(
                  post.content,
                  style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              const SizedBox(height: 10),
              const Divider(height: 1),
              const SizedBox(height: 8),
              Row(
                children: [
                  const Icon(Icons.access_time_rounded, size: 14, color: Colors.grey),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            '${post.dateText} ${post.timeSlot} • ${post.authorName}',
                            style: const TextStyle(fontSize: 12, color: Colors.grey),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (post.isAnonymous) ...[
                          const SizedBox(width: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                            decoration: BoxDecoration(
                              color: const Color(0xFF2563EB).withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Text('익명', style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Color(0xFF2563EB))),
                          ),
                        ],
                      ],
                    ),
                  ),

                  if (post.bumpedAt != null) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                      decoration: BoxDecoration(
                        color: Colors.amber.shade50,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: Colors.amber.shade300),
                      ),
                      child: const Text('⚡ 끌올', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: Color(0xFFB45309))),
                    ),
                    const SizedBox(width: 6),
                  ],
                  const Text('상세보기 >', style: TextStyle(fontSize: 12, color: Color(0xFF2563EB), fontWeight: FontWeight.bold)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (!isNewbie) return card;
    final mode = getNewbieModeInfo(post.newbieMode);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
      decoration: BoxDecoration(color: pal.soft2, borderRadius: BorderRadius.circular(19)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(9, 7, 9, 6),
            child: Row(
              children: [
                Icon(Icons.eco_rounded, size: 14, color: pal.acc2),
                const SizedBox(width: 4),
                Text(
                  '뉴비존 · ${mode.shortLabel}',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: pal.acc2),
                ),
              ],
            ),
          ),
          card,
        ],
      ),
    );
  }
}
