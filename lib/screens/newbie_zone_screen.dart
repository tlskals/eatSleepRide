import 'dart:async';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../main.dart';
import '../services/firebase_service.dart';

// -------------------------------------------------------------
// 🌱 뉴비존 모드 메타데이터 (뉴비끼리 / 일일제자 / 일일스승)
// -------------------------------------------------------------
class NewbieModeInfo {
  final String key; // 'buddy' | 'mentee' | 'mentor'
  final String emoji;
  final String label;
  final String shortLabel;
  final String tagline;
  final Color color;
  final Color bgColor;

  const NewbieModeInfo({
    required this.key,
    required this.emoji,
    required this.label,
    required this.shortLabel,
    required this.tagline,
    required this.color,
    required this.bgColor,
  });
}

const List<NewbieModeInfo> kNewbieModes = [
  NewbieModeInfo(
    key: 'buddy',
    emoji: '🐣',
    label: '뉴비끼리 으쌰으쌰',
    shortLabel: '뉴비끼리',
    tagline: '입문·초급끼리 부담 없이 같이 타며 적응하고 응원해요',
    color: Color(0xFF059669),
    bgColor: Color(0xFFECFDF5),
  ),
  NewbieModeInfo(
    key: 'mentee',
    emoji: '🙋‍♂️',
    label: '일일제자 (도움 요청)',
    shortLabel: '일일제자',
    tagline: '내 실력과 성장 목표를 적으면 숙련자가 1:1 동행 조언해요',
    color: Color(0xFFD97706),
    bgColor: Color(0xFFFFFBEB),
  ),
  NewbieModeInfo(
    key: 'mentor',
    emoji: '🎓',
    label: '일일스승 (알려줄게요)',
    shortLabel: '일일스승',
    tagline: '숙련자가 먼저 초보 1~2분과 같이 타며 무료 조언·격려해요',
    color: Color(0xFF4F46E5),
    bgColor: Color(0xFFEEF2FF),
  ),
];

NewbieModeInfo getNewbieModeInfo(String key) {
  return kNewbieModes.firstWhere(
    (m) => m.key == key,
    orElse: () => kNewbieModes.first,
  );
}

// -------------------------------------------------------------
// 🌱 탭 3: 뉴비존 메인 화면 (초보끼리 · 일일제자 · 일일스승)
// -------------------------------------------------------------
class NewbieZoneScreen extends StatefulWidget {
  final String initialMode;
  final int modeChangeTick;

  const NewbieZoneScreen({
    super.key,
    this.initialMode = 'all',
    this.modeChangeTick = 0,
  });

  @override
  State<NewbieZoneScreen> createState() => _NewbieZoneScreenState();
}

class _NewbieZoneScreenState extends State<NewbieZoneScreen> {
  late String _selectedMode; // 'all', 'buddy', 'mentee', 'mentor'
  String _selectedResort = '전체';
  String _selectedDiscipline = '전체'; // '전체', '스노보드', '스키'
  bool _onlyRecruiting = false;

  @override
  void initState() {
    super.initState();
    _selectedMode = widget.initialMode;
  }

  @override
  void didUpdateWidget(covariant NewbieZoneScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.modeChangeTick != oldWidget.modeChangeTick) {
      setState(() {
        _selectedMode = widget.initialMode;
      });
    }
  }

  bool get _hasActiveFilter =>
      _selectedMode != 'all' ||
      _selectedResort != '전체' ||
      _selectedDiscipline != '전체' ||
      _onlyRecruiting;

  void _resetFilters() {
    setState(() {
      _selectedMode = 'all';
      _selectedResort = '전체';
      _selectedDiscipline = '전체';
      _onlyRecruiting = false;
    });
  }

  bool _isVisibleNewbiePost(RidePost post) {
    if (!post.isNewbiePost) return false;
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
  }

  int _getCountForMode(List<RidePost> allPosts, String modeKey) {
    return allPosts.where((p) {
      if (!_isVisibleNewbiePost(p)) return false;
      if (modeKey == 'all') return true;
      return p.newbieMode == modeKey;
    }).length;
  }

  String _formatDdayBadge(RidePost post) {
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

  void _openWriteNewbiePost({String initialMode = 'buddy'}) {
    if (!ensureUserLoggedIn(context, actionName: '뉴비존 글 작성')) return;
    if (checkUserSanctionAndAlert(context)) return;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => WriteNewbiePostScreen(
          initialMode: initialMode,
          initialResortName: _selectedResort != '전체' ? _selectedResort : null,
        ),
      ),
    ).then((created) {
      if (created == true && mounted) {
        setState(() {});
      }
    });
  }

  void _openModePickerSheet() {
    if (!ensureUserLoggedIn(context, actionName: '뉴비존 글 작성')) return;
    if (checkUserSanctionAndAlert(context)) return;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                '어떤 뉴비존 글을 올리실까요? 🌱',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Colors.black87),
              ),
              const SizedBox(height: 4),
              Text(
                '100% 무료 순수 동행·조언 공간입니다 (유료 강습 · 성별 언급 금지)',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
              ),
              const SizedBox(height: 14),
              ...kNewbieModes.map((mode) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () {
                      Navigator.pop(ctx);
                      _openWriteNewbiePost(initialMode: mode.key);
                    },
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: mode.bgColor,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: mode.color.withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(mode.emoji, style: const TextStyle(fontSize: 22)),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  mode.label,
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                    color: mode.color,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  mode.tagline,
                                  style: TextStyle(fontSize: 12, color: Colors.grey.shade700, height: 1.3),
                                ),
                              ],
                            ),
                          ),
                          Icon(Icons.chevron_right_rounded, color: mode.color),
                        ],
                      ),
                    ),
                  ),
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  void _openMyNewbieChatRoomsModal(List<RidePost> allPosts) {
    final joined = allPosts.where((p) => p.isNewbiePost && p.canAccessChat).toList();
    if (joined.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('참여 중인 뉴비존 대화방이 없습니다. 글을 작성하거나 참여해보세요!')),
      );
      return;
    }

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '내 뉴비존 대화방 💬',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              ...joined.map((post) {
                final info = getNewbieModeInfo(post.newbieMode);
                return ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  leading: CircleAvatar(
                    backgroundColor: info.bgColor,
                    child: Text(info.emoji, style: const TextStyle(fontSize: 18)),
                  ),
                  title: Text(
                    post.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  subtitle: Text(
                    '${post.resortName} · ${post.dateText} · ${post.currentMembers}/${post.maxMembers + 1}명',
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    Navigator.pop(ctx);
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => ChatRoomScreen(post: post)),
                    ).then((_) {
                      if (mounted) setState(() {});
                    });
                  },
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  void _showDeletePostDialog(RidePost post) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('게시글 삭제', style: TextStyle(fontWeight: FontWeight.bold)),
        content: const Text('작성하신 뉴비존 게시글을 삭제하시겠습니까?\n삭제 후에는 복구할 수 없습니다.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('취소', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red.shade600, foregroundColor: Colors.white),
            onPressed: () async {
              Navigator.pop(ctx);
              gRidePosts.removeWhere((p) => p.id == post.id);
              gRidePostsNotifier.value = List.from(gRidePosts);
              if (post.id.isNotEmpty) {
                await AppFirebaseService.instance.deleteRidePost(post.id);
              }
              if (mounted) {
                setState(() {});
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('뉴비존 게시글이 삭제되었습니다.')),
                );
              }
            },
            child: const Text('삭제'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<RidePost>>(
      valueListenable: gRidePostsNotifier,
      builder: (context, allPosts, _) {
        final newbiePosts = allPosts.where((post) {
          if (!_isVisibleNewbiePost(post)) return false;
          if (_selectedMode != 'all' && post.newbieMode != _selectedMode) return false;
          if (_selectedResort != '전체' && !post.resortName.contains(_selectedResort)) return false;
          if (_selectedDiscipline != '전체' && post.discipline != _selectedDiscipline) return false;
          if (_onlyRecruiting && post.isFull) return false;
          return true;
        }).toList();

        newbiePosts.sort((a, b) {
          final aTime = a.bumpedAt ?? a.createdAt;
          final bTime = b.bumpedAt ?? b.createdAt;
          return bTime.compareTo(aTime);
        });

        final joinedNewbieCount = allPosts.where((p) => p.isNewbiePost && p.canAccessChat).length;
        final unreadNewbieCount = allPosts
            .where((p) => p.isNewbiePost && p.canAccessChat)
            .fold<int>(0, (sum, p) => sum + p.unreadCount);

        return Scaffold(
          backgroundColor: const Color(0xFFF8FAFC),
          appBar: AppBar(
            backgroundColor: Colors.white,
            elevation: 0,
            scrolledUnderElevation: 1,
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: const Color(0xFFECFDF5),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.eco_rounded, color: Color(0xFF059669), size: 20),
                ),
                const SizedBox(width: 8),
                const Text(
                  '뉴비존',
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 20,
                    letterSpacing: -0.5,
                    color: Colors.black87,
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFF059669),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text(
                    '일일스승·제자',
                    style: TextStyle(fontSize: 10.5, color: Colors.white, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    IconButton(
                      tooltip: '내 뉴비존 대화방',
                      onPressed: () => _openMyNewbieChatRoomsModal(allPosts),
                      icon: Icon(
                        Icons.forum_outlined,
                        color: joinedNewbieCount > 0 ? const Color(0xFF059669) : Colors.grey.shade700,
                      ),
                    ),
                    if (unreadNewbieCount > 0)
                      Positioned(
                        right: 6,
                        top: 6,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                          decoration: BoxDecoration(
                            color: Colors.red,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '$unreadNewbieCount',
                            style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          body: CustomScrollView(
            physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
            slivers: [
              CupertinoSliverRefreshControl(
                refreshTriggerPullDistance: 60.0,
                refreshIndicatorExtent: 45.0,
                onRefresh: () async {
                  unawaited(HapticFeedback.mediumImpact());
                  final refreshed = await AppFirebaseService.instance.getRidePostsOnce();
                  gRidePosts = refreshed;
                  gRidePostsNotifier.value = List.from(refreshed);
                  if (mounted) setState(() {});
                },
              ),
              SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildHeroBanner(),
                    _buildModeFilterBar(allPosts),
                    _buildResortAndSubFilters(),
                  ],
                ),
              ),
              if (newbiePosts.isEmpty)
                SliverToBoxAdapter(child: _buildEmptyState())
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 96),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) => _buildNewbiePostCard(newbiePosts[index]),
                      childCount: newbiePosts.length,
                    ),
                  ),
                ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            heroTag: 'newbie_zone_fab',
            onPressed: _openModePickerSheet,
            backgroundColor: const Color(0xFF059669),
            foregroundColor: Colors.white,
            elevation: 3,
            icon: const Icon(Icons.edit_rounded, size: 19),
            label: const Text('뉴비존 글쓰기', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
          ),
        );
      },
    );
  }

  Widget _buildHeroBanner() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF047857), Color(0xFF0F766E)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF059669).withValues(alpha: 0.22),
            blurRadius: 12,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  '🌱 초보 환영 · 7일 사전 약속 가능',
                  style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3.5),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  '무료 · 성별언급 금지',
                  style: TextStyle(color: Color(0xFFA7F3D0), fontSize: 10.5, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Text(
            '혼자 넘어지기 무서운 입문자 모여라!\n일일스승 · 일일제자로 함께 성장해요',
            style: TextStyle(
              color: Colors.white,
              fontSize: 16.5,
              fontWeight: FontWeight.w800,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '초보끼리 으쌰으쌰 연습하거나, 숙련자와 함께 타며 따뜻한 조언과 격려를 나눠보세요.',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.88),
              fontSize: 12,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _buildQuickModeBtn(
                  emoji: '🙋‍♂️',
                  label: '도움 요청하기',
                  onTap: () => _openWriteNewbiePost(initialMode: 'mentee'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildQuickModeBtn(
                  emoji: '🎓',
                  label: '일일스승 등록',
                  onTap: () => _openWriteNewbiePost(initialMode: 'mentor'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildQuickModeBtn({
    required String emoji,
    required String label,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(emoji, style: const TextStyle(fontSize: 14)),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF065F46),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildModeFilterBar(List<RidePost> allPosts) {
    final tabs = [
      ('all', '전체', '🌱', const Color(0xFF059669)),
      ('buddy', '뉴비끼리', '🐣', const Color(0xFF059669)),
      ('mentee', '일일제자', '🙋‍♂️', const Color(0xFFD97706)),
      ('mentor', '일일스승', '🎓', const Color(0xFF4F46E5)),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      child: Row(
        children: tabs.map((t) {
          final key = t.$1;
          final label = t.$2;
          final emoji = t.$3;
          final activeColor = t.$4;
          final isSelected = _selectedMode == key;
          final count = _getCountForMode(allPosts, key);

          return Padding(
            padding: const EdgeInsets.only(right: 6),
            child: GestureDetector(
              onTap: () => setState(() => _selectedMode = key),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: isSelected ? activeColor : Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: isSelected ? activeColor : Colors.grey.shade300,
                    width: isSelected ? 1.5 : 1,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(emoji, style: const TextStyle(fontSize: 12.5)),
                    const SizedBox(width: 3.5),
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: isSelected ? Colors.white : Colors.black87,
                      ),
                    ),
                    if (count > 0) ...[
                      const SizedBox(width: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? Colors.white.withValues(alpha: 0.25)
                              : activeColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '$count',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.bold,
                            color: isSelected ? Colors.white : activeColor,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildResortAndSubFilters() {
    final homeResort = gCurrentUser?.homeResort.split(' ')[0] ?? '';
    final hasHome = homeResort.isNotEmpty &&
        kSkiResorts.any((r) => r.shortName == homeResort || r.name.contains(homeResort));

    return Container(
      padding: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 스키장 가로 칩
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              children: [
                _buildSmallChoiceChip(
                  label: '전체 스키장',
                  selected: _selectedResort == '전체',
                  onTap: () => setState(() => _selectedResort = '전체'),
                ),
                if (hasHome)
                  _buildSmallChoiceChip(
                    label: '⭐ $homeResort',
                    selected: _selectedResort == homeResort,
                    onTap: () => setState(() => _selectedResort = homeResort),
                  ),
                ...kSkiResorts
                    .where((r) => r.shortName != homeResort)
                    .map((r) => _buildSmallChoiceChip(
                          label: r.shortName,
                          selected: _selectedResort == r.shortName,
                          onTap: () => setState(() => _selectedResort = r.shortName),
                        )),
              ],
            ),
          ),
          // 종목 + 모집중만
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 2),
            child: Row(
              children: [
                ...['전체', '스노보드', '스키'].map((disc) {
                  final sel = _selectedDiscipline == disc;
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: GestureDetector(
                      onTap: () => setState(() => _selectedDiscipline = disc),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: sel ? const Color(0xFF059669).withValues(alpha: 0.12) : Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: sel ? const Color(0xFF059669) : Colors.grey.shade300,
                          ),
                        ),
                        child: Text(
                          disc == '전체' ? '종목 전체' : (disc == '스노보드' ? '🏂 스노보드' : '🎿 스키'),
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: sel ? FontWeight.bold : FontWeight.w500,
                            color: sel ? const Color(0xFF047857) : Colors.grey.shade700,
                          ),
                        ),
                      ),
                    ),
                  );
                }),
                GestureDetector(
                  onTap: () => setState(() => _onlyRecruiting = !_onlyRecruiting),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: _onlyRecruiting ? const Color(0xFF059669) : Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: _onlyRecruiting ? const Color(0xFF059669) : Colors.grey.shade300,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _onlyRecruiting ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
                          size: 13,
                          color: _onlyRecruiting ? Colors.white : Colors.grey.shade600,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '모집 중만',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: _onlyRecruiting ? Colors.white : Colors.grey.shade700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (_hasActiveFilter) ...[
                  const SizedBox(width: 6),
                  GestureDetector(
                    onTap: _resetFilters,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                      decoration: BoxDecoration(
                        color: Colors.red.shade50,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: Colors.red.shade200),
                      ),
                      child: Text(
                        '초기화',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.red.shade700),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSmallChoiceChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5.5),
          decoration: BoxDecoration(
            color: selected ? const Color(0xFF1E293B) : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: selected ? const Color(0xFF1E293B) : Colors.grey.shade300),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: selected ? FontWeight.bold : FontWeight.w500,
              color: selected ? Colors.white : Colors.grey.shade800,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNewbiePostCard(RidePost post) {
    final mode = getNewbieModeInfo(post.newbieMode);
    final dday = _formatDdayBadge(post);
    final isMentor = post.newbieMode == 'mentor';
    final isMentee = post.newbieMode == 'mentee';

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: mode.color.withValues(alpha: 0.25), width: 1.2),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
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
              // 상단 배지 행 (소형 기기 오버플로우 방어 Wrap + 우측 고정 인원/메뉴)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 5,
                      runSpacing: 5,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                          decoration: BoxDecoration(
                            color: mode.bgColor,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: mode.color.withValues(alpha: 0.35)),
                          ),
                          child: Text(
                            '${mode.emoji} ${mode.shortLabel}',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: mode.color,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7.5, vertical: 3.5),
                          decoration: BoxDecoration(
                            color: const Color(0xFF2563EB).withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            post.resortName.split(' ').first,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF1D4ED8),
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3.5),
                          decoration: BoxDecoration(
                            color: dday == '오늘' ? Colors.red.shade50 : Colors.grey.shade100,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            dday,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.bold,
                              color: dday == '오늘' ? Colors.red.shade700 : Colors.grey.shade700,
                            ),
                          ),
                        ),
                        if (post.isMyPost && post.pendingApplicationCount > 0)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7.5, vertical: 3),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFEF3C7),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: const Color(0xFFF59E0B)),
                            ),
                            child: Text(
                              '📩 신청 ${post.pendingApplicationCount}건',
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFFB45309),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7.5, vertical: 3.5),
                    decoration: BoxDecoration(
                      color: post.isFull ? Colors.grey.shade200 : const Color(0xFFECFDF5),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      post.isFull
                          ? '마감'
                          : '${post.currentMembers}/${post.maxMembers + 1}명',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: post.isFull ? Colors.grey.shade600 : const Color(0xFF059669),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 28,
                    height: 28,
                    child: PopupMenuButton<String>(
                      padding: EdgeInsets.zero,
                      icon: Icon(Icons.more_vert_rounded, size: 18, color: Colors.grey.shade500),
                      onSelected: (val) {
                        if (val == 'delete') {
                          _showDeletePostDialog(post);
                        } else if (val == 'report') {
                          if (!ensureUserLoggedIn(context, actionName: '게시글 신고')) return;
                          showReportContentDialog(
                            context: context,
                            targetType: '모집글',
                            targetAuthor: post.authorName,
                            targetUid: post.authorUid,
                            targetId: post.id,
                            contentSnippet: '${post.title} ${post.content}',
                            currentReportCount: post.reportCount,
                            onReportSuccess: (catId, catName, details) {
                              setState(() {
                                hideContentPermanently(post.id);
                                post.reportCount += 1;
                                if (gCurrentUser != null) {
                                  post.reportedUserIds.add(gCurrentUser!.id);
                                }
                              });
                              if (post.id.isNotEmpty && gCurrentUser != null) {
                                AppFirebaseService.instance.reportRidePost(post.id, gCurrentUser!.id);
                              }
                            },
                          );
                        } else if (val == 'block') {
                          if (!ensureUserLoggedIn(context, actionName: '사용자 차단')) return;
                          final target = (post.authorUid != null && post.authorUid!.isNotEmpty)
                              ? post.authorUid!
                              : post.authorName;
                          gCurrentUser!.blockUser(target);
                          AppFirebaseService.instance.saveUserProfile(gCurrentUser!);
                          setState(() {});
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('\'${post.authorName}\' 님을 차단했습니다.')),
                          );
                        }
                      },
                      itemBuilder: (ctx) => post.isMyPost
                          ? [
                              const PopupMenuItem(
                                value: 'delete',
                                child: Text('게시글 삭제', style: TextStyle(color: Colors.red, fontSize: 13)),
                              ),
                            ]
                          : [
                              const PopupMenuItem(
                                value: 'report',
                                child: Text('신고하기 (유료강습·성별언급 등)', style: TextStyle(fontSize: 13)),
                              ),
                              const PopupMenuItem(
                                value: 'block',
                                child: Text('작성자 차단하기', style: TextStyle(color: Colors.red, fontSize: 13)),
                              ),
                            ],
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
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 10),
              // 실력 & 성장 방향성 / 알려줄 포인트 박스
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(11),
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
                        Text(
                          isMentor ? '🎿 스승 실력' : '📊 현재 실력',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: Colors.grey.shade600,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${post.discipline} · ${post.currentAbility.isNotEmpty ? post.currentAbility : post.skillLevel}',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: Colors.black87,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    if (post.growthGoal.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isMentor ? '💡 조언 가능' : '🎯 성장 목표',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.bold,
                              color: mode.color,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              post.growthGoal,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: Colors.grey.shade800,
                                height: 1.3,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 10),
              // 하단 메타 (일정/시간대 + CTA 힌트)
              Row(
                children: [
                  Icon(Icons.calendar_today_rounded, size: 13, color: Colors.grey.shade500),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      '${post.dateText} · ${post.timeSlot} · ${post.authorName}',
                      style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Text(
                    post.isMyPost
                        ? '내 글 관리 >'
                        : (isMentee
                            ? '일일스승 되어주기 >'
                            : (isMentor ? '일일제자 신청 >' : '같이 참여하기 >')),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: mode.color,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 28, 20, 100),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.grey.shade200),
        ),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: const BoxDecoration(
                color: Color(0xFFECFDF5),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.eco_rounded, size: 42, color: Color(0xFF059669)),
            ),
            const SizedBox(height: 14),
            Text(
              _hasActiveFilter ? '선택한 조건의 뉴비존 글이 아직 없어요' : '아직 등록된 뉴비존 글이 없어요',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.black87),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              '첫 번째 글의 주인공이 되어보세요!\n초보끼리 으쌰으쌰하거나, 일일스승·일일제자로 만날 수 있어요.',
              style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600, height: 1.45),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 18),
            if (_hasActiveFilter) ...[
              OutlinedButton.icon(
                onPressed: _resetFilters,
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text('필터 초기화'),
              ),
              const SizedBox(height: 10),
            ],
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: kNewbieModes.map((m) {
                return ActionChip(
                  avatar: Text(m.emoji, style: const TextStyle(fontSize: 13)),
                  label: Text(
                    m.shortLabel,
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: m.color),
                  ),
                  backgroundColor: m.bgColor,
                  side: BorderSide(color: m.color.withValues(alpha: 0.35)),
                  onPressed: () => _openWriteNewbiePost(initialMode: m.key),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }
}

// -------------------------------------------------------------
// ✍️ 뉴비존 전용 글쓰기 화면 (7일 일정 · 성별/유료강습 차단 · 3모드)
// -------------------------------------------------------------
class WriteNewbiePostScreen extends StatefulWidget {
  final String initialMode; // 'buddy' | 'mentee' | 'mentor'
  final String? initialResortName;

  const WriteNewbiePostScreen({
    super.key,
    this.initialMode = 'buddy',
    this.initialResortName,
  });

  @override
  State<WriteNewbiePostScreen> createState() => _WriteNewbiePostScreenState();
}

class _WriteNewbiePostScreenState extends State<WriteNewbiePostScreen> {
  late String _mode;
  late SkiResort _selectedResort;
  String _discipline = '스노보드';
  int _selectedDayOffset = 0; // 0 = 오늘 ~ 6 = +6일 (총 7일)
  String _timeSlot = '주간 (09~17)';
  String _currentAbility = '';
  final Set<String> _selectedGoals = {};
  int _maxMembers = 1;
  bool _isAnonymous = true;
  bool _agreedFreePolicy = false;
  bool _isSubmitting = false;

  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _contentController = TextEditingController();
  final TextEditingController _customGoalController = TextEditingController();

  static const List<String> _timeSlots = [
    '주간 (09~17)',
    '오후 (13~17)',
    '야간 (18:30~23:00)',
    '심야 (22:00~02:00)',
  ];

  static const List<String> _weekDays = ['월', '화', '수', '목', '금', '토', '일'];

  List<String> get _abilityOptions {
    if (_mode == 'mentor') {
      return _discipline == '스노보드'
          ? ['중급 (3~5년차)', '상급 (6년차+)', '카빙·전향각 가능', '그라운드트릭 가능']
          : ['중급 (3~5년차)', '상급 (6년차+)', '패러렐·카빙 가능', '인터스키 경험'];
    }
    return _discipline == '스노보드'
        ? ['생초보 (첫 방문)', '넘어지기·정지 연습', '낙엽(힐·토) 가능', '초급 슬로프 완주', 'S턴 도전 중']
        : ['생초보 (첫 방문)', '장비 적응·평지', 'A자(플루그) 정지', 'A자 턴(보겐)', '패러렐 도전 중'];
  }

  List<String> get _goalOptions {
    if (_mode == 'mentor') {
      return _discipline == '스노보드'
          ? ['안전하게 넘어지기 & 장비 적응', '낙엽(힐·토) 마스터 돕기', '초급 S턴 연결 코칭', '자세 교정 & 짧은 영상 촬영', '리프트 동승 & 겁 없애기']
          : ['장비 착탈 & 안전한 정지', 'A자(플루그) 감속·턴 돕기', '패러렐 입문 조언', '자세 피드백 & 격려', '초급 슬로프 함께 완주'];
    }
    return _discipline == '스노보드'
        ? ['안전하게 넘어지고 일어서기', '낙엽(힐·토) 안정적으로 타기', '낙엽 탈출 & 첫 S턴 연결', '혼자 리프트 타기 적응', '자세 조언 & 짧은 영상 찍기', '초급 슬로프 같이 완주하기']
        : ['장비 적응 & 안전하게 멈추기', 'A자(플루그) 턴 안정화', '패러렐 턴 도전해보기', '혼자 리프트 타기 적응', '자세 피드백 & 격려 받기', '초급 슬로프 같이 완주하기'];
  }

  List<String> get _titleTemplates {
    final r = _selectedResort.shortName;
    if (_mode == 'mentor') {
      return [
        '$r $_discipline 낙엽/기본기 무료로 같이 봐드릴 일일제자 구해요!',
        '혼자 타기 심심해서 초보분 같이 타며 조언·격려해드릴게요',
      ];
    } else if (_mode == 'mentee') {
      return [
        '$r $_discipline 입문인데 낙엽 탈출 도와주실 일일스승님 구해요!',
        '첫 스키장이라 막막한데 같이 타며 조언해주실 분 계실까요?',
      ];
    }
    return [
      '$r 초보끼리 부담 없이 같이 넘어지며 연습하실 분!',
      '$_discipline 입문자끼리 으쌰으쌰 초급 완주 도전해요!',
    ];
  }

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
    _selectedResort = kSkiResorts.firstWhere(
      (r) =>
          widget.initialResortName != null &&
          (r.shortName == widget.initialResortName || r.name.contains(widget.initialResortName!)),
      orElse: () {
        final home = gCurrentUser?.homeResort ?? '';
        return kSkiResorts.firstWhere(
          (r) => home.isNotEmpty && (r.name.contains(home) || home.contains(r.shortName)),
          orElse: () => kSkiResorts.first,
        );
      },
    );
    _syncDefaultsForMode();
  }

  void _syncDefaultsForMode() {
    _currentAbility = _abilityOptions.first;
    _selectedGoals.clear();
    if (_mode == 'mentee') {
      _maxMembers = 1; // 1:1
    } else if (_mode == 'mentor') {
      _maxMembers = 1; // 기본 1:1 (최대 2명 선택 가능)
    } else {
      _maxMembers = 2; // 뉴비끼리 기본 3인 (본인+2)
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _contentController.dispose();
    _customGoalController.dispose();
    super.dispose();
  }

  DateTime get _selectedDate {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day).add(Duration(days: _selectedDayOffset));
  }

  String _formatDateText(DateTime dt, int offset) {
    final wd = _weekDays[(dt.weekday - 1) % 7];
    final prefix = offset == 0 ? '오늘 ' : (offset == 1 ? '내일 ' : '');
    return '$prefix${dt.month}월 ${dt.day}일($wd)';
  }

  Future<void> _submitPost() async {
    if (_isSubmitting) return;
    if (!ensureUserLoggedIn(context, actionName: '뉴비존 글 등록')) return;
    if (checkUserSanctionAndAlert(context)) return;

    final title = _titleController.text.trim();
    final content = _contentController.text.trim();
    final customGoal = _customGoalController.text.trim();

    if (title.isEmpty) {
      _showAlert('제목을 입력해 주세요. (추천 예시를 눌러 바로 채울 수도 있어요!)');
      return;
    }

    final goalsList = <String>[..._selectedGoals];
    if (customGoal.isNotEmpty) goalsList.add(customGoal);
    if (goalsList.isEmpty) {
      _showAlert(_mode == 'mentor'
          ? '알려줄 수 있는 포인트를 1개 이상 선택하거나 입력해 주세요.'
          : '성장하고 싶은 방향성을 1개 이상 선택하거나 입력해 주세요.');
      return;
    }

    if (!_agreedFreePolicy) {
      _showAlert('무료 순수 동행 및 성별 언급 금지 정책에 동의해 주세요.');
      return;
    }

    // 🛡️ 성별 언급 + 비속어 + 유료 강습 + 외부연락처 통합 검증
    final combinedText = '$title $content $customGoal';
    final filterError = ContentFilterService.validate(combinedText);
    if (filterError != null) {
      _showAlert(filterError);
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      final modeInfo = getNewbieModeInfo(_mode);
      final targetDt = _selectedDate;
      final dateText = _formatDateText(targetDt, _selectedDayOffset);
      final authorName = _isAnonymous
          ? '익명의라이더 A'
          : (gCurrentUser?.nickname.isNotEmpty == true ? gCurrentUser!.nickname : '라이더');
      final authorUid = gCurrentUser?.id ?? '';

      final newPost = RidePost(
        id: 'post_${DateTime.now().millisecondsSinceEpoch}',
        authorUid: authorUid,
        title: title,
        content: content.isNotEmpty
            ? content
            : '${modeInfo.emoji} ${modeInfo.label}\n• ${_mode == 'mentor' ? '스승 실력' : '현재 실력'}: $_currentAbility\n• ${_mode == 'mentor' ? '조언 가능' : '성장 목표'}: ${goalsList.join(', ')}',
        resortName: _selectedResort.name,
        slopes: const ['초급 슬로프 위주'],
        discipline: _discipline,
        style: _mode == 'mentor' ? '일일스승 조언' : (_mode == 'mentee' ? '일일제자 입문' : '뉴비 연습'),
        skillLevel: _mode == 'mentor' ? '중·상급' : '입문/초급',
        purpose: modeInfo.label,
        dateText: dateText,
        timeSlot: _timeSlot,
        maxMembers: _maxMembers,
        currentMembers: 1,
        authorName: authorName,
        participantNames: [authorName],
        participantUids: authorUid.isNotEmpty ? [authorUid] : [],
        isJoined: true,
        isAuthor: true,
        isAnonymous: _isAnonymous,
        chatMessages: [],
        createdAt: DateTime.now(),
        isNewbiePost: true,
        newbieMode: _mode,
        currentAbility: _currentAbility,
        growthGoal: goalsList.join(' · '),
        targetDate: targetDt,
      );

      await AppFirebaseService.instance.createRidePost(newPost);

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: modeInfo.color,
          content: Text('${modeInfo.emoji} 뉴비존 글이 등록되었습니다! (+50P 적립)'),
        ),
      );
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        _showAlert('글 등록 중 오류가 발생했습니다. 잠시 후 다시 시도해 주세요.');
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _showAlert(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: Colors.red.shade700,
        content: Text(msg),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final modeInfo = getNewbieModeInfo(_mode);
    final isMentor = _mode == 'mentor';
    final isMentee = _mode == 'mentee';

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 1,
        title: const Text('뉴비존 글쓰기', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12, top: 8, bottom: 8),
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: modeInfo.color,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                padding: const EdgeInsets.symmetric(horizontal: 18),
              ),
              onPressed: _isSubmitting ? null : _submitPost,
              child: _isSubmitting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Text('등록', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 40),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 🛡️ 안전 & 성별/유료강습 차단 배너
            Container(
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFFECACA)),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.shield_rounded, color: Color(0xFFDC2626), size: 17),
                      SizedBox(width: 6),
                      Text(
                        '뉴비존 안전 운영 수칙 (필독)',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF991B1B)),
                      ),
                    ],
                  ),
                  SizedBox(height: 5),
                  Text(
                    '• 100% 무료 순수 동행·조언 공간입니다. (유료 강습·금전·대가 요구 시 영구 정지)\n'
                    '• 건전한 라이딩 문화를 위해 성별 언급(남성/여성/남자/여자 등)은 자동 차단됩니다.\n'
                    '• 만 19세(18+) 이상 성인 전용이며, 부적절한 글은 즉시 신고·숨김 처리됩니다.',
                    style: TextStyle(fontSize: 11.5, color: Color(0xFF7F1D1D), height: 1.45),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),

            // 1. 모드 선택
            _buildSectionTitle('1. 참여 유형 선택'),
            const SizedBox(height: 8),
            Row(
              children: kNewbieModes.map((m) {
                final sel = _mode == m.key;
                return Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(right: m.key == 'mentor' ? 0 : 8),
                    child: GestureDetector(
                      onTap: () {
                        setState(() {
                          _mode = m.key;
                          _syncDefaultsForMode();
                        });
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
                        decoration: BoxDecoration(
                          color: sel ? m.bgColor : Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: sel ? m.color : Colors.grey.shade300,
                            width: sel ? 1.8 : 1,
                          ),
                        ),
                        child: Column(
                          children: [
                            Text(m.emoji, style: const TextStyle(fontSize: 22)),
                            const SizedBox(height: 4),
                            Text(
                              m.shortLabel,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                color: sel ? m.color : Colors.black87,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 6),
            Text(
              modeInfo.tagline,
              style: TextStyle(fontSize: 12, color: modeInfo.color, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 18),

            // 2. 스키장 선택
            _buildSectionTitle('2. 스키장 선택'),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey.shade300),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<SkiResort>(
                  isExpanded: true,
                  value: _selectedResort,
                  items: kSkiResorts.map((r) {
                    return DropdownMenuItem(
                      value: r,
                      child: Text('${r.name} (${r.region})', style: const TextStyle(fontSize: 14)),
                    );
                  }).toList(),
                  onChanged: (val) {
                    if (val != null) setState(() => _selectedResort = val);
                  },
                ),
              ),
            ),
            const SizedBox(height: 18),

            // 3. 일정 (오늘 ~ 7일) & 시간대
            _buildSectionTitle('3. 예정 일정 (오늘 ~ 7일 이내) & 시간대'),
            const SizedBox(height: 8),
            SizedBox(
              height: 58,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: 7,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, idx) {
                  final now = DateTime.now();
                  final dt = DateTime(now.year, now.month, now.day).add(Duration(days: idx));
                  final wd = _weekDays[(dt.weekday - 1) % 7];
                  final sel = _selectedDayOffset == idx;
                  final topLabel = idx == 0 ? '오늘' : (idx == 1 ? '내일' : '$wd요일');
                  return GestureDetector(
                    onTap: () => setState(() => _selectedDayOffset = idx),
                    child: Container(
                      width: 72,
                      decoration: BoxDecoration(
                        color: sel ? modeInfo.color : Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: sel ? modeInfo.color : Colors.grey.shade300,
                          width: sel ? 1.5 : 1,
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            topLabel,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: sel ? Colors.white.withValues(alpha: 0.9) : Colors.grey.shade600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${dt.month}/${dt.day}',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: sel ? Colors.white : Colors.black87,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _timeSlots.map((slot) {
                final sel = _timeSlot == slot;
                return ChoiceChip(
                  label: Text(slot, style: TextStyle(fontSize: 12, fontWeight: sel ? FontWeight.bold : FontWeight.w500)),
                  selected: sel,
                  selectedColor: modeInfo.bgColor,
                  side: BorderSide(color: sel ? modeInfo.color : Colors.grey.shade300),
                  labelStyle: TextStyle(color: sel ? modeInfo.color : Colors.black87),
                  onSelected: (_) => setState(() => _timeSlot = slot),
                );
              }).toList(),
            ),
            const SizedBox(height: 18),

            // 4. 종목 & 현재 실력(또는 스승 실력)
            _buildSectionTitle(isMentor ? '4. 종목 & 스승 경력/실력' : '4. 종목 & 나의 현재 실력'),
            const SizedBox(height: 8),
            Row(
              children: ['스노보드', '스키'].map((disc) {
                final sel = _discipline == disc;
                return Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(right: disc == '스노보드' ? 8 : 0),
                    child: GestureDetector(
                      onTap: () {
                        setState(() {
                          _discipline = disc;
                          _currentAbility = _abilityOptions.first;
                          _selectedGoals.clear();
                        });
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        decoration: BoxDecoration(
                          color: sel ? modeInfo.bgColor : Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: sel ? modeInfo.color : Colors.grey.shade300,
                            width: sel ? 1.6 : 1,
                          ),
                        ),
                        child: Center(
                          child: Text(
                            disc == '스노보드' ? '🏂 스노보드' : '🎿 스키',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.bold,
                              color: sel ? modeInfo.color : Colors.black87,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _abilityOptions.map((opt) {
                final sel = _currentAbility == opt;
                return ChoiceChip(
                  label: Text(opt, style: const TextStyle(fontSize: 12)),
                  selected: sel,
                  selectedColor: modeInfo.bgColor,
                  side: BorderSide(color: sel ? modeInfo.color : Colors.grey.shade300),
                  labelStyle: TextStyle(
                    fontWeight: sel ? FontWeight.bold : FontWeight.w500,
                    color: sel ? modeInfo.color : Colors.black87,
                  ),
                  onSelected: (_) => setState(() => _currentAbility = opt),
                );
              }).toList(),
            ),
            const SizedBox(height: 18),

            // 5. 성장 방향성 / 알려줄 수 있는 포인트
            _buildSectionTitle(isMentor ? '5. 함께 타며 조언 가능한 포인트 (복수 선택)' : '5. 성장하고 싶은 방향성 (복수 선택)'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _goalOptions.map((goal) {
                final sel = _selectedGoals.contains(goal);
                return FilterChip(
                  label: Text(goal, style: const TextStyle(fontSize: 12)),
                  selected: sel,
                  selectedColor: modeInfo.bgColor,
                  checkmarkColor: modeInfo.color,
                  side: BorderSide(color: sel ? modeInfo.color : Colors.grey.shade300),
                  labelStyle: TextStyle(
                    fontWeight: sel ? FontWeight.bold : FontWeight.w500,
                    color: sel ? modeInfo.color : Colors.black87,
                  ),
                  onSelected: (v) {
                    setState(() {
                      if (v) {
                        _selectedGoals.add(goal);
                      } else {
                        _selectedGoals.remove(goal);
                      }
                    });
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _customGoalController,
              decoration: InputDecoration(
                hintText: isMentor
                    ? '직접 추가할 조언 포인트가 있다면 입력하세요 (선택)'
                    : '직접 추가할 성장 목표가 있다면 입력하세요 (예: 토엣지 감 잡기)',
                hintStyle: TextStyle(fontSize: 12.5, color: Colors.grey.shade400),
                filled: true,
                fillColor: Colors.white,
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: Colors.grey.shade300),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: Colors.grey.shade300),
                ),
              ),
            ),
            const SizedBox(height: 18),

            // 6. 모집 인원
            _buildSectionTitle(isMentee ? '6. 모집 인원 (1:1 일일스승)' : '6. 모집 인원 (본인 제외)'),
            const SizedBox(height: 8),
            if (isMentee)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                decoration: BoxDecoration(
                  color: modeInfo.bgColor,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: modeInfo.color.withValues(alpha: 0.35)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.person_add_alt_1_rounded, size: 18, color: modeInfo.color),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '일일스승 1분과 1:1로 편안하게 함께 탑니다 (총 2명)',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: modeInfo.color),
                      ),
                    ),
                  ],
                ),
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: (isMentor ? [1, 2] : [1, 2, 3]).map((cnt) {
                  final sel = _maxMembers == cnt;
                  return ChoiceChip(
                    label: Text('$cnt명 (총 ${cnt + 1}명)', style: const TextStyle(fontSize: 12.5)),
                    selected: sel,
                    selectedColor: modeInfo.bgColor,
                    side: BorderSide(color: sel ? modeInfo.color : Colors.grey.shade300),
                    labelStyle: TextStyle(
                      fontWeight: sel ? FontWeight.bold : FontWeight.w500,
                      color: sel ? modeInfo.color : Colors.black87,
                    ),
                    onSelected: (_) => setState(() => _maxMembers = cnt),
                  );
                }).toList(),
              ),
            const SizedBox(height: 18),

            // 7. 제목 & 상세 설명 + 원터치 추천 제목
            _buildSectionTitle('7. 제목 & 소개글'),
            const SizedBox(height: 6),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: _titleTemplates.map((tpl) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => setState(() => _titleController.text = tpl),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.grey.shade300),
                      ),
                      child: Text(
                        '✨ $tpl',
                        style: const TextStyle(fontSize: 11.5, color: Color(0xFF334155), fontWeight: FontWeight.w500),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _titleController,
              maxLength: 45,
              decoration: InputDecoration(
                hintText: '제목을 입력해 주세요 (성별 언급 금지)',
                filled: true,
                fillColor: Colors.white,
                counterText: '',
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: Colors.grey.shade300),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: Colors.grey.shade300),
                ),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _contentController,
              maxLines: 4,
              maxLength: 300,
              decoration: InputDecoration(
                hintText: isMentor
                    ? '어떤 스타일로 함께 타며 조언해 줄 수 있는지 편하게 적어주세요.\n(구체적인 만남 위치/착장은 대화방에서 조율합니다)'
                    : '현재 어떤 부분이 어려운지, 어떤 느낌으로 함께 타고 싶은지 편하게 적어주세요.\n(성별 언급·외부 연락처 기재는 제한됩니다)',
                hintStyle: TextStyle(fontSize: 12.5, color: Colors.grey.shade400),
                filled: true,
                fillColor: Colors.white,
                contentPadding: const EdgeInsets.all(14),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: Colors.grey.shade300),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: Colors.grey.shade300),
                ),
              ),
            ),
            const SizedBox(height: 12),

            // 8. 익명 모드 + 필수 안전 정책 동의
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Row(
                children: [
                  const Icon(Icons.shield_outlined, color: Color(0xFF2563EB), size: 20),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('익명 모드로 등록', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold)),
                        Text(
                          '닉네임 대신 익명의라이더 A로 표시됩니다 (신고·차단 정상 작동)',
                          style: TextStyle(fontSize: 11, color: Colors.grey),
                        ),
                      ],
                    ),
                  ),
                  CupertinoSwitch(
                    value: _isAnonymous,
                    activeTrackColor: const Color(0xFF2563EB),
                    onChanged: (v) => setState(() => _isAnonymous = v),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => setState(() => _agreedFreePolicy = !_agreedFreePolicy),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                decoration: BoxDecoration(
                  color: _agreedFreePolicy ? const Color(0xFFECFDF5) : Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _agreedFreePolicy ? const Color(0xFF059669) : Colors.grey.shade300,
                    width: _agreedFreePolicy ? 1.5 : 1,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      _agreedFreePolicy ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
                      color: _agreedFreePolicy ? const Color(0xFF059669) : Colors.grey.shade500,
                    ),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        '[필수] 100% 무료 순수 동행·조언이며, 유료 강습·금전 요구 및 성별 언급을 하지 않겠습니다.',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, height: 1.35),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: modeInfo.color,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: _isSubmitting ? null : _submitPost,
                child: Text(
                  '${modeInfo.emoji} ${modeInfo.label} 등록하기',
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionTitle(String text) {
    return Text(
      text,
      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Colors.black87),
    );
  }
}

// -------------------------------------------------------------
// 📩 뉴비존 참여 신청서 작성 바텀시트 (신청자 -> 작성자 검토 후 수락)
// -------------------------------------------------------------
Future<bool> showNewbieApplicationSheet({
  required BuildContext context,
  required RidePost post,
}) async {
  if (!ensureUserLoggedIn(context, actionName: '참여 신청서 작성')) return false;
  if (checkUserSanctionAndAlert(context)) return false;

  final mode = getNewbieModeInfo(post.newbieMode);
  // 일일제자(mentee) 글에는 숙련자가 스승으로 지원, 일일스승(mentor)/뉴비끼리(buddy) 글에는 초보가 지원
  final bool applicantIsMentor = post.newbieMode == 'mentee';

  String discipline = post.discipline == '스키' ? '스키' : '스노보드';
  List<String> getAbilities(String disc) {
    if (applicantIsMentor) {
      return disc == '스노보드'
          ? ['중급 (3~5년차)', '상급 (6년차+)', '카빙·전향각 가능', '그라운드트릭 가능']
          : ['중급 (3~5년차)', '상급 (6년차+)', '패러렐·카빙 가능', '인터스키 경험'];
    }
    return disc == '스노보드'
        ? ['생초보 (첫 방문)', '넘어지기·정지 연습', '낙엽(힐·토) 가능', '초급 슬로프 완주', 'S턴 도전 중']
        : ['생초보 (첫 방문)', '장비 적응·평지', 'A자(플루그) 정지', 'A자 턴(보겐)', '패러렐 도전 중'];
  }

  String selectedAbility = getAbilities(discipline).first;
  final messageController = TextEditingController();
  bool isSubmitting = false;
  String? errorText;

  final result = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) {
      return StatefulBuilder(
        builder: (context, setModalState) {
          final abilities = getAbilities(discipline);
          return Padding(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 14,
              bottom: MediaQuery.of(context).viewInsets.bottom + 24,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 38,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.grey.shade300,
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: mode.bgColor,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '${mode.emoji} ${applicantIsMentor ? '일일스승 신청서' : (post.newbieMode == 'mentor' ? '일일제자 신청서' : '뉴비끼리 참여 신청서')}',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: mode.color),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    applicantIsMentor
                        ? '어떻게 도와줄 수 있는지 간단히 적어주세요'
                        : '현재 실력과 원하는 방향성을 간단히 적어주세요',
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Colors.black87),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '글 작성자가 신청서를 확인한 뒤 수락하면 전용 대화방이 열립니다.',
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                  ),
                  const SizedBox(height: 14),

                  // 1. 종목
                  const Text('종목', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  Row(
                    children: ['스노보드', '스키'].map((disc) {
                      final sel = discipline == disc;
                      return Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(right: disc == '스노보드' ? 8 : 0),
                          child: GestureDetector(
                            onTap: () {
                              setModalState(() {
                                discipline = disc;
                                selectedAbility = getAbilities(disc).first;
                              });
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 9),
                              decoration: BoxDecoration(
                                color: sel ? mode.bgColor : Colors.grey.shade50,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: sel ? mode.color : Colors.grey.shade300,
                                  width: sel ? 1.5 : 1,
                                ),
                              ),
                              child: Center(
                                child: Text(
                                  disc == '스노보드' ? '🏂 스노보드' : '🎿 스키',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                    color: sel ? mode.color : Colors.black87,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 14),

                  // 2. 실력/경력
                  Text(
                    applicantIsMentor ? '나의 라이딩 경력/실력' : '나의 현재 실력',
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: abilities.map((ab) {
                      final sel = selectedAbility == ab;
                      return ChoiceChip(
                        label: Text(ab, style: const TextStyle(fontSize: 12)),
                        selected: sel,
                        selectedColor: mode.bgColor,
                        side: BorderSide(color: sel ? mode.color : Colors.grey.shade300),
                        labelStyle: TextStyle(
                          fontWeight: sel ? FontWeight.bold : FontWeight.w500,
                          color: sel ? mode.color : Colors.black87,
                        ),
                        onSelected: (_) => setModalState(() => selectedAbility = ab),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 14),

                  // 3. 방향성 / 한마디
                  Text(
                    applicantIsMentor ? '조언 가능한 방향성 & 한마디 (필수)' : '원하는 방향성 & 한마디 (필수)',
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: messageController,
                    maxLines: 3,
                    maxLength: 200,
                    decoration: InputDecoration(
                      hintText: applicantIsMentor
                          ? '예: 보드 5년차입니다! 낙엽 안정화랑 첫 S턴까지 천천히 같이 타며 봐드릴 수 있어요.'
                          : '예: 낙엽(힐사이드)은 되는데 토사이드랑 턴 연결이 무서워요. 천천히 같이 연습하고 싶습니다!',
                      hintStyle: TextStyle(fontSize: 12, color: Colors.grey.shade400),
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      contentPadding: const EdgeInsets.all(12),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: Colors.grey.shade300),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: Colors.grey.shade300),
                      ),
                    ),
                  ),
                  if (errorText != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      errorText!,
                      style: TextStyle(fontSize: 12, color: Colors.red.shade700, fontWeight: FontWeight.w600),
                    ),
                  ],
                  const SizedBox(height: 6),
                  Text(
                    '• 순수 무료 동행·조언 전용 (유료 강습·금전 요구 및 성별 언급 자동 차단)',
                    style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: mode.color,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: isSubmitting
                          ? null
                          : () async {
                              final msg = messageController.text.trim();
                              if (msg.length < 5) {
                                setModalState(() {
                                  errorText = '작성자가 판단할 수 있도록 5자 이상 간단히 적어주세요.';
                                });
                                return;
                              }
                              final filterErr = ContentFilterService.validate(msg);
                              if (filterErr != null) {
                                setModalState(() => errorText = filterErr);
                                return;
                              }
                              setModalState(() {
                                errorText = null;
                                isSubmitting = true;
                              });
                              try {
                                final uid = gCurrentUser?.id ?? '';
                                final name = (gCurrentUser?.nickname.isNotEmpty == true)
                                    ? gCurrentUser!.nickname
                                    : '라이더';
                                await AppFirebaseService.instance.submitNewbieApplication(
                                  postId: post.id,
                                  applicantUid: uid,
                                  applicantName: name,
                                  discipline: discipline,
                                  ability: selectedAbility,
                                  message: msg,
                                );
                                if (ctx.mounted) Navigator.pop(ctx, true);
                              } catch (e) {
                                setModalState(() {
                                  isSubmitting = false;
                                  errorText = '신청서 전송 중 오류가 발생했습니다. 다시 시도해 주세요.';
                                });
                              }
                            },
                      child: isSubmitting
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Text('신청서 보내기', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );

  messageController.dispose();
  return result == true;
}

// -------------------------------------------------------------
// 📋 상세 화면 내 신청서 검토 섹션 (작성자: 수락/거절, 신청자: 내 신청 상태)
// -------------------------------------------------------------
class NewbieApplicationsSection extends StatelessWidget {
  final RidePost post;
  final VoidCallback onStateChanged;

  const NewbieApplicationsSection({
    super.key,
    required this.post,
    required this.onStateChanged,
  });

  @override
  Widget build(BuildContext context) {
    final myUid = gCurrentUser?.id ?? '';
    final mode = getNewbieModeInfo(post.newbieMode);

    return StreamBuilder<List<NewbieApplication>>(
      stream: AppFirebaseService.instance.streamNewbieApplications(post.id),
      builder: (context, snapshot) {
        final apps = snapshot.data ?? [];

        // 1. 글 작성자 화면: 들어온 신청서 목록 + 수락/거절 UI (차단한 신청자는 자동 숨김)
        if (post.isMyPost) {
          final visibleApps = apps.where((a) {
            return !(gCurrentUser?.isUserBlocked(a.applicantUid, uid: a.applicantUid) ?? false);
          }).toList();
          final pendingApps = visibleApps.where((a) => a.status == 'pending').toList();
          final processedApps = visibleApps.where((a) => a.status != 'pending').toList();

          return Container(
            width: double.infinity,
            margin: const EdgeInsets.only(top: 18),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: pendingApps.isNotEmpty
                    ? mode.color.withValues(alpha: 0.45)
                    : Colors.grey.shade200,
                width: pendingApps.isNotEmpty ? 1.5 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.mark_email_unread_outlined, size: 18, color: mode.color),
                    const SizedBox(width: 6),
                    const Text(
                      '들어온 참여 신청서',
                      style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: pendingApps.isNotEmpty ? const Color(0xFFFEF3C7) : Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '대기 ${pendingApps.length}건',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: pendingApps.isNotEmpty ? const Color(0xFFB45309) : Colors.grey.shade600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '신청자의 실력과 방향성을 직접 확인한 뒤 수락하면 전용 대화방에 초대됩니다.',
                  style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
                ),
                const SizedBox(height: 12),
                if (visibleApps.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '아직 도착한 신청서가 없습니다.\n신청서가 오면 여기에서 실력과 방향성을 보고 수락할 수 있어요.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: Colors.grey.shade600, height: 1.4),
                    ),
                  )
                else ...[
                  ...pendingApps.map((app) => _buildAuthorAppCard(context, app, mode)),
                  if (processedApps.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      '처리된 신청 (${processedApps.length}건)',
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Colors.grey.shade600),
                    ),
                    const SizedBox(height: 6),
                    ...processedApps.map((app) => _buildAuthorAppCard(context, app, mode)),
                  ],
                ],
              ],
            ),
          );
        }

        // 2. 신청자(비작성자) 화면: 본인의 신청서 상태 표시
        if (myUid.isEmpty) return const SizedBox.shrink();
        final myApps = apps.where((a) => a.applicantUid == myUid).toList();
        if (myApps.isEmpty) return const SizedBox.shrink();
        final myApp = myApps.first;

        if (myApp.status == 'accepted') {
          return const SizedBox.shrink(); // 이미 수락되어 대화방 열기 안내가 표시됨
        }

        final isPending = myApp.status == 'pending';
        final isFullWhilePending = isPending && post.isFull;
        return Container(
          width: double.infinity,
          margin: const EdgeInsets.only(top: 16),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: (isPending && !isFullWhilePending) ? const Color(0xFFFFFBEB) : Colors.grey.shade100,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: (isPending && !isFullWhilePending) ? const Color(0xFFFCD34D) : Colors.grey.shade300,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    (isPending && !isFullWhilePending) ? Icons.hourglass_top_rounded : Icons.info_outline_rounded,
                    size: 18,
                    color: (isPending && !isFullWhilePending) ? const Color(0xFFD97706) : Colors.grey.shade600,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      isFullWhilePending
                          ? '모집 정원이 마감되었습니다'
                          : (isPending
                              ? '작성자가 신청서를 검토 중입니다'
                              : '아쉽게도 이번 동행은 성사되지 않았습니다'),
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                        color: (isPending && !isFullWhilePending) ? const Color(0xFF92400E) : Colors.grey.shade800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '• 내 신청 정보: ${myApp.discipline} · ${myApp.ability}\n• 보낸 메시지: "${myApp.message}"',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade700, height: 1.4),
              ),
              if (isPending) ...[
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.red.shade600,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    ),
                    onPressed: () async {
                      await AppFirebaseService.instance.cancelNewbieApplication(
                        postId: post.id,
                        applicantUid: myUid,
                      );
                      onStateChanged();
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('참여 신청을 취소했습니다.')),
                        );
                      }
                    },
                    child: const Text('신청 취소하기', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildAuthorAppCard(BuildContext context, NewbieApplication app, NewbieModeInfo mode) {
    final isPending = app.status == 'pending';
    final isAccepted = app.status == 'accepted';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isPending ? const Color(0xFFF8FAFC) : Colors.grey.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isPending
              ? mode.color.withValues(alpha: 0.3)
              : (isAccepted ? Colors.green.shade200 : Colors.grey.shade200),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 15,
                backgroundColor: mode.bgColor,
                child: Icon(Icons.person_rounded, size: 17, color: mode.color),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      post.isAnonymous ? '신청 라이더' : app.applicantName,
                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold),
                    ),
                    Text(
                      '${app.discipline} · ${app.ability}',
                      style: TextStyle(fontSize: 11.5, color: mode.color, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
              if (!isPending)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: isAccepted ? Colors.green.shade50 : Colors.grey.shade200,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    isAccepted ? '✅ 수락됨' : '거절됨',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: isAccepted ? Colors.green.shade700 : Colors.grey.shade600,
                    ),
                  ),
                ),
              SizedBox(
                width: 28,
                height: 28,
                child: PopupMenuButton<String>(
                  padding: EdgeInsets.zero,
                  icon: Icon(Icons.more_vert_rounded, size: 17, color: Colors.grey.shade500),
                  onSelected: (val) {
                    if (val == 'report') {
                      showReportContentDialog(
                        context: context,
                        targetType: '참가자',
                        targetAuthor: app.applicantName,
                        targetUid: app.applicantUid,
                        targetId: '${post.id}_${app.applicantUid}',
                        contentSnippet: app.message,
                        onReportSuccess: (catId, catName, details) async {
                          await AppFirebaseService.instance.rejectNewbieApplication(
                            postId: post.id,
                            applicantUid: app.applicantUid,
                          );
                          gCurrentUser?.blockUser(app.applicantUid);
                          if (gCurrentUser != null) {
                            await AppFirebaseService.instance.saveUserProfile(gCurrentUser!);
                          }
                          onStateChanged();
                        },
                      );
                    } else if (val == 'block') {
                      if (gCurrentUser != null) {
                        gCurrentUser!.blockUser(app.applicantUid);
                        AppFirebaseService.instance.saveUserProfile(gCurrentUser!);
                        AppFirebaseService.instance.rejectNewbieApplication(
                          postId: post.id,
                          applicantUid: app.applicantUid,
                        );
                        onStateChanged();
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('신청자를 차단하고 거절 처리했습니다.')),
                        );
                      }
                    }
                  },
                  itemBuilder: (ctx) => const [
                    PopupMenuItem(
                      value: 'report',
                      child: Text('부적절한 신청자 신고', style: TextStyle(fontSize: 13)),
                    ),
                    PopupMenuItem(
                      value: 'block',
                      child: Text('신청자 차단 및 거절', style: TextStyle(fontSize: 13, color: Colors.red)),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Text(
              app.message,
              style: TextStyle(fontSize: 12.5, color: Colors.grey.shade800, height: 1.4),
            ),
          ),
          if (isPending) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  flex: 4,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.grey.shade700,
                      side: BorderSide(color: Colors.grey.shade300),
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: () async {
                      await AppFirebaseService.instance.rejectNewbieApplication(
                        postId: post.id,
                        applicantUid: app.applicantUid,
                      );
                      onStateChanged();
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('신청을 정중히 거절했습니다.')),
                        );
                      }
                    },
                    child: const Text('정중히 거절', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 6,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: post.isFull ? Colors.grey : mode.color,
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: post.isFull
                        ? null
                        : () async {
                            final err = await AppFirebaseService.instance.acceptNewbieApplication(
                              postId: post.id,
                              app: app,
                            );
                            onStateChanged();
                            if (!context.mounted) return;
                            if (err != null) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(backgroundColor: Colors.red.shade700, content: Text(err)),
                              );
                            } else {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  backgroundColor: mode.color,
                                  content: const Text('🎉 수락 완료! 전용 대화방에 초대되었습니다.'),
                                ),
                              );
                            }
                          },
                    child: Text(
                      post.isFull ? '정원 마감' : '✅ 수락하고 대화방 초대',
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
