part of '../main.dart';

// 🛡️ Apple Guideline 1.2: 피드에서 즉시 숨김(Immediate Removal) 처리된 항목 ID 세트 및 영구 로컬 캐시
final Set<String> gHiddenContentIds = <String>{};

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

class UserProfile {
  final String id;
  final SocialAuthProvider provider;
  final String email;
  String nickname;
  String preferredDiscipline;
  String homeResort;
  String level;
  String ageGroup; // 🎂 연령대 ('20대', '30대', '40대')
  final DateTime joinedAt;

  // 🏂 나의 슬로프 활동 지표 & 계정 가꾸기 데이터
  int completedRidesCount; // 같이타요 성사 횟수
  int taggedReviewsCount; // 태그/작성된 후기 개수
  int snowPoints; // 슬로프 파우더 포인트
  String riderTitle; // 라이더 등급/칭호
  List<String> blockedUsers; // 차단한 사용자 닉네임 목록
  bool matchNotification; // 🌱 뉴비존 신청·수락 및 동행·파티 매칭 알림 수신 여부
  bool chatNotification; // 💬 대화방 새 채팅 메시지 알림 수신 여부
  bool baseResortNotification; // 🏔️ 내 베이스 스키장 새 글(같이타요·뉴비존, 매칭 제외) 푸시 알림 (기본 OFF, 설정 필수)
  bool eventNotification; // 🎁 시즌 이벤트 및 혜택 알림 수신 동의 여부 (정보통신망법)
  DateTime? eventConsentDate; // 수신 동의/변경 일시
  DateTime? lastSnowPointDate;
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

  bool get hasCheckedInToday {
    if (lastAttendanceDate == null) return false;
    final now = DateTime.now();
    return lastAttendanceDate!.year == now.year &&
           lastAttendanceDate!.month == now.month &&
           lastAttendanceDate!.day == now.day;
  }

  /// 🎖️ 동행 성사 횟수(completedRidesCount) 및 설질 포인트(snowPoints) 기준 실시간 자동 언락 뱃지
  List<RiderBadge> get badges => [
    RiderBadge(
      id: 'first_ride',
      title: '첫 동행 성사',
      emoji: '⛷️',
      description: '첫 같이타요 슬로프 동행 1회 완료 시 획득',
      isUnlocked: completedRidesCount >= 1,
      unlockedDate: completedRidesCount >= 1 ? '조건 달성' : '미획득',
    ),
    RiderBadge(
      id: 'ride_veteran',
      title: '동행 베테랑',
      emoji: '🏂',
      description: '슬로프 동행 3회 이상 완료 시 획득',
      isUnlocked: completedRidesCount >= 3,
      unlockedDate: completedRidesCount >= 3 ? '조건 달성' : '미획득',
    ),
    RiderBadge(
      id: 'ride_master',
      title: '슬로프 마스터',
      emoji: '🏆',
      description: '슬로프 동행 5회 이상 완료 시 획득',
      isUnlocked: completedRidesCount >= 5,
      unlockedDate: completedRidesCount >= 5 ? '조건 달성' : '미획득',
    ),
    RiderBadge(
      id: 'powder_sprout',
      title: '설질 새싹',
      emoji: '❄️',
      description: '설질 포인트 50P 이상 달성 시 획득',
      isUnlocked: snowPoints >= 50,
      unlockedDate: snowPoints >= 50 ? '조건 달성' : '미획득',
    ),
    RiderBadge(
      id: 'powder_collector',
      title: '파우더 수집가',
      emoji: '✨',
      description: '설질 포인트 150P 이상 달성 시 획득',
      isUnlocked: snowPoints >= 150,
      unlockedDate: snowPoints >= 150 ? '조건 달성' : '미획득',
    ),
    RiderBadge(
      id: 'powder_ambassador',
      title: '설질 앰버서더',
      emoji: '👑',
      description: '설질 포인트 300P 이상 달성 시 획득',
      isUnlocked: snowPoints >= 300,
      unlockedDate: snowPoints >= 300 ? '조건 달성' : '미획득',
    ),
  ];

  String get effectiveRiderTitle {
    if (completedRidesCount >= 5 || snowPoints >= 300) {
      return '골드 마스터 🏆';
    } else if (completedRidesCount >= 3 || snowPoints >= 150) {
      return '실버 라이더 🏂';
    } else if (completedRidesCount >= 1 || snowPoints >= 50) {
      return '슬로프 라이더 ⛷️';
    }
    return riderTitle.isNotEmpty ? riderTitle : '비기너 라이더 🏂';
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
    this.lastAttendanceDate,
    this.sanctionCount = 0,
    this.sanctionUntil,
    this.isPermanentlyBanned = false,
    this.sanctionReason,
  })  : riderTitle = riderTitle ?? '비기너 라이더 🏂',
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
      joinedAt: json['joinedAt'] != null
          ? DateTime.tryParse(json['joinedAt']) ?? DateTime.now()
          : DateTime.now(),
      completedRidesCount: json['completedRidesCount'] ?? 0,
      taggedReviewsCount: json['taggedReviewsCount'] ?? 0,
      snowPoints: json['snowPoints'] ?? 0,
      riderTitle: json['riderTitle'] ?? '비기너 라이더 🏂',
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

// 1일 랜덤 매칭 횟수 제한 (클린한 만남 & 어뷰징 방지: 1일 2회)
int gDailyRandomMatchLimit = 2;
int gDailyRandomMatchRemaining = 2;
DateTime? gLastMatchCountDate;

Future<void> loadDailyMatchCount() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final todayStr = DateTime.now().toIso8601String().substring(0, 10);
    final savedDate = prefs.getString('daily_match_count_date') ?? '';
    if (savedDate == todayStr) {
      gDailyRandomMatchRemaining = prefs.getInt('daily_match_remaining') ?? 2;
    } else {
      gDailyRandomMatchRemaining = 2;
      await prefs.setString('daily_match_count_date', todayStr);
      await prefs.setInt('daily_match_remaining', 2);
    }
  } catch (e) {
    debugPrint('Error loading daily match count: $e');
  }
}

Future<void> consumeMatchTicket() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final todayStr = DateTime.now().toIso8601String().substring(0, 10);
    gDailyRandomMatchRemaining = (gDailyRandomMatchRemaining - 1).clamp(0, 2);
    await prefs.setString('daily_match_count_date', todayStr);
    await prefs.setInt('daily_match_remaining', gDailyRandomMatchRemaining);
  } catch (e) {
    debugPrint('Error saving match ticket: $e');
  }
}
DateTime? gPostBanUntil; // 🚨 랜덤 매칭 중도 퇴장 탈주 시 2시간 작성/참여 페널티 만료 시간
DateTime? gPartySkipCooldownUntil; // ⏱️ 파티 수락 창에서 '다음에 하기' 거절(또는 강제종료 이탈) 시 5분간 매칭 제한 만료 시간
bool gBypassWritingHoursForQA = false; // 🛠️ QA 샌드박스용 시간제한 우회

Duration getRemainingSkipCooldown() {
  if (gPartySkipCooldownUntil == null) return Duration.zero;
  final diff = gPartySkipCooldownUntil!.difference(DateTime.now());
  return diff.isNegative ? Duration.zero : diff;
}

Future<void> loadMatchPenaltyState() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    int maxUntilMs = prefs.getInt('party_skip_cooldown_until_ms') ?? 0;

    final uid = gCurrentUser?.id;
    if (uid != null && uid.isNotEmpty) {
      final userUntilMs = prefs.getInt('party_skip_cooldown_until_$uid') ?? 0;
      if (userUntilMs > maxUntilMs) maxUntilMs = userUntilMs;
    }

    // 🛡️ 악용 방지: 매칭 수락 모달이 뜬 상태에서 버튼 대신 앱을 강제 종료한 경우에도 동일하게 5분 페널티 유지 및 방 퇴장 처리
    final pendingPostId = prefs.getString('pending_unaccepted_party_post_id');
    final pendingUserId = prefs.getString('pending_unaccepted_party_user_id');
    final pendingShownMs = prefs.getInt('pending_unaccepted_party_shown_ms') ?? 0;
    if (pendingPostId != null && pendingPostId.isNotEmpty && pendingShownMs > 0) {
      final enforcedUntilMs = pendingShownMs + const Duration(minutes: 5).inMilliseconds;
      if (enforcedUntilMs > maxUntilMs) {
        maxUntilMs = enforcedUntilMs;
        await prefs.setInt('party_skip_cooldown_until_ms', enforcedUntilMs);
        if (pendingUserId != null && pendingUserId.isNotEmpty) {
          await prefs.setInt('party_skip_cooldown_until_$pendingUserId', enforcedUntilMs);
          unawaited(
            AppFirebaseService.instance.savePartySkipCooldown(
              pendingUserId,
              DateTime.fromMillisecondsSinceEpoch(enforcedUntilMs),
            ),
          );
        }
      }
      if (pendingUserId != null && pendingUserId.isNotEmpty) {
        unawaited(AppFirebaseService.instance.leaveRidePost(pendingPostId, pendingUserId));
      }
      await prefs.remove('pending_unaccepted_party_post_id');
      await prefs.remove('pending_unaccepted_party_user_id');
      await prefs.remove('pending_unaccepted_party_shown_ms');
    }

    if (maxUntilMs > DateTime.now().millisecondsSinceEpoch) {
      gPartySkipCooldownUntil = DateTime.fromMillisecondsSinceEpoch(maxUntilMs);
    } else {
      gPartySkipCooldownUntil = null;
    }
  } catch (e) {
    debugPrint('Error loading match penalty state: $e');
  }
}

Future<void> markPendingPartyAcceptance(String postId, String userId) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('pending_unaccepted_party_post_id', postId);
    await prefs.setString('pending_unaccepted_party_user_id', userId);
    await prefs.setInt('pending_unaccepted_party_shown_ms', DateTime.now().millisecondsSinceEpoch);
  } catch (_) {}
}

Future<void> clearPendingPartyAcceptance() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('pending_unaccepted_party_post_id');
    await prefs.remove('pending_unaccepted_party_user_id');
    await prefs.remove('pending_unaccepted_party_shown_ms');
  } catch (_) {}
}

Future<void> applyPartySkipCooldown({
  String? postIdToLeave,
  String? userId,
  Duration duration = const Duration(minutes: 5),
}) async {
  final until = DateTime.now().add(duration);
  gPartySkipCooldownUntil = until;
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('pending_unaccepted_party_post_id');
    await prefs.remove('pending_unaccepted_party_user_id');
    await prefs.remove('pending_unaccepted_party_shown_ms');
    await prefs.setInt('party_skip_cooldown_until_ms', until.millisecondsSinceEpoch);
    final targetUid = userId ?? gCurrentUser?.id;
    if (targetUid != null && targetUid.isNotEmpty) {
      await prefs.setInt('party_skip_cooldown_until_$targetUid', until.millisecondsSinceEpoch);
      unawaited(AppFirebaseService.instance.savePartySkipCooldown(targetUid, until));
      if (postIdToLeave != null && postIdToLeave.isNotEmpty) {
        unawaited(AppFirebaseService.instance.leaveRidePost(postIdToLeave, targetUid));
      }
    }
  } catch (e) {
    debugPrint('Error applying skip cooldown: $e');
  }
}

// ⏰ 모집글 작성 가능 시간 (07:00 ~ 익일 02:00) 체크
bool isWritingHoursAllowed() {
  if (gBypassWritingHoursForQA) return true;
  final now = DateTime.now();
  // 새벽 02:00 ~ 06:59:59 (새벽 2시~7시)에는 작성 제한
  if (now.hour >= 2 && now.hour < 7) {
    return false;
  }
  return true;
}

/// 🗑️ 이번 세션에서 삭제한 모집글 ID (Firestore 스트림 반영 전에도 1인 1글 제한에서 즉시 제외)
final Set<String> gDeletedRidePostIds = <String>{};

/// 모집글 삭제 후 로컬 상태 정리 (삭제 즉시 새 글 작성 가능하도록)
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
      if (p.isNewbiePost || p.isExpired || p.purpose.contains('랜덤')) return false;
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
      title: const Row(
        children: [
          Icon(Icons.lock_rounded, color: Color(0xFF2563EB), size: 24),
          SizedBox(width: 8),
          Text('로그인이 필요합니다', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
        ],
      ),
      content: Text(
        '$actionName을(를) 이용하시려면 로그인이 필요합니다.\n\n카카오, Apple, Google 소셜 계정으로 3초 만에 안전하게 시작해보세요 🎿',
        style: const TextStyle(fontSize: 13.5, height: 1.45, color: Colors.black87),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('취소', style: TextStyle(color: Colors.grey)),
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
            backgroundColor: const Color(0xFF2563EB),
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
          child: const Text('소셜 로그인하기'),
        ),
      ],
    ),
  );
  return false;
}

// ✍️ 안전한 모집글 작성 화면 오픈 핸들러 (로그인 검증 / 새벽시간 제한 / 1인 1글 제한 / 탈주 페널티 전방위 검증)
Future<void> tryOpenWriteRidePostScreen(
  BuildContext context, {
  VoidCallback? onPostCreated,
  String? initialResortName,
}) async {
  // 0. 로그인 여부 및 이용 제재 확인
  if (!ensureUserLoggedIn(context, actionName: '모집글을 작성')) return;
  if (checkUserSanctionAndAlert(context)) return;

  // 1. 새벽 글작성 제한 시간대 검사 (02:00 ~ 07:00)
  if (!isWritingHoursAllowed()) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.nightlight_round, color: Color(0xFF6366F1), size: 22),
            SizedBox(width: 8),
            Text('새벽 슬로프 정비 시간', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
          ],
        ),
        content: const Text(
          '새벽 02:00 ~ 오전 07:00에는 슬로프 정비 및 안전을 위해 신규 같이타요 모집글 작성이 제한됩니다.\n\n오전 7시부터 작성하실 수 있습니다. ⛷️',
          style: TextStyle(fontSize: 13.5, height: 1.45),
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(context),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2563EB),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text('확인'),
          ),
        ],
      ),
    );
    return;
  }

  // 2. 1인 1 활성 모집글 제한 검사
  final activePost = getMyActivePost();
  if (activePost != null) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.info_outline_rounded, color: Color(0xFF2563EB), size: 22),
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
            child: const Text('닫기', style: TextStyle(color: Colors.grey)),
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
              backgroundColor: const Color(0xFF2563EB),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text('내 모집글 보기'),
          ),
        ],
      ),
    );
    return;
  }

  // 3. 탈주 페널티 검사
  if (gPostBanUntil != null && DateTime.now().isBefore(gPostBanUntil!)) {
    final remaining = gPostBanUntil!.difference(DateTime.now());
    final minutes = remaining.inMinutes + 1;
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.red, size: 22),
            SizedBox(width: 8),
            Text('모집글 작성 제한', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
          ],
        ),
        content: Text(
          '최근 4인 슬로프 파티 대화방에서 퇴장하여 $minutes분 동안 새 모집글 작성이 제한됩니다.',
          style: const TextStyle(fontSize: 13.5, height: 1.4),
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(context),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade600,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text('확인'),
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
