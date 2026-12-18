import 'dart:async';
import 'package:flutter/material.dart';
import '../main.dart';
import '../core/theme/app_theme.dart';
import '../services/webcam_live_service.dart';
import 'in_app_webcam_widget.dart';

/// 📺 라운지 > 웹캠 탭
/// - 상단: 고정 플레이어 1개
/// - 가운데: 스키장 선택 줄(로고 + 카메라 수, 가로 스크롤)
/// - 하단: 선택한 스키장의 카메라를 구역별 2열 그리드로 나열 → 누르면 위 플레이어에서 재생
class WebcamHubView extends StatefulWidget {
  const WebcamHubView({super.key});

  /// 탭을 오가도 마지막으로 보던 스키장을 기억
  static String? lastSelectedResortId;

  @override
  State<WebcamHubView> createState() => _WebcamHubViewState();
}

class _WebcamHubViewState extends State<WebcamHubView> {
  final Map<String, GlobalKey> _chipKeys = {};
  String? _selectedResortId;

  @override
  void initState() {
    super.initState();
    _selectedResortId = gWebcamHubFocusRequest.value ?? WebcamHubView.lastSelectedResortId;
    gWebcamHubFocusRequest.addListener(_handleFocusRequest);
    unawaited(WebcamLiveService.instance.fetchLiveWebcams());
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollChipIntoView());
  }

  @override
  void dispose() {
    gWebcamHubFocusRequest.removeListener(_handleFocusRequest);
    super.dispose();
  }

  void _handleFocusRequest() {
    final id = gWebcamHubFocusRequest.value;
    if (id == null || !mounted) return;
    _select(id);
  }

  void _select(String resortId) {
    if (_selectedResortId == resortId) return;
    setState(() => _selectedResortId = resortId);
    WebcamHubView.lastSelectedResortId = resortId;
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollChipIntoView());
  }

  void _scrollChipIntoView() {
    final ctx = _chipKeys[_selectedResortId]?.currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      alignment: 0.5,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOutCubic,
    );
  }

  /// 카메라가 있는 스키장을 앞쪽에, 없는 스키장은 뒤쪽에 (각각 기존 순서 유지)
  List<SkiResort> _orderedResorts(WebcamLiveSnapshot? snapshot) {
    int count(SkiResort r) => snapshot?.resorts[r.id]?.cams.length ?? 0;
    final withCams = kSkiResorts.where((r) => count(r) > 0).toList();
    final withoutCams = kSkiResorts.where((r) => count(r) == 0).toList();
    return [...withCams, ...withoutCams];
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<WebcamLiveSnapshot?>(
      valueListenable: WebcamLiveService.instance.snapshotNotifier,
      builder: (context, snapshot, _) {
        final resorts = _orderedResorts(snapshot);
        final selected = resorts.firstWhere(
          (r) => r.id == _selectedResortId,
          orElse: () => resorts.first,
        );

        return Container(
          color: context.pal.bg,
          child: InAppWebcamSection(
            // 스키장을 바꾸면 플레이어·선택 상태를 새로 시작
            key: ValueKey('webcam_hub_${selected.id}'),
            resort: selected,
            hubLayout: true,
            hubSelector: _buildResortStrip(resorts, selected, snapshot),
            onOpenOfficialPage: () => launchResortOfficialWebcam(context, selected),
          ),
        );
      },
    );
  }

  Widget _buildResortStrip(List<SkiResort> resorts, SkiResort selected, WebcamLiveSnapshot? snapshot) {
    return Container(
      height: 64,
      margin: const EdgeInsets.only(top: 10, bottom: 6),
      child: ListView.separated(
        key: const ValueKey('webcam_hub_resort_strip'),
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        itemCount: resorts.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final resort = resorts[index];
          final camCount = snapshot?.resorts[resort.id]?.cams.length ?? 0;
          final isSelected = resort.id == selected.id;
          final key = _chipKeys.putIfAbsent(resort.id, () => GlobalKey());
          return Opacity(
            key: key,
            opacity: camCount == 0 && !isSelected ? 0.55 : 1,
            child: Material(
              color: isSelected ? context.pal.soft : context.pal.card,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                key: ValueKey('webcam_hub_resort_${resort.id}'),
                borderRadius: BorderRadius.circular(14),
                onTap: () => _select(resort.id),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(8, 8, 12, 8),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isSelected ? context.pal.acct : context.pal.line,
                      width: isSelected ? 1.5 : 1,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.grey.shade200),
                        ),
                        child: Image.asset(
                          resort.logoAsset,
                          fit: BoxFit.contain,
                          errorBuilder: (_, _, _) => Icon(resort.icon, color: resort.themeColor, size: 20),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            resort.shortName,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: isSelected ? FontWeight.w900 : FontWeight.w700,
                              color: context.pal.text,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            camCount > 0 ? '웹캠 $camCount대' : '웹캠 없음',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: camCount > 0 ? context.pal.danger : context.pal.sub,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
