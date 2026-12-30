part of '../main.dart';

class SkiWebcam {
  final String name;
  final String location;
  final String streamUrl;

  const SkiWebcam({
    required this.name,
    required this.location,
    required this.streamUrl,
  });
}

class DailyWeatherForecast {
  final String date;
  final String dayName;
  final double maxTemp;
  final double minTemp;
  final double snowfall;
  final String weatherDesc;
  final String iconEmoji;

  const DailyWeatherForecast({
    required this.date,
    required this.dayName,
    required this.maxTemp,
    required this.minTemp,
    this.snowfall = 0.0,
    required this.weatherDesc,
    required this.iconEmoji,
  });
}

class ResortWeather {
  final double temp;
  final double apparentTemp;
  final double windSpeed;
  final int humidity;
  final String weatherDesc;
  final String iconEmoji;
  final List<DailyWeatherForecast> dailyForecasts;

  const ResortWeather({
    required this.temp,
    required this.apparentTemp,
    required this.windSpeed,
    required this.humidity,
    required this.weatherDesc,
    required this.iconEmoji,
    this.dailyForecasts = const [],
  });

  factory ResortWeather.fromJson(Map<String, dynamic> json) {
    final current = json['current'] as Map<String, dynamic>? ?? {};
    final double temp = (current['temperature_2m'] as num?)?.toDouble() ?? -2.5;
    final double apparentTemp = (current['apparent_temperature'] as num?)?.toDouble() ?? -5.0;
    final double windSpeed = (current['wind_speed_10m'] as num?)?.toDouble() ?? 2.0;
    final int humidity = (current['relative_humidity_2m'] as num?)?.toInt() ?? 55;
    final int code = (current['weather_code'] as num?)?.toInt() ?? 0;

    String desc = _parseWeatherDesc(code);
    String emoji = _parseWeatherEmoji(code);

    List<DailyWeatherForecast> forecasts = [];
    if (json.containsKey('daily')) {
      final daily = json['daily'] as Map<String, dynamic>;
      final times = (daily['time'] as List<dynamic>?) ?? [];
      final codes = (daily['weather_code'] as List<dynamic>?) ?? [];
      final maxTemps = (daily['temperature_2m_max'] as List<dynamic>?) ?? [];
      final minTemps = (daily['temperature_2m_min'] as List<dynamic>?) ?? [];
      final snowfalls = (daily['snowfall_sum'] as List<dynamic>?) ?? [];

      final now = DateTime.now();
      final weekDays = ['월', '화', '수', '목', '금', '토', '일'];

      for (int i = 0; i < times.length && i < 5; i++) {
        final dateStr = times[i].toString();
        final parts = dateStr.split('-');
        final monthDay = parts.length >= 3 ? '${parts[1]}/${parts[2]}' : dateStr;
        
        final dt = now.add(Duration(days: i));
        String dayLabel = i == 0 ? '오늘' : (i == 1 ? '내일' : weekDays[(dt.weekday - 1) % 7]);

        final c = i < codes.length ? (codes[i] as num).toInt() : 0;
        final maxT = i < maxTemps.length ? (maxTemps[i] as num).toDouble() : (temp + 2.0);
        final minT = i < minTemps.length ? (minTemps[i] as num).toDouble() : (temp - 4.0);
        final snow = i < snowfalls.length ? (snowfalls[i] as num).toDouble() : 0.0;

        forecasts.add(
          DailyWeatherForecast(
            date: monthDay,
            dayName: '$dayLabel (${weekDays[(dt.weekday - 1) % 7]})',
            maxTemp: maxT,
            minTemp: minT,
            snowfall: snow,
            weatherDesc: _parseWeatherDesc(c),
            iconEmoji: snow > 0 ? '❄️' : _parseWeatherEmoji(c),
          ),
        );
      }
    }

    return ResortWeather(
      temp: temp,
      apparentTemp: apparentTemp,
      windSpeed: windSpeed,
      humidity: humidity,
      weatherDesc: desc,
      iconEmoji: emoji,
      dailyForecasts: forecasts,
    );
  }

  factory ResortWeather.fromWttrJson(Map<String, dynamic> json) {
    final currents = json['current_condition'] as List<dynamic>? ?? [];
    final current = currents.isNotEmpty ? currents[0] as Map<String, dynamic> : <String, dynamic>{};

    final double temp = double.tryParse(current['temp_C']?.toString() ?? '-2.0') ?? -2.0;
    final double apparentTemp = double.tryParse(current['FeelsLikeC']?.toString() ?? temp.toString()) ?? temp;
    final double windKmh = double.tryParse(current['windspeedKmph']?.toString() ?? '7.0') ?? 7.0;
    final double windSpeed = (windKmh / 3.6);
    final int humidity = int.tryParse(current['humidity']?.toString() ?? '55') ?? 55;

    final descList = current['weatherDesc'] as List<dynamic>? ?? [];
    final rawDesc = descList.isNotEmpty ? (descList[0]['value']?.toString() ?? '') : '';
    final code = int.tryParse(current['weatherCode']?.toString() ?? '113') ?? 113;

    final desc = _parseWttrDesc(rawDesc, code);
    final emoji = _parseWttrEmoji(rawDesc, code);

    List<DailyWeatherForecast> forecasts = [];
    final weatherList = json['weather'] as List<dynamic>? ?? [];
    final now = DateTime.now();
    final weekDays = ['월', '화', '수', '목', '금', '토', '일'];

    for (int i = 0; i < weatherList.length && i < 5; i++) {
      final w = weatherList[i] as Map<String, dynamic>;
      final dateStr = w['date']?.toString() ?? '';
      final parts = dateStr.split('-');
      final monthDay = parts.length >= 3 ? '${parts[1]}/${parts[2]}' : dateStr;
      
      final dt = now.add(Duration(days: i));
      String dayLabel = i == 0 ? '오늘' : (i == 1 ? '내일' : weekDays[(dt.weekday - 1) % 7]);

      final maxT = double.tryParse(w['maxtempC']?.toString() ?? '') ?? (temp + 2.0);
      final minT = double.tryParse(w['mintempC']?.toString() ?? '') ?? (temp - 4.0);
      final snow = double.tryParse(w['totalSnow_cm']?.toString() ?? '0.0') ?? 0.0;

      final hourly = w['hourly'] as List<dynamic>? ?? [];
      final midHourly = hourly.length > 4 ? hourly[4] as Map<String, dynamic> : (hourly.isNotEmpty ? hourly[0] as Map<String, dynamic> : null);
      final hDescList = midHourly?['weatherDesc'] as List<dynamic>? ?? [];
      final hRawDesc = hDescList.isNotEmpty ? (hDescList[0]['value']?.toString() ?? rawDesc) : rawDesc;
      final hCode = int.tryParse(midHourly?['weatherCode']?.toString() ?? '') ?? code;

      final fDesc = _parseWttrDesc(hRawDesc, hCode);
      final fEmoji = snow > 0 ? '❄️' : _parseWttrEmoji(hRawDesc, hCode);

      forecasts.add(
        DailyWeatherForecast(
          date: monthDay,
          dayName: '$dayLabel (${weekDays[(dt.weekday - 1) % 7]})',
          maxTemp: maxT,
          minTemp: minT,
          snowfall: snow,
          weatherDesc: fDesc,
          iconEmoji: fEmoji,
        ),
      );
    }

    return ResortWeather(
      temp: temp,
      apparentTemp: apparentTemp,
      windSpeed: double.parse(windSpeed.toStringAsFixed(1)),
      humidity: humidity,
      weatherDesc: desc,
      iconEmoji: emoji,
      dailyForecasts: forecasts,
    );
  }

  static String _parseWttrDesc(String raw, int code) {
    final lower = raw.toLowerCase();
    if (lower.contains('snow') || lower.contains('sleet') || lower.contains('blizzard') || lower.contains('ice')) return '눈';
    if (lower.contains('thunder')) return '뇌우';
    if (lower.contains('rain') || lower.contains('drizzle') || lower.contains('shower')) return '비';
    if (lower.contains('fog') || lower.contains('mist')) return '안개';
    if (lower.contains('overcast')) return '흐림';
    if (lower.contains('cloud')) return '구름많음';
    if (lower.contains('clear') || lower.contains('sunny')) return '맑음';
    return '맑음';
  }

  static String _parseWttrEmoji(String raw, int code) {
    final lower = raw.toLowerCase();
    if (lower.contains('snow') || lower.contains('sleet') || lower.contains('blizzard') || lower.contains('ice')) return '❄️';
    if (lower.contains('thunder')) return '⚡';
    if (lower.contains('rain') || lower.contains('drizzle') || lower.contains('shower')) return '🌧️';
    if (lower.contains('fog') || lower.contains('mist')) return '🌫️';
    if (lower.contains('cloud') || lower.contains('overcast')) return '⛅';
    if (lower.contains('clear') || lower.contains('sunny')) return '☀️';
    return '☀️';
  }

  static String _parseWeatherDesc(int code) {
    if (code == 0) return '맑음';
    if (code >= 1 && code <= 3) return '구름많음';
    if (code == 45 || code == 48) return '안개';
    if (code >= 71 && code <= 77 || code == 85 || code == 86) return '눈';
    if (code >= 51 && code <= 67 || code >= 80 && code <= 82) return '비';
    if (code >= 95) return '뇌우';
    return '맑음';
  }

  static String _parseWeatherEmoji(int code) {
    if (code == 0) return '☀️';
    if (code >= 1 && code <= 3) return '⛅';
    if (code == 45 || code == 48) return '🌫️';
    if (code >= 71 && code <= 77 || code == 85 || code == 86) return '❄️';
    if (code >= 51 && code <= 67 || code >= 80 && code <= 82) return '🌧️';
    if (code >= 95) return '⚡';
    return '☀️';
  }
}

enum SlopeStatus {
  open('운영중', Color(0xFF16A34A), Icons.check_circle_rounded),
  closed('미운영/마감', Color(0xFFEF4444), Icons.cancel_rounded),
  mogul('모굴 전용', Color(0xFFEA580C), Icons.waves_rounded),
  park('파크/키커', Color(0xFF7C3AED), Icons.sports_kabaddi_rounded),
  maintenance('정설/대기', Color(0xFFF59E0B), Icons.build_circle_rounded);

  final String label;
  final Color color;
  final IconData icon;
  const SlopeStatus(this.label, this.color, this.icon);
}

enum SlopeDifficulty {
  beginner('초급', Color(0xFF22C55E)),
  novice('초중급', Color(0xFF06B6D4)),
  intermediate('중급', Color(0xFF3B82F6)),
  advanced('중상급', Color(0xFF8B5CF6)),
  expert('상급', Color(0xFFEF4444)),
  extreme('최상급', Color(0xFF0F172A)),
  park('익스트림파크', Color(0xFFD97706));

  final String label;
  final Color color;
  const SlopeDifficulty(this.label, this.color);
}

class DetailedSlope {
  final String name;
  final String section;
  final SlopeDifficulty difficulty;
  final SlopeStatus status;
  final String length;
  final String slopeDegree;
  final String note;
  final double mapX;
  final double mapY;

  const DetailedSlope({
    required this.name,
    this.section = '메인 구역',
    required this.difficulty,
    this.status = SlopeStatus.open,
    this.length = '',
    this.slopeDegree = '',
    this.note = '',
    this.mapX = 0.5,
    this.mapY = 0.5,
  });

  String get displayName => '$name (${difficulty.label})';
}

class SkiResort {
  final String id;
  final String name;
  final String shortName;
  final String region;
  final double lat;
  final double lng;
  final List<DetailedSlope> detailedSlopes;
  final List<String> availableTimeSlots;
  final String operatingHours; // 26/27 시즌 공식 안내 기준 (2026-12-29 확인)
  final String officialWebcamUrl;
  final IconData icon;
  final Color themeColor;

  const SkiResort({
    required this.id,
    required this.name,
    required this.shortName,
    required this.region,
    required this.lat,
    required this.lng,
    required this.detailedSlopes,
    this.availableTimeSlots = const ['주간 (09~17)', '오후 (13~17)', '야간 (18~22)'],
    this.operatingHours = '',
    required this.officialWebcamUrl,
    this.icon = Icons.snowboarding_rounded,
    this.themeColor = const Color(0xFF2563EB),
  });

  /// 모집글에서 고를 시간대. [keep]은 수정 중인 글의 시간대로, 운영시간이 바뀌었어도 저장할 때 멋대로 바뀌지 않게 남김
  List<String> timeSlotsWith(String? keep) =>
      [if (keep != null && keep.isNotEmpty && !availableTimeSlots.contains(keep)) keep, ...availableTimeSlots];

  /// 스키장을 바꿨을 때 같은 시간대(주간·야간 등)를 찾음
  String sameTimeSlot(String slot) => availableTimeSlots.firstWhere(
        (s) => s.split(' ').first == slot.split(' ').first,
        orElse: () => availableTimeSlots.first,
      );

  List<SkiWebcam> get webcams => const [];
  List<String> get slopes => detailedSlopes.map((s) => s.displayName).toList();
  String get logoAsset => 'assets/logos/$id.png';
  String get trailMapAsset => 'assets/trailmaps/$id.png';
}

class ChatMessage {
  final String sender;
  final String? senderUid;
  final String? realSenderName;
  final String text;
  final DateTime time;
  final bool isMe;
  final bool isSystem;

  /// 📎 첨부 미디어 (사진/동영상) — Firebase Storage 다운로드 URL
  final String? mediaUrl;

  /// 'image' | 'video'
  final String? mediaType;

  ChatMessage({
    required this.sender,
    this.senderUid,
    this.realSenderName,
    required this.text,
    required this.time,
    this.isMe = false,
    this.isSystem = false,
    this.mediaUrl,
    this.mediaType,
  });

  bool get hasMedia => mediaUrl != null && mediaUrl!.isNotEmpty;
  bool get isImage => hasMedia && mediaType == 'image';
  bool get isVideo => hasMedia && mediaType == 'video';

  /// 대화방 목록 미리보기·푸시 본문용 요약 텍스트
  String get previewText {
    if (isImage) return text.isNotEmpty ? '사진 · $text' : '사진';
    if (isVideo) return text.isNotEmpty ? '동영상 · $text' : '동영상';
    return text;
  }
}

// 🛠️ 운영자 문의함에 표시하는 문의 1건
class OperatorInquiry {
  final String id, category, title, content, senderUid, senderNickname, appVersion;
  final DateTime? createdAt;
  final bool isDone;

  OperatorInquiry.fromMap(this.id, Map<String, dynamic> d)
      : category = '${d['category'] ?? '기타'}',
        title = '${d['title'] ?? ''}',
        content = '${d['content'] ?? ''}',
        senderUid = '${d['senderUid'] ?? ''}',
        senderNickname = '${d['senderNickname'] ?? '익명'}',
        appVersion = '${d['appVersion'] ?? ''}',
        createdAt = d['createdAt'] is Timestamp ? (d['createdAt'] as Timestamp).toDate() : null,
        isDone = d['status'] == 'done';

  /// 로그인한 회원이 보낸 문의만 1:1 대화방으로 답장 가능
  bool get canReply => senderUid.isNotEmpty && senderUid != 'guest_user' && senderUid != kOperatorUid;
}

// 🛠️ 운영자 1:1 메시지 (운영자 계정에만 메뉴가 보이고, 서버 규칙에서도 이 계정만 방을 만들 수 있음)
const String kOperatorUid = 'nvh8H0dTi6cCp4pqoVH6K5PqVnh1';
// '랜덤'·'2인 매칭'은 이미 배포된 구버전 앱에서도 모집글 목록에 안 보이고, 나갈 때 페널티가 없도록 하는 표시
const String kOperatorRoomPurpose = '운영자 메시지 (랜덤 2인 매칭 아님)';
bool get isOperatorAccount => gCurrentUser?.id == kOperatorUid;

/// 🪪 내가 쓴 것인지는 닉네임이 아니라 계정(UID)으로 판별. 작성자 UID가 없는 아주 오래된 데이터만 닉네임으로 판별
/// (닉네임이 같은 다른 사람의 글·메시지가 내 것으로 보이지 않게 함)
bool isMineByAccount({required String? ownerUid, required String ownerName}) {
  final me = gCurrentUser;
  if (me == null) return false;
  if (ownerUid != null && ownerUid.isNotEmpty) return ownerUid == me.id;
  return me.nickname.isNotEmpty && ownerName == me.nickname;
}

/// 다른 계정으로 로그인한 채 예전 계정의 대화방 알림을 눌렀을 때의 안내
const String kNotMyRoomNotice = '지금 로그인한 계정으로 참여한 대화방이 아니에요. 참여했던 계정으로 다시 로그인해 주세요.';

/// 🪪 대화방 참여 여부도 계정(UID)으로 판별. 참여자 UID가 없는 아주 오래된 방만 닉네임으로 판별
bool isMemberByAccount({required List<String> participantUids, required List<String> participantNames}) {
  final me = gCurrentUser;
  if (me == null) return false;
  if (participantUids.any((u) => u.isNotEmpty)) return participantUids.contains(me.id);
  return me.nickname.isNotEmpty && participantNames.contains(me.nickname);
}

class RidePost {
  final String id;
  final String? authorUid;
  String title;
  String content;
  String resortName;
  List<String> slopes;
  String discipline;
  String style;
  String skillLevel;
  String purpose;
  String dateText;
  String timeSlot;
  int maxMembers;
  int currentMembers;
  String authorName; // 작성자가 닉네임을 바꾸면 열려 있는 대화방에도 반영
  List<String> participantNames;
  List<String> participantUids;
  bool hasMemberLeft;
  bool isJoined;
  bool isAuthor;
  bool needsRefill;
  final List<ChatMessage> chatMessages;
  int unreadCount; // 💬 읽지 않은 신규 메시지 수
  DateTime createdAt;
  DateTime? bumpedAt;

  // 🚨 실시간 신고 및 3회 누적 자동 블라인드
  int reportCount;
  bool isBlinded;
  List<String> reportedUserIds;

  // 🛡️ 익명 모드 (기본값 ON: '익명의라이더 A, B, C, D' 순차 부여)
  bool isAnonymous;

  // 🎯 조건 매칭 메타데이터 (유저 피드백 기반 조건 매칭 기능)
  bool isCustomMatch;
  List<String> matchFilterAgeGroups;

  // 🌱 뉴비존 (뉴비끼리 / 일일제자 / 일일스승) 메타데이터 & 7일 일정
  final bool isNewbiePost;
  final String newbieMode; // 'buddy' | 'mentee' | 'mentor' | ''
  String currentAbility;
  String growthGoal;
  DateTime? targetDate;
  int pendingApplicationCount;

  // 🚪 참여 방식: true면 방장 승인, false면 바로 참여 (따로 정하지 않으면 뉴비존만 승인제)
  bool requiresApproval;

  // 💬 대화방 목록 최신 메시지 미리보기 메타데이터 (추가 Firestore 읽기 0건)
  String? lastMessageText;
  String? lastMessageSender;
  DateTime? lastMessageAt;

  // 🕯️ 방장이 모임을 종료한 시각 (삭제 대신 종료 표시 → 참여자는 24시간 동안 대화 내용 열람 가능)
  DateTime? closedAt;

  RidePost({
    required this.id,
    this.authorUid,
    required this.title,
    required this.content,
    required this.resortName,
    required this.slopes,
    required this.discipline,
    required this.style,
    required this.skillLevel,
    required this.purpose,
    required this.dateText,
    required this.timeSlot,
    required this.maxMembers,
    this.currentMembers = 1,
    required this.authorName,
    List<String>? participantNames,
    List<String>? participantUids,
    this.hasMemberLeft = false,
    this.isJoined = false,
    this.isAuthor = false,
    this.needsRefill = false,
    required this.chatMessages,
    this.unreadCount = 0,
    DateTime? createdAt,
    this.bumpedAt,
    this.reportCount = 0,
    this.isBlinded = false,
    List<String>? reportedUserIds,
    this.isAnonymous = true,
    this.isCustomMatch = false,
    List<String>? matchFilterAgeGroups,
    this.isNewbiePost = false,
    this.newbieMode = '',
    this.currentAbility = '',
    this.growthGoal = '',
    this.targetDate,
    this.pendingApplicationCount = 0,
    bool? requiresApproval,
    this.lastMessageText,
    this.lastMessageSender,
    this.lastMessageAt,
    this.closedAt,
  })  : createdAt = createdAt ?? DateTime.now(),
        requiresApproval = requiresApproval ?? isNewbiePost,
        participantNames = participantNames ?? [authorName],
        participantUids = participantUids ?? (authorUid != null ? [authorUid] : []),
        reportedUserIds = reportedUserIds ?? [],
        matchFilterAgeGroups = matchFilterAgeGroups ?? [];

  static final RegExp _anonymousLetter = RegExp(r'^익명의\s?라이더 ([A-Z])');

  /// 🛡️ 새 참여자의 익명 이름: 지금 쓰이는 가장 뒤 글자의 다음 글자 (중간에 누가 나가도 겹치지 않게)
  static String nextAnonymousName(List<String> names) {
    final used = {
      for (final n in names)
        if (_anonymousLetter.firstMatch(n) case final m?) m.group(1)!.codeUnitAt(0) - 65,
    };
    var next = used.isEmpty ? names.length : used.reduce((a, b) => a > b ? a : b) + 1;
    if (next > 25) next = List.generate(26, (i) => i).firstWhere((i) => !used.contains(i), orElse: () => 25);
    return '익명의라이더 ${String.fromCharCode(65 + next)}';
  }

  /// 🎓 뉴비존 방의 스승 (서버 집계 functions/ride_counts.js의 teachersOf와 같은 기준). 없거나 알 수 없으면 null
  String? get teacherUid {
    if (!isNewbiePost) return null;
    final members = participantUids.where((u) => u.isNotEmpty).toSet();
    if (newbieMode == 'mentor') return members.contains(authorUid) ? authorUid : null;
    if (newbieMode != 'mentee' || members.length != 2 || !members.contains(authorUid)) return null;
    return members.firstWhere((u) => u != authorUid);
  }

  /// 익명방에서 [uid]에게 배정된 이름 (방장이거나 목록에 없으면 null)
  String? assignedAnonymousName(String uid) {
    if (!isAnonymous || uid.isEmpty || uid == authorUid || participantUids.length != participantNames.length) return null;
    final i = participantUids.indexOf(uid);
    return i != -1 && participantNames[i].startsWith('익명의라이더') ? participantNames[i] : null;
  }

  DateTime get expiresAt {
    // 📅 일정일(targetDate)이 지정된 글(뉴비존 + v1.3.0 이후 같이타요)은 일정 다음날 02:00 만료
    if (targetDate != null) {
      final nextDay = DateTime(targetDate!.year, targetDate!.month, targetDate!.day).add(const Duration(days: 1));
      return DateTime(nextDay.year, nextDay.month, nextDay.day, 2, 0, 0);
    }
    if (isNewbiePost) {
      final weekLater = createdAt.add(const Duration(days: 7));
      return DateTime(weekLater.year, weekLater.month, weekLater.day, 2, 0, 0);
    }
    final base = createdAt;
    if (base.hour < 2) {
      // 00:00 ~ 01:59에 작성된 경우 -> 당일 02:00 만료
      return DateTime(base.year, base.month, base.day, 2, 0, 0);
    } else {
      // 02:00 이후 작성된 경우 -> 익일 02:00 만료
      final nextDay = base.add(const Duration(days: 1));
      return DateTime(nextDay.year, nextDay.month, nextDay.day, 2, 0, 0);
    }
  }

  bool get isOperatorRoom => purpose == kOperatorRoomPurpose;

  /// 화면 표시용 제목: 운영자에게는 상대 닉네임으로 보여 여러 방을 구분할 수 있게 함
  String get displayTitle {
    if (!isOperatorRoom || !isOperatorAccount) return title;
    final others = [
      for (int i = 0; i < participantNames.length; i++)
        if (i >= participantUids.length || participantUids[i] != gCurrentUser?.id) participantNames[i],
    ];
    return others.isEmpty ? '나간 사용자' : '${others.first}님과 1:1 대화';
  }

  bool get isExpired => DateTime.now().isAfter(expiresAt);

  // 🕯️ 대화방 종료 후 열람 유예 (방장 종료 또는 일정 만료 → 24시간 동안 읽기 전용)
  static const Duration kEndedRoomReadWindow = Duration(hours: 24);
  bool get isClosed => closedAt != null;
  DateTime? get roomEndedAt => closedAt ?? (isExpired ? expiresAt : null);
  bool get isRoomEnded => roomEndedAt != null;
  DateTime? get roomReadableUntil => roomEndedAt?.add(kEndedRoomReadWindow);
  bool get isRoomReadable => roomReadableUntil != null && DateTime.now().isBefore(roomReadableUntil!);
  // 신고 누적으로 가려진 글 (종료 처리 시에도 구버전 호환용으로 isBlinded 를 함께 켬)
  bool get isReportBlinded => (isBlinded && closedAt == null) || reportCount >= 3;
  bool get isFull => currentMembers >= (maxMembers + 1);

  // ❄️ 당일 모집글 여부 판별 (00:00~01:59 심야 세션은 전일 세션 유효 인정 및 당일 외 숨김 처리)
  bool get isToday {
    final now = DateTime.now();
    final effectiveDate = now.hour < 2 ? now.subtract(const Duration(days: 1)) : now;
    final currentMonth = effectiveDate.month;
    final currentDay = effectiveDate.day;

    if (dateText.contains('오늘')) {
      return !isExpired;
    }

    final match = RegExp(r'(\d+)\s*월\s*(\d+)\s*일').firstMatch(dateText);
    if (match != null) {
      final m = int.tryParse(match.group(1) ?? '');
      final d = int.tryParse(match.group(2) ?? '');
      if (m != null && d != null) {
        if (m == currentMonth && d == currentDay) {
          return !isExpired;
        }
        return false;
      }
    }

    return !isExpired && now.difference(createdAt).inHours < 24;
  }

  // 🛡️ 내가 작성한 모집글 여부
  bool get isMyPost {
    if (isAuthor) return true;
    return isMineByAccount(ownerUid: authorUid, ownerName: authorName);
  }

  bool get canAccessChat =>
      gCurrentUser != null &&
      (isMyPost || isJoined || isMemberByAccount(participantUids: participantUids, participantNames: participantNames)) &&
      !isReportBlinded &&
      (!isRoomEnded || isRoomReadable);

  // 🛡️ Apple Guideline 1.2: 로컬 피드 즉시 숨김(Immediate Removal) 및 신고 즉시 숨김
  // ❄️ 일정일(targetDate)이 있는 글은 최대 7일 앞 일정까지 만료(isExpired) 기준으로 노출,
  //    일정일이 없는 구버전 일반 모집글만 기존처럼 당일 외 숨김
  bool get shouldHide =>
      isClosed ||
      isBlinded ||
      reportCount >= 3 ||
      isExpired ||
      (!isNewbiePost && targetDate == null && !isToday) ||
      (!isMyPost && gCurrentUser != null && reportedUserIds.contains(gCurrentUser!.id)) ||
      (!isMyPost && gHiddenContentIds.contains(id));
}

// 🌱 승인제 모집글의 참여 신청서 모델 (작성자 검토 후 수락/거절)
class NewbieApplication {
  final String id;
  final String applicantUid;
  final String applicantName;
  final String discipline;
  final String ability;
  final String message;
  final String status; // 'pending' | 'accepted' | 'rejected' | 'left'(수락 후 퇴장) | 'canceled'(재신청 후 본인 취소)
  final String rejectMessage; // 거절할 때 작성자가 보낸 메시지 (없으면 빈 문자열)
  final bool reapplied; // 거절된 뒤 다시 보낸 신청서인지 (재신청은 한 번만)
  final DateTime createdAt;

  const NewbieApplication({
    required this.id,
    required this.applicantUid,
    required this.applicantName,
    required this.discipline,
    required this.ability,
    required this.message,
    required this.status,
    this.rejectMessage = '',
    this.reapplied = false,
    required this.createdAt,
  });

  /// 거절된 신청자가 한 번 더 신청할 수 있는지
  bool get canReapply => status == 'rejected' && !reapplied;

  /// 새 신청서를 저장할 때 남길 재신청 표시. null이면 더는 신청할 수 없음
  /// [previous]: 같은 글에 남아 있던 내 신청서 (없으면 null)
  static bool? nextReapplied(Map<String, dynamic>? previous) {
    if (previous == null) return false;
    final used = previous['reapplied'] == true;
    if (previous['status'] != 'rejected') return used;
    return used ? null : true;
  }
}
