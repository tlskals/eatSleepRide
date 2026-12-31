part of '../main.dart';

// 🛡️ Apple Guideline 1.2: 피드에서 즉시 숨김(Immediate Removal) 처리된 항목 ID 세트 및 영구 로컬 캐시
final Set<String> gHiddenContentIds = <String>{};

// 🚫 양방향 차단: 나를 차단한 사용자 uid 목록 (users.blockedUsers에 내 uid/닉네임이 들어 있는 문서)
//    차단당한 쪽에서도 차단한 사람의 글·댓글·후기가 보이지 않고, 그 사람이 있는 모임에는 참여할 수 없음
final Set<String> gBlockedByUids = <String>{};
bool isBlockedByUser(String? uid) => uid != null && uid.isNotEmpty && gBlockedByUids.contains(uid);

Future<void> loadHiddenContentIds() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList('hidden_content_ids') ?? [];
    gHiddenContentIds.addAll(list);
  } catch (e) {
    debugPrint('Error loading hidden content ids: $e');
  }
}

Future<void> hideContentPermanently(String id) async {
  gHiddenContentIds.add(id);
  try {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList('hidden_content_ids') ?? [];
    if (!list.contains(id)) {
      list.add(id);
      await prefs.setStringList('hidden_content_ids', list);
    }
  } catch (e) {
    debugPrint('Error saving hidden content id: $e');
  }
}


// -------------------------------------------------------------
// OAuth 소셜 인증 및 사용자 프로필 모델 (카카오, Apple, Google 전용)
// -------------------------------------------------------------

enum SocialAuthProvider {
  kakao,
  apple,
  google,
}

// -------------------------------------------------------------
// 슬로프 배지 모델
// -------------------------------------------------------------

class RiderBadge {
  final String id;
  final String title;
  final String emoji;
  final String description;
  final bool isUnlocked;
  final String unlockedDate;

  const RiderBadge({
    required this.id,
    required this.title,
    required this.emoji,
    required this.description,
    required this.isUnlocked,
    this.unlockedDate = '',
  });
}

const String kPointRankBadgeId = 'point_rank';

/// 🤝 서버가 매일 새벽 집계한 동행 기록 (ride_counts/{uid}, 기준은 functions/ride_counts.js)
class RideStats {
  final int count; // 전체
  final int postCount; // 모집글·매칭 (뉴비존 제외)
  final int teachCount; // 뉴비존에서 스승으로 탄 횟수
  final int resortCount; // 같이 탄 스키장 수
  final int pointRank; // 현재 파우더 포인트 순위 1~3 (아니면 0). 서버가 10분마다 갱신
  final bool point2500; // 2,500P를 달성한 적 있음
  final int snowTier; // 설질 뱃지 단계 0~3
  final String titleId; // 칭호로 고른 뱃지 id (없으면 빈 값)
  final bool badgesHidden; // 본인이 칭호와 뱃지를 숨김
  const RideStats({
    this.count = 0,
    this.postCount = 0,
    this.teachCount = 0,
    this.resortCount = 0,
    this.pointRank = 0,
    this.point2500 = false,
    this.snowTier = 0,
    this.titleId = '',
    this.badgesHidden = false,
  });

  factory RideStats.fromMap(Map<String, dynamic>? d) {
    int n(String key) => (d?[key] as num?)?.toInt() ?? 0;
    return RideStats(
      count: n('count'),
      postCount: n('postCount'),
      teachCount: n('teachCount'),
      resortCount: n('resortCount'),
      pointRank: n('pointRank'),
      point2500: d?['point2500'] == true,
      snowTier: n('snowTier'),
      titleId: '${d?['title'] ?? ''}',
      badgesHidden: d?['badgesHidden'] == true,
    );
  }

  /// 내 화면용: 이름을 숨겨도 내 순위 뱃지는 나에게 보임
  RideStats withMyPoints({required int rank, required int points}) => _copy(
        pointRank: rank >= 1 && rank <= 3 ? rank : 0,
        point2500: point2500 || points >= 2500,
        snowTier: snowTierOf(points),
      );

  /// 내 칭호·숨기기 설정을 서버 반영을 기다리지 않고 바로 적용
  RideStats withMySettings(UserProfile me) =>
      _copy(titleId: me.titleBadgeId, badgesHidden: me.badgesHidden, snowTier: snowTierOf(me.snowPoints));

  RideStats _copy({int? pointRank, bool? point2500, int? snowTier, String? titleId, bool? badgesHidden}) => RideStats(
        count: count,
        postCount: postCount,
        teachCount: teachCount,
        resortCount: resortCount,
        pointRank: pointRank ?? this.pointRank,
        point2500: point2500 ?? this.point2500,
        snowTier: snowTier ?? this.snowTier,
        titleId: titleId ?? this.titleId,
        badgesHidden: badgesHidden ?? this.badgesHidden,
      );

  static int snowTierOf(int points) => const [50, 150, 300].where((p) => points >= p).length;

  static RiderBadge _badge(String id, String emoji, String title, String description, bool done) => RiderBadge(
        id: id,
        emoji: emoji,
        title: title,
        description: description,
        isUnlocked: done,
        unlockedDate: done ? '조건 달성' : '미획득',
      );

  static List<RiderBadge> snowBadges(int tier) => [
        _badge('powder_sprout', '❄️', '설질 새싹', '설질 포인트 50P 이상 달성 시 획득', tier >= 1),
        _badge('powder_collector', '✨', '파우더 수집가', '설질 포인트 150P 이상 달성 시 획득', tier >= 2),
        _badge('powder_ambassador', '👑', '설질 앰버서더', '설질 포인트 300P 이상 달성 시 획득', tier >= 3),
      ];

  /// 포인트 뱃지: 2,500P 달성 → 1~3위인 동안에는 순위 뱃지 (내려오면 다시 2,500P 뱃지)
  List<RiderBadge> get pointBadges => [
        _badge('point_2500', '💎', '파우더 레전드', '파우더 포인트 2,500P 이상 달성 시 획득', point2500),
        _badge(
          kPointRankBadgeId,
          const {1: '🥇', 2: '🥈', 3: '🥉'}[pointRank] ?? '🥇',
          pointRank > 0 ? '포인트 $pointRank위' : '포인트 TOP 3',
          '파우더 포인트 1~3위인 동안에만 받는 특별 뱃지예요. 순위가 바뀌면 함께 바뀌어요.',
          pointRank > 0,
        ),
      ];

  /// 종류마다 낮은 단계부터. 이름·설명을 바꿔도 기록은 그대로
  List<List<RiderBadge>> get _badgeGroups {
    const badge = _badge;
    return [
      [
        badge('first_ride', '⛷️', '첫 동행 성사', '모집글·매칭으로 같이타요 1회 완료 시 획득', postCount >= 1),
        badge('ride_veteran', '🏂', '동행 베테랑', '모집글·매칭으로 같이타요 5회 이상 완료 시 획득', postCount >= 5),
        badge('ride_master', '🏆', '슬로프 마스터', '모집글·매칭으로 같이타요 10회 이상 완료 시 획득', postCount >= 10),
      ],
      [
        badge('teach_1', '🌱', '뉴비 키우기', '뉴비존에서 일일스승으로 1회 같이 타면 획득', teachCount >= 1),
        badge('teach_5', '🧺', '뉴비 수집가', '뉴비존에서 일일스승으로 5회 이상 같이 타면 획득', teachCount >= 5),
        badge('teach_10', '😈', '뉴비 학살자', '뉴비존에서 일일스승으로 10회 이상 같이 타면 획득', teachCount >= 10),
      ],
      [
        badge('resort_3', '🧭', '원정 라이더', '서로 다른 스키장 3곳에서 같이 타면 획득', resortCount >= 3),
        badge('resort_5', '🚠', '전국구 라이더', '서로 다른 스키장 5곳에서 같이 타면 획득', resortCount >= 5),
        badge('resort_13', '🏔️', '전국 제패', '스키장 13곳 모두에서 같이 타면 획득', resortCount >= 13),
      ],
    ];
  }

  List<RiderBadge> get badges => [for (final g in _badgeGroups) ...g];

  /// 이름 아래에 나열할 획득 뱃지 전부. 포인트 → 종류마다 높은 단계부터
  /// 1~3위인 동안에는 순위 뱃지가 2,500P 뱃지를 대신하고, 익명으로 쓰는 곳에서는 순위 뱃지를 뺌
  /// (순위표의 이름과 맞춰 보면 누구인지 알 수 있어서)
  List<RiderBadge> earnedBadges({required bool anonymous}) => badgesHidden ? const [] : [
        ?[for (final b in pointBadges) if (b.isUnlocked && (!anonymous || b.id != kPointRankBadgeId)) b].lastOrNull,
        for (final g in [..._badgeGroups, snowBadges(snowTier)])
          for (final b in g.reversed)
            if (b.isUnlocked) b,
      ];

  /// 칭호로 고른 뱃지. 획득하지 않은 뱃지면 null, 익명으로 쓰는 곳에서는 순위 칭호도 숨김
  RiderBadge? titleBadge({required bool anonymous}) {
    if (badgesHidden || titleId.isEmpty || (anonymous && titleId == kPointRankBadgeId)) return null;
    return [...badges, ...snowBadges(snowTier), ...pointBadges].where((b) => b.id == titleId && b.isUnlocked).firstOrNull;
  }
}

class UserProfile {
  RideStats rideStats = const RideStats();
  final String id;
  final SocialAuthProvider provider;
  final String email;
  String nickname;
  String preferredDiscipline;
  String homeResort;
  String level;
  String ageGroup; // 🎂 연령대 ('20대', '30대', '40대')
  String? photoUrl; // 👤 프로필 사진 (없으면 주종목 펭귄)
  bool profilePublic; // 👤 대화방에서 라이딩 정보(홈·종목·레벨·연령대) 공개 여부
  final DateTime joinedAt;

  // 🏂 나의 슬로프 활동 지표 & 계정 가꾸기 데이터
  int completedRidesCount; // 같이타요 성사 횟수
  int taggedReviewsCount; // 태그/작성된 후기 개수
  int snowPoints; // 슬로프 파우더 포인트
  String riderTitle; // 라이더 등급/칭호
  String titleBadgeId; // 🎖️ 칭호로 고른 뱃지 id (없으면 빈 값)
  bool badgesHidden; // 🙈 다른 사람에게 칭호와 뱃지 숨기기
  List<String> blockedUsers; // 차단한 사용자 닉네임 목록
  bool matchNotification; // 🌱 뉴비존 신청·수락 및 동행·파티 매칭 알림 수신 여부
  bool chatNotification; // 💬 대화방 새 채팅 메시지 알림 수신 여부
  bool baseResortNotification; // 🏔️ 내 베이스 스키장 새 글(같이타요·뉴비존, 매칭 제외) 푸시 알림 (기본 OFF, 설정 필수)
  bool eventNotification; // 🎁 시즌 이벤트 및 혜택 알림 수신 동의 여부 (정보통신망법)
  DateTime? eventConsentDate; // 수신 동의/변경 일시
  DateTime? lastSnowPointDate;
  DateTime? lastPostPointDate; // ✍️ 모집글 작성 포인트를 마지막으로 받은 일시
  bool rankingNamePublic; // ❄️ 파우더 순위에 내 이름 공개 여부 (기본: 숨김)
  DateTime? lastAttendanceDate; // 📅 매일 첫 접속 출석체크 일시

  // 🚨 신고 및 단계별 제재 (1회: 24h, 2회: 72h, 3회: 144h, 4회: 영구정지)
  int sanctionCount;
  DateTime? sanctionUntil;
  bool isPermanentlyBanned;
  String? sanctionReason;

  bool get isCurrentlySanctioned {
    if (isPermanentlyBanned) return true;
    if (sanctionUntil != null && DateTime.now().isBefore(sanctionUntil!)) {
      return true;
    }
    return false;
  }

  bool get hasEarnedSnowPointToday {
    if (lastSnowPointDate == null) return false;
    final cutoff = AppFirebaseService.getDailySnowPointCutoffTime();
    return lastSnowPointDate!.isAfter(cutoff);
  }

  /// 모집글 작성 포인트는 하루 한 번
  bool get hasEarnedPostPointToday {
    final last = lastPostPointDate, now = DateTime.now();
    return last != null && last.year == now.year && last.month == now.month && last.day == now.day;
  }

  bool get hasCheckedInToday {
    if (lastAttendanceDate == null) return false;
    final now = DateTime.now();
    return lastAttendanceDate!.year == now.year &&
           lastAttendanceDate!.month == now.month &&
           lastAttendanceDate!.day == now.day;
  }

  /// 🎖️ 동행 기록(rideStats) 및 설질 포인트(snowPoints) 기준 실시간 자동 언락 뱃지
  List<RiderBadge> get badges => [
    ...rideStats.badges,
    ...RideStats.snowBadges(RideStats.snowTierOf(snowPoints)),
    ...rideStats.pointBadges,
  ];

  /// 내가 고른 칭호 (획득한 뱃지만)
  RiderBadge? get titleBadge => badges.where((b) => b.id == titleBadgeId && b.isUnlocked).firstOrNull;

  String get effectiveRiderTitle {
    if (completedRidesCount >= 5 || snowPoints >= 300) {
      return '골드 마스터';
    } else if (completedRidesCount >= 3 || snowPoints >= 150) {
      return '실버 라이더';
    } else if (completedRidesCount >= 1 || snowPoints >= 50) {
      return '슬로프 라이더';
    }
    return riderTitle.isNotEmpty ? riderTitle : '비기너 라이더';
  }

  UserProfile({
    required this.id,
    required this.provider,
    required this.email,
    required this.nickname,
    this.preferredDiscipline = '스노보드',
    this.homeResort = '비발디파크',
    this.level = '중급',
    this.ageGroup = '20대',
    this.photoUrl,
    this.profilePublic = false,
    required this.joinedAt,
    this.completedRidesCount = 0,
    this.taggedReviewsCount = 0,
    this.snowPoints = 0,
    String? riderTitle,
    List<RiderBadge>? badges,
    List<String>? blockedUsers,
    this.matchNotification = true,
    this.chatNotification = true,
    this.baseResortNotification = false,
    this.eventNotification = true,
    this.eventConsentDate,
    this.lastSnowPointDate,
    this.lastPostPointDate,
    this.rankingNamePublic = false,
    this.titleBadgeId = '',
    this.badgesHidden = false,
    this.lastAttendanceDate,
    this.sanctionCount = 0,
    this.sanctionUntil,
    this.isPermanentlyBanned = false,
    this.sanctionReason,
  })  : riderTitle = riderTitle ?? '비기너 라이더',
        blockedUsers = blockedUsers ?? [];

  String get disciplineAvatarAsset {
    if (preferredDiscipline.contains('보드')) {
      return 'assets/logos/penguin_board.png';
    }
    return 'assets/logos/penguin_ski.png';
  }

  String get providerDisplayName {
    switch (provider) {
      case SocialAuthProvider.kakao:
        return '카카오 계정 연동';
      case SocialAuthProvider.apple:
        return 'Apple ID 연동';
      case SocialAuthProvider.google:
        return 'Google 계정 연동';
    }
  }

  Color get providerColor {
    switch (provider) {
      case SocialAuthProvider.kakao:
        return const Color(0xFFFEE500);
      case SocialAuthProvider.apple:
        return Colors.black;
      case SocialAuthProvider.google:
        return Colors.white;
    }
  }

  Color get providerTextColor {
    switch (provider) {
      case SocialAuthProvider.kakao:
        return const Color(0xFF191919);
      case SocialAuthProvider.apple:
        return Colors.white;
      case SocialAuthProvider.google:
        return const Color(0xFF1F1F1F);
    }
  }

  bool isUserBlocked(String nicknameOrUid, {String? uid}) {
    // 1. 내 자신은 절대 차단 대상이 아님
    if (uid != null && uid.isNotEmpty && uid == id) return false;
    if (id.isNotEmpty && (nicknameOrUid == id || (uid != null && uid == id))) return false;

    // 2. uid가 제공된 경우 uid로 우선 검사
    if (uid != null && uid.isNotEmpty) {
      if (blockedUsers.any((b) => b.trim().toLowerCase() == uid.trim().toLowerCase())) {
        return true;
      }
    }

    final trimmed = nicknameOrUid.trim();
    if (trimmed.isEmpty) return false;

    // 3. 익명 닉네임 문자열("익명의라이더 A" 등)로는 절대 차단 여부를 판단하지 않음!
    final cleanInput = trimmed.replaceAll(RegExp(r'\s*\([^)]*\)'), '').trim().toLowerCase();
    if (cleanInput.isEmpty ||
        cleanInput.startsWith('익명의') ||
        cleanInput.startsWith('익명') ||
        cleanInput == '시스템' ||
        cleanInput == '나' ||
        cleanInput == '나 (방장)' ||
        cleanInput == nickname.trim().toLowerCase()) {
      return false;
    }

    return blockedUsers.any((blocked) {
      final cleanBlocked = blocked.replaceAll(RegExp(r'\s*\([^)]*\)'), '').trim().toLowerCase();
      if (cleanBlocked.isEmpty || cleanBlocked.startsWith('익명의') || cleanBlocked.startsWith('익명')) {
        return false;
      }
      return cleanBlocked == cleanInput || blocked.toLowerCase() == trimmed.toLowerCase();
    });
  }

  void blockUser(String uidOrNickname) {
    final trimmed = uidOrNickname.trim();
    final clean = trimmed.replaceAll(RegExp(r'\s*\([^)]*\)'), '').trim().toLowerCase();
    // 익명 별칭, 자기 자신, 시스템은 차단 목록에 등록 불가
    if (clean.isEmpty ||
        trimmed == id ||
        clean.startsWith('익명의') ||
        clean.startsWith('익명') ||
        clean == '시스템' ||
        clean == '나' ||
        clean == '나 (방장)' ||
        clean == nickname.trim().toLowerCase()) {
      return;
    }
    if (!blockedUsers.contains(trimmed)) {
      blockedUsers.add(trimmed);
    }
  }

  void unblockUser(String uidOrNickname) {
    final trimmed = uidOrNickname.trim().toLowerCase();
    final clean = trimmed.replaceAll(RegExp(r'\s*\([^)]*\)'), '').trim().toLowerCase();
    blockedUsers.removeWhere((b) {
      final cleanB = b.replaceAll(RegExp(r'\s*\([^)]*\)'), '').trim().toLowerCase();
      return b.toLowerCase() == trimmed || cleanB == clean;
    });
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'provider': provider.name,
      'email': email,
      'nickname': nickname,
      'preferredDiscipline': preferredDiscipline,
      'homeResort': homeResort,
      'level': level,
      'ageGroup': ageGroup,
      'photoUrl': photoUrl,
      'profilePublic': profilePublic,
      'joinedAt': joinedAt.toIso8601String(),
      'completedRidesCount': completedRidesCount,
      'taggedReviewsCount': taggedReviewsCount,
      'snowPoints': snowPoints,
      'riderTitle': riderTitle,
      'blockedUsers': blockedUsers,
      'matchNotification': matchNotification,
      'chatNotification': chatNotification,
      'baseResortNotification': baseResortNotification,
      'eventNotification': eventNotification,
      'eventConsentDate': eventConsentDate?.toIso8601String(),
      'lastSnowPointDate': lastSnowPointDate?.toIso8601String(),
      'lastPostPointDate': lastPostPointDate?.toIso8601String(),
      'rankingNamePublic': rankingNamePublic,
      'titleBadge': titleBadgeId,
      'badgesHidden': badgesHidden,
      'lastAttendanceDate': lastAttendanceDate?.toIso8601String(),
      'sanctionCount': sanctionCount,
      'sanctionUntil': sanctionUntil?.toIso8601String(),
      'isPermanentlyBanned': isPermanentlyBanned,
      'sanctionReason': sanctionReason,
    };
  }

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      id: json['id'] ?? '',
      provider: SocialAuthProvider.values.firstWhere(
        (p) => p.name == json['provider'],
        orElse: () => SocialAuthProvider.kakao,
      ),
      email: json['email'] ?? '',
      nickname: json['nickname'] ?? '',
      preferredDiscipline: json['preferredDiscipline'] ?? '스노보드',
      homeResort: json['homeResort'] ?? '비발디파크',
      level: json['level'] ?? '중급',
      ageGroup: json['ageGroup'] ?? '20대',
      photoUrl: json['photoUrl'] as String?,
      profilePublic: json['profilePublic'] == true,
      joinedAt: json['joinedAt'] != null
          ? DateTime.tryParse(json['joinedAt']) ?? DateTime.now()
          : DateTime.now(),
      completedRidesCount: json['completedRidesCount'] ?? 0,
      taggedReviewsCount: json['taggedReviewsCount'] ?? 0,
      snowPoints: json['snowPoints'] ?? 0,
      riderTitle: json['riderTitle'] ?? '비기너 라이더',
      blockedUsers: (List<String>.from(json['blockedUsers'] ?? []))
          .where((b) {
            final lower = b.trim().toLowerCase();
            return lower.isNotEmpty &&
                !lower.startsWith('익명의') &&
                !lower.startsWith('익명') &&
                lower != '시스템' &&
                lower != '나' &&
                lower != '나 (방장)';
          })
          .toList(),
      matchNotification: json['matchNotification'] ?? true,
      chatNotification: json['chatNotification'] ?? true,
      baseResortNotification: json['baseResortNotification'] ?? false,
      eventNotification: json['eventNotification'] ?? true,
      eventConsentDate: json['eventConsentDate'] != null
          ? DateTime.tryParse(json['eventConsentDate'])
          : null,
      lastSnowPointDate: json['lastSnowPointDate'] != null
          ? DateTime.tryParse(json['lastSnowPointDate'])
          : null,
      lastPostPointDate: DateTime.tryParse('${json['lastPostPointDate'] ?? ''}'),
      rankingNamePublic: json['rankingNamePublic'] == true,
      titleBadgeId: '${json['titleBadge'] ?? ''}',
      badgesHidden: json['badgesHidden'] == true,
      lastAttendanceDate: json['lastAttendanceDate'] != null
          ? DateTime.tryParse(json['lastAttendanceDate'])
          : null,
      sanctionCount: json['sanctionCount'] ?? 0,
      sanctionUntil: json['sanctionUntil'] != null
          ? DateTime.tryParse(json['sanctionUntil'])
          : null,
      isPermanentlyBanned: json['isPermanentlyBanned'] ?? false,
      sanctionReason: json['sanctionReason'],
    );
  }
}

// -------------------------------------------------------------
// 기본 로그인 사용자 (반응형 전역 상태 노티파이어)
// -------------------------------------------------------------
class CurrentUserNotifier extends ValueNotifier<UserProfile?> {
  CurrentUserNotifier(super.value);

  void notifyChanged() {
    notifyListeners();
  }
}

final CurrentUserNotifier gCurrentUserNotifier = CurrentUserNotifier(null);

UserProfile? get gCurrentUser => gCurrentUserNotifier.value;
set gCurrentUser(UserProfile? val) {
  gCurrentUserNotifier.value = val;
  gCurrentUserNotifier.notifyChanged();
}

void notifyCurrentUserChanged() {
  gCurrentUserNotifier.notifyChanged();
}

/// 🗑️ 이번 세션에서 삭제한 모집글 ID (Firestore 스트림 반영 전에도 1인 1글 제한에서 즉시 제외)
final Set<String> gDeletedRidePostIds = <String>{};

/// 모집글 삭제 후 로컬 상태 정리 (삭제 즉시 새 글 작성 가능하도록)
/// 🕯️ 모집글 삭제(방 종료): 다른 참여자가 있으면 바로 지우지 않고 '종료' 처리해서
///    참여자들이 24시간 동안 대화 내용을 볼 수 있게 함. 혼자였던 글은 바로 삭제.
Future<void> endRidePostRoom(RidePost post) async {
  if (post.id.isEmpty) return;
  final myUid = gCurrentUser?.id ?? '';
  // 화면을 연 뒤에 들어온 참여자가 있을 수 있으므로, 화면의 post 가 아니라 서버 최신 참여자로 판단
  // (예전엔 오래된 post 로 '혼자'라고 보고 즉시 삭제해, 나중에 들어온 참여자의 대화방이 사라졌음)
  try {
    final deleted = await AppFirebaseService.instance.deleteRidePostIfAlone(post.id, myUid);
    if (deleted) return;
  } catch (e) {
    // 확인 실패 시 지우지 않고 '종료' 처리 (24시간 열람 유예 후 서버가 정리)
    debugPrint('deleteRidePostIfAlone error: $e');
  }
  // 종료 버튼이 두 번 눌려도 안내는 한 번만 남김
  if (!await AppFirebaseService.instance.closeRidePost(post.id)) return;
  try {
    await AppFirebaseService.instance.sendChatMessage(
      post.id,
      ChatMessage(
        sender: '시스템',
        text: '방장이 모임을 종료했습니다.\n대화 내용은 24시간 동안 볼 수 있고, 이후 자동으로 삭제됩니다.',
        time: DateTime.now(),
        isSystem: true,
      ),
    );
  } catch (_) {}
}

void markRidePostDeleted(RidePost post) {
  if (post.id.isNotEmpty) gDeletedRidePostIds.add(post.id);
  gRidePosts.removeWhere((p) =>
      (p.id.isNotEmpty && p.id == post.id) ||
      (p.id.isEmpty && p.title == post.title && p.authorName == post.authorName));
  gRidePostsNotifier.value = List<RidePost>.from(gRidePosts);
}

// 🔒 현재 로그인 사용자의 진행 중인 활성 같이타요 모집글 조회 (1인 1글 제한)
// - 작성자 UID 기준으로 판별 (익명 글도 포함), UID가 없는 구버전 글만 닉네임으로 판별
// - 뉴비존 글·랜덤 매칭·삭제한 글·만료된 글은 제외 → 글을 삭제하면 바로 다시 작성 가능
RidePost? getMyActivePost() {
  final myUid = gCurrentUser?.id ?? '';
  final myNick = gCurrentUser?.nickname ?? '';
  if (myUid.isEmpty && myNick.isEmpty) return null;
  return gRidePosts.cast<RidePost?>().firstWhere(
    (p) {
      if (p == null) return false;
      if (p.isNewbiePost || p.isExpired || p.isClosed || p.purpose.contains('랜덤')) return false;
      if (p.id.isNotEmpty && gDeletedRidePostIds.contains(p.id)) return false;
      final uid = p.authorUid ?? '';
      if (uid.isNotEmpty) return myUid.isNotEmpty && uid == myUid;
      return myNick.isNotEmpty && p.authorName == myNick;
    },
    orElse: () => null,
  );
}

/// 🔒 로그인 여부 전역 검증 및 소셜 로그인 유도 모달
bool ensureUserLoggedIn(BuildContext context, {String actionName = '이 기능'}) {
  if (gCurrentUser != null) return true;
  showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      title: Row(
        children: [
          Icon(Icons.lock_rounded, color: context.pal.acct, size: 24),
          SizedBox(width: 8),
          Text('로그인이 필요합니다', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
        ],
      ),
      content: Text(
        '$actionName을(를) 이용하시려면 로그인이 필요합니다.\n\n카카오, Apple, Google 소셜 계정으로 3초 만에 안전하게 시작해보세요',
        style: TextStyle(fontSize: 13.5, height: 1.45, color: context.pal.text),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text('취소', style: TextStyle(color: context.pal.sub)),
        ),
        ElevatedButton(
          onPressed: () {
            Navigator.pop(ctx);
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const LoginScreen()),
            );
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: context.pal.acc,
            foregroundColor: context.pal.on,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
          child: const Text('소셜 로그인하기'),
        ),
      ],
    ),
  );
  return false;
}

// ✍️ 안전한 모집글 작성 화면 오픈 핸들러 (로그인 검증 / 1인 1글 제한 / 탈주 페널티 전방위 검증)
Future<void> tryOpenWriteRidePostScreen(
  BuildContext context, {
  VoidCallback? onPostCreated,
  String? initialResortName,
}) async {
  // 0. 로그인 여부 및 이용 제재 확인
  if (!ensureUserLoggedIn(context, actionName: '모집글을 작성')) return;
  if (checkUserSanctionAndAlert(context)) return;

  // 2. 1인 1 활성 모집글 제한 검사
  final activePost = getMyActivePost();
  if (activePost != null) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(Icons.info_outline_rounded, color: context.pal.acct, size: 22),
            SizedBox(width: 8),
            Text('진행 중인 모집글 안내', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
          ],
        ),
        content: Text(
          '\'${activePost.title}\' 모집글이 현재 진행 중입니다.\n\n같이타요는 원활한 매칭을 위해 한 번에 1개의 모집글만 등록할 수 있습니다. 기존 글을 삭제하면 바로 새 글을 작성할 수 있어요. (삭제하지 않으면 일정 다음날 02시에 자동 만료됩니다)',
          style: const TextStyle(fontSize: 13.5, height: 1.45),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('닫기', style: TextStyle(color: context.pal.sub)),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => RidePostDetailScreen(post: activePost)),
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: context.pal.acc,
              foregroundColor: context.pal.on,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text('내 모집글 보기'),
          ),
        ],
      ),
    );
    return;
  }

  final result = await Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => WriteRidePostScreen(initialResortName: initialResortName)),
  );
  if (result == true) {
    onPostCreated?.call();
  }
}

// -------------------------------------------------------------
// 같이 탔어요 (후기 & 설질 피드) 데이터 모델
// -------------------------------------------------------------
