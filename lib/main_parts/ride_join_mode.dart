part of '../main.dart';

// -------------------------------------------------------------
// 🚪 참여 방식: 바로 참여 / 방장 승인
// -------------------------------------------------------------

/// 서버 문서 기준 승인제 여부. 이 필드가 생기기 전 글은 뉴비존만 승인제 (보안 규칙과 같은 기준)
bool gatheringRequiresApproval(Map<String, dynamic> data) =>
    data['requiresApproval'] as bool? ?? (data['isNewbiePost'] as bool? ?? false);

/// 바로 참여할 수 없는 이유 (화면에 그대로 보여 주는 문구)
class RideJoinException implements Exception {
  final String message;
  const RideJoinException(this.message);
  @override
  String toString() => message;
}

/// 바로 참여를 막아야 하면 그 이유를, 참여해도 되면 null
/// [myApplicationStatus]: 이 글에 남아 있는 내 신청서 상태 (없으면 null)
String? directJoinBlockReason(Map<String, dynamic> post, String? myApplicationStatus) {
  if (gatheringRequiresApproval(post)) return '방장이 수락해야 참여할 수 있는 글로 바뀌었어요. 신청서를 보내 주세요.';
  if (myApplicationStatus == 'rejected') return '이 모임은 방장이 다시 수락해야 참여할 수 있어요.';
  return null;
}

/// 등록·수정 화면의 참여 방식 선택
class JoinModePicker extends StatelessWidget {
  final bool requiresApproval;
  final Color accent;
  final Color softColor;
  final ValueChanged<bool> onChanged;

  const JoinModePicker({
    super.key,
    required this.requiresApproval,
    required this.accent,
    required this.softColor,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    Widget option(bool approval, IconData icon, String label) {
      final sel = requiresApproval == approval;
      return Expanded(
        child: Semantics(
          button: true,
          selected: sel,
          child: GestureDetector(
            key: ValueKey(approval ? 'join_mode_approval' : 'join_mode_direct'),
            onTap: () => onChanged(approval),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                color: sel ? softColor : context.pal.card,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: sel ? accent : context.pal.line, width: sel ? 1.5 : 1),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 17, color: sel ? accent : context.pal.sub),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: sel ? accent : context.pal.text),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            option(false, Icons.bolt_rounded, '바로 참여'),
            const SizedBox(width: 8),
            option(true, Icons.how_to_reg_rounded, '방장 승인'),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          requiresApproval ? '신청서를 보고 내가 수락한 사람만 대화방에 들어와요.' : '참가하기를 누르면 바로 대화방에 들어와요.',
          style: TextStyle(fontSize: 12, color: context.pal.sub),
        ),
      ],
    );
  }
}

/// 카드에 붙는 참여 방식 표시. 기본값과 다를 때만 씀 (일반 동행의 '승인제', 뉴비존의 '바로 참여')
class JoinModeChip extends StatelessWidget {
  final String label;
  const JoinModeChip(this.label, {super.key});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: context.pal.line),
        ),
        child: Text(label, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: context.pal.sub)),
      );
}
