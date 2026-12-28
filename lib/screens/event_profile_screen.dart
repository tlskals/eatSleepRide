import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../main.dart';
import '../core/theme/app_theme.dart';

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

// -------------------------------------------------------------
// 이벤트 프로필 만들기 / 수정
// -------------------------------------------------------------
const String _kEventRulesText =
    '• 같은 스키장, 같은 나이대끼리만 매칭돼요\n'
    '• 서로 원하는 조건이 맞는 사람부터 이어드려요\n'
    '• 매칭되면 이벤트 닉네임만 공개돼요. 나머지는 대화방에서!\n'
    '• 성별은 매칭에만 쓰고, 매칭이 끝나면 지워요\n'
    '• 만남은 리조트·슬로프 같은 공개된 장소에서, 불편하면 신고·차단해 주세요';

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
