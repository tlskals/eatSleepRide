import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../main.dart';
import '../services/firebase_service.dart';
import '../core/theme/app_theme.dart';

// 🎉 이벤트 2인 매칭 (크리스마스 · 신년 · 명절 등 기간 한정)
//  - 일정·이름은 Firestore app_config/match_event 문서에서 읽음 (앱 업데이트 없이 다음 이벤트 오픈)
//  - 문서가 없거나 읽기 실패 시 아래 기본값(크리스마스) 사용
class MatchEvent {
  final String id; // 대기열 분리용 (예: xmas2026, newyear2027)
  final String title; // 예: 크리스마스 2인 매칭
  final String headline; // 신청 화면 큰 제목 둘째 줄
  final DateTime startAt; // 오픈 시각 (포함)
  final DateTime endAt; // 종료 시각 (미포함)
  final int previewDays; // 오픈 며칠 전부터 '예정' 카드 노출

  const MatchEvent({
    required this.id,
    required this.title,
    required this.headline,
    required this.startAt,
    required this.endAt,
    this.previewDays = 7,
  });

  bool get isOpen {
    if (kDebugMode && kDebugForceEventOpen) return true;
    final now = DateTime.now();
    return !now.isBefore(startAt) && now.isBefore(endAt);
  }

  bool get isVisible {
    final now = DateTime.now();
    return now.isBefore(endAt) &&
        !now.isBefore(startAt.subtract(Duration(days: previewDays)));
  }

  DateTime get lastDay => endAt.subtract(const Duration(minutes: 1));
  int get days => (endAt.difference(startAt).inHours / 24).ceil();

  String get shortTitle => title.replaceAll(' 2인 매칭', '');

  /// 예: 12월 24일 ~ 26일 / 12월 31일 ~ 1월 2일
  String get periodKo => startAt.month == lastDay.month
      ? '${_mdKo(startAt)} ~ ${lastDay.day}일'
      : '${_mdKo(startAt)} ~ ${_mdKo(lastDay)}';

  static MatchEvent? fromMap(Map<String, dynamic>? m) {
    if (m == null || m['enabled'] == false) return null;
    final start = m['startAt'];
    final end = m['endAt'];
    if (start is! DateTime || end is! DateTime || !end.isAfter(start)) {
      return null;
    }
    final id = (m['id'] as String?)?.trim() ?? '';
    return MatchEvent(
      id: id.isNotEmpty ? id : 'event',
      title: (m['title'] as String?) ?? '이벤트 2인 매칭',
      headline: (m['headline'] as String?) ?? '둘이서 타는 이벤트 매칭',
      startAt: start,
      endAt: end,
      previewDays: (m['previewDays'] as num?)?.toInt() ?? 7,
    );
  }
}

/// 🧪 개발 빌드(디버그)에서만 이벤트를 강제로 OPEN 상태로 보기. 릴리스 빌드에는 영향 없음.
const bool kDebugForceEventOpen = false;

/// 서버 설정을 못 읽었을 때 쓰는 기본 이벤트
final MatchEvent kDefaultMatchEvent = MatchEvent(
  id: 'xmas2026',
  title: '크리스마스 2인 매칭',
  headline: '둘이서 타는 크리스마스',
  startAt: DateTime(2026, 12, 24),
  endAt: DateTime(2026, 12, 27),
);

/// 현재 이벤트 (null이면 진행/예정 이벤트 없음)
final ValueNotifier<MatchEvent?> gMatchEventNotifier =
    ValueNotifier<MatchEvent?>(kDefaultMatchEvent);
DateTime? _matchEventLoadedAt;

/// 서버 설정 읽기 (10분 캐시)
Future<void> loadMatchEvent({bool force = false}) async {
  final last = _matchEventLoadedAt;
  if (!force && last != null && DateTime.now().difference(last).inMinutes < 10) {
    return;
  }
  try {
    final result = await AppFirebaseService.instance.fetchMatchEventConfig();
    if (result.found) {
      gMatchEventNotifier.value = MatchEvent.fromMap(result.data);
    }
    _matchEventLoadedAt = DateTime.now();
  } catch (e) {
    debugPrint('loadMatchEvent error: $e');
  }
}

String _mdKo(DateTime d) => '${d.month}월 ${d.day}일';

const String _kEventSkipCooldownKey = 'event_skip_cooldown_until_ms';
const Duration _kEventSkipCooldown = Duration(minutes: 10);
const Duration _kEventQueueTimeout = Duration(minutes: 15);

// -------------------------------------------------------------
// 이벤트 전용 프로필 (한 번 만들면 계속 사용, 이 기기에만 저장)
// -------------------------------------------------------------
class EventProfile {
  final String nickname; // 비어 있으면 기본 닉네임 사용
  final String gender; // 남자 / 여자
  final String ageGroup; // 20대 / 30대 / 40대
  const EventProfile({
    required this.nickname,
    required this.gender,
    required this.ageGroup,
  });

  String get displayNickname {
    final n = nickname.trim();
    if (n.isNotEmpty) return n;
    final d = gCurrentUser?.nickname ?? '';
    return d.isNotEmpty ? d : '라이더';
  }
}

const String _kEventProfileKey = 'event_match_profile_v1';
const List<String> _kEventGenders = ['남자', '여자'];
const List<String> _kEventAges = ['20대', '30대', '40대'];
const int _kEventNickMaxLength = 10;

final ValueNotifier<EventProfile?> gEventProfileNotifier =
    ValueNotifier<EventProfile?>(null);
bool _eventProfileLoaded = false;

Future<void> loadEventProfile() async {
  if (_eventProfileLoaded) return;
  final prefs = await SharedPreferences.getInstance();
  final saved = prefs.getStringList(_kEventProfileKey); // [닉네임, 성별, 나이대]
  if (saved != null &&
      saved.length == 3 &&
      _kEventGenders.contains(saved[1]) &&
      _kEventAges.contains(saved[2])) {
    gEventProfileNotifier.value = EventProfile(
      nickname: saved[0],
      gender: saved[1],
      ageGroup: saved[2],
    );
  }
  _eventProfileLoaded = true;
}

Future<void> saveEventProfile(EventProfile p) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setStringList(_kEventProfileKey, [
    p.nickname.trim(),
    p.gender,
    p.ageGroup,
  ]);
  _eventProfileLoaded = true;
  gEventProfileNotifier.value = p;
}

Future<Duration> _eventCooldownRemaining() async {
  final prefs = await SharedPreferences.getInstance();
  final ms = prefs.getInt(_kEventSkipCooldownKey);
  if (ms == null) return Duration.zero;
  final d = DateTime.fromMillisecondsSinceEpoch(ms).difference(DateTime.now());
  return d.isNegative ? Duration.zero : d;
}

// 매칭 조건
class EventPref {
  final String key; // same / opposite / any (서버 저장값)
  final String emoji;
  final String label;
  final String stat; // 기록 필드명
  const EventPref(this.key, this.emoji, this.label, this.stat);
}

const List<EventPref> _kEventPrefs = [
  EventPref('same', '🙂', '동성과 편하게 타고 싶어요', 'prefSame'),
  EventPref('opposite', '💓', '이성과 설레게 타고 싶어요', 'prefOpposite'),
  EventPref('any', '🥱', '너무 심심해서 누구든 상관없어요', 'prefAny'),
];

const String _kEventRulesText =
    '• 같은 스키장, 같은 나이대 라이더와 2인으로 매칭돼요\n'
    '• 서로 원하는 조건이 맞는 사람끼리만 매칭돼요\n'
    '• 매칭되면 이벤트 닉네임만 공개돼요. 나머지는 대화방에서!\n'
    '• 성별은 매칭에만 쓰고 회원 정보에 저장하지 않아요\n'
    '• 이벤트 기간에는 횟수 제한 없이 매칭할 수 있어요\n'
    '• 만남은 리조트·슬로프 같은 공개된 장소에서, 불편하면 신고·차단해 주세요';

// -------------------------------------------------------------
// 4인 매칭 화면 안의 이벤트 매칭 카드 (매칭 찾기 박스와 스키장 변경 사이)
// -------------------------------------------------------------
class EventMatchEntryCard extends StatefulWidget {
  final SkiResort resort; // 4인 매칭에서 선택된 스키장
  const EventMatchEntryCard({super.key, required this.resort});

  @override
  State<EventMatchEntryCard> createState() => _EventMatchEntryCardState();
}

class _EventMatchEntryCardState extends State<EventMatchEntryCard> {
  @override
  void initState() {
    super.initState();
    loadMatchEvent();
    loadEventProfile();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<MatchEvent?>(
      valueListenable: gMatchEventNotifier,
      builder: (context, event, _) {
        if (event == null || !event.isVisible) return const SizedBox.shrink();
        return ValueListenableBuilder<EventProfile?>(
          valueListenable: gEventProfileNotifier,
          builder: (context, profile, _) => ListenableBuilder(
            listenable: EventMatchSession.instance,
            builder: (context, _) => _buildCard(context, event, profile),
          ),
        );
      },
    );
  }

  Future<void> _openProfile(EventProfile? current) async {
    if (!ensureUserLoggedIn(context, actionName: '이벤트 프로필 만들기')) return;
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => EventProfileScreen(current: current)),
    );
  }

  Future<void> _onFind(MatchEvent event, EventProfile profile) async {
    if (!ensureUserLoggedIn(context, actionName: '이벤트 매칭')) return;
    final session = EventMatchSession.instance;
    if (session.isWaiting) {
      session.openWaitingScreen();
      return;
    }
    final cd = await _eventCooldownRemaining();
    if (!mounted) return;
    if (cd > Duration.zero) {
      final mm = cd.inMinutes.toString().padLeft(2, '0');
      final ss = (cd.inSeconds % 60).toString().padLeft(2, '0');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('매칭을 건너뛰어 잠시 제한 중이에요. $mm:$ss 후에 다시 시도해 주세요.')),
      );
      return;
    }
    final pref = await showModalBottomSheet<EventPref>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _EventPrefSheet(event: event),
    );
    if (pref == null || !mounted) return;
    unawaited(
      session.start(
        event: event,
        resort: widget.resort,
        profile: profile,
        pref: pref,
      ),
    );
    session.openWaitingScreen();
  }

  Widget _buildCard(
    BuildContext context,
    MatchEvent event,
    EventProfile? profile,
  ) {
    final pal = context.pal;
    final open = event.isOpen;
    final resort = widget.resort;

    String subtitle;
    if (profile == null) {
      subtitle = '${event.periodKo} · 이벤트 프로필을 만들고 참여해요';
    } else {
      subtitle =
          '${profile.displayNickname} · ${profile.gender} · ${profile.ageGroup}';
    }

    String buttonText;
    VoidCallback? onPressed;
    if (profile == null) {
      buttonText = '이벤트 프로필 만들기';
      onPressed = () => _openProfile(null);
    } else if (EventMatchSession.instance.isWaiting) {
      buttonText = '${event.shortTitle} 매칭 중 · 화면 열기';
      onPressed = EventMatchSession.instance.openWaitingScreen;
    } else if (!open) {
      buttonText = '${_mdKo(event.startAt)} 오픈 예정';
      onPressed = null;
    } else {
      buttonText = '[${resort.shortName}] ${event.title} 찾기';
      onPressed = () => _onFind(event, profile);
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: pal.card,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: pal.line),
        ),
        child: Column(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: pal.soft,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: pal.line),
                  ),
                  child: profile == null
                      ? Icon(
                          Icons.person_add_alt_1_rounded,
                          size: 22,
                          color: pal.acct,
                        )
                      : Text(
                          profile.displayNickname.characters.first,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: pal.acct,
                          ),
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
                              event.title,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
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
                              color: open ? pal.acc : pal.soft,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              open ? 'OPEN' : '예정',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                color: open ? pal.on : pal.acct,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: pal.acct,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                if (profile != null)
                  InkWell(
                    onTap: () => _openProfile(profile),
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: pal.line),
                      ),
                      child: Text(
                        '프로필 수정',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: pal.sub,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                onPressed: onPressed,
                style: ElevatedButton.styleFrom(
                  backgroundColor: pal.acc,
                  foregroundColor: pal.on,
                  disabledBackgroundColor: pal.line,
                  disabledForegroundColor: pal.sub,
                  elevation: 0,
                  shadowColor: Colors.transparent,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: Text(
                  buttonText,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// -------------------------------------------------------------
// 이벤트 프로필 만들기 / 수정
// -------------------------------------------------------------
class EventProfileScreen extends StatefulWidget {
  final EventProfile? current;
  const EventProfileScreen({super.key, this.current});

  @override
  State<EventProfileScreen> createState() => _EventProfileScreenState();
}

class _EventProfileScreenState extends State<EventProfileScreen> {
  late final TextEditingController _nick = TextEditingController(
    text: widget.current?.nickname ?? '',
  );
  late String? _gender = widget.current?.gender;
  late String? _ageGroup = widget.current?.ageGroup;
  late bool _adultChecked = widget.current != null;

  bool get _ready => _gender != null && _ageGroup != null && _adultChecked;

  @override
  void dispose() {
    _nick.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_ready) return;
    await saveEventProfile(
      EventProfile(
        nickname: _nick.text.trim(),
        gender: _gender!,
        ageGroup: _ageGroup!,
      ),
    );
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(top: 22, bottom: 10),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w800,
        color: context.pal.text,
      ),
    ),
  );

  Widget _chips(
    List<String> options,
    String? selected,
    ValueChanged<String> onSelect,
  ) {
    final pal = context.pal;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: options.map((o) {
        final sel = o == selected;
        return ChoiceChip(
          label: Text(o),
          selected: sel,
          onSelected: (_) => setState(() => onSelect(o)),
          showCheckmark: false,
          selectedColor: pal.acc,
          backgroundColor: pal.card2,
          labelStyle: TextStyle(
            fontWeight: FontWeight.w700,
            color: sel ? pal.on : pal.text,
          ),
          side: BorderSide(color: sel ? pal.acc : pal.line),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        );
      }).toList(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final defaultNick = gCurrentUser?.nickname ?? '';
    return Scaffold(
      backgroundColor: pal.bg,
      appBar: AppBar(
        backgroundColor: pal.bg,
        foregroundColor: pal.text,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        surfaceTintColor: Colors.transparent,
        title: Text(
          widget.current == null ? '이벤트 프로필 만들기' : '이벤트 프로필 수정',
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
        ),
      ),
      body: SafeArea(
        child: GestureDetector(
          onTap: () => FocusScope.of(context).unfocus(),
          behavior: HitTestBehavior.translucent,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '이벤트 매칭에서만 쓰는 프로필이에요.\n한 번 만들어 두면 계속 사용돼요.',
                  style: TextStyle(fontSize: 13.5, color: pal.sub, height: 1.5),
                ),
                _label('이벤트 닉네임'),
                TextField(
                  controller: _nick,
                  maxLength: _kEventNickMaxLength,
                  textInputAction: TextInputAction.done,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: pal.text,
                  ),
                  decoration: InputDecoration(
                    hintText: defaultNick.isNotEmpty ? defaultNick : '닉네임',
                    hintStyle: TextStyle(color: pal.sub.withValues(alpha: 0.6)),
                    filled: true,
                    fillColor: pal.card2,
                    counterText: '',
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: pal.line),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: pal.line),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    '비워두면 지금 닉네임으로 매칭돼요',
                    style: TextStyle(fontSize: 11.5, color: pal.sub),
                  ),
                ),
                _label('성별'),
                _chips(_kEventGenders, _gender, (v) => _gender = v),
                _label('나이대 (같은 나이대끼리 매칭)'),
                _chips(_kEventAges, _ageGroup, (v) => _ageGroup = v),
                const SizedBox(height: 22),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: pal.card2,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: pal.line),
                  ),
                  child: Text(
                    _kEventRulesText,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: pal.sub,
                      height: 1.6,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                InkWell(
                  onTap: () => setState(() => _adultChecked = !_adultChecked),
                  borderRadius: BorderRadius.circular(10),
                  child: Row(
                    children: [
                      Checkbox(
                        value: _adultChecked,
                        onChanged: (v) =>
                            setState(() => _adultChecked = v ?? false),
                        activeColor: pal.acc,
                        checkColor: pal.on,
                      ),
                      Expanded(
                        child: Text(
                          '만 19세 이상이며, 위 이용 안내를 확인했어요',
                          style: TextStyle(
                            fontSize: 13,
                            color: pal.text,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton(
                    onPressed: _ready ? _save : null,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: pal.acc,
                      foregroundColor: pal.on,
                      disabledBackgroundColor: pal.line,
                      disabledForegroundColor: pal.sub,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: const Text(
                      '저장',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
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
}

// -------------------------------------------------------------
// 누구랑 타고 싶어요? (매칭 조건 선택 시트)
// -------------------------------------------------------------
class _EventPrefSheet extends StatefulWidget {
  final MatchEvent event;
  const _EventPrefSheet({required this.event});

  @override
  State<_EventPrefSheet> createState() => _EventPrefSheetState();
}

class _EventPrefSheetState extends State<_EventPrefSheet> {
  EventPref? _selected;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Container(
      decoration: BoxDecoration(
        color: pal.bg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        12,
        20,
        20 + MediaQuery.of(context).padding.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: pal.line,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 18),
          Text(
            '누구랑 타고 싶어요?',
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w800,
              color: pal.text,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '서로 원하는 조건이 맞는 사람끼리 매칭돼요',
            style: TextStyle(fontSize: 12.5, color: pal.sub),
          ),
          const SizedBox(height: 16),
          ..._kEventPrefs.map((p) {
            final sel = _selected?.key == p.key;
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Material(
                color: sel ? pal.text : pal.card,
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => setState(() => _selected = p),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 15,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: sel ? pal.text : pal.line),
                    ),
                    child: Row(
                      children: [
                        Text(p.emoji, style: const TextStyle(fontSize: 20)),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            p.label,
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              color: sel ? pal.bg : pal.text,
                            ),
                          ),
                        ),
                        if (sel)
                          Icon(Icons.check_circle, size: 20, color: pal.bg),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton(
              onPressed: _selected == null
                  ? null
                  : () => Navigator.of(context).pop(_selected),
              style: ElevatedButton.styleFrom(
                backgroundColor: pal.acc,
                foregroundColor: pal.on,
                disabledBackgroundColor: pal.line,
                disabledForegroundColor: pal.sub,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: const Text(
                '매칭 시작',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// -------------------------------------------------------------
// 이벤트 매칭 진행 (화면과 별개로 유지 → 다른 화면을 보거나 대기 화면을 닫아도 계속 찾음)
//  * 시도/조건/성사/수락/거절 횟수는 event_match_stats 에만 기록 (앱에 표시 안 함)
// -------------------------------------------------------------
/// 서버 호출 모음 (테스트에서 바꿔 끼울 수 있게 분리)
class EventMatchBackend {
  const EventMatchBackend();

  DateTime now() => DateTime.now();

  Stream<Map<String, dynamic>?> statusStream(String uid) =>
      AppFirebaseService.instance.streamUserMatchStatus(uid);

  Future<Map<String, dynamic>?> fetchStatus(String uid) =>
      AppFirebaseService.instance.fetchUserMatchStatus(uid);

  Future<void> join(EventMatchSession s) =>
      AppFirebaseService.instance.joinEventMatchQueue(
        eventId: s.event!.id,
        eventTitle: s.event!.title,
        resortId: s.resort!.id,
        resortName: s.resort!.name,
        shortName: s.resort!.shortName,
        uid: s.uid,
        nickname: s.profile!.displayNickname,
        gender: s.profile!.gender,
        pref: s.pref!.key,
        ageGroup: s.profile!.ageGroup,
      );

  Future<void> leave(String queueId, String uid) =>
      AppFirebaseService.instance.leaveMatchQueue(queueId, uid);

  Future<void> stat(EventMatchSession s, List<String> fields) =>
      AppFirebaseService.instance.recordEventStat(
        s.event!.id,
        s.uid,
        s.profile!.displayNickname,
        fields,
      );

  Future<RidePost?> loadPost(String postId) async =>
      gRidePosts.where((p) => p.id == postId).firstOrNull ??
      await AppFirebaseService.instance.getRidePostById(postId);
}

class EventMatchSession extends ChangeNotifier {
  EventMatchSession._();
  static final EventMatchSession instance = EventMatchSession._();

  static const String _kLastHandledPostKey = 'event_last_handled_match_post';

  @visibleForTesting
  EventMatchBackend backend = const EventMatchBackend();

  MatchEvent? event;
  SkiResort? resort;
  EventProfile? profile;
  EventPref? pref;
  String uid = '';

  /// 열려 있는 대기 화면 (없으면 null)
  Route<dynamic>? waitingRoute;

  bool _waiting = false;
  bool get isWaiting => _waiting;

  DateTime _startedAt = DateTime.now();
  int get elapsedSeconds {
    final s = backend.now().difference(_startedAt).inSeconds;
    return s < 0 ? 0 : s;
  }

  int _run = 0;
  bool _checkingTimeout = false;
  StreamSubscription<Map<String, dynamic>?>? _statusSub;
  Timer? _tick;

  String get _queueId =>
      AppFirebaseService.eventQueueId(event!.id, resort!.id);

  Future<void> start({
    required MatchEvent event,
    required SkiResort resort,
    required EventProfile profile,
    required EventPref pref,
  }) async {
    final user = gCurrentUser;
    if (user == null || _waiting) return;
    this.event = event;
    this.resort = resort;
    this.profile = profile;
    this.pref = pref;
    uid = user.id;
    _startedAt = backend.now();
    _waiting = true;
    _cancelled = false;
    _checkingTimeout = false;
    final run = ++_run;
    MatchProgressController.instance
      ..onEventOpen = openWaitingScreen
      ..onEventCancel = cancel;
    _tick?.cancel();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
    notifyListeners();
    unawaited(backend.stat(this, ['attempts', pref.stat]));

    final prefs = await SharedPreferences.getInstance();
    if (!_waiting || run != _run) return;
    _statusSub = backend
        .statusStream(uid)
        .listen(
          (data) => _onStatus(data, prefs),
          onError: (Object e) => debugPrint('event match status error: $e'),
        );
    await backend.join(this);
    // 등록하는 사이에 취소했다면 대기열에 남지 않게 다시 정리
    if (run == _run && _cancelled) await backend.leave(_queueId, uid);
  }

  bool _cancelled = false;

  void _onTick() {
    if (!_waiting) return;
    // 로그아웃·계정 전환 시 중단
    if (gCurrentUser?.id != uid) {
      cancel();
      return;
    }
    if (elapsedSeconds >= _kEventQueueTimeout.inSeconds) {
      unawaited(_onTimeout());
      return;
    }
    _publish();
    notifyListeners();
  }

  void _publish() {
    MatchProgressController.instance.eventProgress.value = EventMatchProgress(
      label: '${resort!.shortName} ${event!.shortTitle} 매칭 중',
      elapsedSeconds: elapsedSeconds,
    );
  }

  /// 15분 경과. 앱을 내려 둔 사이 이미 매칭됐을 수 있어 서버 상태를 먼저 확인
  Future<void> _onTimeout() async {
    if (_checkingTimeout) return;
    _checkingTimeout = true;
    final run = _run;
    try {
      final data = await backend.fetchStatus(uid);
      final prefs = await SharedPreferences.getInstance();
      if (run != _run || !_waiting) return;
      if (_onStatus(data, prefs)) return;
    } catch (e) {
      debugPrint('event match timeout check error: $e');
    }
    if (run != _run || !_waiting) return;
    cancel();
    _snack('15분 동안 메이트를 찾지 못해 대기를 종료했어요. 다시 시도해 주세요.');
  }

  /// 매칭 성사로 처리했으면 true
  bool _onStatus(Map<String, dynamic>? data, SharedPreferences prefs) {
    if (!_waiting || data == null) return false;
    final postId = data['matchedPostId'];
    if (data['mode'] != 'event' ||
        data['status'] != 'matched' ||
        postId is! String) {
      return false;
    }
    // 이전 매칭 결과가 다시 들어오는 경우 무시
    if (prefs.getString(_kLastHandledPostKey) == postId) return false;
    _stop();
    unawaited(_onMatched(postId, prefs));
    return true;
  }

  Future<void> _onMatched(String postId, SharedPreferences prefs) async {
    await prefs.setString(_kLastHandledPostKey, postId);
    unawaited(backend.stat(this, ['matched']));
    RidePost? post;
    try {
      post = await backend.loadPost(postId);
    } catch (e) {
      debugPrint('event match post error: $e');
    }
    if (post == null) {
      _closeWaitingScreen();
      _snack('매칭됐지만 대화방을 불러오지 못했어요. 대화방 목록에서 확인해 주세요.');
      return;
    }
    await _showAcceptDialog(post);
  }

  void _stop() {
    _waiting = false;
    _cancelled = false;
    _tick?.cancel();
    _tick = null;
    _statusSub?.cancel();
    _statusSub = null;
    MatchProgressController.instance.eventProgress.value = null;
    notifyListeners();
  }

  /// 매칭 취소: 대기열에서 나가고 대기 화면이 열려 있으면 닫음
  Future<void> cancel() async {
    if (!_waiting) return;
    _stop();
    _cancelled = true;
    _closeWaitingScreen();
    // 네트워크가 끊겨도 로그아웃 등 다음 동작이 막히지 않게 3초만 기다림
    await backend
        .leave(_queueId, uid)
        .timeout(const Duration(seconds: 3), onTimeout: () {});
  }

  /// 대기 화면으로 이동 (이미 쌓여 있으면 그 화면까지 돌아감)
  void openWaitingScreen() {
    final nav = gRootNavigatorKey.currentState;
    if (nav == null || !_waiting) return;
    final route = waitingRoute;
    if (route != null && route.isActive) {
      nav.popUntil((r) => r == route || r.isFirst);
      return;
    }
    nav.push(
      MaterialPageRoute(builder: (_) => const EventMatchWaitingScreen()),
    );
  }

  void _closeWaitingScreen() {
    final route = waitingRoute;
    final nav = gRootNavigatorKey.currentState;
    if (route == null || nav == null || !route.isActive) return;
    if (route.isCurrent) {
      nav.pop();
    } else {
      nav.removeRoute(route);
    }
  }

  void _snack(String text) {
    final ctx = gRootNavigatorKey.currentContext;
    if (ctx == null) return;
    ScaffoldMessenger.maybeOf(ctx)?.showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _showAcceptDialog(RidePost post) async {
    final context = gRootNavigatorKey.currentContext;
    if (context == null) return;
    final myUid = uid;
    final others = <String>[];
    for (int i = 0; i < post.participantUids.length; i++) {
      if (post.participantUids[i] == myUid) continue;
      others.add(
        i < post.participantNames.length ? post.participantNames[i] : '라이더',
      );
    }
    final partnerName = others.isNotEmpty ? others.first : '라이더';

    final accepted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        final pal = ctx.pal;
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          title: Text(
            '${event!.shortTitle} 매칭 완료!',
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('함께할 메이트', style: TextStyle(fontSize: 12.5, color: pal.sub)),
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: pal.card2,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: pal.line),
                ),
                child: Text(
                  partnerName,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: pal.text,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                '누구인지는 대화방에서 확인해 보세요!\n[다음에 하기]를 누르면 10분간 이벤트 매칭이 제한돼요.',
                style: TextStyle(fontSize: 12, color: pal.sub, height: 1.4),
              ),
            ],
          ),
          actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          actions: [
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: pal.sub,
                      side: BorderSide(color: pal.line),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      '다음에 하기\n(10분 제한)',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, height: 1.2),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: pal.acc,
                      foregroundColor: pal.on,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      '같이 타기\n(수락)',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        height: 1.2,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );

    if (accepted == true) {
      unawaited(backend.stat(this, ['accepted']));
      final nav = gRootNavigatorKey.currentState;
      if (nav == null) return;
      final chat = MaterialPageRoute<void>(
        builder: (_) => ChatRoomScreen(post: post),
      );
      final route = waitingRoute;
      if (route != null && route.isCurrent) {
        unawaited(nav.pushReplacement(chat));
      } else {
        _closeWaitingScreen();
        unawaited(nav.push(chat));
      }
      return;
    }

    unawaited(backend.stat(this, ['declined']));
    _closeWaitingScreen();
    if (myUid.isNotEmpty) {
      await AppFirebaseService.instance.leaveRidePost(post.id, myUid);
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(
      _kEventSkipCooldownKey,
      DateTime.now().add(_kEventSkipCooldown).millisecondsSinceEpoch,
    );
    _snack('매칭을 건너뛰어 10분간 이벤트 매칭이 제한됩니다.');
  }
}

// -------------------------------------------------------------
// 매칭 대기 화면 (EventMatchSession 상태를 보여주기만 함, 닫아도 매칭은 계속됨)
// -------------------------------------------------------------
class EventMatchWaitingScreen extends StatefulWidget {
  const EventMatchWaitingScreen({super.key});

  @override
  State<EventMatchWaitingScreen> createState() =>
      _EventMatchWaitingScreenState();
}

class _EventMatchWaitingScreenState extends State<EventMatchWaitingScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController =
      AnimationController(vsync: this, duration: const Duration(seconds: 2))..repeat(reverse: true);
  late final Animation<double> _pulse = Tween<double>(begin: 0.95, end: 1.08)
      .animate(CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut));

  final EventMatchSession _session = EventMatchSession.instance;
  Route<dynamic>? _route;

  @override
  void initState() {
    super.initState();
    _session.addListener(_onSessionChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
    _session.waitingRoute = _route;
  }

  void _onSessionChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _session.removeListener(_onSessionChanged);
    if (_session.waitingRoute == _route) _session.waitingRoute = null;
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final resort = _session.resort!;
    final elapsed = _session.elapsedSeconds;
    final mm = (elapsed ~/ 60).toString().padLeft(2, '0');
    final ss = (elapsed % 60).toString().padLeft(2, '0');
    final slots = <String?>[_session.profile!.displayNickname, null];

    return Scaffold(
      backgroundColor: pal.bg,
      appBar: AppBar(
        backgroundColor: pal.bg,
        foregroundColor: pal.text,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        title: Text(_session.event!.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
          child: Column(
            children: [
              // 상단 상태 배지
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(
                  color: pal.acct.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${resort.shortName} 대기열 탐색 중 ($mm:$ss)',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: pal.acct),
                ),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: pal.soft,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: pal.line, width: 0.8),
                ),
                child: Text(
                  '매칭 조건: ${_session.pref!.label}',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: pal.acct),
                ),
              ),
              const SizedBox(height: 24),

              // 레이더 펄스 (4인 매칭과 동일)
              ScaleTransition(
                scale: _pulse,
                child: Container(
                  width: 140,
                  height: 140,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white,
                    border: Border.all(color: pal.acct.withValues(alpha: 0.3), width: 3),
                    boxShadow: [
                      BoxShadow(color: pal.acct.withValues(alpha: 0.2), blurRadius: 24, spreadRadius: 6),
                    ],
                  ),
                  padding: const EdgeInsets.all(16),
                  child: Center(
                    child: Image.asset(
                      resort.logoAsset,
                      fit: BoxFit.contain,
                      errorBuilder: (context, error, stackTrace) => Icon(resort.icon, size: 50, color: pal.acct),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 24),

              Text('1 / 2명 모임', style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: pal.text)),
              const SizedBox(height: 6),
              Text(
                '${resort.shortName}에서 함께 탈 메이트를 찾는 중...',
                style: TextStyle(fontSize: 14, color: pal.sub),
              ),
              const SizedBox(height: 4),
              Text(
                '다른 화면을 봐도 매칭은 계속돼요',
                style: TextStyle(fontSize: 12.5, color: pal.sub),
              ),
              const SizedBox(height: 28),

              // 2인 슬롯
              ...slots.map((name) {
                final isFilled = name != null;
                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  decoration: BoxDecoration(
                    color: isFilled ? pal.card : pal.card2,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isFilled ? pal.acct.withValues(alpha: 0.4) : pal.line,
                      width: isFilled ? 1.5 : 1,
                    ),
                    boxShadow: isFilled
                        ? [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 6, offset: const Offset(0, 2))]
                        : [],
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 18,
                        backgroundColor: isFilled ? pal.acc : pal.card,
                        child: Icon(
                          isFilled ? Icons.person_rounded : Icons.hourglass_empty_rounded,
                          color: isFilled ? pal.on : pal.sub,
                          size: 18,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(
                          isFilled ? name : '대기열 탐색 중...',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: isFilled ? pal.text : pal.sub,
                          ),
                        ),
                      ),
                      if (isFilled)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(color: pal.soft2, borderRadius: BorderRadius.circular(8)),
                          child: Text('참여완료',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: pal.acc2)),
                        )
                      else
                        SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: pal.acct),
                        ),
                    ],
                  ),
                );
              }),
              const SizedBox(height: 24),

              SizedBox(
                width: double.infinity,
                height: 50,
                child: OutlinedButton(
                  onPressed: _session.isWaiting ? _session.cancel : null,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: pal.danger,
                    side: BorderSide(color: pal.danger),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  child: const Text('매칭 취소하기', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
