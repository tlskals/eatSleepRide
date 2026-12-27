import 'dart:async';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../main.dart';
import '../services/firebase_service.dart';
import '../core/theme/app_theme.dart';
import '../core/theme/app_widgets.dart';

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
/// 2.0: 같이타요 > 모집글 쓰기 시트에서 바로 뉴비존 글쓰기로 이동
void openWriteNewbiePostFlow(BuildContext context, {String initialMode = 'buddy', String? initialResortName}) {
  if (!ensureUserLoggedIn(context, actionName: '뉴비존 글 작성')) return;
  if (checkUserSanctionAndAlert(context)) return;
  Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => WriteNewbiePostScreen(initialMode: initialMode, initialResortName: initialResortName),
    ),
  );
}

class NewbieZoneScreen extends StatefulWidget {
  final String initialMode;
  final int modeChangeTick;
  /// 2.0: 같이타요 탭 안에 넣을 때 true (자체 상단바 없음)
  final bool embedded;

  const NewbieZoneScreen({
    super.key,
    this.initialMode = 'all',
    this.modeChangeTick = 0,
    this.embedded = false,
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
        ((gCurrentUser?.isUserBlocked(post.authorUid!, uid: post.authorUid) ?? false) || isBlockedByUser(post.authorUid) || post.participantUids.any(isBlockedByUser))) {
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
      backgroundColor: context.pal.card,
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
                    color: context.pal.card2,
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                '어떤 뉴비존 글을 올리실까요?',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: context.pal.text),
              ),
              const SizedBox(height: 4),
              Text(
                '100% 무료 순수 동행·조언 공간입니다 (유료 강습 · 성별 언급 금지)',
                style: TextStyle(fontSize: 12, color: context.pal.sub),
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
                        color: context.pal.soft2,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: context.pal.acc2.withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: context.pal.card,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(Icons.eco_rounded, color: context.pal.acc2, size: 22),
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
                                    color: context.pal.acc2,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  mode.tagline,
                                  style: TextStyle(fontSize: 12, color: context.pal.sub, height: 1.3),
                                ),
                              ],
                            ),
                          ),
                          Icon(Icons.chevron_right_rounded, color: context.pal.acc2),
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

  void _showDeletePostDialog(RidePost post) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('게시글 삭제', style: TextStyle(fontWeight: FontWeight.bold)),
        content: const Text('작성하신 뉴비존 게시글을 삭제하시겠습니까?\n삭제 후에는 복구할 수 없습니다.\n참여자가 있으면 대화 내용은 24시간 동안 남았다가 자동으로 삭제됩니다.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('취소', style: TextStyle(color: context.pal.sub)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: context.pal.danger, foregroundColor: Colors.white),
            onPressed: () async {
              Navigator.pop(ctx);
              markRidePostDeleted(post);
              await endRidePostRoom(post);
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

        return Scaffold(
          backgroundColor: widget.embedded ? Colors.transparent : context.pal.bg,
          appBar: widget.embedded ? null : AppBar(
            elevation: 0,
            scrolledUnderElevation: 1,
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: context.pal.soft2,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(Icons.eco_rounded, color: context.pal.acc2, size: 20),
                ),
                const SizedBox(width: 8),
                Text(
                  '뉴비존',
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 20,
                    letterSpacing: -0.5,
                    color: context.pal.text,
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: context.pal.acc2,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '일일스승·제자',
                    style: TextStyle(fontSize: 10.5, color: context.pal.on2, fontWeight: FontWeight.bold),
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
            backgroundColor: context.pal.acc2,
            foregroundColor: context.pal.on2,
            elevation: 3,
            icon: const Icon(Icons.edit_rounded, size: 19),
            label: const Text('뉴비존 글쓰기', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
          ),
        );
      },
    );
  }

  Widget _buildModeFilterBar(List<RidePost> allPosts) {
    final tabs = [
      ('all', '전체', '🌱', context.pal.acc2),
      ('buddy', '뉴비끼리', '🐣', context.pal.acc2),
      ('mentee', '일일제자', '🙋‍♂️', context.pal.warn),
      ('mentor', '일일스승', '🎓', context.pal.acct),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      child: Row(
        children: tabs.map((t) {
          final key = t.$1;
          final label = t.$2;
          final activeColor = context.pal.acc2;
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
                  color: isSelected ? activeColor : context.pal.card,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: isSelected ? activeColor : context.pal.line,
                    width: 1,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: isSelected ? context.pal.on2 : context.pal.text,
                      ),
                    ),
                    if (count > 0) ...[
                      const SizedBox(width: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? context.pal.on2.withValues(alpha: 0.25)
                              : activeColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '$count',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.bold,
                            color: isSelected ? context.pal.on2 : activeColor,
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
        border: Border(bottom: BorderSide(color: context.pal.line)),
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
                    label: '$homeResort',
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
                          color: sel ? context.pal.acc2 : context.pal.card,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: sel ? context.pal.acc2 : context.pal.line,
                          ),
                        ),
                        child: Text(
                          disc == '전체' ? '종목 전체' : (disc == '스노보드' ? '스노보드' : '스키'),
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: sel ? FontWeight.bold : FontWeight.w500,
                            color: sel ? context.pal.on2 : context.pal.text,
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
                      color: _onlyRecruiting ? context.pal.acc2 : context.pal.card,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: _onlyRecruiting ? context.pal.acc2 : context.pal.line,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _onlyRecruiting ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
                          size: 13,
                          color: _onlyRecruiting ? context.pal.on2 : context.pal.sub,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '모집 중만',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: _onlyRecruiting ? context.pal.on2 : context.pal.text,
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
                        color: context.pal.dangerSoft,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: context.pal.dangerLine),
                      ),
                      child: Text(
                        '초기화',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: context.pal.danger),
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
            color: selected ? context.pal.acc2 : context.pal.card,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: selected ? context.pal.acc2 : context.pal.line),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: selected ? FontWeight.bold : FontWeight.w500,
              color: selected ? context.pal.on2 : context.pal.text,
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
      color: context.pal.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: context.pal.acc2.withValues(alpha: 0.25), width: 1.2),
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
                            color: context.pal.soft2,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: context.pal.acc2.withValues(alpha: 0.35)),
                          ),
                          child: Text(
                            mode.shortLabel,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: context.pal.acc2,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7.5, vertical: 3.5),
                          decoration: BoxDecoration(
                            color: context.pal.acct.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            post.resortName.split(' ').first,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: context.pal.acct,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3.5),
                          decoration: BoxDecoration(
                            color: dday == '오늘' ? context.pal.dangerSoft : context.pal.card2,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            dday,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.bold,
                              color: dday == '오늘' ? context.pal.danger : context.pal.sub,
                            ),
                          ),
                        ),
                        if (post.isMyPost && post.pendingApplicationCount > 0)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7.5, vertical: 3),
                            decoration: BoxDecoration(
                              color: context.pal.warnSoft,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: context.pal.warn),
                            ),
                            child: Text(
                              '신청 ${post.pendingApplicationCount}건',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                color: context.pal.warn,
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
                      color: post.isFull ? context.pal.card2 : context.pal.soft2,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      post.isFull
                          ? '마감'
                          : '${post.currentMembers}/${post.maxMembers + 1}명',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: post.isFull ? context.pal.sub : context.pal.acc2,
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 28,
                    height: 28,
                    child: PopupMenuButton<String>(
                      padding: EdgeInsets.zero,
                      icon: Icon(Icons.more_vert_rounded, size: 18, color: context.pal.sub),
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
                              PopupMenuItem(
                                value: 'delete',
                                child: Text('게시글 삭제', style: TextStyle(color: context.pal.danger, fontSize: 13)),
                              ),
                            ]
                          : [
                              const PopupMenuItem(
                                value: 'report',
                                child: Text('신고하기 (유료강습·성별언급 등)', style: TextStyle(fontSize: 13)),
                              ),
                              PopupMenuItem(
                                value: 'block',
                                child: Text('작성자 차단하기', style: TextStyle(color: context.pal.danger, fontSize: 13)),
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
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                  color: context.pal.text,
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
                  color: context.pal.bg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: context.pal.line),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          isMentor ? '스승 실력' : '현재 실력',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: context.pal.sub,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${post.discipline} · ${post.currentAbility.isNotEmpty ? post.currentAbility : post.skillLevel}',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: context.pal.text,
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
                            isMentor ? '조언 가능' : '성장 목표',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.bold,
                              color: context.pal.acc2,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              post.growthGoal,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: context.pal.text,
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
                  Icon(Icons.calendar_today_rounded, size: 13, color: context.pal.sub),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      '${post.dateText} · ${post.timeSlot} · ${post.authorName}',
                      style: TextStyle(fontSize: 11.5, color: context.pal.sub),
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
                      color: context.pal.acc2,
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
          color: context.pal.card,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: context.pal.line),
        ),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: context.pal.soft2,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.eco_rounded, size: 42, color: context.pal.acc2),
            ),
            const SizedBox(height: 14),
            Text(
              _hasActiveFilter ? '선택한 조건의 뉴비존 글이 아직 없어요' : '아직 등록된 뉴비존 글이 없어요',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: context.pal.text),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              '첫 번째 글의 주인공이 되어보세요!\n초보끼리 으쌰으쌰하거나, 일일스승·일일제자로 만날 수 있어요.',
              style: TextStyle(fontSize: 12.5, color: context.pal.sub, height: 1.45),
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
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: context.pal.acc2),
                  ),
                  backgroundColor: context.pal.soft2,
                  side: BorderSide(color: context.pal.acc2.withValues(alpha: 0.35)),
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
    final prefix = offset == 0 ? '오늘' : (offset == 1 ? '내일' : '');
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
            : '${modeInfo.emoji} ${modeInfo.label}\n• ${_mode =='mentor'?'스승 실력':'현재 실력'}: $_currentAbility\n• ${_mode =='mentor'?'조언 가능':'성장 목표'}: ${goalsList.join(', ')}',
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
        growthGoal: goalsList.join('·'),
        targetDate: targetDt,
      );

      await AppFirebaseService.instance.createRidePost(newPost);

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: context.pal.acc2,
          content: const Text('뉴비존 글이 등록됐어요. (+50P 적립)'),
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
        backgroundColor: context.pal.danger,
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
      backgroundColor: context.pal.bg,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.close_rounded),
          tooltip: '닫기',
          onPressed: () => Navigator.maybePop(context),
        ),
        centerTitle: true,
        title: const Text('뉴비존 글쓰기', style: TextStyle(fontSize: 16.5)),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12, top: 8, bottom: 8),
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: context.pal.acc2,
                foregroundColor: context.pal.on2,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                padding: const EdgeInsets.symmetric(horizontal: 18),
              ),
              onPressed: _isSubmitting ? null : _submitPost,
              child: _isSubmitting
                  ? SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: context.pal.on2),
                    )
                  : const Text('등록', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
            ),
          ),
        ],
      ),
      bottomNavigationBar: AppBottomActionBar(
        label: '${modeInfo.shortLabel} 등록하기',
        loading: _isSubmitting,
        onPressed: _submitPost,
        color: context.pal.acc2,
        onColor: context.pal.on2,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 40),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 무료 동행·조언 공간 안내 (2.0: 한 줄)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(color: context.pal.soft2, borderRadius: BorderRadius.circular(12)),
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(text: '무료 동행 · 조언 공간', style: TextStyle(fontWeight: FontWeight.w800, color: context.pal.acc2)),
                  TextSpan(text: '  유료 강습·금전 요구, 성별 언급은 금지돼요 · 만 19세 이상', style: TextStyle(color: context.pal.sub)),
                ]),
                style: const TextStyle(fontSize: 11.5, height: 1.4),
              ),
            ),
            const SizedBox(height: 18),

            // 1. 모드 선택
            _buildSectionTitle('1. 참여 유형'),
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
                          color: sel ? context.pal.soft2 : context.pal.card,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: sel ? context.pal.acc2 : context.pal.line,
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
                                color: sel ? context.pal.acc2 : context.pal.text,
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
              style: TextStyle(fontSize: 12, color: context.pal.acc2, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 18),

            // 2. 스키장 선택
            _buildSectionTitle('2. 스키장'),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: context.pal.card,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: context.pal.line),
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
            _buildSectionTitle('3. 일정 · 시간대 (7일 이내)'),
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
                        color: sel ? context.pal.acc2 : context.pal.card,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: sel ? context.pal.acc2 : context.pal.line,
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
                              color: sel ? context.pal.on2.withValues(alpha: 0.85) : context.pal.sub,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${dt.month}/${dt.day}',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: sel ? context.pal.on2 : context.pal.text,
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
                  selectedColor: context.pal.soft2,
                  side: BorderSide(color: sel ? context.pal.acc2 : context.pal.line),
                  labelStyle: TextStyle(color: sel ? context.pal.acc2 : context.pal.text),
                  onSelected: (_) => setState(() => _timeSlot = slot),
                );
              }).toList(),
            ),
            const SizedBox(height: 18),

            // 4. 종목 & 현재 실력(또는 스승 실력)
            _buildSectionTitle(isMentor ? '4. 종목 · 스승 경력' : '4. 종목 · 현재 실력'),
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
                          color: sel ? context.pal.soft2 : context.pal.card,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: sel ? context.pal.acc2 : context.pal.line,
                            width: sel ? 1.6 : 1,
                          ),
                        ),
                        child: Center(
                          child: Text(
                            disc == '스노보드' ? '스노보드' : '스키',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.bold,
                              color: sel ? context.pal.acc2 : context.pal.text,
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
                  selectedColor: context.pal.soft2,
                  side: BorderSide(color: sel ? context.pal.acc2 : context.pal.line),
                  labelStyle: TextStyle(
                    fontWeight: sel ? FontWeight.bold : FontWeight.w500,
                    color: sel ? context.pal.acc2 : context.pal.text,
                  ),
                  onSelected: (_) => setState(() => _currentAbility = opt),
                );
              }).toList(),
            ),
            const SizedBox(height: 18),

            // 5. 성장 방향성 / 알려줄 수 있는 포인트
            _buildSectionTitle(isMentor ? '5. 조언 가능한 포인트 (여러 개 선택)' : '5. 성장하고 싶은 방향 (여러 개 선택)'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _goalOptions.map((goal) {
                final sel = _selectedGoals.contains(goal);
                return FilterChip(
                  label: Text(goal, style: const TextStyle(fontSize: 12)),
                  selected: sel,
                  selectedColor: context.pal.soft2,
                  checkmarkColor: context.pal.acc2,
                  side: BorderSide(color: sel ? context.pal.acc2 : context.pal.line),
                  labelStyle: TextStyle(
                    fontWeight: sel ? FontWeight.bold : FontWeight.w500,
                    color: sel ? context.pal.acc2 : context.pal.text,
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
                hintStyle: TextStyle(fontSize: 12.5, color: context.pal.sub),
                filled: true,
                fillColor: context.pal.card,
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: context.pal.line),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: context.pal.line),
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
                  color: context.pal.soft2,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: context.pal.acc2.withValues(alpha: 0.35)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.person_add_alt_1_rounded, size: 18, color: context.pal.acc2),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '일일스승 1분과 1:1로 편안하게 함께 탑니다 (총 2명)',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: context.pal.acc2),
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
                    selectedColor: context.pal.soft2,
                    side: BorderSide(color: sel ? context.pal.acc2 : context.pal.line),
                    labelStyle: TextStyle(
                      fontWeight: sel ? FontWeight.bold : FontWeight.w500,
                      color: sel ? context.pal.acc2 : context.pal.text,
                    ),
                    onSelected: (_) => setState(() => _maxMembers = cnt),
                  );
                }).toList(),
              ),
            const SizedBox(height: 18),

            // 7. 제목 & 상세 설명 + 원터치 추천 제목
            _buildSectionTitle('7. 제목 · 소개'),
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
                        color: context.pal.card,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: context.pal.line),
                      ),
                      child: Text(
                        '$tpl',
                        style: TextStyle(fontSize: 11.5, color: context.pal.sub, fontWeight: FontWeight.w500),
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
                fillColor: context.pal.card,
                counterText: '',
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: context.pal.line),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: context.pal.line),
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
                hintStyle: TextStyle(fontSize: 12.5, color: context.pal.sub),
                filled: true,
                fillColor: context.pal.card,
                contentPadding: const EdgeInsets.all(14),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: context.pal.line),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: context.pal.line),
                ),
              ),
            ),
            const SizedBox(height: 12),

            // 8. 익명 모드 + 필수 안전 정책 동의
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: context.pal.card,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: context.pal.line),
              ),
              child: Row(
                children: [
                  Icon(Icons.shield_outlined, color: context.pal.acct, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('익명 모드로 등록', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold)),
                        Text(
                          '닉네임 대신 익명의라이더 A로 표시됩니다 (신고·차단 정상 작동)',
                          style: TextStyle(fontSize: 11, color: context.pal.sub),
                        ),
                      ],
                    ),
                  ),
                  // 뉴비존은 한 가지 색(초록)으로: 켜짐 = 초록 트랙 + 흰 손잡이
                  Switch(
                    value: _isAnonymous,
                    activeTrackColor: context.pal.acc2,
                    activeThumbColor: context.pal.on2,
                    trackOutlineColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? context.pal.acc2 : context.pal.line),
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
                  color: _agreedFreePolicy ? context.pal.soft2 : context.pal.card,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _agreedFreePolicy ? context.pal.acc2 : context.pal.line,
                    width: _agreedFreePolicy ? 1.5 : 1,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      _agreedFreePolicy ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
                      color: _agreedFreePolicy ? context.pal.acc2 : context.pal.sub,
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
          ],
        ),
      ),
    );
  }

  Widget _buildSectionTitle(String text) => AppFormSectionTitle(text);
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
    backgroundColor: context.pal.card,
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
                        color: context.pal.card2,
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
                          color: context.pal.soft2,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '${applicantIsMentor ?'일일스승 신청서': (post.newbieMode =='mentor'?'일일제자 신청서':'뉴비끼리 참여 신청서')}',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: context.pal.acc2),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    applicantIsMentor
                        ? '어떻게 도와줄 수 있는지 간단히 적어주세요'
                        : '현재 실력과 원하는 방향성을 간단히 적어주세요',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: context.pal.text),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '글 작성자가 신청서를 확인한 뒤 수락하면 전용 대화방이 열립니다.',
                    style: TextStyle(fontSize: 12, color: context.pal.sub),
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
                                color: sel ? context.pal.soft2 : context.pal.card2,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: sel ? context.pal.acc2 : context.pal.line,
                                  width: sel ? 1.5 : 1,
                                ),
                              ),
                              child: Center(
                                child: Text(
                                  disc == '스노보드' ? '스노보드' : '스키',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                    color: sel ? context.pal.acc2 : context.pal.text,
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
                        selectedColor: context.pal.soft2,
                        side: BorderSide(color: sel ? context.pal.acc2 : context.pal.line),
                        labelStyle: TextStyle(
                          fontWeight: sel ? FontWeight.bold : FontWeight.w500,
                          color: sel ? context.pal.acc2 : context.pal.text,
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
                      hintStyle: TextStyle(fontSize: 12, color: context.pal.sub),
                      filled: true,
                      fillColor: context.pal.bg,
                      contentPadding: const EdgeInsets.all(12),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: context.pal.line),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: context.pal.line),
                      ),
                    ),
                  ),
                  if (errorText != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      errorText!,
                      style: TextStyle(fontSize: 12, color: context.pal.danger, fontWeight: FontWeight.w600),
                    ),
                  ],
                  const SizedBox(height: 6),
                  Text(
                    '• 순수 무료 동행·조언 전용 (유료 강습·금전 요구 및 성별 언급 자동 차단)',
                    style: TextStyle(fontSize: 11, color: context.pal.sub),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: context.pal.acc2,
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
                              // 🚫 작성자가 나를 차단한 경우 신청 불가 (목록에서 이미 숨겨짐. 차단 사실이 드러나지 않도록 마감 문구 사용)
                              if (isBlockedByUser(post.authorUid) || post.participantUids.any(isBlockedByUser)) {
                                setModalState(() => errorText = '모집이 마감되었습니다.');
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
// 🙏 거절 메시지 선택 시트 (이유 4개 + 직접 입력)
// -------------------------------------------------------------
const List<String> kNewbieRejectReasons = [
  '일정이 바뀌어서 이번에는 같이 타기 어려워졌어요. 죄송해요!',
  '오늘은 일찍 마무리하고 들어가게 됐어요. 다음에 같이 타요!',
  '같이 탈 분이 먼저 정해졌어요. 신청해 주셔서 감사해요!',
  '이번 모집과는 실력이나 스타일이 조금 다른 것 같아요. 다음에 함께해요!',
];

/// 고른 거절 메시지를 돌려줌 (닫으면 null = 거절하지 않음)
Future<String?> showNewbieRejectSheet(BuildContext context) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: context.pal.card,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => const _NewbieRejectSheet(),
  );
}

class _NewbieRejectSheet extends StatefulWidget {
  const _NewbieRejectSheet();

  @override
  State<_NewbieRejectSheet> createState() => _NewbieRejectSheetState();
}

class _NewbieRejectSheetState extends State<_NewbieRejectSheet> {
  static final int _customIndex = kNewbieRejectReasons.length;

  final TextEditingController _controller = TextEditingController();
  int? _selected; // 실수로 보내지 않도록 처음에는 아무것도 고르지 않음
  String? _errorText;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final selected = _selected;
    if (selected == null) return;
    if (selected != _customIndex) {
      Navigator.pop(context, kNewbieRejectReasons[selected]);
      return;
    }
    final text = _controller.text.trim();
    final error = text.isEmpty ? '전할 말을 적어주세요.' : ContentFilterService.validate(text);
    if (error != null) {
      setState(() => _errorText = error);
      return;
    }
    Navigator.pop(context, text);
  }

  Widget _buildOption(int index, String label) {
    final sel = _selected == index;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Semantics(
        inMutuallyExclusiveGroup: true,
        checked: sel,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () {
            if (index != _customIndex) FocusScope.of(context).unfocus();
            setState(() {
              _selected = index;
              _errorText = null;
            });
          },
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            decoration: BoxDecoration(
              color: sel ? context.pal.soft2 : context.pal.bg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: sel ? context.pal.acc2 : context.pal.line),
            ),
            child: Row(
              children: [
                Icon(
                  sel ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                  size: 20,
                  color: sel ? context.pal.acc2 : context.pal.sub,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 13.5,
                      height: 1.4,
                      fontWeight: sel ? FontWeight.w700 : FontWeight.w500,
                      color: context.pal.text,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 22, 20, MediaQuery.of(context).viewInsets.bottom + 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '어떤 말과 함께 거절할까요?',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: context.pal.text),
          ),
          const SizedBox(height: 4),
          Text(
            '고른 메시지가 신청자에게 알림으로 전달돼요.',
            style: TextStyle(fontSize: 12, color: context.pal.sub),
          ),
          const SizedBox(height: 14),
          for (var i = 0; i < kNewbieRejectReasons.length; i++) _buildOption(i, kNewbieRejectReasons[i]),
          _buildOption(_customIndex, '직접 입력하기'),
          if (_selected == _customIndex)
            TextField(
              controller: _controller,
              autofocus: true,
              minLines: 2,
              maxLines: 3,
              maxLength: 100,
              onChanged: (_) {
                if (_errorText != null) setState(() => _errorText = null);
              },
              decoration: InputDecoration(
                hintText: '예: 야간에 너무 추워서 먼저 들어왔어요. 죄송해요!',
                hintStyle: TextStyle(fontSize: 12.5, color: context.pal.sub),
                errorText: _errorText,
                errorMaxLines: 3,
                filled: true,
                fillColor: context.pal.bg,
                contentPadding: const EdgeInsets.all(12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: context.pal.line),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: context.pal.line),
                ),
              ),
            ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: context.pal.acc2,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: _selected == null ? null : _submit,
              child: const Text('거절 메시지 보내기', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
            ),
          ),
        ],
      ),
    );
  }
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
              color: context.pal.card,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: pendingApps.isNotEmpty
                    ? context.pal.acc2.withValues(alpha: 0.45)
                    : context.pal.line,
                width: pendingApps.isNotEmpty ? 1.5 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.mark_email_unread_outlined, size: 18, color: context.pal.acc2),
                    const SizedBox(width: 6),
                    const Text(
                      '들어온 참여 신청서',
                      style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: pendingApps.isNotEmpty ? context.pal.warnSoft : context.pal.card2,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '대기 ${pendingApps.length}건',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: pendingApps.isNotEmpty ? context.pal.warn : context.pal.sub,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '신청자의 실력과 방향성을 직접 확인한 뒤 수락하면 전용 대화방에 초대됩니다.',
                  style: TextStyle(fontSize: 11.5, color: context.pal.sub),
                ),
                const SizedBox(height: 12),
                if (visibleApps.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 12),
                    decoration: BoxDecoration(
                      color: context.pal.bg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '아직 도착한 신청서가 없습니다.\n신청서가 오면 여기에서 실력과 방향성을 보고 수락할 수 있어요.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: context.pal.sub, height: 1.4),
                    ),
                  )
                else ...[
                  ...pendingApps.map((app) => _buildAuthorAppCard(context, app, mode)),
                  if (processedApps.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      '처리된 신청 (${processedApps.length}건)',
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: context.pal.sub),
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
            color: (isPending && !isFullWhilePending) ? context.pal.warnSoft : context.pal.card2,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: (isPending && !isFullWhilePending) ? context.pal.warn : context.pal.line,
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
                    color: (isPending && !isFullWhilePending) ? context.pal.warn : context.pal.sub,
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
                        color: (isPending && !isFullWhilePending) ? context.pal.warn : context.pal.text,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '• 내 신청 정보: ${myApp.discipline} · ${myApp.ability}\n• 보낸 메시지: "${myApp.message}"',
                style: TextStyle(fontSize: 12, color: context.pal.sub, height: 1.4),
              ),
              if (myApp.status == 'rejected' && myApp.rejectMessage.isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: context.pal.card,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: context.pal.line),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '작성자가 남긴 말',
                        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: context.pal.sub),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        myApp.rejectMessage,
                        style: TextStyle(fontSize: 13, color: context.pal.text, height: 1.4),
                      ),
                    ],
                  ),
                ),
              ],
              if (isPending) ...[
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: context.pal.danger,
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
        color: isPending ? context.pal.bg : context.pal.card2,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isPending
              ? context.pal.acc2.withValues(alpha: 0.3)
              : (isAccepted ? context.pal.acc2 : context.pal.line),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 15,
                backgroundColor: context.pal.soft2,
                child: Icon(Icons.person_rounded, size: 17, color: context.pal.acc2),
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
                      style: TextStyle(fontSize: 11.5, color: context.pal.acc2, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
              if (!isPending)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: isAccepted ? context.pal.soft2 : context.pal.card2,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    isAccepted ? '수락됨' : '거절됨',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: isAccepted ? context.pal.acc2 : context.pal.sub,
                    ),
                  ),
                ),
              SizedBox(
                width: 28,
                height: 28,
                child: PopupMenuButton<String>(
                  padding: EdgeInsets.zero,
                  icon: Icon(Icons.more_vert_rounded, size: 17, color: context.pal.sub),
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
                          SnackBar(content: Text('신청자를 차단하고 거절 처리했습니다.')),
                        );
                      }
                    }
                  },
                  itemBuilder: (ctx) => [
                    PopupMenuItem(
                      value: 'report',
                      child: Text('부적절한 신청자 신고', style: TextStyle(fontSize: 13)),
                    ),
                    PopupMenuItem(
                      value: 'block',
                      child: Text('신청자 차단 및 거절', style: TextStyle(fontSize: 13, color: context.pal.danger)),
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
              color: context.pal.card,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: context.pal.line),
            ),
            child: Text(
              app.message,
              style: TextStyle(fontSize: 12.5, color: context.pal.text, height: 1.4),
            ),
          ),
          if (app.status == 'rejected' && app.rejectMessage.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              '보낸 거절 메시지: ${app.rejectMessage}',
              style: TextStyle(fontSize: 12, color: context.pal.sub, height: 1.4),
            ),
          ],
          if (isPending) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  flex: 4,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: context.pal.sub,
                      side: BorderSide(color: context.pal.line),
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: () async {
                      final messenger = ScaffoldMessenger.of(context);
                      final message = await showNewbieRejectSheet(context);
                      if (message == null) return;
                      try {
                        await AppFirebaseService.instance.rejectNewbieApplication(
                          postId: post.id,
                          applicantUid: app.applicantUid,
                          message: message,
                        );
                      } catch (e) {
                        debugPrint('reject application error: $e');
                        messenger.showSnackBar(
                          const SnackBar(content: Text('거절하지 못했어요. 신청이 취소됐거나 연결이 불안정할 수 있어요.')),
                        );
                        return;
                      }
                      onStateChanged();
                      messenger.showSnackBar(
                        const SnackBar(content: Text('거절 메시지를 보냈어요.')),
                      );
                    },
                    child: const Text('정중히 거절', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 6,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: post.isFull ? context.pal.sub : context.pal.acc2,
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
                                SnackBar(backgroundColor: context.pal.danger, content: Text(err)),
                              );
                            } else {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  backgroundColor: context.pal.acc2,
                                  content: const Text('수락 완료! 전용 대화방에 초대되었습니다.'),
                                ),
                              );
                            }
                          },
                    child: Text(
                      post.isFull ? '정원 마감' : '수락하고 대화방 초대',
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
