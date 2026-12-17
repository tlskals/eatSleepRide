part of '../main.dart';

class RideReview {
  final String id;
  final String authorName;
  final String resortName;
  final String snowCondition;
  final int rating;
  final String content;
  final List<String> photoLabels;
  final List<String> tags;
  final DateTime createdAt;
  int likeCount;
  bool isLiked;
  final int commentCount;
  final String? authorUid;
  final bool isAuthor;

  // 🚨 실시간 신고 및 3회 누적 자동 블라인드
  int reportCount;
  bool isBlinded;
  List<String> reportedUserIds;

  RideReview({
    required this.id,
    required this.authorName,
    this.authorUid,
    this.isAuthor = false,
    required this.resortName,
    required this.snowCondition,
    this.rating = 5,
    required this.content,
    this.photoLabels = const [],
    this.tags = const [],
    required this.createdAt,
    this.likeCount = 0,
    this.isLiked = false,
    this.commentCount = 0,
    this.reportCount = 0,
    this.isBlinded = false,
    List<String>? reportedUserIds,
  }) : reportedUserIds = reportedUserIds ?? [];

  // 🛡️ 내가 작성한 후기 여부
  bool get isMyReview {
    if (isAuthor) return true;
    final myUid = gCurrentUser?.id ?? '';
    final myNick = gCurrentUser?.nickname ?? '';
    if (myUid.isNotEmpty && authorUid != null && authorUid == myUid) return true;
    if (myNick.isNotEmpty && authorName.isNotEmpty && authorName == myNick) return true;
    return false;
  }

  // 🛡️ Apple Guideline 1.2: 로컬 피드 즉시 숨김(Immediate Removal) 및 신고 즉시 숨김
  bool get shouldHide =>
      isBlinded ||
      reportCount >= 3 ||
      (!isMyReview && gCurrentUser != null && reportedUserIds.contains(gCurrentUser!.id)) ||
      (!isMyReview && gHiddenContentIds.contains(id));
}

// -------------------------------------------------------------
// ❄️ 실시간 슬로프 설질 한줄평 모델
// -------------------------------------------------------------

class LiveSnowComment {
  final String id;
  final String resortId;
  final String resortName;
  final String authorName;
  final String? authorUid;
  final String content;
  final String snowCondition;
  final String snowConditionEmoji;
  final DateTime createdAt;
  int likes;
  List<String> likedUserNames;
  int reportCount;
  List<String> reportedUserIds;
  bool isBlinded;

  LiveSnowComment({
    required this.id,
    required this.resortId,
    required this.resortName,
    required this.authorName,
    this.authorUid,
    required this.content,
    required this.snowCondition,
    required this.snowConditionEmoji,
    required this.createdAt,
    this.likes = 0,
    List<String>? likedUserNames,
    this.reportCount = 0,
    List<String>? reportedUserIds,
    this.isBlinded = false,
  })  : likedUserNames = likedUserNames ?? [],
        reportedUserIds = reportedUserIds ?? [];

  // 🛡️ 내가 작성한 한줄평 여부
  bool get isMyComment {
    final myUid = gCurrentUser?.id ?? '';
    final myNick = gCurrentUser?.nickname ?? '';
    if (myUid.isNotEmpty && authorUid != null && authorUid == myUid) return true;
    if (myNick.isNotEmpty && authorName.isNotEmpty && authorName == myNick) return true;
    return false;
  }

  // 🛡️ Apple Guideline 1.2: 로컬 피드 즉시 숨김(Immediate Removal)
  bool get shouldHide =>
      isBlinded ||
      reportCount >= 3 ||
      (!isMyComment && gCurrentUser != null && reportedUserIds.contains(gCurrentUser!.id)) ||
      (!isMyComment && gHiddenContentIds.contains(id));
}

// -------------------------------------------------------------
// 🛡️ 금칙어 & 외부 링크 실시간 자동 필터링 서비스 (Apple Guideline 1.2)
// -------------------------------------------------------------

class ContentFilterService {
  // 음란/도박/불법 대출/욕설 및 비방 금칙어 목록
  static const List<String> _bannedKeywords = [
    '조건만남', '성인용품', '출장샵', '원나잇', '애인대행', '유흥', '섹스', '야동', '오프녀',
    '바카라', '카지노', '사설토토', '토토사이트', '릴게임', '홀덤펍광고', '불법대출', '코인리딩',
    '고수익알바', '입금요구', '몸캠', '비아그라', '마약', '대마',
    'fuck', 'shit', 'bitch', 'asshole', 'bastard', 'dick', 'pussy', 'slut', 'cunt',
    '씨발', '시발', '병신', '지랄', '개새끼', '존나', '좆', '새끼', '미친년', '미친놈', '등신', '호구',
  ];

  // 🚫 성별 언급/헌팅 방지 금칙어 (건전한 라이딩 커뮤니티 유지)
  static const List<String> _genderKeywords = [
    '남성', '여성', '남자', '여자', '남성분', '여성분', '남자분', '여자분',
    '남보더', '여보더', '남스키', '여스키', '남제자', '여제자', '남스승', '여스승',
    '남초보', '여초보', '남뉴비', '여뉴비', '보더남', '보더녀', '스키남', '스키녀',
    '훈남', '훈녀', '미남', '미녀', '솔로남', '솔로녀', '이성친구', '헌팅',
    '남자만', '여자만', '남성만', '여성만', '남친', '여친', '남자친구', '여자친구',
  ];

  // 🚫 성별 축약 표현 정밀 정규식 (경남/강남/여유/여름 등 정상 단어 오탐 방지)
  static final List<RegExp> _genderRegexes = [
    RegExp(r'(?:[1-6]0대|초보|뉴비|제자|스승|보더|스키어?)\s*[남녀여](?![가-힣])'),
    RegExp(r'(?<![가-힣])[남녀여]\s*(?:분|만|환영|우대|구함|구해요|모집|제자|스승|초보|뉴비|동행|메이트|라이더)'),
  ];

  // 🚫 불법 유료 강습·금전 요구 차단 키워드
  static const List<String> _paidLessonKeywords = [
    '강습비', '레슨비', '강습료', '레슨료', '시간당', '유료강습', '유료레슨',
    '사설강습', '선입금', '계좌이체', '강습문의',
  ];

  // 외부 링크 및 연락처 패턴
  static final RegExp _phoneRegex = RegExp(r'01[0-9]-?[0-9]{3,4}-?[0-9]{4}|010\s?[0-9]{4}\s?[0-9]{4}');
  static final RegExp _urlRegex = RegExp(r'https?:\/\/[^\s]+|t\.me\/|open\.kakao\.com');
  static const List<String> _externalContactKeywords = [
    '카톡id', '카카오톡id', '라인id', '텔레그램', '오픈카톡', '오픈채팅', 't.me/', 'open.kakao',
  ];

  /// 텍스트 검증: 금칙어, 성별 언급, 유료 강습, 외부 링크가 포함되어 있으면 사유 반환, 정상일 경우 null 반환
  static String? validate(String text) {
    if (text.isEmpty) return null;
    final lower = text.toLowerCase();

    // 1. 금칙어 검사
    for (final word in _bannedKeywords) {
      if (text.contains(word)) {
        return '부적절한 단어("$word")가 포함되어 있어 등록할 수 없습니다.';
      }
    }

    // 2. 성별 언급 차단 검사
    for (final gWord in _genderKeywords) {
      if (text.contains(gWord)) {
        return '건전한 라이딩 커뮤니티 운영을 위해 성별 언급("$gWord")은 제한됩니다.';
      }
    }
    for (final regex in _genderRegexes) {
      final match = regex.firstMatch(text);
      if (match != null) {
        return '건전한 라이딩 커뮤니티 운영을 위해 성별 언급("${match.group(0)}")은 제한됩니다.';
      }
    }

    // 3. 유료 강습 / 금전 유도 차단 검사
    for (final paid in _paidLessonKeywords) {
      if (lower.contains(paid)) {
        return '유료 강습 및 금전 유도("$paid")는 안전 정책상 제한됩니다. 순수 무료 동행만 이용해 주세요.';
      }
    }

    // 4. 외부 연락처 키워드 검사
    for (final contact in _externalContactKeywords) {
      if (lower.contains(contact.toLowerCase())) {
        return '외부 메신저/연락처("$contact") 유도는 안전 정책상 제한됩니다.';
      }
    }

    // 5. 휴대폰 번호 정규식 검사
    if (_phoneRegex.hasMatch(text)) {
      return '개인정보 보호를 위해 전화번호 노출은 제한됩니다. 안전한 인앱 대화방을 이용해주세요.';
    }

    // 6. URL 링크 정규식 검사
    if (_urlRegex.hasMatch(text)) {
      return '외부 웹사이트 링크는 보안 정책상 등록할 수 없습니다.';
    }

    return null;
  }

  /// 텍스트 내 비속어/비방 단어 포함 여부 자동 검출 (신고 검증용)
  static bool hasProfanity(String text) {
    if (text.isEmpty) return false;
    final lower = text.toLowerCase();
    for (final word in _bannedKeywords) {
      if (lower.contains(word)) return true;
    }
    return false;
  }

  /// 텍스트 내 광고/도배/상업적 패턴 포함 여부 자동 검출 (신고 검증용)
  static bool hasAdOrSpam(String text) {
    if (text.isEmpty) return false;
    final lower = text.toLowerCase();
    if (_phoneRegex.hasMatch(text)) return true;
    if (_urlRegex.hasMatch(text)) return true;
    for (final contact in _externalContactKeywords) {
      if (lower.contains(contact.toLowerCase())) return true;
    }
    const adKeywords = ['강습문의', '강습 알바', '렌탈할인', '수강생', '입금', '계좌', '입금요구'];
    for (final ad in adKeywords) {
      if (lower.contains(ad)) return true;
    }
    return false;
  }
}

// -------------------------------------------------------------
// 🚨 신고 카테고리 정의 및 단계별 제재 정책 (공정 검증 기준)
// -------------------------------------------------------------

class ReportCategoryOption {
  final String id;
  final String name;
  final String description;
  final String badgeText;
  final Color badgeColor;
  final IconData icon;

  const ReportCategoryOption({
    required this.id,
    required this.name,
    required this.description,
    required this.badgeText,
    required this.badgeColor,
    required this.icon,
  });
}

const List<ReportCategoryOption> kReportCategories = [
  ReportCategoryOption(
    id: 'profanity',
    name: '욕설 및 타인 비방 / 성희롱',
    description: '채팅·댓글 내 언어폭력, 모욕, 비하, 성적 불쾌감 유발',
    badgeText: '1회 적발 즉시 24h 제한',
    badgeColor: Colors.red,
    icon: Icons.record_voice_over_rounded,
  ),
  ReportCategoryOption(
    id: 'ad_spam',
    name: '광고 / 도배 / 상업적 유도',
    description: '강습 알바·렌탈샵 홍보, 오픈채팅 링크, 금전 요구',
    badgeText: '1회 적발 즉시 24h 제한',
    badgeColor: Colors.orange,
    icon: Icons.campaign_rounded,
  ),
  ReportCategoryOption(
    id: 'no_show',
    name: '매칭 노쇼(No-Show) / 고의 잠수',
    description: '4인 파티 매칭 후 현장 불참, 대화 잠수, 고의적 트롤링',
    badgeText: '3회 누적 시 제재',
    badgeColor: Colors.purple,
    icon: Icons.person_off_rounded,
  ),
  ReportCategoryOption(
    id: 'fraud_other',
    name: '허위 모집 / 불법 행위 및 기타',
    description: '실력·장비 스펙 사기, 불법 거래, 기타 커뮤니티 규칙 위반',
    badgeText: '3회 누적 시 제재',
    badgeColor: Colors.indigo,
    icon: Icons.report_problem_rounded,
  ),
];

/// 🚫 현재 로그인 유저의 계정 이용 제한(제재) 상태 검사 및 경고 다이얼로그
bool checkUserSanctionAndAlert(BuildContext context) {
  final user = gCurrentUser;
  if (user == null) return false;

  if (user.isPermanentlyBanned) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: const Row(
          children: [
            Icon(Icons.block_rounded, color: Colors.red, size: 24),
            SizedBox(width: 8),
            Text('계정 영구 정지 안내', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17, color: Colors.red)),
          ],
        ),
        content: const Text(
          '회원님의 계정은 커뮤니티 이용 규약 4회 누적 위반으로 인해 영구 정지 조치되었습니다.\n\n건전한 슬로프 문화 조성을 위해 모든 글쓰기, 댓글 작성 및 파티 매칭 참여가 영구히 제한됩니다.',
          style: TextStyle(fontSize: 13.5, height: 1.45),
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade700,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text('확인'),
          ),
        ],
      ),
    );
    return true; // 제재 상태
  }

  if (user.sanctionUntil != null && DateTime.now().isBefore(user.sanctionUntil!)) {
    final diff = user.sanctionUntil!.difference(DateTime.now());
    final hours = diff.inHours;
    final minutes = diff.inMinutes % 60;
    final timeStr = hours > 0 ? '$hours시간 $minutes분' : '$minutes분';

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.orange.shade800, size: 24),
            const SizedBox(width: 8),
            Text('계정 이용 제한 (${user.sanctionCount}차 제재)', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.orange.shade50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.orange.shade200),
              ),
              child: Row(
                children: [
                  Icon(Icons.timer_outlined, color: Colors.orange.shade800, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '남은 제한 시간: $timeStr',
                      style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: Colors.orange.shade900),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text(
              '회원님의 계정은 커뮤니티 이용 가이드라인 위반(${user.sanctionReason ?? "규정 위반"})으로 인해 현재 일시 제한 중입니다.\n\n• 제한 기간: ${user.sanctionCount == 1 ? "24시간" : (user.sanctionCount == 2 ? "72시간" : "144시간")}\n• 제한 항목: 모집글 작성, 댓글 등록, 파티 매칭 참여\n\n깨끗하고 안전한 슬로프 매칭을 위해 협조 부탁드립니다.',
              style: const TextStyle(fontSize: 13, color: Colors.black87, height: 1.45),
            ),
          ],
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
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
    return true; // 제재 상태
  }

  return false;
}

// -------------------------------------------------------------
// 🚨 공통 신고 다이얼로그 (유형 선택 모달 & 공정 검증 파이프라인)
// -------------------------------------------------------------

void showReportContentDialog({
  required BuildContext context,
  required String targetType, // '모집글', '후기', '한줄평', '참가자'
  required String targetAuthor,
  String? targetUid,
  String? targetId,
  String? contentSnippet,
  int currentReportCount = 0,
  required Function(String categoryId, String categoryName, String details) onReportSuccess,
}) {
  ReportCategoryOption selectedCategory = kReportCategories.first;
  final detailsController = TextEditingController();

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) {
      return StatefulBuilder(
        builder: (context, setModalState) {
          return SafeArea(
            child: Padding(
              padding: EdgeInsets.fromLTRB(20, 16, 20, 24 + MediaQuery.of(context).viewInsets.bottom),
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
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.red.shade50,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(Icons.flag_rounded, color: Colors.red.shade600, size: 24),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '$targetType 신고하기',
                                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, letterSpacing: -0.3),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '대상: $targetAuthor',
                                style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    const Text(
                      '신고 유형 선택 (공정 검증 기준 적용)',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.black87),
                    ),
                    const SizedBox(height: 8),

                    ...kReportCategories.map((cat) {
                      final isSelected = selectedCategory.id == cat.id;
                      return InkWell(
                        onTap: () {
                          setModalState(() {
                            selectedCategory = cat;
                          });
                        },
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          decoration: BoxDecoration(
                            color: isSelected ? const Color(0xFF2563EB).withValues(alpha: 0.05) : Colors.grey.shade50,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: isSelected ? const Color(0xFF2563EB) : Colors.grey.shade200,
                              width: isSelected ? 1.5 : 1,
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(cat.icon, size: 20, color: isSelected ? const Color(0xFF2563EB) : Colors.grey.shade600),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            cat.name,
                                            style: TextStyle(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.bold,
                                              color: isSelected ? const Color(0xFF2563EB) : Colors.black87,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                          decoration: BoxDecoration(
                                            color: cat.badgeColor.withValues(alpha: 0.1),
                                            borderRadius: BorderRadius.circular(4),
                                          ),
                                          child: Text(
                                            cat.badgeText,
                                            style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: cat.badgeColor),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      cat.description,
                                      style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(
                                isSelected ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                                color: isSelected ? const Color(0xFF2563EB) : Colors.grey.shade400,
                                size: 20,
                              ),
                            ],
                          ),
                        ),
                      );
                    }),

                    const SizedBox(height: 12),
                    TextField(
                      controller: detailsController,
                      maxLines: 2,
                      maxLength: 100,
                      style: const TextStyle(fontSize: 13),
                      decoration: InputDecoration(
                        hintText: '구체적인 피해 내용이나 정황을 적어주세요 (선택 사항)',
                        hintStyle: TextStyle(fontSize: 12, color: Colors.grey.shade400),
                        contentPadding: const EdgeInsets.all(12),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: Colors.grey.shade200),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: Colors.grey.shade200),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: Color(0xFF2563EB)),
                        ),
                      ),
                    ),

                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade50,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.grey.shade200),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.gavel_rounded, color: Colors.indigo.shade700, size: 16),
                              const SizedBox(width: 6),
                              Text(
                                '공정 검증 및 단계별 이용 제한 정책',
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.indigo.shade900),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '• 위반 확정 시: 1회 24시간 / 2회 72시간 / 3회 144시간 / 4회 영구 정지 조치됩니다.\n'
                            '• 욕설 및 광고는 텍스트 자동 검증을 거쳐 1회 즉시 위반으로 처리됩니다.\n'
                            '• 노쇼/잠수는 고의성 확인을 위해 3회 누적 시 위반으로 처리됩니다.\n'
                            '• 타인을 음해하기 위한 허위 신고 적발 시 신고자 본인의 계정 이용이 제한될 수 있습니다.',
                            style: TextStyle(fontSize: 11, color: Colors.grey.shade700, height: 1.45),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.pop(ctx),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              side: BorderSide(color: Colors.grey.shade300),
                            ),
                            child: const Text('취소', style: TextStyle(color: Colors.black87, fontWeight: FontWeight.w600)),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 2,
                          child: ElevatedButton(
                            onPressed: () {
                              Navigator.pop(ctx);
                              onReportSuccess(
                                selectedCategory.id,
                                selectedCategory.name,
                                detailsController.text.trim(),
                              );
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.red.shade600,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              elevation: 0,
                            ),
                            child: const Text('신고 접수', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
    },
  );
}

// -------------------------------------------------------------
// 국내 3대 스키장 (곤지암, 비발디파크, 모나용평)
// -------------------------------------------------------------
