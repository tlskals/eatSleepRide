part of '../main.dart';

// -------------------------------------------------------------
// 모집글 카드 공통 부분: 타는 날 · 작성자 · NEW 딱지 · 필터 접기
// -------------------------------------------------------------

const List<String> _kWeekDayNames = ['월', '화', '수', '목', '금', '토', '일'];

/// 등록한 지 24시간이 안 된 글
bool isNewRidePost(RidePost post, {DateTime? now}) =>
    (now ?? DateTime.now()).difference(post.createdAt) < const Duration(hours: 24);

/// 타는 날 '12월 31일(목)'. 등록 당시 기준인 '오늘/내일' 글자는 날이 지나면 틀리므로 뺌
String rideDayLabel(RidePost post) {
  final d = post.targetDate;
  if (d != null) return '${d.month}월 ${d.day}일(${_kWeekDayNames[d.weekday - 1]})';
  final stripped = post.dateText.replaceFirst(RegExp(r'^(오늘|내일)\s*(?=\d)'), '').trim();
  return stripped.isEmpty ? post.dateText : stripped;
}

/// 타는 날까지 남은 날: '오늘' · '내일' · 'D-3' (일정일이 없는 옛 글은 빈 문자열)
String rideDdayLabel(RidePost post, {DateTime? now}) {
  final d = post.targetDate;
  if (d == null) return '';
  final n = now ?? DateTime.now();
  final diff = DateTime.utc(d.year, d.month, d.day).difference(DateTime.utc(n.year, n.month, n.day)).inDays;
  if (diff <= 0) return '오늘';
  if (diff == 1) return '내일';
  return 'D-$diff';
}

/// 등록 시각: 24시간 안은 '3시간 전 등록', 그 뒤로는 '12/28 등록'
String ridePostedLabel(RidePost post, {DateTime? now}) {
  final diff = (now ?? DateTime.now()).difference(post.createdAt);
  if (diff.inMinutes < 1) return '방금 등록';
  if (diff.inMinutes < 60) return '${diff.inMinutes}분 전 등록';
  if (diff.inHours < 24) return '${diff.inHours}시간 전 등록';
  return '${post.createdAt.month}/${post.createdAt.day} 등록';
}

/// 카드 맨 위 한 줄: 타는 날(크게) + 오늘/내일 + 시간대
class RidePostCardHeader extends StatelessWidget {
  final RidePost post;

  /// 오른쪽 위 (인원 수·더보기 메뉴)
  final List<Widget> trailing;
  const RidePostCardHeader({super.key, required this.post, this.trailing = const []});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final dday = rideDdayLabel(post);
    final isToday = dday == '오늘';
    return Row(
      children: [
        Expanded(
          // 좁은 화면이나 큰 글씨에서는 두 줄로 넘기지 않고 살짝 줄임 (시간이 잘리지 않게)
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              children: [
                Text(
                  rideDayLabel(post),
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: pal.text, letterSpacing: -0.3),
                ),
                if (dday.isNotEmpty) ...[
                  const SizedBox(width: 5),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                    decoration: BoxDecoration(
                      color: isToday ? pal.dangerSoft : pal.card2,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      dday,
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: isToday ? pal.danger : pal.text),
                    ),
                  ),
                ],
                if (post.timeSlot.isNotEmpty) ...[
                  const SizedBox(width: 6),
                  Text(
                    post.timeSlot,
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: pal.text, letterSpacing: -0.2),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(width: 6),
        ...trailing,
      ],
    );
  }
}

/// 카드 맨 아래 한 줄: 왼쪽 슬로프(또는 [action]), 오른쪽 작성자 · 등록 시각
class RidePostCardFooter extends StatelessWidget {
  final RidePost post;

  /// 있으면 슬로프 대신 작성자를 왼쪽에, 이 위젯을 오른쪽 끝에 둠 (뉴비존 카드)
  final Widget? action;
  const RidePostCardFooter({super.key, required this.post, this.action});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final posted = ridePostedLabel(post);
    final author = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // 닉네임을 공개한 작성자는 박스로 강조, 익명은 흐린 글씨
        Flexible(
          child: Container(
            padding: post.isAnonymous ? EdgeInsets.zero : const EdgeInsets.fromLTRB(5, 3, 7, 3),
            decoration: post.isAnonymous
                ? null
                : BoxDecoration(
                    color: pal.acct.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(7),
                    border: Border.all(color: pal.acct.withValues(alpha: 0.35)),
                  ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.person_rounded, size: 13, color: post.isAnonymous ? pal.sub : pal.acct),
                const SizedBox(width: 2),
                // 칭호는 자리가 좁아 그림만 (이름은 상세에서)
                RideStatsBuilder(
                  uid: post.authorUid,
                  builder: (_, stats) {
                    final title = stats.titleBadge(anonymous: roomHidesIdentity(post));
                    return title == null ? const SizedBox.shrink() : Text('${title.emoji} ', style: const TextStyle(fontSize: 11.5));
                  },
                ),
                Flexible(
                  child: Text(
                    post.authorName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: post.isAnonymous ? 11.5 : 12,
                      fontWeight: post.isAnonymous ? FontWeight.w500 : FontWeight.w800,
                      color: post.isAnonymous ? pal.sub : pal.acct,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Text(' · ${posted.replaceFirst('전 등록', '전')}', style: TextStyle(fontSize: 11.5, color: pal.sub)),
        if (post.bumpedAt != null) ...[
          const SizedBox(width: 4),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            decoration: BoxDecoration(color: pal.warnSoft, borderRadius: BorderRadius.circular(5)),
            child: Text('끌올', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: pal.warn)),
          ),
        ],
      ],
    );
    if (action != null) {
      return Row(
        children: [
          Expanded(child: author),
          const SizedBox(width: 8),
          action!,
        ],
      );
    }
    return LayoutBuilder(
      builder: (context, box) => Row(
        children: [
          Expanded(child: RideSlopeLine(slopes: post.slopes)),
          const SizedBox(width: 8),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: box.maxWidth * (post.slopes.isEmpty ? 0.9 : 0.6)),
            child: author,
          ),
        ],
      ),
    );
  }
}

/// 제목. 등록 24시간 안에는 앞에 NEW 딱지
class RidePostCardTitle extends StatelessWidget {
  final RidePost post;
  const RidePostCardTitle({super.key, required this.post});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Text.rich(
      TextSpan(
        children: [
          if (isNewRidePost(post))
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Container(
                margin: const EdgeInsets.only(right: 6),
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                decoration: BoxDecoration(color: const Color(0xFFD9363E), borderRadius: BorderRadius.circular(5)),
                child: const Text(
                  'NEW',
                  style: TextStyle(fontSize: 10, height: 1.2, fontWeight: FontWeight.w800, color: Colors.white),
                ),
              ),
            ),
          TextSpan(text: post.title),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: pal.text, height: 1.3),
    );
  }
}

// -------------------------------------------------------------
// 필터 접기: 전체·뉴비존·일반 동행이 같은 상태를 쓰고, 앱을 다시 켜도 유지
// -------------------------------------------------------------
final ValueNotifier<bool> gFeedFiltersCollapsed = ValueNotifier(false);
const String _kFeedFiltersCollapsedKey = 'feed_filters_collapsed';

Future<void> loadFeedFiltersCollapsed() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    gFeedFiltersCollapsed.value = prefs.getBool(_kFeedFiltersCollapsedKey) ?? false;
  } catch (_) {}
}

void setFeedFiltersCollapsed(bool collapsed) {
  gFeedFiltersCollapsed.value = collapsed;
  unawaited(() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kFeedFiltersCollapsedKey, collapsed);
    } catch (_) {}
  }());
}

/// 접힌 상태에서 필터가 걸려 있을 때만 보이는 한 줄 (왜 글이 적은지 알 수 있게)
class FeedFilterSummaryBar extends StatelessWidget {
  final List<String> labels;
  final VoidCallback onReset;
  const FeedFilterSummaryBar({super.key, required this.labels, required this.onReset});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 8, 2),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setFeedFiltersCollapsed(false),
              child: Text(
                '필터: ${labels.join(' · ')}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: pal.text),
              ),
            ),
          ),
          TextButton(
            onPressed: onReset,
            style: TextButton.styleFrom(
              foregroundColor: pal.danger,
              minimumSize: const Size(0, 30),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text('초기화', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }
}

/// 카드의 슬로프 한 줄. 다 안 들어가면 들어가는 만큼만 쓰고 나머지는 '외 n'
class RideSlopeLine extends StatelessWidget {
  final List<String> slopes;
  const RideSlopeLine({super.key, required this.slopes});

  /// [fits]: 그 문구가 한 줄에 들어가는지. 하나도 안 들어가면 첫 슬로프만 쓰고 말줄임에 맡김
  static String labelFor(List<String> slopes, bool Function(String) fits) {
    for (var shown = slopes.length; shown > 0; shown--) {
      final rest = slopes.length - shown;
      final label = '슬로프: ${slopes.take(shown).join(', ')}${rest > 0 ? ' 외 $rest' : ''}';
      if (shown == 1 || fits(label)) return label;
    }
    return '';
  }

  @override
  Widget build(BuildContext context) {
    if (slopes.isEmpty) return const SizedBox.shrink();
    final style = DefaultTextStyle.of(context).style.merge(TextStyle(fontSize: 12, color: context.pal.sub, fontWeight: FontWeight.w500));
    return LayoutBuilder(
      builder: (context, box) {
        final painter = TextPainter(
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: 1,
        );
        final label = labelFor(slopes, (v) {
          painter
            ..text = TextSpan(text: v, style: style)
            ..layout();
          return painter.width <= box.maxWidth;
        });
        painter.dispose();
        return Text(label, style: style, maxLines: 1, overflow: TextOverflow.ellipsis);
      },
    );
  }
}
