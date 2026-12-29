import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

/// 🎿 개별 슬로프 실시간 운영 상태
class LiveSlopeStatus {
  final String name;
  final bool day;
  final bool night;
  final bool late;

  const LiveSlopeStatus({
    required this.name,
    required this.day,
    required this.night,
    required this.late,
  });

  bool get isOpen => day || night || late;

  factory LiveSlopeStatus.fromJson(Map<String, dynamic> json) {
    return LiveSlopeStatus(
      name: (json['name'] ?? '').toString().trim(),
      day: json['day'] == true,
      night: json['night'] == true,
      late: json['late'] == true,
    );
  }
}

/// 🏔️ 스키장별 실시간 슬로프 운영 현황
class ResortLiveSlopeData {
  final String resortId;
  final String status; // 'ok' | 'error'
  final String sourceUrl;
  final int openCount;
  final int totalCount;
  final bool dayOpen;
  final bool nightOpen;
  final bool lateOpen;
  final String dayHours;
  final String nightHours;

  /// 공식 페이지 안내 문구 (예: '오픈 준비중')
  final String note;
  final List<LiveSlopeStatus> slopes;

  const ResortLiveSlopeData({
    required this.resortId,
    required this.status,
    required this.sourceUrl,
    required this.openCount,
    required this.totalCount,
    required this.dayOpen,
    required this.nightOpen,
    required this.lateOpen,
    required this.dayHours,
    required this.nightHours,
    this.note = '',
    required this.slopes,
  });

  bool get isOk => status == 'ok';
  bool get hasLiveSlopes => isOk && slopes.isNotEmpty;
  bool get isResortOperating => isOk && (openCount > 0 || dayOpen || nightOpen || lateOpen);

  /// 실시간 현황판이 없어 리조트가 공지한 오픈 일정으로 계산한 정보 (scripts/fetch_slope_status.py 에서 표시)
  bool get isBySchedule => note.startsWith('공지 일정 기준');

  /// 공지에 적힌 다음 오픈 예정 (예: '우라누스 1/1, 쥬피터 1/8 오픈 예정')
  String get upcomingOpenings => isBySchedule && note.endsWith('오픈 예정') ? note.split(' · ').last : '';

  /// 시즌 개장 전 (공식 페이지에 '오픈 준비중' 표기 + 운영 슬로프 0개)
  bool get isPreSeason => isOk && openCount == 0 && note.contains('준비');

  /// 개장 전 표시 문구: 공식 안내에 날짜가 있으면 '12/26 개장', 없으면 '오픈 준비중'
  String get preSeasonLabel => RegExp(r'\d{1,2}/\d{1,2} 개장').firstMatch(note)?.group(0) ?? '오픈 준비중';

  factory ResortLiveSlopeData.fromJson(String resortId, Map<String, dynamic> json) {
    final rawSlopes = (json['slopes'] as List<dynamic>?) ?? const [];
    final parsedSlopes = rawSlopes
        .whereType<Map<String, dynamic>>()
        .map(LiveSlopeStatus.fromJson)
        .where((s) => s.name.isNotEmpty)
        .toList();

    return ResortLiveSlopeData(
      resortId: resortId,
      status: (json['status'] ?? 'error').toString(),
      sourceUrl: (json['sourceUrl'] ?? '').toString(),
      openCount: (json['openCount'] as num?)?.toInt() ?? parsedSlopes.where((s) => s.isOpen).length,
      totalCount: (json['totalCount'] as num?)?.toInt() ?? parsedSlopes.length,
      dayOpen: json['dayOpen'] == true,
      nightOpen: json['nightOpen'] == true,
      lateOpen: json['lateOpen'] == true,
      dayHours: (json['dayHours'] ?? '').toString().trim(),
      nightHours: (json['nightHours'] ?? '').toString().trim(),
      note: (json['note'] ?? '').toString().trim(),
      slopes: parsedSlopes,
    );
  }

  /// 🔍 앱 정적 슬로프명과 공식 홈페이지 슬로프명 정규화 매칭
  /// 예: '씽큐1' ⇔ '씽큐 1', '제우스3-1' ⇔ '제우스 Ⅲ-1', '1번(초급)' ⇔ '1', '챌린지1' ⇔ '첼린지1'
  static String normalizeSlopeName(String raw) {
    var s = raw
        .replaceAll(RegExp(r'\([^)]*\)'), '')
        .replaceAll('Ⅲ', '3')
        .replaceAll('Ⅱ', '2')
        .replaceAll('Ⅰ', '1')
        .replaceAll('Ⅳ', '4')
        .replaceAll('Ⅴ', '5')
        .replaceAll('Ⅵ', '6')
        .replaceAll('첼린지', '챌린지')
        .replaceAll('번', '')
        .replaceAll('코스', '')
        .replaceAll('구간', '')
        .replaceAll(RegExp(r'[\s_·•]+'), '')
        .replaceAll(RegExp(r'슬로프$'), '')
        .trim()
        .toLowerCase();
    return s;
  }

  LiveSlopeStatus? findSlopeStatus(String appSlopeName) {
    if (!hasLiveSlopes) return null;
    final target = normalizeSlopeName(appSlopeName);
    if (target.isEmpty) return null;

    // 1순위: 정규화 완전 일치
    for (final s in slopes) {
      if (normalizeSlopeName(s.name) == target) return s;
    }

    // 2순위: 접두/포함 일치 (숫자 접미사 오매칭 방지를 위해 길이 2 이상 한글명 우선)
    if (target.length >= 2 && !RegExp(r'^\d+(-\d+)?$').hasMatch(target)) {
      for (final s in slopes) {
        final cand = normalizeSlopeName(s.name);
        if (cand.length < 2) continue;
        // 숫자가 서로 다르면 제외 (예: 아테나1 != 아테나3)
        final targetDigits = RegExp(r'\d+(?:-\d+)?').allMatches(target).map((m) => m.group(0)).join(',');
        final candDigits = RegExp(r'\d+(?:-\d+)?').allMatches(cand).map((m) => m.group(0)).join(',');
        if (targetDigits != candDigits) continue;
        if (cand.contains(target) || target.contains(cand)) {
          return s;
        }
      }
    }

    return null;
  }
}

/// 📡 전국 스키장 실시간 슬로프 스냅샷
class SlopeLiveSnapshot {
  final DateTime? updatedAt;
  final Map<String, ResortLiveSlopeData> resorts;

  const SlopeLiveSnapshot({
    this.updatedAt,
    required this.resorts,
  });

  factory SlopeLiveSnapshot.fromJson(Map<String, dynamic> json) {
    DateTime? parsedTime;
    final rawTime = json['updatedAt']?.toString();
    if (rawTime != null && rawTime.isNotEmpty) {
      parsedTime = DateTime.tryParse(rawTime)?.toLocal();
    }

    final map = <String, ResortLiveSlopeData>{};
    final rawResorts = json['resorts'];
    if (rawResorts is Map<String, dynamic>) {
      rawResorts.forEach((key, value) {
        if (value is Map<String, dynamic>) {
          map[key] = ResortLiveSlopeData.fromJson(key, value);
        }
      });
    }

    return SlopeLiveSnapshot(
      updatedAt: parsedTime,
      resorts: map,
    );
  }

  /// 수집 주기(30분) 대비 충분히 여유를 둔 신선도 기준.
  /// 이보다 오래된 스냅샷(수집 중단·번들 데이터 등)은 '실시간'으로 노출하지 않음
  static const Duration maxAge = Duration(hours: 3);

  bool isStaleAt(DateTime now) {
    final dt = updatedAt;
    if (dt == null) return true;
    return now.difference(dt) > maxAge;
  }

  bool get isStale => isStaleAt(DateTime.now());

  String get formattedUpdatedTime {
    final dt = updatedAt;
    if (dt == null) return '';
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    final now = DateTime.now();
    final sameDay = dt.year == now.year && dt.month == now.month && dt.day == now.day;
    return sameDay ? '$hh:$mm 기준' : '${dt.month}/${dt.day} $hh:$mm 기준';
  }
}

/// 🚀 0원($0) 정적 JSON 기반 실시간 슬로프 운영현황 서비스 (5분 메모리 캐시)
class SlopeLiveService {
  static final SlopeLiveService _instance = SlopeLiveService._internal();
  factory SlopeLiveService() => _instance;
  SlopeLiveService._internal();

  static SlopeLiveService get instance => _instance;

  static const String defaultFeedUrl =
      'https://raw.githubusercontent.com/tlskals/eatSleepRide/main/docs/live_slopes.json';

  static const Duration _cacheTtl = Duration(minutes: 5);

  final ValueNotifier<SlopeLiveSnapshot?> snapshotNotifier = ValueNotifier<SlopeLiveSnapshot?>(null);

  DateTime? _lastFetchedAt;
  Future<SlopeLiveSnapshot?>? _inFlight;

  SlopeLiveSnapshot? get currentSnapshot => snapshotNotifier.value;

  ResortLiveSlopeData? getResortData(String resortId) {
    return snapshotNotifier.value?.resorts[resortId];
  }

  /// 테스트용 스냅샷 주입
  void setSnapshotForTest(SlopeLiveSnapshot? snapshot) {
    snapshotNotifier.value = snapshot;
    _lastFetchedAt = snapshot != null ? DateTime.now() : null;
  }

  Future<SlopeLiveSnapshot?> fetchLiveSlopes({
    bool forceRefresh = false,
    String feedUrl = defaultFeedUrl,
  }) async {
    final now = DateTime.now();
    if (!forceRefresh &&
        snapshotNotifier.value != null &&
        _lastFetchedAt != null &&
        now.difference(_lastFetchedAt!) < _cacheTtl) {
      return snapshotNotifier.value;
    }

    if (!forceRefresh && _inFlight != null) {
      return _inFlight;
    }

    final future = _doFetch(feedUrl);
    _inFlight = future;
    try {
      return await future;
    } finally {
      if (_inFlight == future) {
        _inFlight = null;
      }
    }
  }

  Future<SlopeLiveSnapshot?> _doFetch(String feedUrl) async {
    try {
      final uri = Uri.parse(feedUrl);
      final resp = await http.get(
        uri,
        headers: const {
          'Accept': 'application/json',
          'Cache-Control': 'no-cache',
        },
      ).timeout(const Duration(seconds: 5));

      if (resp.statusCode == 200) {
        final decoded = jsonDecode(utf8.decode(resp.bodyBytes));
        if (decoded is Map<String, dynamic>) {
          final remote = SlopeLiveSnapshot.fromJson(decoded);
          final snapshot = remote.isStale ? remote : await _patchFailedResortsDirectly(remote);
          if (!snapshot.isStale) {
            snapshotNotifier.value = snapshot;
            _lastFetchedAt = DateTime.now();
            return snapshot;
          }
          debugPrint('⛷️ [SlopeLiveService] remote snapshot is stale (${snapshot.updatedAt}); 실시간 표시 생략');
        }
      } else {
        debugPrint('⛷️ [SlopeLiveService] remote fetch HTTP ${resp.statusCode}');
      }
    } catch (e) {
      debugPrint('⛷️ [SlopeLiveService] remote fetch failed: $e');
    }

    // 🛡️ 원격 JSON 미배포/오프라인(리프트 위 약신호) 시 번들 스냅샷으로 Fallback.
    //    단, 빌드 시점에 묶인 오래된 데이터를 '실시간'처럼 보여주지 않도록 신선한 경우에만 사용
    if (snapshotNotifier.value == null) {
      try {
        final raw = await rootBundle.loadString('docs/live_slopes.json');
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          final snapshot = SlopeLiveSnapshot.fromJson(decoded);
          if (!snapshot.isStale) {
            snapshotNotifier.value = snapshot;
            _lastFetchedAt = DateTime.now();
            return snapshot;
          }
        }
      } catch (e) {
        debugPrint('⛷️ [SlopeLiveService] bundled fallback skipped: $e');
      }
    }

    // 이미 표시 중인 스냅샷도 기준 시각이 지나면 내려서 정적 제원 안내로 되돌림
    final current = snapshotNotifier.value;
    if (current != null && current.isStale) {
      snapshotNotifier.value = null;
      _lastFetchedAt = null;
    }
    return snapshotNotifier.value;
  }

  /// 🛰️ 해외 서버(GitHub Actions)에서 막히는 공식 API는 국내 기기에서 직접 조회해 보완
  /// - 휘닉스파크 공식 API는 해외·데이터센터 IP를 차단해 자동 수집이 실패하므로 앱이 직접 읽음
  Future<SlopeLiveSnapshot> _patchFailedResortsDirectly(SlopeLiveSnapshot remote) async {
    final phoenix = remote.resorts['phoenix'];
    if (phoenix != null && phoenix.isOk) return remote;
    final direct = await fetchPhoenixDirect();
    if (direct == null) return remote;
    final merged = Map<String, ResortLiveSlopeData>.from(remote.resorts)..['phoenix'] = direct;
    return SlopeLiveSnapshot(updatedAt: remote.updatedAt, resorts: merged);
  }

  static const List<String> _phoenixApiUrls = [
    'https://phoenixhnr.co.kr/api/snowpark/slope',
    'https://www.phoenixhnr.co.kr/api/snowpark/slope',
  ];

  /// 휘닉스파크 공식 슬로프 API 직접 조회 (실패 시 null)
  Future<ResortLiveSlopeData?> fetchPhoenixDirect() async {
    for (final url in _phoenixApiUrls) {
      try {
        final resp = await http.get(
          Uri.parse(url),
          headers: const {'Accept': 'application/json'},
        ).timeout(const Duration(seconds: 6));
        if (resp.statusCode != 200) continue;
        final parsed = parsePhoenixSlopeApi(jsonDecode(utf8.decode(resp.bodyBytes)));
        if (parsed != null) return parsed;
      } catch (e) {
        debugPrint('⛷️ [SlopeLiveService] phoenix direct fetch failed ($url): $e');
      }
    }
    return null;
  }

  /// 휘닉스 API 응답(슬로프×시간대 행 목록) → 슬로프별 주간/야간/심야 운영 여부
  /// (scripts/fetch_slope_status.py parse_phoenix와 같은 규칙)
  static ResortLiveSlopeData? parsePhoenixSlopeApi(dynamic decoded) {
    if (decoded is! List) return null;
    final order = <String>[];
    final day = <String, bool>{};
    final night = <String, bool>{};
    final late = <String, bool>{};
    var dayHours = '';
    var nightHours = '';
    for (final row in decoded) {
      if (row is! Map) continue;
      final name = (row['slopeNm'] ?? '').toString().trim();
      if (name.isEmpty) continue;
      if (!order.contains(name)) order.add(name);
      final div = (row['slopeOpenDivNm'] ?? '').toString();
      final opened = (row['slopeOpenYn'] ?? '').toString().toUpperCase() == 'Y';
      final time = (row['slopeOpenTime'] ?? '').toString().trim();
      if (div.contains('주간')) {
        day[name] = opened;
        if (opened && time.isNotEmpty && dayHours.isEmpty) dayHours = time;
      } else if (div.contains('심야') || div.contains('백야')) {
        late[name] = opened;
      } else if (div.contains('야간')) {
        night[name] = opened;
        if (opened && time.isNotEmpty && nightHours.isEmpty) nightHours = time;
      }
    }
    if (order.isEmpty) return null;
    final slopes = order
        .map((n) => LiveSlopeStatus(name: n, day: day[n] ?? false, night: night[n] ?? false, late: late[n] ?? false))
        .toList();
    return ResortLiveSlopeData(
      resortId: 'phoenix',
      status: 'ok',
      sourceUrl: 'https://phoenixhnr.co.kr/static/pyeongchang/snowpark/slope-lift',
      openCount: slopes.where((s) => s.isOpen).length,
      totalCount: slopes.length,
      dayOpen: slopes.any((s) => s.day),
      nightOpen: slopes.any((s) => s.night),
      lateOpen: slopes.any((s) => s.late),
      dayHours: dayHours,
      nightHours: nightHours,
      slopes: slopes,
    );
  }
}
