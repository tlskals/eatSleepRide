import 'package:flutter/material.dart';
import '../main.dart';
import '../services/firebase_service.dart';
import '../core/theme/app_theme.dart';

/// 🛠️ 상대와의 운영자 대화방으로 이동 (열려 있는 방이 있으면 이어서, 없으면 확인 후 새로 생성)
Future<void> openOperatorRoom(BuildContext context, {required String uid, required String nickname}) async {
  RidePost? room;
  for (final p in gRidePosts) {
    if (p.isOperatorRoom && p.canAccessChat && !p.isRoomEnded && p.participantUids.contains(uid)) room = p;
  }
  if (room == null) {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('$nickname님과 대화방 열기'),
        content: const Text('상대의 대화방 목록에도 바로 보여요. 알림은 첫 메시지를 보낼 때 가고, 방은 약 7일 뒤 종료돼요.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('열기')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      room = await AppFirebaseService.instance.createOperatorRoom(targetUid: uid, targetNickname: nickname);
    } catch (e) {
      debugPrint('createOperatorRoom error: $e');
    }
    if (!context.mounted) return;
    if (room == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('대화방을 열지 못했어요. 다시 로그인한 뒤 시도해 주세요.')),
      );
      return;
    }
  }
  final target = room;
  await Navigator.push(context, MaterialPageRoute(builder: (_) => ChatRoomScreen(post: target)));
}

/// 🛠️ 운영자 전용: 사용자를 찾아 1:1 대화방을 여는 화면 (설정에서 운영자 계정에만 노출)
class OperatorMessageScreen extends StatefulWidget {
  const OperatorMessageScreen({super.key});

  @override
  State<OperatorMessageScreen> createState() => _OperatorMessageScreenState();
}

class _OperatorMessageScreenState extends State<OperatorMessageScreen> {
  final TextEditingController _controller = TextEditingController();
  List<({String uid, String nickname, String homeResort})> _users = [];
  bool _busy = false;
  String _notice = '닉네임이나 문의 메일에 적힌 사용자 ID로 찾아보세요.';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    if (_busy || _controller.text.trim().isEmpty) return;
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    try {
      _users = await AppFirebaseService.instance.searchUsersForOperator(_controller.text);
      _notice = '일치하는 사용자가 없어요. 닉네임은 앞글자부터 정확히 입력해 주세요.';
    } catch (e) {
      debugPrint('searchUsersForOperator error: $e');
      _users = [];
      _notice = '검색하지 못했어요. 다시 로그인한 뒤 시도해 주세요.';
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _open(({String uid, String nickname, String homeResort}) user) async {
    if (_busy) return;
    setState(() => _busy = true);
    await openOperatorRoom(context, uid: user.uid, nickname: user.nickname);
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.pal.bg,
      appBar: AppBar(title: const Text('사용자에게 메시지 보내기', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              controller: _controller,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _search(),
              decoration: InputDecoration(
                hintText: '닉네임 또는 사용자 ID',
                suffixIcon: IconButton(icon: const Icon(Icons.search_rounded), tooltip: '검색', onPressed: _search),
              ),
            ),
          ),
          if (_busy) const LinearProgressIndicator(minHeight: 2),
          Expanded(
            child: _users.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(_notice, textAlign: TextAlign.center, style: TextStyle(color: context.pal.sub)),
                  )
                : ListView.builder(
                    itemCount: _users.length,
                    itemBuilder: (_, i) {
                      final u = _users[i];
                      return ListTile(
                        title: Text(u.nickname, style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text([if (u.homeResort.isNotEmpty) u.homeResort, u.uid].join(' · '),
                            style: TextStyle(fontSize: 12, color: context.pal.sub)),
                        trailing: Icon(Icons.chat_bubble_outline_rounded, color: context.pal.acct, size: 20),
                        onTap: () => _open(u),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
