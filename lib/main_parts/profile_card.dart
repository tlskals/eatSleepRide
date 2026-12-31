part of '../main.dart';

// -------------------------------------------------------------
// 👤 대화방에서 보이는 프로필 (public_profiles/{uid})
//  - 회원 문서(users)와 따로 두고, 비공개면 라이딩 정보를 아예 올리지 않음
// -------------------------------------------------------------
class PublicProfile {
  final String? photoUrl;
  final bool isPublic;
  final String homeResort, preferredDiscipline, level, ageGroup;

  const PublicProfile({
    this.photoUrl,
    this.isPublic = false,
    this.homeResort = '',
    this.preferredDiscipline = '',
    this.level = '',
    this.ageGroup = '',
  });

  factory PublicProfile.of(UserProfile u) => u.profilePublic
      ? PublicProfile(
          photoUrl: u.photoUrl,
          isPublic: true,
          homeResort: u.homeResort,
          preferredDiscipline: u.preferredDiscipline,
          level: u.level,
          ageGroup: u.ageGroup,
        )
      : PublicProfile(photoUrl: u.photoUrl);

  factory PublicProfile.fromMap(Map<String, dynamic> d) {
    final isPublic = d['isPublic'] == true;
    String field(String key) => isPublic ? '${d[key] ?? ''}' : '';
    final photo = '${d['photoUrl'] ?? ''}';
    return PublicProfile(
      photoUrl: photo.startsWith('https://') ? photo : null,
      isPublic: isPublic,
      homeResort: field('homeResort'),
      preferredDiscipline: field('preferredDiscipline'),
      level: field('level'),
      ageGroup: field('ageGroup'),
    );
  }

  Map<String, dynamic> toMap() => {
        'isPublic': isPublic,
        if (photoUrl != null) 'photoUrl': photoUrl,
        if (isPublic) ...{
          'homeResort': homeResort,
          'preferredDiscipline': preferredDiscipline,
          'level': level,
          'ageGroup': ageGroup,
        },
      };
}

/// 프로필 사진. 사진이 없으면 주종목 펭귄, 정보가 없으면 사람 아이콘
class ProfileAvatar extends StatelessWidget {
  final String? photoUrl;
  final String discipline;
  final double size;
  const ProfileAvatar({super.key, this.photoUrl, this.discipline = '', this.size = 38});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final fallback = discipline.isEmpty
        ? Icon(Icons.person_rounded, size: size * 0.62, color: pal.sub)
        : Padding(
            padding: EdgeInsets.all(size * 0.08),
            child: Image.asset(
              discipline.contains('보드') ? 'assets/logos/penguin_board.png' : 'assets/logos/penguin_ski.png',
              fit: BoxFit.contain,
            ),
          );
    final url = photoUrl;
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: pal.card2, shape: BoxShape.circle),
      child: url == null || url.isEmpty
          ? Center(child: fallback)
          : Image.network(
              url,
              width: size,
              height: size,
              fit: BoxFit.cover,
              cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).round(),
              errorBuilder: (_, _, _) => Center(child: fallback),
            ),
    );
  }
}

/// 익명이어도 '동행 n회'를 보여줄지. 끄면 앱 전체에서 숨김 (내 활동의 횟수는 그대로)
const bool kShowRideCount = true;

/// 🤝 성사된 동행 횟수. 불러오기 전이거나 못 읽으면 아무것도 보이지 않음
class RideCountText extends StatelessWidget {
  final String? uid;
  final String prefix, suffix;
  final TextStyle? style;
  const RideCountText({super.key, required this.uid, this.prefix = '', this.suffix = '', this.style});

  /// 테스트용
  @visibleForTesting
  static Future<RideStats?> Function(String uid)? debugFetch;

  @override
  Widget build(BuildContext context) => RideStatsBuilder(
        uid: uid,
        builder: (context, stats) => Text(
          '$prefix동행 ${stats.count}회$suffix',
          maxLines: 1,
          style: style ?? TextStyle(fontSize: 12, color: context.pal.sub),
        ),
      );
}

/// 🎖️ 획득한 뱃지를 모두 나열. 없으면 아무것도 보이지 않음
class RiderBadgeChips extends StatelessWidget {
  final String? uid;
  final WrapAlignment alignment;
  final EdgeInsets padding;
  final bool anonymous; // 익명 글·대화방이면 순위 뱃지를 숨김
  const RiderBadgeChips({super.key, required this.uid, required this.anonymous, this.alignment = WrapAlignment.start, this.padding = EdgeInsets.zero});

  @override
  Widget build(BuildContext context) => RideStatsBuilder(
        uid: uid,
        builder: (context, stats) {
          final badges = stats.earnedBadges(anonymous: anonymous);
          if (badges.isEmpty) return const SizedBox.shrink();
          final pal = context.pal;
          return Padding(
            padding: padding,
            child: Wrap(
              alignment: alignment,
              spacing: 5,
              runSpacing: 5,
              children: [
                for (final b in badges)
                  Tooltip(
                    message: b.description,
                    triggerMode: TooltipTriggerMode.tap,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: b.id == kPointRankBadgeId ? pal.acc : pal.card2,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: b.id == kPointRankBadgeId ? pal.acc : pal.line),
                      ),
                      child: Text(
                        '${b.emoji} ${b.title}',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: b.id == kPointRankBadgeId ? pal.on : pal.text,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      );
}

/// 🏷️ 본인이 고른 칭호. 고르지 않았으면 아무것도 보이지 않음
class RiderTitleText extends StatelessWidget {
  final String? uid;
  final bool anonymous;
  final TextAlign? textAlign;
  const RiderTitleText({super.key, required this.uid, required this.anonymous, this.textAlign});

  @override
  Widget build(BuildContext context) => RideStatsBuilder(
        uid: uid,
        builder: (context, stats) {
          final title = stats.titleBadge(anonymous: anonymous);
          if (title == null) return const SizedBox.shrink();
          return Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: Text(
              '${title.emoji} ${title.title}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: textAlign,
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: context.pal.acct),
            ),
          );
        },
      );
}

/// 내 칭호가 바뀌면 이미 떠 있는 목록·상세도 다시 그림
final ValueNotifier<int> myRideStatsRevision = ValueNotifier(0);

/// 동행 기록을 한 번만 불러와 그림. 불러오기 전이거나 못 읽으면 아무것도 보이지 않음
class RideStatsBuilder extends StatefulWidget {
  final String? uid;
  final Widget Function(BuildContext context, RideStats stats) builder;
  const RideStatsBuilder({super.key, required this.uid, required this.builder});

  @override
  State<RideStatsBuilder> createState() => _RideStatsBuilderState();
}

class _RideStatsBuilderState extends State<RideStatsBuilder> {
  Future<RideStats?>? _stats;

  @override
  void initState() {
    super.initState();
    _load();
    myRideStatsRevision.addListener(_onMyStatsChanged);
  }

  @override
  void dispose() {
    myRideStatsRevision.removeListener(_onMyStatsChanged);
    super.dispose();
  }

  void _onMyStatsChanged() {
    if (widget.uid != null && widget.uid == gCurrentUser?.id) setState(_load);
  }

  @override
  void didUpdateWidget(RideStatsBuilder old) {
    super.didUpdateWidget(old);
    if (old.uid != widget.uid) _load();
  }

  void _load() {
    final uid = widget.uid ?? '';
    try {
      _stats = !kShowRideCount || uid.isEmpty
          ? null
          : (RideCountText.debugFetch ?? AppFirebaseService.instance.fetchRideStats)(uid);
    } catch (e) {
      _stats = null; // 파이어베이스를 켜지 못했어도 목록은 보여야 함
      debugPrint('동행 기록을 불러오지 못함: $e');
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<RideStats?>(
        future: _stats,
        builder: (context, snap) => snap.data == null ? const SizedBox.shrink() : widget.builder(context, snap.data!),
      );
}

/// 이름 대신 별칭을 쓰는 방(익명방·매칭방)인지. 이런 방에서는 프로필 사진을 보여주지 않음
bool roomHidesIdentity(RidePost post) =>
    !post.isOperatorRoom && (post.isAnonymous || post.purpose.contains('매칭') || post.purpose.contains('랜덤'));

/// 대화방에서 상대 사진을 눌렀을 때 뜨는 프로필
void showPublicProfileSheet(
  BuildContext context, {
  required String name,
  required PublicProfile? profile,
  required bool hidePhoto,
  String? uid,
  VoidCallback? onBlock,
  VoidCallback? onReport,
}) {
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: context.pal.card,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) {
      final pal = ctx.pal;
      final photo = hidePhoto ? null : profile?.photoUrl;
      Widget row(String label, String value) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 11),
            child: Row(
              children: [
                Text(label, style: TextStyle(fontSize: 14, color: pal.sub)),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    value.isEmpty ? '-' : value,
                    textAlign: TextAlign.end,
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: pal.text),
                  ),
                ),
              ],
            ),
          );
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              GestureDetector(
                onTap: photo == null
                    ? null
                    : () => showDialog<void>(
                          context: ctx,
                          builder: (d) => GestureDetector(
                            onTap: () => Navigator.pop(d),
                            child: InteractiveViewer(child: Center(child: Image.network(photo))),
                          ),
                        ),
                child: ProfileAvatar(photoUrl: photo, discipline: profile?.preferredDiscipline ?? '', size: 92),
              ),
              const SizedBox(height: 12),
              RiderTitleText(uid: uid, anonymous: hidePhoto, textAlign: TextAlign.center),
              Text(name, textAlign: TextAlign.center, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: pal.text)),
              const SizedBox(height: 4),
              RideCountText(uid: uid, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: pal.sub)),
              RiderBadgeChips(uid: uid, anonymous: hidePhoto, alignment: WrapAlignment.center, padding: const EdgeInsets.only(top: 10)),
              const SizedBox(height: 12),
              if (profile != null && profile.isPublic)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  decoration: BoxDecoration(color: pal.card2, borderRadius: BorderRadius.circular(14)),
                  child: Column(
                    children: [
                      row('홈 스키장', profile.homeResort),
                      row('주 종목', profile.preferredDiscipline),
                      row('라이딩 레벨', profile.level),
                      row('연령대', profile.ageGroup),
                    ],
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  child: Text(
                    profile == null ? '아직 등록된 프로필 정보가 없어요' : '비공개 프로필이에요',
                    style: TextStyle(fontSize: 14, color: pal.sub),
                  ),
                ),
              if (hidePhoto) ...[
                const SizedBox(height: 10),
                Text('별명으로 대화하는 방이라 프로필 사진은 보이지 않아요', style: TextStyle(fontSize: 12, color: pal.sub)),
              ],
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (onReport != null)
                    TextButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        onReport();
                      },
                      child: Text('신고', style: TextStyle(fontSize: 13, color: pal.sub)),
                    ),
                  if (onBlock != null)
                    TextButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        onBlock();
                      },
                      child: Text('차단', style: TextStyle(fontSize: 13, color: pal.danger)),
                    ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// 같은 사람이 같은 시각(분)에 이어서 보낸 메시지는 한 묶음: 사진·이름은 첫 줄, 시각은 마지막 줄에만
bool isSameChatGroup(ChatMessage? a, ChatMessage? b) {
  if (a == null || b == null || a.isSystem || b.isSystem || a.isMe != b.isMe) return false;
  if (a.sender != b.sender || a.senderUid != b.senderUid) return false;
  final x = a.time, y = b.time;
  return x.year == y.year && x.month == y.month && x.day == y.day && x.hour == y.hour && x.minute == y.minute;
}
