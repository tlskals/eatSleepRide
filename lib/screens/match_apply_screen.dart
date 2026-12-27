import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../main.dart';
import '../core/theme/app_theme.dart';
import '../services/firebase_service.dart';
import '../services/notification_service.dart';
import 'event_match_screen.dart';

// 🎉 신청형 이벤트 매칭 (신청을 모아 정해진 시각에 서버가 한 번에 매칭)
//  - 신청은 한 번, 고른 날마다 전날 밤 9시에 매칭하고 11시에 재매칭
//  - 매칭은 functions/match_apply.js 가 처리. 앱은 신청서 작성·취소와 결과 표시만 담당
//  - 일정은 Firestore app_config/match_apply (없으면 아래 기본값, 서버 기본값과 같아야 함)

/// 화면 확인용: flutter run --dart-define=MATCH_APPLY_PREVIEW=true (디버그 빌드에서만, 서버에 저장하지 않음)
const bool kMatchApplyPreview =
    kDebugMode && bool.fromEnvironment('MATCH_APPLY_PREVIEW');

const int kMatchApplyMaxResorts = 3;
const int _kCountVisibleFrom = 20; // 신청 인원은 20명부터 표시

const List<String> _kWeekdays = ['월', '화', '수', '목', '금', '토', '일'];

/// 한국 시간 기준 날짜 (예: 2026-12-31)
String kstDayOf(DateTime t) =>
    t.toUtc().add(const Duration(hours: 9)).toIso8601String().substring(0, 10);

String dayLabel(String day) {
  final d = DateTime.parse(day);
  return '${d.month}월 ${d.day}일 (${_kWeekdays[d.weekday - 1]})';
}

class MatchApplyEvent {
  final String id;
  final String title;
  final List<String> days; // 함께 탈 날짜 (한국 날짜)
  final List<DateTime> rounds; // 매칭 시각
  const MatchApplyEvent({
    required this.id,
    required this.title,
    required this.days,
    required this.rounds,
  });

  /// 회차가 매칭하는 날짜 (그 회차 다음 첫 이벤트 날짜)
  String? roundDay(DateTime r) {
    final k = kstDayOf(r);
    return days.where((d) => d.compareTo(k) > 0).firstOrNull;
  }

  /// 이 날짜를 매칭할 다음 시각 (모두 지났으면 null = 이 날짜는 마감)
  DateTime? nextRoundFor(String day, DateTime now) =>
      rounds.where((r) => r.isAfter(now) && roundDay(r) == day).firstOrNull;

  /// 이 날짜의 첫 매칭 시각이 지났는지
  bool roundStarted(String day, DateTime now) =>
      rounds.any((r) => !r.isAfter(now) && roundDay(r) == day);

  /// 아직 신청할 수 있는 날짜
  List<String> openDays(DateTime now) =>
      days.where((d) => nextRoundFor(d, now) != null).toList();

  bool isAccepting(DateTime now) => openDays(now).isNotEmpty;

  /// 마지막 날 다음날 02:00 까지 결과 카드 표시
  bool isOver(DateTime now) => now.isAfter(
    DateTime.parse('${days.last}T00:00:00+09:00').add(const Duration(hours: 26)),
  );

  String get periodLabel {
    final a = DateTime.parse(days.first);
    final b = DateTime.parse(days.last);
    return '${a.month}/${a.day} ~ ${b.month}/${b.day}';
  }

  static String roundLabel(DateTime r) {
    final k = r.toUtc().add(const Duration(hours: 9));
    final hour = k.hour > 12 ? k.hour - 12 : k.hour;
    final part = k.hour >= 18 ? '밤' : (k.hour >= 12 ? '오후' : '오전');
    final minute = k.minute == 0 ? '' : ' ${k.minute}분';
    return '${dayLabel(kstDayOf(r))} $part $hour시$minute';
  }

  static MatchApplyEvent? fromMap(Map<String, dynamic> m) {
    if (m['enabled'] == false) return null;
    final base = kDefaultMatchApplyEvent;
    final rounds = (m['rounds'] as List?)
        ?.map((r) => r is DateTime ? r : DateTime.tryParse('$r'))
        .whereType<DateTime>()
        .toList();
    final days = (m['days'] as List?)?.map((d) => '$d').toList();
    return MatchApplyEvent(
      id: (m['id'] as String?) ?? base.id,
      title: (m['title'] as String?) ?? base.title,
      days: days == null || days.isEmpty ? base.days : days,
      rounds: rounds == null || rounds.isEmpty ? base.rounds : rounds,
    );
  }
}

final MatchApplyEvent kDefaultMatchApplyEvent = MatchApplyEvent(
  id: 'newyear2027',
  title: '새해 같이타기',
  days: const ['2026-12-31', '2027-01-01', '2027-01-02'],
  rounds: [
    DateTime.parse('2026-12-30T21:00:00+09:00'),
    DateTime.parse('2026-12-30T23:00:00+09:00'),
    DateTime.parse('2026-12-31T21:00:00+09:00'),
    DateTime.parse('2026-12-31T23:00:00+09:00'),
    DateTime.parse('2027-01-01T21:00:00+09:00'),
    DateTime.parse('2027-01-01T23:00:00+09:00'),
  ],
);

class MatchApplication {
  final String nickname;
  final String gender;
  final String ageGroup;
  final List<String> days;
  final List<String> resorts; // 스키장 id, 먼저 고른 순서
  final String timeSlot; // morning / afternoon / night / any
  final String pref; // same / opposite / any
  final bool flexible; // 못 찾으면 조건 상관없이, 3~4명으로도
  final List<String> rematch; // '다른 사람 찾기'를 누른 날짜
  const MatchApplication({
    required this.nickname,
    required this.gender,
    required this.ageGroup,
    required this.days,
    required this.resorts,
    required this.timeSlot,
    required this.pref,
    required this.flexible,
    this.rematch = const [],
  });

  factory MatchApplication.fromMap(Map<String, dynamic> m) => MatchApplication(
    nickname: (m['nickname'] as String?) ?? '',
    gender: (m['gender'] as String?) ?? '',
    ageGroup: (m['ageGroup'] as String?) ?? '',
    days: List<String>.from(m['days'] ?? const []),
    resorts: List<String>.from(m['resorts'] ?? const []),
    timeSlot: (m['timeSlot'] as String?) ?? 'any',
    pref: (m['pref'] as String?) ?? 'any',
    flexible: m['flexible'] == true,
    rematch: List<String>.from(m['rematch'] ?? const []),
  );

  MatchApplication copyWith({List<String>? days, List<String>? rematch}) => MatchApplication(
    nickname: nickname,
    gender: gender,
    ageGroup: ageGroup,
    days: days ?? this.days,
    resorts: resorts,
    timeSlot: timeSlot,
    pref: pref,
    flexible: flexible,
    rematch: rematch ?? this.rematch,
  );

  /// 서버 저장 형식 (보안 규칙의 허용 항목과 같아야 함, 시각은 저장할 때 추가)
  Map<String, dynamic> toMap(String uid) => {
    'uid': uid,
    'nickname': nickname,
    'gender': gender,
    'ageGroup': ageGroup,
    'days': days,
    'resorts': resorts,
    'timeSlot': timeSlot,
    'pref': pref,
    'flexible': flexible,
    'rematch': rematch,
  };
}

/// 날짜별 매칭 결과 (서버만 기록)
class MatchDayResult {
  final bool matched;
  final String postId;
  final String resortId;
  const MatchDayResult({required this.matched, this.postId = '', this.resortId = ''});

  factory MatchDayResult.fromMap(Map<String, dynamic> m) => MatchDayResult(
    matched: m['status'] == 'matched',
    postId: (m['postId'] as String?) ?? '',
    resortId: (m['resortId'] as String?) ?? '',
  );
}

const Map<String, String> kMatchTimeSlots = {
  'any': '상관없음',
  'morning': '오전',
  'afternoon': '오후',
  'night': '야간',
};

const Map<String, String> kMatchPrefs = {
  'opposite': '이성과 타고 싶어요',
  'same': '동성과 타고 싶어요',
  'any': '누구든 좋아요',
};

SkiResort? _resortById(String id) =>
    kSkiResorts.where((r) => r.id == id).firstOrNull;

// -------------------------------------------------------------
// 상태 (카드와 화면이 함께 사용)
// -------------------------------------------------------------
class MatchApplyController extends ChangeNotifier {
  MatchApplyController._();
  static final MatchApplyController instance = MatchApplyController._();

  MatchApplyEvent? event = kDefaultMatchApplyEvent;
  MatchApplication? mine;
  Map<String, MatchDayResult> results = const {}; // 날짜 → 결과
  bool loaded = false; // 내 신청서를 한 번이라도 읽었는지
  int count = 0;

  String _uid = '';
  bool _started = false;
  DateTime? _configAt;
  StreamSubscription<Map<String, dynamic>?>? _sub;
  StreamSubscription<Map<String, Map<String, dynamic>>>? _resultSub;

  /// 미리보기에서 매칭 이후 화면을 보기 위한 시각
  DateTime? previewNow;
  DateTime now() => previewNow ?? DateTime.now();

  /// 여러 번 불러도 됨: 로그인 계정이 바뀌면 그 계정 신청서로 다시 연결
  void ensureStarted() {
    if (!_started) {
      _started = true;
      gCurrentUserNotifier.addListener(_connect);
    }
    _connect();
    unawaited(_loadConfig());
  }

  Future<void> _loadConfig() async {
    if (kMatchApplyPreview) {
      count = 23;
      return;
    }
    final last = _configAt;
    if (last != null && DateTime.now().difference(last).inMinutes < 5) return;
    _configAt = DateTime.now();
    try {
      final r = await AppFirebaseService.instance.fetchMatchApplyConfig();
      if (r.config != null) event = MatchApplyEvent.fromMap(r.config!);
      count = r.countEventId == event?.id ? r.count : 0;
      _connect(force: r.config != null);
      notifyListeners();
    } catch (e) {
      debugPrint('match apply config error: $e');
    }
  }

  void _connect({bool force = false}) {
    if (kMatchApplyPreview) {
      loaded = true;
      return;
    }
    final uid = gCurrentUser?.id ?? '';
    if (!force && uid == _uid) return;
    final changedUser = uid != _uid;
    _uid = uid;
    _sub?.cancel();
    _sub = null;
    _resultSub?.cancel();
    _resultSub = null;
    if (changedUser) {
      mine = null;
      results = const {};
      loaded = uid.isEmpty;
      // 화면을 그리는 도중에 불릴 수 있어 다음 순서로 미룸
      scheduleMicrotask(notifyListeners);
    }
    final e = event;
    if (uid.isEmpty || e == null) return;
    _sub = AppFirebaseService.instance.streamMatchApplication(e.id, uid).listen(
      (data) {
        mine = data == null ? null : MatchApplication.fromMap(data);
        loaded = true;
        notifyListeners();
      },
      onError: (Object err) {
        debugPrint('match application stream error: $err');
        loaded = true;
        notifyListeners();
      },
    );
    _resultSub = AppFirebaseService.instance.streamMatchResults(e.id, uid).listen(
      (data) {
        results = data.map((k, v) => MapEntry(k, MatchDayResult.fromMap(v)));
        notifyListeners();
      },
      onError: (Object err) => debugPrint('match results stream error: $err'),
    );
  }

  Future<void> submit(MatchApplication a) async {
    if (kMatchApplyPreview) {
      setPreview(a);
      return;
    }
    await AppFirebaseService.instance.saveMatchApplication(
      event!.id,
      gCurrentUser!.id,
      a.toMap(gCurrentUser!.id),
    );
  }

  Future<void> withdraw() async {
    if (kMatchApplyPreview) {
      setPreview(null);
      return;
    }
    await AppFirebaseService.instance.deleteMatchApplication(
      event!.id,
      gCurrentUser!.id,
    );
  }

  void setPreview(MatchApplication? a, {DateTime? at, Map<String, MatchDayResult>? results}) {
    mine = a;
    if (at != null) previewNow = at;
    if (results != null) this.results = results;
    loaded = true;
    notifyListeners();
  }
}

/// 매칭된 날의 지금 상태 (대화방 참여자 목록 기준)
enum MatchRoomState { together, mateLeft, iLeft, unknown }

RidePost? _roomOf(MatchDayResult r) =>
    r.postId.isEmpty ? null : gRidePosts.where((p) => p.id == r.postId).firstOrNull;

MatchRoomState _roomState(MatchDayResult r) {
  if (kMatchApplyPreview) return MatchRoomState.together;
  final post = _roomOf(r);
  if (post == null) return MatchRoomState.unknown;
  if (!post.participantUids.contains(gCurrentUser?.id)) return MatchRoomState.iLeft;
  return post.participantUids.length < 2 ? MatchRoomState.mateLeft : MatchRoomState.together;
}

// -------------------------------------------------------------
// 모집글 목록 · 4인 매칭 화면의 이벤트 카드
// -------------------------------------------------------------
class MatchApplyCard extends StatefulWidget {
  final EdgeInsets padding;
  const MatchApplyCard({super.key, this.padding = EdgeInsets.zero});

  @override
  State<MatchApplyCard> createState() => _MatchApplyCardState();
}

class _MatchApplyCardState extends State<MatchApplyCard> {
  final _c = MatchApplyController.instance;

  @override
  void initState() {
    super.initState();
    _c.ensureStarted();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_c, gRidePostsNotifier]),
    builder: (context, _) {
      final event = _c.event;
      final now = _c.now();
      if (event == null || event.isOver(now)) return const SizedBox.shrink();
      final mine = _c.mine;
      final accepting = event.isAccepting(now);
      final today = kstDayOf(now);
      // 오늘 이후로 매칭된 가장 가까운 날
      final matchedDay = event.days
          .where((d) => d.compareTo(today) >= 0 && (_c.results[d]?.matched ?? false))
          .where((d) => _roomState(_c.results[d]!) != MatchRoomState.iLeft)
          .firstOrNull;
      final next = (mine?.days ?? event.days)
          .map((d) => event.nextRoundFor(d, now))
          .whereType<DateTime>()
          .firstOrNull;

      final String badge;
      final String line;
      if (matchedDay != null) {
        badge = '매칭 완료';
        line =
            '${dayLabel(matchedDay)} ${_resortById(_c.results[matchedDay]!.resortId)?.shortName ?? ''} · 대화방에서 인사해 보세요';
      } else if (mine != null && next != null) {
        badge = '신청 완료';
        line = '${MatchApplyEvent.roundLabel(next)}에 결과를 알려드려요';
      } else if (accepting) {
        final open = event.nextRoundFor(event.openDays(now).first, now)!;
        badge = '신청 중';
        line = _c.count >= _kCountVisibleFrom
            ? '${_c.count}명 신청 · ${MatchApplyEvent.roundLabel(open)} 매칭'
            : '${MatchApplyEvent.roundLabel(open)}에 매칭돼요';
      } else if (_c.results.isNotEmpty) {
        badge = '마감';
        line = '날짜별 매칭 결과를 확인해 보세요';
      } else {
        return const SizedBox.shrink(); // 마감 후 신청하지 않은 사람에게는 숨김
      }

      final pal = context.pal;
      return Padding(
        padding: widget.padding,
        child: Material(
          color: pal.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: pal.acct.withValues(alpha: 0.45)),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => openMatchApplyScreen(context),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: pal.soft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.celebration_rounded,
                      size: 21,
                      color: pal.acct,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                '${event.title} ${event.periodLabel}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: pal.text,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: pal.acc,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                badge,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  color: pal.on,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          line,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            height: 1.35,
                            color: pal.sub,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, color: pal.sub),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

void openMatchApplyScreen(BuildContext context) {
  Navigator.of(
    context,
  ).push(MaterialPageRoute(builder: (_) => const MatchApplyScreen()));
}

// -------------------------------------------------------------
// 신청 화면 / 내 신청 상태
// -------------------------------------------------------------
class MatchApplyScreen extends StatefulWidget {
  const MatchApplyScreen({super.key});

  @override
  State<MatchApplyScreen> createState() => _MatchApplyScreenState();
}

class _MatchApplyScreenState extends State<MatchApplyScreen> {
  final _c = MatchApplyController.instance;
  bool _editing = false;
  bool _busy = false;

  final Set<String> _days = {};
  final List<String> _resorts = [];
  String _timeSlot = 'any';
  String? _pref;
  bool _flexible = true;

  @override
  void initState() {
    super.initState();
    _c.ensureStarted();
    loadEventProfile();
    _resetForm();
  }

  /// 신청서 내용(없으면 내 베이스 스키장)으로 입력칸 채우기
  void _resetForm() {
    final m = _c.mine;
    _days
      ..clear()
      ..addAll(m?.days ?? const []);
    _resorts
      ..clear()
      ..addAll(m?.resorts ?? const []);
    _timeSlot = m?.timeSlot ?? 'any';
    _pref = m?.pref;
    _flexible = m?.flexible ?? true;
    if (m == null) {
      final home = gCurrentUser?.homeResort ?? '';
      final r = kSkiResorts
          .where((r) => isSameSkiResortName(r.name, home) || isSameSkiResortName(r.shortName, home))
          .firstOrNull;
      if (r != null) _resorts.add(r.id);
    }
  }

  void _snack(String text) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _openProfile(EventProfile? p) => Navigator.of(context).push(
    MaterialPageRoute(builder: (_) => EventProfileScreen(current: p)),
  );

  Future<void> _submit(MatchApplyEvent event, EventProfile? profile) async {
    if (!ensureUserLoggedIn(context, actionName: '매칭 신청')) return;
    if (checkUserSanctionAndAlert(context)) return;
    if (profile == null) {
      await _openProfile(null);
      return;
    }
    // 화면을 열어 둔 사이 마감된 날짜는 빼고 확인
    final open = event.openDays(_c.now());
    final picked = _days.where(open.contains).toList();
    if (open.isEmpty) return _snack('신청이 마감됐어요.');
    // 이미 매칭이 진행된 날은 화면에서 고르지 않아도 그대로 유지
    final kept = (_c.mine?.days ?? const <String>[]).where((d) => !_selectable(event, d));
    final days = {...kept, ...picked}.toList()..sort();
    if (picked.isEmpty) return _snack('갈 날을 골라주세요.');
    if (_resorts.isEmpty) return _snack('갈 수 있는 스키장을 골라주세요.');
    if (_pref == null) return _snack('누구와 타고 싶은지 골라주세요.');
    final nick = profile.displayNickname;
    setState(() => _busy = true);
    try {
      await _c
          .submit(
            MatchApplication(
              nickname: nick.length > 30 ? nick.substring(0, 30) : nick,
              gender: profile.gender,
              ageGroup: profile.ageGroup,
              days: days,
              resorts: List.of(_resorts),
              timeSlot: _timeSlot,
              pref: _pref!,
              flexible: _flexible,
              rematch: _c.mine?.rematch ?? const [],
            ),
          )
          .timeout(const Duration(seconds: 12));
      if (!mounted) return;
      setState(() => _editing = false);
    } catch (e) {
      debugPrint('match apply submit error: $e');
      if (mounted) _snack('신청하지 못했어요. 잠시 후 다시 시도해 주세요.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// 신청서에서 고르거나 뺄 수 있는 날 (이미 매칭된 날은 날짜별 결과에서 처리)
  bool _selectable(MatchApplyEvent event, String d) =>
      event.nextRoundFor(d, _c.now()) != null && !(_c.results[d]?.matched ?? false);

  Future<bool> _confirm(String title, String body, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
          ),
          content: Text(body, style: const TextStyle(fontSize: 14, height: 1.5)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text('돌아가기', style: TextStyle(color: ctx.pal.sub)),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(
                action,
                style: TextStyle(
                  color: ctx.pal.danger,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ) ??
      false;

  /// 서버 작업 공통 처리: 실패하면 안내하고 false
  Future<bool> _run(Future<void> Function() job) async {
    setState(() => _busy = true);
    try {
      await job().timeout(const Duration(seconds: 12));
      return true;
    } catch (e) {
      debugPrint('match apply error: $e');
      if (mounted) _snack('처리하지 못했어요. 잠시 후 다시 시도해 주세요.');
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// 신청에서 날짜 하나 빼기 (남는 날이 없으면 신청서 삭제)
  Future<void> _dropDay(String day) async {
    final m = _c.mine;
    if (m == null) return;
    final days = m.days.where((d) => d != day).toList();
    final left = days.where((d) => _c.event!.nextRoundFor(d, _c.now()) != null);
    if (left.isEmpty) {
      await _c.withdraw();
    } else {
      await _c.submit(m.copyWith(days: days, rematch: m.rematch.where((d) => d != day).toList()));
    }
  }

  Future<void> _removeDay(String day) async {
    if (!await _confirm('${dayLabel(day)}을 뺄까요?', '이날은 매칭하지 않아요. 다른 날은 그대로예요.', '빼기')) return;
    if (!mounted) return;
    await _run(() => _dropDay(day));
  }

  Future<void> _withdraw() async {
    if (!await _confirm(
      '남은 날 매칭을 그만할까요?',
      '더는 새로 매칭하지 않아요. 이미 열린 대화방은 이벤트가 끝날 때까지 그대로 쓸 수 있어요.',
      '그만하기',
    )) {
      return;
    }
    if (!mounted) return;
    if (await _run(_c.withdraw)) _resetForm();
  }

  Future<RidePost?> _loadRoom(MatchDayResult m) async {
    if (kMatchApplyPreview) {
      _snack('미리보기에서는 대화방이 없어요.');
      return null;
    }
    setState(() => _busy = true);
    try {
      final post = await AppFirebaseService.instance.getRidePostById(m.postId);
      if (!mounted) return null;
      if (post == null || !post.participantUids.contains(gCurrentUser?.id)) {
        _snack('이미 나갔거나 종료된 대화방이에요.');
        return null;
      }
      return post;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openRoom(MatchDayResult m) async {
    final post = await _loadRoom(m);
    if (post == null || !mounted) return;
    await Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => ChatRoomScreen(post: post)));
  }

  /// 매칭된 방에서 나가고 남은 사람에게 알림
  Future<void> _leaveRoom(String day, MatchDayResult r, {required String title, required String body}) async {
    if (kMatchApplyPreview) return;
    final uid = gCurrentUser?.id ?? '';
    final post = await AppFirebaseService.instance.getRidePostById(r.postId);
    if (post == null || uid.isEmpty || !post.participantUids.contains(uid)) return;
    final i = post.participantUids.indexOf(uid);
    final myName = i < post.participantNames.length ? post.participantNames[i] : '라이더';
    final others = post.participantUids.where((u) => u != uid).toList();
    await AppFirebaseService.instance.toggleJoinRidePost(post.id, myName);
    if (others.isEmpty) return;
    await NotificationService.instance.notifyRider(
      senderNickname: '시스템',
      targetAuthorName: '',
      targetParticipants: const [],
      targetUids: others,
      title: title,
      body: body,
      type: 'match_apply_result',
      postId: 'match_apply',
    );
  }

  /// 남은 사람에게 보낼 안내 (둘이 만난 방이고 재매칭이 남았으면 자동으로 다시 찾음)
  String _leftBody(String day) => _c.event!.nextRoundFor(day, _c.now()) != null
      ? '혼자 남았다면 밤 11시에 새 메이트를 자동으로 찾아드려요.'
      : '대화방과 모집글에서 같이 탈 사람을 찾아보세요.';

  Future<void> _cannotGo(String day, MatchDayResult r) async {
    if (!await _confirm('못 가게 됐나요?', '대화방에서 나가고 메이트에게 바로 알려드려요. 다른 날은 그대로예요.', '못 가요')) return;
    if (!mounted) return;
    final ok = await _run(() async {
      await _leaveRoom(day, r, title: '${dayLabel(day)} 메이트가 못 오게 됐어요', body: _leftBody(day));
      await _dropDay(day);
    });
    if (ok && mounted) _snack('메이트에게 알려드렸어요.');
  }

  Future<void> _findAnother(String day, MatchDayResult r) async {
    if (!await _confirm(
      '다른 사람을 찾을까요?',
      '지금 대화방에서 나가고 밤 11시에 새 메이트를 찾아드려요. 짝을 못 찾을 수도 있고, 지금 메이트와는 이날 다시 매칭되지 않아요.',
      '다른 사람 찾기',
    )) {
      return;
    }
    if (!mounted) return;
    final m = _c.mine;
    if (m == null) return _snack('신청이 남아 있지 않아요. 다시 신청해 주세요.');
    final ok = await _run(() async {
      // 재매칭 표시를 먼저 남겨야 방에서 나간 뒤에도 밤 11시에 포함됨
      await _c.submit(m.copyWith(rematch: {...m.rematch, day}.toList()));
      await _leaveRoom(day, r, title: '${dayLabel(day)} 메이트가 바뀌게 됐어요', body: _leftBody(day));
    });
    if (ok && mounted) _snack('밤 11시에 새 메이트를 찾아볼게요.');
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Scaffold(
      backgroundColor: pal.bg,
      appBar: AppBar(
        backgroundColor: pal.bg,
        foregroundColor: pal.text,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        surfaceTintColor: Colors.transparent,
        title: Text(
          _c.event?.title ?? '이벤트 매칭',
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
        ),
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: Listenable.merge([_c, gRidePostsNotifier]),
          builder: (context, _) {
            final event = _c.event;
            if (event == null) return _message('지금은 진행 중인 이벤트가 없어요.');
            if (!_c.loaded) {
              return const Center(child: CircularProgressIndicator());
            }
            final accepting = event.isAccepting(_c.now());
            final hasAny = _c.mine != null || _c.results.isNotEmpty;
            if (hasAny && !(_editing && accepting)) return _statusView(event, _c.mine);
            if (!accepting) return _message('신청이 마감됐어요.\n다음 이벤트에서 만나요!');
            return ValueListenableBuilder<EventProfile?>(
              valueListenable: gEventProfileNotifier,
              builder: (context, profile, _) => _form(event, profile),
            );
          },
        ),
      ),
    );
  }

  Widget _message(String text) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 15, height: 1.6, color: context.pal.sub),
      ),
    ),
  );

  Widget _button(String label, VoidCallback? onPressed) => SizedBox(
    width: double.infinity,
    height: 52,
    child: ElevatedButton(
      onPressed: _busy ? null : onPressed,
      style: ElevatedButton.styleFrom(
        backgroundColor: context.pal.acc,
        foregroundColor: context.pal.on,
        disabledBackgroundColor: context.pal.line,
        disabledForegroundColor: context.pal.sub,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      child: Text(
        label,
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
      ),
    ),
  );

  // ---------------- 내 신청 상태 ----------------
  Widget _statusView(MatchApplyEvent event, MatchApplication? m) {
    final pal = context.pal;
    final now = _c.now();
    final days = event.days
        .where((d) => _c.results.containsKey(d) || (m?.days.contains(d) ?? false))
        .toList();
    final waitingDays = days
        .where((d) => _selectable(event, d) && (m?.days.contains(d) ?? false))
        .toList();
    final canAdd = event.days.any((d) => _selectable(event, d));

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '내 매칭',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
              color: pal.text,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '고른 날마다 전날 밤 9시에 매칭하고, 못 찾으면 밤 11시에 한 번 더 찾아요.',
            style: TextStyle(fontSize: 13.5, height: 1.5, color: pal.sub),
          ),
          _guideLink(event),
          const SizedBox(height: 8),
          for (final d in days) _dayCard(event, m, d, now),
          if (m != null && waitingDays.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              '${m.resorts.map((r) => _resortById(r)?.shortName ?? r).join(', ')} · ${kMatchTimeSlots[m.timeSlot] == '상관없음' ? '시간 상관없음' : kMatchTimeSlots[m.timeSlot]} · ${m.ageGroup}끼리\n'
              '${kMatchPrefs[m.pref] ?? ''}${m.flexible ? ' (못 찾으면 조건 상관없이)' : ''}',
              style: TextStyle(fontSize: 13, height: 1.6, color: pal.sub),
            ),
          ],
          if (gCurrentUser?.matchNotification == false) ...[
            const SizedBox(height: 12),
            Text(
              '매칭 알림이 꺼져 있어요. 설정에서 켜면 결과를 바로 받을 수 있어요.',
              style: TextStyle(fontSize: 12.5, color: pal.warn),
            ),
          ],
          const SizedBox(height: 20),
          if (canAdd)
            _button(m == null ? '남은 날 신청하기' : '신청 내용 바꾸기', () {
              setState(() {
                _resetForm();
                _editing = true;
              });
            }),
          if (waitingDays.isNotEmpty)
            Center(
              child: TextButton(
                onPressed: _busy ? null : _withdraw,
                child: Text('남은 날 매칭 그만하기', style: TextStyle(color: pal.sub)),
              ),
            ),
          if (kMatchApplyPreview && m != null) _previewButtons(event, m),
        ],
      ),
    );
  }

  Widget _dayCard(MatchApplyEvent event, MatchApplication? m, String day, DateTime now) {
    final pal = context.pal;
    final r = _c.results[day];
    final next = event.nextRoundFor(day, now);
    final applied = m?.days.contains(day) ?? false;
    final today = kstDayOf(now);
    final over = day.compareTo(today) < 0;
    final room = r != null && r.matched ? _roomState(r) : null;
    final searching = applied && (m?.rematch.contains(day) ?? false) && room == MatchRoomState.iLeft;
    final active = room == MatchRoomState.together || room == MatchRoomState.unknown;

    final String state;
    final String detail;
    final actions = <Widget>[];
    Widget act(String label, VoidCallback onTap, {bool strong = false}) => OutlinedButton(
      onPressed: _busy ? null : onTap,
      style: OutlinedButton.styleFrom(
        foregroundColor: strong ? pal.on : pal.text,
        backgroundColor: strong ? pal.acc : null,
        side: BorderSide(color: strong ? pal.acc : pal.line),
        padding: const EdgeInsets.symmetric(horizontal: 13),
        minimumSize: const Size(0, 38),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
      ),
      child: Text(label),
    );

    if (active) {
      final post = _roomOf(r!);
      final mates = <String>[
        if (post != null)
          for (int i = 0; i < post.participantNames.length; i++)
            if (i >= post.participantUids.length || post.participantUids[i] != gCurrentUser?.id)
              post.participantNames[i],
        if (kMatchApplyPreview) '눈꽃라이더',
      ];
      state = over ? '함께 탔어요' : '매칭 완료';
      detail = [
        _resortById(r.resortId)?.shortName ?? '',
        if (mates.isNotEmpty) '${mates.join(', ')}님',
      ].where((t) => t.isNotEmpty).join(' · ');
      actions.add(act('대화방 열기', () => _openRoom(r), strong: true));
      if (!over && next != null && applied) actions.add(act('다른 사람 찾기', () => _findAnother(day, r)));
      if (!over) actions.add(act('못 가게 됐어요', () => _cannotGo(day, r)));
    } else if (room == MatchRoomState.mateLeft) {
      state = '메이트가 못 오게 됐어요';
      detail = next != null && applied
          ? '밤 11시에 새 메이트를 자동으로 찾아드려요.'
          : '같은 스키장 모집글에서 같이 탈 사람을 찾아보세요.';
      if (next != null && applied) actions.add(act('이날 빼기', () => _cannotGo(day, r!)));
    } else if (searching && next != null) {
      state = '새 메이트를 찾는 중';
      detail = '밤 11시에 결과를 알려드려요.';
      actions.add(act('이날 빼기', () => _removeDay(day)));
    } else if (room == MatchRoomState.iLeft) {
      state = '취소했어요';
      detail = '이날은 매칭하지 않아요.';
    } else if (applied && next != null) {
      final retry = event.roundStarted(day, now);
      state = retry ? '아직 찾는 중' : '신청 완료';
      detail = '${MatchApplyEvent.roundLabel(next)}에 ${retry ? '한 번 더 찾아요' : '매칭'}';
      actions.add(act('이날 빼기', () => _removeDay(day)));
    } else if (r == null) {
      state = '매칭하고 있어요';
      detail = '결과가 나오면 바로 알려드려요.';
    } else {
      state = '짝을 찾지 못했어요';
      detail = '같은 스키장 모집글을 둘러보거나 직접 글을 올려보세요.';
    }

    // 당일 노쇼·불발: 바로 모집글로
    final noMate = !active && !searching && (next == null) && r != null && room != MatchRoomState.iLeft;
    if (!over && (noMate || (active && day == today))) {
      actions.add(act(active ? '메이트가 안 왔어요' : '모집글 보기', () => _goToFeed(noShow: active)));
    }

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: pal.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: active && !over ? pal.acct : pal.line,
          width: active && !over ? 1.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  dayLabel(day),
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: over ? pal.sub : pal.text,
                  ),
                ),
              ),
              Text(
                state,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: active && !over ? pal.acct : pal.sub,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(detail, style: TextStyle(fontSize: 13.5, height: 1.45, color: pal.sub)),
          if (actions.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: actions),
          ],
        ],
      ),
    );
  }

  /// 모집글 목록으로 돌아가기 (현장에서 메이트가 안 온 경우에도 바로 다른 사람을 찾을 수 있게)
  Future<void> _goToFeed({required bool noShow}) async {
    if (noShow &&
        !await _confirm(
          '메이트가 안 왔나요?',
          '먼저 대화방에서 연락해 보세요. 연락이 안 되면 오늘 모집글에서 바로 같이 탈 사람을 찾을 수 있어요.',
          '모집글 보기',
        )) {
      return;
    }
    if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
  }

  Widget _previewButtons(MatchApplyEvent event, MatchApplication m) {
    final first = m.days.first;
    final rounds = event.rounds.where((r) => event.roundDay(r) == first).toList();
    final hit = MatchDayResult(matched: true, resortId: m.resorts.first);
    void show(DateTime at, Map<String, MatchDayResult> results) =>
        _c.setPreview(m, at: at, results: results);
    const five = Duration(minutes: 5);
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Wrap(
        spacing: 8,
        children: [
          OutlinedButton(
            onPressed: () => show(rounds.first.subtract(const Duration(days: 1)), {}),
            child: const Text('미리보기: 매칭 전'),
          ),
          OutlinedButton(
            onPressed: () => show(rounds.first.add(five), {first: hit}),
            child: const Text('9시 매칭됨'),
          ),
          OutlinedButton(
            onPressed: () => show(rounds.first.add(five), {first: const MatchDayResult(matched: false)}),
            child: const Text('9시 못 찾음'),
          ),
          OutlinedButton(
            onPressed: () => show(rounds.last.add(five), {first: const MatchDayResult(matched: false)}),
            child: const Text('11시도 못 찾음'),
          ),
          OutlinedButton(
            onPressed: () => show(rounds.last.add(const Duration(hours: 12)), {first: hit}),
            child: const Text('타는 날'),
          ),
        ],
      ),
    );
  }

  // ---------------- 이용 가이드 ----------------
  Widget _guideLink(MatchApplyEvent event) => InkWell(
    borderRadius: BorderRadius.circular(8),
    onTap: () => _openGuide(event),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(color: context.pal.acc, borderRadius: BorderRadius.circular(6)),
            child: Text(
              '가이드',
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: context.pal.on),
            ),
          ),
          const SizedBox(width: 7),
          Flexible(
            child: Text(
              '다른 사람 찾기 · 취소 방법 보기',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: context.pal.acct),
            ),
          ),
          Icon(Icons.chevron_right_rounded, size: 18, color: context.pal.acct),
        ],
      ),
    ),
  );

  /// 신청 화면 위쪽의 짧은 순서 안내
  Widget _guideCard(MatchApplyEvent event) {
    final pal = context.pal;
    Widget step(String when, String what) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 86,
            child: Text(
              when,
              style: TextStyle(fontSize: 13, height: 1.4, fontWeight: FontWeight.w800, color: pal.text),
            ),
          ),
          Expanded(
            child: Text(what, style: TextStyle(fontSize: 13, height: 1.4, color: pal.sub)),
          ),
        ],
      ),
    );
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 3),
      decoration: BoxDecoration(
        color: pal.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: pal.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          step('전날 밤 9시', '메이트를 찾아 대화방을 열어드려요'),
          step('전날 밤 11시', '못 찾았거나 바꾸고 싶으면 한 번 더 찾아요'),
          step('타는 날', '슬로프에서 만나 같이 타요'),
          _guideLink(event),
        ],
      ),
    );
  }

  void _openGuide(MatchApplyEvent event) => showDialog<void>(
    context: context,
    builder: (_) => _GuideDialog(event: event),
  );

  // ---------------- 신청서 ----------------
  Widget _section(String title, {String? hint}) => Padding(
    padding: const EdgeInsets.only(top: 26, bottom: 10),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: context.pal.text,
          ),
        ),
        if (hint != null) ...[
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              hint,
              style: TextStyle(fontSize: 12.5, color: context.pal.sub),
            ),
          ),
        ],
      ],
    ),
  );

  Widget _chip(String label, bool selected, VoidCallback onTap) {
    final pal = context.pal;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => setState(onTap),
      showCheckmark: false,
      selectedColor: pal.acc,
      backgroundColor: pal.card2,
      labelStyle: TextStyle(
        fontWeight: FontWeight.w700,
        color: selected ? pal.on : pal.text,
      ),
      side: BorderSide(color: selected ? pal.acc : pal.line),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    );
  }

  Widget _form(MatchApplyEvent event, EventProfile? profile) {
    final pal = context.pal;
    final open = event.days.where((d) => _selectable(event, d)).toList();

    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '미리 신청하고\n같이 탈 사람을 만나요',
                  style: TextStyle(
                    fontSize: 24,
                    height: 1.3,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                    color: pal.text,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _c.count >= _kCountVisibleFrom
                      ? '지금까지 ${_c.count}명이 신청했어요.'
                      : '갈 날을 고르면 날짜마다 메이트를 찾아드려요.',
                  style: TextStyle(fontSize: 13.5, height: 1.5, color: pal.sub),
                ),
                const SizedBox(height: 14),
                _guideCard(event),
                _section('내 프로필'),
                _profileTile(profile),
                _section('갈 날', hint: '실제로 갈 날을 모두 골라주세요'),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final d in open)
                      _chip(
                        dayLabel(d),
                        _days.contains(d),
                        () => _days.contains(d) ? _days.remove(d) : _days.add(d),
                      ),
                  ],
                ),
                _section(
                  '갈 수 있는 스키장',
                  hint: '${_resorts.length}/$kMatchApplyMaxResorts곳',
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final r in kSkiResorts)
                      _chip(r.shortName, _resorts.contains(r.id), () {
                        if (_resorts.contains(r.id)) {
                          _resorts.remove(r.id);
                        } else if (_resorts.length < kMatchApplyMaxResorts) {
                          _resorts.add(r.id);
                        } else {
                          _snack('스키장은 $kMatchApplyMaxResorts곳까지 고를 수 있어요.');
                        }
                      }),
                  ],
                ),
                _section('시간대', hint: '비슷한 분을 먼저 찾아드려요'),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final e in kMatchTimeSlots.entries)
                      _chip(e.value, _timeSlot == e.key, () => _timeSlot = e.key),
                  ],
                ),
                _section('누구와 타고 싶어요?'),
                for (final e in kMatchPrefs.entries) _prefTile(e.key, e.value),
                const SizedBox(height: 6),
                SwitchListTile(
                  value: _flexible,
                  onChanged: (v) => setState(() => _flexible = v),
                  contentPadding: EdgeInsets.zero,
                  activeTrackColor: pal.acc,
                  title: Text(
                    '짝을 못 찾으면 조건 상관없이 타기',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: pal.text,
                    ),
                  ),
                  subtitle: Text(
                    '성별 조건을 풀거나 3~4명으로 묶어드려요. 나이대는 그대로 지켜요.',
                    style: TextStyle(fontSize: 12.5, height: 1.4, color: pal.sub),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  '매칭 전까지는 신청 내용을 자유롭게 바꿀 수 있어요.\n만남은 리조트·슬로프 같은 공개된 장소에서 해주세요.',
                  style: TextStyle(fontSize: 12.5, height: 1.5, color: pal.sub),
                ),
              ],
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
          decoration: BoxDecoration(
            color: pal.bg,
            border: Border(top: BorderSide(color: pal.line)),
          ),
          child: Row(
            children: [
              if (_editing) ...[
                TextButton(
                  onPressed: _busy ? null : () => setState(() => _editing = false),
                  child: Text('돌아가기', style: TextStyle(color: pal.sub)),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: _button(
                  _busy
                      ? '저장하는 중...'
                      : (_editing ? '바꾼 내용 저장' : '매칭 신청하기'),
                  () => _submit(event, profile),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _profileTile(EventProfile? p) {
    final pal = context.pal;
    return Material(
      color: pal.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: pal.line),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () {
          if (ensureUserLoggedIn(context, actionName: '이벤트 프로필 만들기')) {
            _openProfile(p);
          }
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  p == null
                      ? '프로필을 만들어 주세요'
                      : '${p.displayNickname} · ${p.gender} · ${p.ageGroup}',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: p == null ? pal.acct : pal.text,
                  ),
                ),
              ),
              Text(
                p == null ? '만들기' : '수정',
                style: TextStyle(fontSize: 13, color: pal.sub),
              ),
              Icon(Icons.chevron_right_rounded, size: 20, color: pal.sub),
            ],
          ),
        ),
      ),
    );
  }

  Widget _prefTile(String key, String label) {
    final pal = context.pal;
    final sel = _pref == key;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: pal.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: sel ? pal.acct : pal.line, width: sel ? 1.6 : 1),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => setState(() => _pref = key),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: pal.text,
                    ),
                  ),
                ),
                Icon(
                  sel ? Icons.check_circle_rounded : Icons.circle_outlined,
                  size: 21,
                  color: sel ? pal.acct : pal.line,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 이용 가이드 팝업: 매칭 순서와 상황별 방법을 카드로 구분
class _GuideDialog extends StatelessWidget {
  final MatchApplyEvent event;
  const _GuideDialog({required this.event});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final end = DateTime.parse(event.days.last).add(const Duration(days: 1));

    Widget group(String title) => Padding(
      padding: const EdgeInsets.fromLTRB(2, 18, 0, 9),
      child: Text(title, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: pal.sub)),
    );

    Widget card({required Widget head, required String body}) => Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 14),
      decoration: BoxDecoration(
        color: pal.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: pal.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          head,
          const SizedBox(height: 7),
          Text(body, style: TextStyle(fontSize: 13.5, height: 1.5, color: pal.sub)),
        ],
      ),
    );

    Widget title(String t) => Expanded(
      child: Text(t, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: pal.text)),
    );

    Widget step(String when, String t, String body) => card(
      head: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
            decoration: BoxDecoration(color: pal.acc, borderRadius: BorderRadius.circular(7)),
            child: Text(when, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: pal.on)),
          ),
          const SizedBox(width: 8),
          title(t),
        ],
      ),
      body: body,
    );

    Widget how(IconData? icon, String t, String body) => card(
      head: Row(
        children: [
          // 아이콘이 없으면 어깨동무 그림
          icon != null
              ? Icon(icon, size: 19, color: pal.acct)
              : CustomPaint(size: const Size.square(21), painter: _BuddiesPainter(pal.acct)),
          const SizedBox(width: 8),
          title(t),
        ],
      ),
      body: body,
    );

    return Dialog(
      backgroundColor: pal.bg,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 32),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 8, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${event.title} 가이드',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.4,
                      color: pal.text,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: '닫기',
                  onPressed: () => Navigator.pop(context),
                  icon: Icon(Icons.close_rounded, color: pal.sub),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: pal.line),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  group('매칭 순서'),
                  step('신청', '갈 날을 모두 골라요', '날짜마다 따로 매칭해서 날마다 다른 메이트를 만날 수 있어요. 같은 스키장, 같은 나이대끼리만 만나요.'),
                  step('전날 밤 9시', '첫 매칭', '메이트를 찾으면 알림을 보내고 대화방을 열어드려요.'),
                  step('전날 밤 11시', '마지막 매칭', '9시에 못 찾았으면 자동으로 한 번 더 찾아요. 9시를 놓쳤어도 11시 전에 신청하면 돼요.'),
                  group('이럴 땐 이렇게'),
                  how(Icons.sync_rounded, '다른 사람을 찾고 싶어요', "밤 11시 전에 '다른 사람 찾기'를 누르면 대화방에서 나가고 11시에 새로 찾아요. 짝을 못 찾을 수도 있고, 지금 메이트와는 그날 다시 매칭되지 않아요."),
                  how(Icons.event_busy_rounded, '못 가게 됐어요', "'못 가게 됐어요'를 누르면 메이트에게 바로 알려드려요. 다른 날 신청은 그대로예요."),
                  how(Icons.person_search_rounded, '메이트가 못 오거나 안 왔어요', '밤 11시 전에 혼자 남으면 새 메이트를 자동으로 찾아드려요. 그 뒤나 당일에는 모집글에서 바로 찾아보세요.'),
                  how(null, '만난 메이트와 계속 타고 싶어요', "'남은 날 매칭 그만하기'를 누르면 새로 매칭하지 않아요. 대화방은 ${end.month}월 ${end.day}일 새벽 2시까지 쓸 수 있어요."),
                  how(Icons.shield_rounded, '안전하게 만나요', '리조트나 슬로프처럼 공개된 장소에서 만나주세요.'),
                ],
              ),
            ),
          ),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
            decoration: BoxDecoration(border: Border(top: BorderSide(color: pal.line))),
            child: SizedBox(
              height: 48,
              child: ElevatedButton(
                onPressed: () => Navigator.pop(context),
                style: ElevatedButton.styleFrom(
                  backgroundColor: pal.acc,
                  foregroundColor: pal.on,
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                ),
                child: const Text('확인했어요', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 두 사람이 어깨동무한 아이콘 (24x24 기준)
class _BuddiesPainter extends CustomPainter {
  final Color color;
  const _BuddiesPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final fill = Paint()..color = color;
    Paint line(double w) => Paint()
      ..color = color
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round;
    for (final x in const [7.4, 16.6]) {
      final out = x < 12 ? -1 : 1;
      canvas.drawCircle(Offset(x, 4.6), 2.7, fill);
      canvas.drawRRect(RRect.fromLTRBR(x - 2.6, 8.6, x + 2.6, 16, const Radius.circular(1.8)), fill);
      // 다리와 바깥쪽 팔
      canvas.drawLine(Offset(x - 1.4, 15), Offset(x - 1.4, 21.6), line(2.1));
      canvas.drawLine(Offset(x + 1.4, 15), Offset(x + 1.4, 21.6), line(2.1));
      canvas.drawLine(Offset(x + out * 2.6, 10), Offset(x + out * 4.6, 15), line(1.9));
    }
    // 서로의 어깨에 두른 팔
    canvas.drawLine(const Offset(7.4, 9.8), const Offset(16.6, 9.8), line(2.4));
  }

  @override
  bool shouldRepaint(_BuddiesPainter old) => old.color != color;
}
