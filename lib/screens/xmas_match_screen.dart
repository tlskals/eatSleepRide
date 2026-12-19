import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../main.dart';
import '../services/firebase_service.dart';
import '../core/theme/app_theme.dart';

// 🎄 크리스마스 2인 매칭 (2026-12-24 00:00 ~ 12-26 23:59 한정)
final DateTime kXmasMatchStart = DateTime(2026, 12, 24);
final DateTime kXmasMatchEnd = DateTime(2026, 12, 27);

bool get isXmasMatchOpen {
  final now = DateTime.now();
  return !now.isBefore(kXmasMatchStart) && now.isBefore(kXmasMatchEnd);
}

/// 이벤트 종료 전까지 진입 카드 노출 (오픈 전에는 '오픈 예정'으로 규칙·신청 화면 미리보기)
bool get isXmasMatchVisible => DateTime.now().isBefore(kXmasMatchEnd);

const String _kXmasSkipCooldownKey = 'xmas_skip_cooldown_until_ms';
const Duration _kXmasSkipCooldown = Duration(minutes: 10);
const Duration _kXmasQueueTimeout = Duration(minutes: 15);

/// 4인 매칭 화면 상단에 붙는 이벤트 진입 카드
class XmasMatchEntryCard extends StatelessWidget {
  const XmasMatchEntryCard({super.key});

  @override
  Widget build(BuildContext context) {
    if (!isXmasMatchVisible) return const SizedBox.shrink();
    final open = isXmasMatchOpen;
    final pal = context.pal;
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Material(
        color: pal.card,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const XmasMatchScreen())),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: pal.line),
            ),
            child: Row(
              children: [
                const Text('🎄', style: TextStyle(fontSize: 28)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('크리스마스 2인 매칭',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: pal.text)),
                      const SizedBox(height: 3),
                      Text(
                        open ? '12/26까지 · 같은 나이대 메이트와 둘이서 타요' : '12/24 ~ 12/26 오픈 예정 · 규칙 미리 보기',
                        style: TextStyle(fontSize: 12, color: pal.sub),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: open ? pal.acc : pal.soft,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(open ? 'OPEN' : '예정',
                      style: TextStyle(
                          fontSize: 11, fontWeight: FontWeight.w800, color: open ? pal.on : pal.acct)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class XmasMatchScreen extends StatefulWidget {
  const XmasMatchScreen({super.key});

  @override
  State<XmasMatchScreen> createState() => _XmasMatchScreenState();
}

class _XmasMatchScreenState extends State<XmasMatchScreen> {
  SkiResort _resort = kSkiResorts.first;
  String? _gender;
  String? _ageGroup;
  bool _adultChecked = false;

  bool _waiting = false;
  String _waitingQueueResortId = '';
  StreamSubscription<Map<String, dynamic>?>? _statusSub;
  Timer? _tick;
  int _elapsed = 0;
  DateTime? _cooldownUntil;

  static const _genders = ['남자', '여자', '상관없음'];
  static const _ages = ['20대', '30대', '40대'];

  @override
  void initState() {
    super.initState();
    _loadCooldown();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (_waiting) {
        _elapsed++;
        if (_elapsed >= _kXmasQueueTimeout.inSeconds) {
          _stopWaiting();
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('15분 동안 메이트를 찾지 못해 대기를 종료했어요. 다시 시도해 주세요.')),
          );
        }
      }
      setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _statusSub?.cancel();
    if (_waiting) {
      final uid = gCurrentUser?.id ?? '';
      if (uid.isNotEmpty) {
        AppFirebaseService.instance.leaveMatchQueue(_waitingQueueResortId, uid);
      }
    }
    super.dispose();
  }

  Future<void> _loadCooldown() async {
    final prefs = await SharedPreferences.getInstance();
    final ms = prefs.getInt(_kXmasSkipCooldownKey);
    if (ms != null && mounted) {
      setState(() => _cooldownUntil = DateTime.fromMillisecondsSinceEpoch(ms));
    }
  }

  Duration get _cooldownRemaining {
    final until = _cooldownUntil;
    if (until == null) return Duration.zero;
    final d = until.difference(DateTime.now());
    return d.isNegative ? Duration.zero : d;
  }

  Future<void> _applySkipCooldown() async {
    final until = DateTime.now().add(_kXmasSkipCooldown);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kXmasSkipCooldownKey, until.millisecondsSinceEpoch);
    if (mounted) setState(() => _cooldownUntil = until);
  }

  bool get _canStart =>
      isXmasMatchOpen && _gender != null && _ageGroup != null && _adultChecked && _cooldownRemaining == Duration.zero;

  Future<void> _start() async {
    if (!ensureUserLoggedIn(context, actionName: '크리스마스 매칭 신청')) return;
    final user = gCurrentUser;
    if (user == null || !_canStart) return;

    final queueResortId = AppFirebaseService.xmasQueueId(_resort.id);
    setState(() {
      _waiting = true;
      _elapsed = 0;
      _waitingQueueResortId = queueResortId;
    });

    _statusSub?.cancel();
    _statusSub = AppFirebaseService.instance.streamUserMatchStatus(user.id).listen((data) async {
      if (!mounted || !_waiting || data == null) return;
      if (data['mode'] == 'xmas' && data['status'] == 'matched' && data['matchedPostId'] != null) {
        final postId = data['matchedPostId'] as String;
        _statusSub?.cancel();
        setState(() => _waiting = false);
        RidePost? post = gRidePosts.where((p) => p.id == postId).firstOrNull;
        post ??= await AppFirebaseService.instance.getRidePostById(postId);
        if (!mounted || post == null) return;
        await _showAcceptDialog(post);
      }
    });

    await AppFirebaseService.instance.joinXmasMatchQueue(
      resortId: _resort.id,
      resortName: _resort.name,
      shortName: _resort.shortName,
      uid: user.id,
      nickname: user.nickname,
      gender: _gender!,
      ageGroup: _ageGroup!,
    );
  }

  void _stopWaiting() {
    final uid = gCurrentUser?.id ?? '';
    _statusSub?.cancel();
    if (uid.isNotEmpty && _waitingQueueResortId.isNotEmpty) {
      AppFirebaseService.instance.leaveMatchQueue(_waitingQueueResortId, uid);
    }
    setState(() => _waiting = false);
  }

  // 수락 화면: 상대 닉네임만 공개 (성별·나이대·프로필은 대화방 입장 후 확인)
  Future<void> _showAcceptDialog(RidePost post) async {
    final myUid = gCurrentUser?.id ?? '';
    final others = <String>[];
    for (int i = 0; i < post.participantUids.length; i++) {
      if (post.participantUids[i] == myUid) continue;
      others.add(i < post.participantNames.length ? post.participantNames[i] : '라이더');
    }
    final partnerName = others.isNotEmpty ? others.first : '라이더';

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        final pal = ctx.pal;
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          title: const Text('🎄 크리스마스 매칭 완료!', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('함께할 메이트', style: TextStyle(fontSize: 12.5, color: pal.sub)),
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                decoration: BoxDecoration(
                  color: pal.card2,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: pal.line),
                ),
                child: Text(partnerName,
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: pal.text)),
              ),
              const SizedBox(height: 12),
              Text(
                '누구인지는 대화방에서 확인해 보세요!\n[다음에 하기]를 누르면 10분간 크리스마스 매칭이 제한돼요.',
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
                    onPressed: () async {
                      Navigator.pop(ctx);
                      if (myUid.isNotEmpty) {
                        await AppFirebaseService.instance.leaveRidePost(post.id, myUid);
                      }
                      await _applySkipCooldown();
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('매칭을 건너뛰어 10분간 크리스마스 매칭이 제한됩니다.')),
                      );
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: pal.sub,
                      side: BorderSide(color: pal.line),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: const Text('다음에 하기\n(10분 제한)',
                        textAlign: TextAlign.center, style: TextStyle(fontSize: 12, height: 1.2)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.pop(ctx);
                      Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChatRoomScreen(post: post)));
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: pal.acc,
                      foregroundColor: pal.on,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: const Text('같이 타기\n(수락)',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, height: 1.2)),
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _chips(List<String> options, String? selected, ValueChanged<String> onSelect) {
    final pal = context.pal;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: options.map((o) {
        final sel = o == selected;
        return ChoiceChip(
          label: Text(o),
          selected: sel,
          onSelected: _waiting ? null : (_) => setState(() => onSelect(o)),
          showCheckmark: false,
          selectedColor: pal.acc,
          backgroundColor: pal.card2,
          labelStyle: TextStyle(fontWeight: FontWeight.w700, color: sel ? pal.on : pal.text),
          side: BorderSide(color: sel ? pal.acc : pal.line),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        );
      }).toList(),
    );
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(top: 22, bottom: 10),
        child: Text(text, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: context.pal.text)),
      );

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final open = isXmasMatchOpen;
    final cd = _cooldownRemaining;
    final cdText = '${cd.inMinutes.toString().padLeft(2, '0')}:${(cd.inSeconds % 60).toString().padLeft(2, '0')}';

    String buttonText;
    if (!open) {
      buttonText = '12월 24일 오픈';
    } else if (cd > Duration.zero) {
      buttonText = '매칭 제한 중 $cdText';
    } else {
      buttonText = '크리스마스 매칭 시작';
    }

    return Scaffold(
      backgroundColor: pal.bg,
      appBar: AppBar(
        backgroundColor: pal.bg,
        foregroundColor: pal.text,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        surfaceTintColor: Colors.transparent,
        title: const Text('🎄 크리스마스 2인 매칭', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
      ),
      body: SafeArea(
        child: _waiting ? _buildWaiting() : _buildForm(pal, open, buttonText),
      ),
    );
  }

  Widget _buildWaiting() {
    final pal = context.pal;
    final mm = (_elapsed ~/ 60).toString().padLeft(2, '0');
    final ss = (_elapsed % 60).toString().padLeft(2, '0');
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('🎄', style: TextStyle(fontSize: 56)),
            const SizedBox(height: 16),
            Text('${_resort.shortName}에서 메이트를 찾는 중…',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: pal.text)),
            const SizedBox(height: 6),
            Text('$mm:$ss', style: TextStyle(fontSize: 14, color: pal.sub)),
            const SizedBox(height: 22),
            SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 3, color: pal.acct)),
            const SizedBox(height: 26),
            OutlinedButton(
              onPressed: _stopWaiting,
              style: OutlinedButton.styleFrom(
                foregroundColor: pal.sub,
                side: BorderSide(color: pal.line),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text('매칭 취소'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildForm(AppPalette pal, bool open, String buttonText) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('12월 24일 ~ 26일, 3일 한정\n둘이서 타는 크리스마스',
              style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: pal.text, height: 1.3)),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: pal.card2,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: pal.line),
            ),
            child: Text(
              '• 같은 스키장, 같은 나이대 라이더와 2인으로 매칭돼요\n'
              '• 남자는 여자 또는 상관없음, 여자는 남자 또는 상관없음과 매칭돼요\n'
              '• 상관없음을 고르면 누구와도 매칭될 수 있어요\n'
              '• 매칭되면 상대 닉네임만 공개돼요. 나머지는 대화방에서!\n'
              '• 성별은 매칭에만 쓰고 저장하지 않아요\n'
              '• 만남은 리조트·슬로프 같은 공개된 장소에서, 불편하면 신고·차단해 주세요',
              style: TextStyle(fontSize: 12.5, color: pal.sub, height: 1.6),
            ),
          ),
          _label('스키장'),
          DropdownButtonFormField<String>(
            initialValue: _resort.id,
            isExpanded: true,
            decoration: InputDecoration(
              filled: true,
              fillColor: pal.card2,
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: pal.line)),
              enabledBorder:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: pal.line)),
            ),
            items: kSkiResorts.map((r) => DropdownMenuItem(value: r.id, child: Text(r.name))).toList(),
            onChanged: (id) {
              if (id == null) return;
              setState(() => _resort = kSkiResorts.firstWhere((r) => r.id == id));
            },
          ),
          _label('내 성별'),
          _chips(_genders, _gender, (v) => _gender = v),
          _label('나이대 (같은 나이대끼리 매칭)'),
          _chips(_ages, _ageGroup, (v) => _ageGroup = v),
          const SizedBox(height: 18),
          InkWell(
            onTap: () => setState(() => _adultChecked = !_adultChecked),
            borderRadius: BorderRadius.circular(10),
            child: Row(
              children: [
                Checkbox(
                  value: _adultChecked,
                  onChanged: (v) => setState(() => _adultChecked = v ?? false),
                  activeColor: pal.acc,
                  checkColor: pal.on,
                ),
                Expanded(
                  child: Text('만 19세 이상이며, 위 이용 안내를 확인했어요',
                      style: TextStyle(fontSize: 13, color: pal.text, fontWeight: FontWeight.w600)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton(
              onPressed: _canStart ? _start : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: pal.acc,
                foregroundColor: pal.on,
                disabledBackgroundColor: pal.soft,
                disabledForegroundColor: pal.sub,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              child: Text(buttonText, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
            ),
          ),
        ],
      ),
    );
  }
}
