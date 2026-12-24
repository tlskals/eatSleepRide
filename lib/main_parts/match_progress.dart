part of '../main.dart';

// -------------------------------------------------------------
// 4인 파티 매칭 진행 상태 (앱 어디서든 상단 띠로 표시)
// -------------------------------------------------------------

/// 앱 전체 내비게이터 (상단 띠에서 첫 화면으로 돌아가거나 확인창을 띄울 때 사용)
final GlobalKey<NavigatorState> gRootNavigatorKey = GlobalKey<NavigatorState>();

class MatchProgress {
  final String resortName;
  final int elapsedSeconds;
  final int count;
  final bool isCustom;

  const MatchProgress({
    required this.resortName,
    required this.elapsedSeconds,
    required this.count,
    required this.isCustom,
  });

  String get elapsedLabel {
    final m = (elapsedSeconds ~/ 60).toString().padLeft(2, '0');
    final s = (elapsedSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }
}

/// 이벤트 2인 매칭 진행 상태
class EventMatchProgress {
  final String label;
  final int elapsedSeconds;
  const EventMatchProgress({required this.label, required this.elapsedSeconds});

  String get elapsedLabel {
    final m = (elapsedSeconds ~/ 60).toString().padLeft(2, '0');
    final s = (elapsedSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }
}

class MatchProgressController {
  MatchProgressController._();
  static final MatchProgressController instance = MatchProgressController._();

  /// 매칭 중이면 값이 있고, 아니면 null
  final ValueNotifier<MatchProgress?> progress = ValueNotifier<MatchProgress?>(null);

  /// 하단 '같이타요' + '4인 파티 매칭' 탭이 열려 있는지 (열려 있으면 띠를 숨김)
  final ValueNotifier<bool> matchTabActive = ValueNotifier<bool>(false);

  /// 매칭 화면이 등록하는 취소 동작
  VoidCallback? onCancel;

  /// 메인 화면이 등록하는 '매칭 화면으로 이동' 동작
  VoidCallback? onOpen;

  /// 이벤트 2인 매칭 중이면 값이 있고, 아니면 null (4인 매칭과 동시에 진행되지 않음)
  final ValueNotifier<EventMatchProgress?> eventProgress = ValueNotifier<EventMatchProgress?>(null);
  VoidCallback? onEventCancel;
  VoidCallback? onEventOpen;
}

/// 화면 위에 다른 화면(상세, 대화방 등)이 쌓였는지 알기 위한 관찰자
class AppRouteDepthObserver extends NavigatorObserver {
  final ValueNotifier<int> depth = ValueNotifier<int>(0);

  void _set(int v) {
    // 화면 전환 도중(빌드 중)에 바로 알리면 오류가 날 수 있어 다음 프레임에 반영
    WidgetsBinding.instance.addPostFrameCallback((_) => depth.value = v < 0 ? 0 : v);
  }

  int _count = 0;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => _set(++_count);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => _set(--_count);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) => _set(--_count);
}

final AppRouteDepthObserver gRouteDepthObserver = AppRouteDepthObserver();

/// MaterialApp.builder 에서 모든 화면을 감싸, 매칭 중이면 맨 위에 진행 띠를 보여줌
class MatchProgressOverlay extends StatelessWidget {
  final Widget child;
  const MatchProgressOverlay({super.key, required this.child});

  void _open() {
    if (MatchProgressController.instance.eventProgress.value != null) {
      MatchProgressController.instance.onEventOpen?.call();
      return;
    }
    final nav = gRootNavigatorKey.currentState;
    nav?.popUntil((route) => route.isFirst);
    MatchProgressController.instance.onOpen?.call();
  }

  Future<void> _confirmCancel() async {
    final c = MatchProgressController.instance;
    final isEvent = c.eventProgress.value != null;
    final ctx = gRootNavigatorKey.currentContext;
    if (ctx == null) return;
    final ok = await showDialog<bool>(
      context: ctx,
      builder: (dCtx) => AlertDialog(
        title: const Text('매칭을 취소할까요?'),
        content: const Text('대기열에서 나가며, 다시 찾으려면 처음부터 시작해야 해요.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dCtx, false), child: const Text('계속 찾기')),
          TextButton(onPressed: () => Navigator.pop(dCtx, true), child: const Text('매칭 취소')),
        ],
      ),
    );
    if (ok == true) (isEvent ? c.onEventCancel : c.onCancel)?.call();
  }

  @override
  Widget build(BuildContext context) {
    final c = MatchProgressController.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([c.progress, c.eventProgress, c.matchTabActive, gRouteDepthObserver.depth]),
      child: child,
      builder: (context, child) {
        final p = c.progress.value;
        final onMatchScreen = c.matchTabActive.value && gRouteDepthObserver.depth.value <= 1;
        final ev = c.eventProgress.value;
        // 이벤트 대기 화면을 보고 있을 때만 숨김
        final onEventScreen = EventMatchSession.instance.waitingRoute?.isCurrent ?? false;
        final show = ev != null ? !onEventScreen : (p != null && !onMatchScreen);
        final label = ev != null
            ? '${ev.label} · ${ev.elapsedLabel}'
            : p != null
                ? '${p.resortName} ${p.isCustom ? '조건 ' : ''}매칭 중 · ${p.count}/4명 · ${p.elapsedLabel}'
                : '';

        final pal = context.pal;
        // 띠가 생기고 없어져도 아래 화면(내비게이터)이 다시 만들어지지 않도록 구조는 항상 같게 유지
        return Column(
          children: [
            if (show)
            Material(
              key: const ValueKey('match_progress_bar'),
              color: pal.acc,
              child: SafeArea(
                bottom: false,
                child: InkWell(
                  onTap: _open,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 6, 8),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2, color: pal.on),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: pal.on),
                          ),
                        ),
                        TextButton(
                          onPressed: _confirmCancel,
                          style: TextButton.styleFrom(
                            foregroundColor: pal.on,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            minimumSize: const Size(0, 32),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: const Text('취소', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                        ),
                        Icon(Icons.chevron_right_rounded, size: 20, color: pal.on),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              key: const ValueKey('app_body'),
              child: MediaQuery.removePadding(context: context, removeTop: show, child: child!),
            ),
          ],
        );
      },
    );
  }
}
