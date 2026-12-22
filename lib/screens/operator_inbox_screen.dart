import 'package:flutter/material.dart';
import '../main.dart';
import '../services/firebase_service.dart';
import '../core/theme/app_theme.dart';
import 'operator_message_screen.dart';

/// 🛠️ 운영자 전용 문의함 (서버 규칙에서도 운영자 계정만 읽을 수 있음)
class OperatorInboxScreen extends StatefulWidget {
  const OperatorInboxScreen({super.key});

  @override
  State<OperatorInboxScreen> createState() => _OperatorInboxScreenState();
}

class _OperatorInboxScreenState extends State<OperatorInboxScreen> {
  final Stream<List<OperatorInquiry>> _stream = AppFirebaseService.instance.streamInquiriesForOperator();

  Future<void> _setDone(OperatorInquiry q) async {
    try {
      await AppFirebaseService.instance.setInquiryDone(q.id, !q.isDone);
    } catch (e) {
      debugPrint('setInquiryDone error: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('상태를 바꾸지 못했어요. 다시 시도해 주세요.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.pal.bg,
      appBar: AppBar(title: const Text('문의함', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
      body: StreamBuilder<List<OperatorInquiry>>(
        stream: _stream,
        builder: (context, snap) {
          if (snap.hasError) return _notice('문의를 불러오지 못했어요. 운영자 계정으로 다시 로그인해 주세요.');
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final items = snap.data!;
          if (items.isEmpty) return _notice('들어온 문의가 없어요.');
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(height: 12),
            itemBuilder: (_, i) => OperatorInquiryCard(
              inquiry: items[i],
              onReply: () => openOperatorRoom(context, uid: items[i].senderUid, nickname: items[i].senderNickname),
              onToggleDone: () => _setDone(items[i]),
            ),
          );
        },
      ),
    );
  }

  Widget _notice(String text) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(text, textAlign: TextAlign.center, style: TextStyle(color: context.pal.sub)),
        ),
      );
}

class OperatorInquiryCard extends StatelessWidget {
  final OperatorInquiry inquiry;
  final VoidCallback onReply;
  final VoidCallback onToggleDone;

  const OperatorInquiryCard({super.key, required this.inquiry, required this.onReply, required this.onToggleDone});

  @override
  Widget build(BuildContext context) {
    final q = inquiry;
    final t = q.createdAt;
    final date = t == null ? '' : '${t.month}/${t.day} ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    final sub = TextStyle(fontSize: 12, color: context.pal.sub);
    return Opacity(
      opacity: q.isDone ? 0.6 : 1,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
        decoration: BoxDecoration(
          color: context.pal.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: context.pal.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text([q.category, date, if (q.isDone) '처리 완료'].where((e) => e.isNotEmpty).join(' · '), style: sub),
            const SizedBox(height: 4),
            Text(q.title, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: context.pal.text)),
            const SizedBox(height: 6),
            SelectableText(q.content, style: TextStyle(fontSize: 14, height: 1.45, color: context.pal.text)),
            const SizedBox(height: 8),
            Text([q.senderNickname, if (q.appVersion.isNotEmpty) 'v${q.appVersion}', q.senderUid].join(' · '), style: sub),
            Wrap(
              children: [
                if (q.canReply) TextButton(onPressed: onReply, child: const Text('답장하기')),
                TextButton(onPressed: onToggleDone, child: Text(q.isDone ? '처리 전으로 되돌리기' : '처리 완료')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
