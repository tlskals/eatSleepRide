import 'dart:async';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';
import '../main.dart';
import '../core/theme/app_theme.dart';
import '../services/webcam_live_service.dart';

/// 🌐 웹캠용 WebView 생성 — iOS에서 영상이 전체화면으로 튀지 않고 카드 안에서(인라인) 자동 재생되도록 설정
WebViewController createWebcamWebViewController({Color background = Colors.black}) {
  final PlatformWebViewControllerCreationParams params;
  if (WebViewPlatform.instance is WebKitWebViewPlatform) {
    params = WebKitWebViewControllerCreationParams(
      allowsInlineMediaPlayback: true,
      mediaTypesRequiringUserAction: const <PlaybackMediaTypes>{},
    );
  } else {
    params = const PlatformWebViewControllerCreationParams();
  }
  final ctrl = WebViewController.fromPlatformCreationParams(params)
    ..setJavaScriptMode(JavaScriptMode.unrestricted)
    ..setBackgroundColor(background);
  final platform = ctrl.platform;
  if (platform is AndroidWebViewController) {
    unawaited(platform.setMediaPlaybackRequiresUserGesture(false));
  }
  return ctrl;
}

/// ▶️ YouTube 라이브: 출처가 있는 페이지 안에서 공식 IFrame API로 재생 (직접 embed URL 열기 시 오류 153 방지)
WebViewController createYouTubeWebViewController(LiveWebcamItem cam, String url) {
  final videoId = cam.videoId.isNotEmpty ? cam.videoId : WebcamLiveService.extractYouTubeVideoId(url);
  final ctrl = createWebcamWebViewController();
  if (videoId == null || videoId.isEmpty) {
    ctrl.loadRequest(Uri.parse(url));
    return ctrl;
  }
  ctrl.loadHtmlString(
    WebcamLiveService.buildYouTubeEmbedHtml(videoId),
    baseUrl: WebcamLiveService.youTubeEmbedOrigin,
  );
  return ctrl;
}

/// 🏔️ 리조트 공식 웹캠 페이지를 열고, 고른 카메라만 크게 보여줌 (다른 사이트로는 이동하지 않음)
WebViewController createOfficialPageWebViewController(LiveWebcamItem cam) {
  final page = Uri.parse(cam.url);
  final ctrl = createWebcamWebViewController();
  Future<void> focus() async {
    try {
      await ctrl.runJavaScript(WebcamLiveService.buildOfficialPageFocusJs(cam.channel));
    } catch (e) {
      debugPrint('📹 [InAppWebcam] official page focus skipped: $e');
    }
  }

  unawaited(ctrl.setNavigationDelegate(NavigationDelegate(
    onProgress: (_) => unawaited(focus()),
    onPageFinished: (_) => unawaited(focus()),
    onNavigationRequest: (req) => !req.isMainFrame || Uri.tryParse(req.url)?.host == page.host || req.url == 'about:blank'
        ? NavigationDecision.navigate
        : NavigationDecision.prevent,
  )));
  unawaited(ctrl.loadRequest(page));
  return ctrl;
}

/// 🎞️ 네이티브 플레이어가 거부한 HLS를 hls.js WebView 플레이어로 재생할 컨트롤러 생성
Future<WebViewController> createHlsWebFallbackController(String streamUrl) async {
  final hlsJs = await WebcamLiveService.loadBundledHlsJs();
  return createWebcamWebViewController()
    ..loadHtmlString(
      WebcamLiveService.buildHlsWebPlayerHtml(streamUrl, hlsJs),
      baseUrl: WebcamLiveService.streamOrigin(streamUrl),
    );
}

/// 📹 스키장 상세 화면 내 인앱 실시간 웹캠 플레이어 섹션
/// - 네이티브 HLS(.m3u8)는 video_player(AVPlayer/ExoPlayer)로 직접 60fps 재생
/// - YouTube Live / 비발디 공식 WESP SDK는 webview_flutter로 인앱 재생
/// - 데이터 절약을 위해 사용자가 재생 버튼을 눌렀을 때만 스트림 연결 & 자동 일시정지
class InAppWebcamSection extends StatefulWidget {
  final SkiResort resort;
  final VoidCallback onOpenOfficialPage;

  /// 라운지 > 웹캠 탭 전용 배치: 상단 고정 플레이어 + [hubSelector] + 스크롤되는 2열 카메라 그리드
  final bool hubLayout;
  final Widget? hubSelector;

  const InAppWebcamSection({
    super.key,
    required this.resort,
    required this.onOpenOfficialPage,
    this.hubLayout = false,
    this.hubSelector,
  });

  @override
  State<InAppWebcamSection> createState() => _InAppWebcamSectionState();
}

class _InAppWebcamSectionState extends State<InAppWebcamSection> {
  static const int _autoPauseSeconds = 45;
  static const int _wespAutoPauseSeconds = 35; // 영상 방식 채널은 첫 화면까지 6~9초 걸림
  static const int _pageAutoPauseSeconds = 90; // 페이지 안에서 재생을 한 번 더 누르고 첫 화면까지 15초쯤 걸림

  int _pauseSecondsFor(LiveWebcamItem cam) =>
      cam.isVivaldiWesp ? _wespAutoPauseSeconds : (cam.isOfficialPage ? _pageAutoPauseSeconds : _autoPauseSeconds);

  int _selectedCamIndex = 0;

  /// 카메라가 많은 스키장(예: 하이원 18대)은 목록을 접어서 보여줌
  static const int _collapsedCamCount = 6;
  bool _showAllCams = false;
  bool _isLoading = false;
  bool _isPlaying = false;
  bool _isAutoPaused = false;
  bool _isMuted = true;
  String? _errorMessage;
  int _remainingSeconds = _autoPauseSeconds;

  VideoPlayerController? _videoController;
  WebViewController? _webViewController;
  Timer? _countdownTimer;
  int _playSessionId = 0;

  @override
  void initState() {
    super.initState();
    unawaited(WebcamLiveService.instance.fetchLiveWebcams());
  }

  @override
  void dispose() {
    _stopAndDisposePlayer(notify: false);
    super.dispose();
  }

  void _disposeWebView(WebViewController? ctrl) {
    if (ctrl == null) return;
    unawaited(ctrl.loadHtmlString('<html><body style="background:#0F172A"></body></html>'));
  }

  void _stopAndDisposePlayer({bool notify = true}) {
    _playSessionId++;
    _countdownTimer?.cancel();
    _countdownTimer = null;

    final oldVideo = _videoController;
    _videoController = null;
    if (oldVideo != null) {
      unawaited(oldVideo.dispose());
    }
    final oldWeb = _webViewController;
    _webViewController = null;
    _disposeWebView(oldWeb);

    if (notify && mounted) {
      setState(() {
        _isLoading = false;
        _isPlaying = false;
        _isAutoPaused = false;
        _errorMessage = null;
        _remainingSeconds = _autoPauseSeconds;
      });
    }
  }

  void _startAutoPauseTimer({int seconds = _autoPauseSeconds}) {
    _countdownTimer?.cancel();
    _remainingSeconds = seconds;
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_remainingSeconds <= 1) {
        timer.cancel();
        _pauseForDataSaving();
      } else {
        setState(() {
          _remainingSeconds--;
        });
      }
    });
  }

  void _pauseForDataSaving() {
    final oldVideo = _videoController;
    _videoController = null;
    if (oldVideo != null) {
      unawaited(oldVideo.dispose());
    }
    final oldWeb = _webViewController;
    _webViewController = null;
    _disposeWebView(oldWeb);
    if (mounted) {
      setState(() {
        _isPlaying = false;
        _isLoading = false;
        _isAutoPaused = true;
        _remainingSeconds = 0;
      });
    }
  }

  Future<void> _playCam(LiveWebcamItem cam) async {
    _stopAndDisposePlayer(notify: false);
    final session = _playSessionId;

    setState(() {
      _isLoading = true;
      _isPlaying = false;
      _isAutoPaused = false;
      _errorMessage = null;
    });

    String? playableUrl;
    VideoPlayerController? nativeController;
    try {
      // 비발디파크 공식 WESP SDK WebView 실시간 스트리밍
      if (cam.isVivaldiWesp) {
        final ctrl = createWebcamWebViewController(background: const Color(0xFF0F1012))
          ..loadHtmlString(
            WebcamLiveService.buildVivaldiWespHtml(cam),
            baseUrl: 'https://www.sonohotelsresorts.com',
          );

        if (!mounted || session != _playSessionId) return;
        setState(() {
          _webViewController = ctrl;
          _isLoading = false;
          _isPlaying = true;
        });
        _startAutoPauseTimer(seconds: _wespAutoPauseSeconds);
        return;
      }

      if (cam.isOfficialPage) {
        setState(() {
          _webViewController = createOfficialPageWebViewController(cam);
          _isLoading = false;
          _isPlaying = true;
        });
        _startAutoPauseTimer(seconds: _pageAutoPauseSeconds);
        return;
      }

      playableUrl = await WebcamLiveService.instance.resolvePlayableUrl(cam);
      if (!mounted || session != _playSessionId) return;

      if (playableUrl == null || playableUrl.isEmpty) {
        setState(() {
          _isLoading = false;
          _errorMessage = '현재 스트림 주소를 불러올 수 없습니다.';
        });
        return;
      }

      if (cam.isYouTube) {
        final ctrl = createYouTubeWebViewController(cam, playableUrl);

        if (!mounted || session != _playSessionId) return;
        setState(() {
          _webViewController = ctrl;
          _isLoading = false;
          _isPlaying = true;
        });
        _startAutoPauseTimer();
        return;
      }

      // 네이티브 HLS(.m3u8) 재생 (iOS AVPlayer / Android ExoPlayer)
      final controller = VideoPlayerController.networkUrl(
        Uri.parse(playableUrl),
        formatHint: VideoFormat.hls,
        httpHeaders: const {
          'User-Agent': 'Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X)',
        },
      );

      nativeController = controller;
      await controller.initialize().timeout(const Duration(seconds: 12));
      if (!mounted || session != _playSessionId) {
        unawaited(controller.dispose());
        return;
      }

      await controller.setVolume(_isMuted ? 0.0 : 1.0);
      await controller.play();

      setState(() {
        _videoController = controller;
        _isLoading = false;
        _isPlaying = true;
      });
      _startAutoPauseTimer();
    } catch (e) {
      debugPrint('📹 [InAppWebcam] play failed for ${cam.name}: $e');
      if (nativeController != null) unawaited(nativeController.dispose());
      if (!mounted || session != _playSessionId) return;
      // 🔁 기본 플레이어가 거부한 HLS(예: 하이원 일부 채널)는 hls.js WebView 플레이어로 자동 전환
      final url = playableUrl;
      if (nativeController != null && url != null && url.contains('.m3u8')) {
        try {
          final webCtrl = await createHlsWebFallbackController(url);
          if (!mounted || session != _playSessionId) return;
          setState(() {
            _webViewController = webCtrl;
            _isLoading = false;
            _isPlaying = true;
          });
          _startAutoPauseTimer();
          return;
        } catch (fallbackError) {
          debugPrint('📹 [InAppWebcam] web fallback failed for ${cam.name}: $fallbackError');
          if (!mounted || session != _playSessionId) return;
        }
      }
      setState(() {
        _isLoading = false;
        _isPlaying = false;
        _errorMessage = '현재 웹캠 송출이 일시 중단되었거나 점검 중입니다.';
      });
    }
  }

  void _toggleMute() {
    setState(() {
      _isMuted = !_isMuted;
    });
    _videoController?.setVolume(_isMuted ? 0.0 : 1.0);
  }

  void _openFullScreen(LiveWebcamItem cam) {
    // 전체화면 전환 시 인라인 플레이어는 잠시 정지하고 전체화면 전용 플레이어에서 바로 재생
    _stopAndDisposePlayer();
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => WebcamFullScreenPlayer(
          resortName: widget.resort.shortName,
          cam: cam,
          onOpenOfficialPage: widget.onOpenOfficialPage,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<WebcamLiveSnapshot?>(
      valueListenable: WebcamLiveService.instance.snapshotNotifier,
      builder: (context, snapshot, _) {
        final cams = snapshot?.resorts[widget.resort.id]?.cams ?? const <LiveWebcamItem>[];
        final hasInAppCams = cams.isNotEmpty;
        final safeIndex = hasInAppCams ? _selectedCamIndex.clamp(0, cams.length - 1) : 0;
        final activeCam = hasInAppCams ? cams[safeIndex] : null;

        if (widget.hubLayout) {
          return _buildHubLayout(cams, safeIndex, activeCam);
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Flexible(
                  child: Text(
                    '실시간 슬로프 웹캠',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                  decoration: BoxDecoration(
                    color: context.pal.dangerSoft,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: context.pal.dangerLine),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.fiber_manual_record, color: context.pal.danger, size: 8),
                      const SizedBox(width: 4),
                      Text(
                        hasInAppCams ? '인앱 라이브 ${cams.length}대' : 'OFFICIAL LIVE',
                        style: TextStyle(color: context.pal.danger, fontSize: 10.5, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                if (hasInAppCams)
                  TextButton.icon(
                    onPressed: widget.onOpenOfficialPage,
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      foregroundColor: context.pal.sub,
                    ),
                    icon: const Icon(Icons.open_in_new_rounded, size: 13),
                    label: const Text('공식 웹', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            if (hasInAppCams && activeCam != null) ...[
              // 16:9 인앱 라이브 비디오 카드
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: Container(
                    key: const ValueKey('in_app_webcam_player_box'),
                    color: const Color(0xFF0F1012),
                    child: _buildPlayerBody(activeCam),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '모바일 데이터 절약을 위해 탭 시 재생되며 ${_pauseSecondsFor(activeCam)}초 후 자동 일시정지됩니다.',
                style: TextStyle(fontSize: 11, color: context.pal.sub),
              ),
              // 구역별 카메라 목록 (슬로프 / 베이스·정상 / 진입로·주변)
              if (cams.length > 1) ...[
                const SizedBox(height: 12),
                _buildZoneCamList(cams, safeIndex),
              ],
            ] else
              _buildOfficialLinkFallbackCard(),
          ],
        );
      },
    );
  }

  void _selectCam(List<LiveWebcamItem> cams, int idx) {
    if (widget.hubLayout) {
      // 웹캠 탭: 고르면 바로 상단 플레이어에서 재생
      if (idx == _selectedCamIndex && (_isPlaying || _isLoading)) return;
      setState(() => _selectedCamIndex = idx);
      unawaited(_playCam(cams[idx]));
      return;
    }
    if (idx == _selectedCamIndex) {
      // 이미 선택된 카메라를 다시 누르면 바로 재생
      if (!_isPlaying && !_isLoading) unawaited(_playCam(cams[idx]));
      return;
    }
    final wasActive = _isPlaying || _isLoading;
    setState(() {
      _selectedCamIndex = idx;
    });
    if (wasActive) {
      unawaited(_playCam(cams[idx]));
    } else {
      _stopAndDisposePlayer();
    }
  }

  /// 🗂️ 구역별로 묶은 카메라 목록 (선택/시청 중 상태 표시, 많으면 접기)
  Widget _buildZoneCamList(List<LiveWebcamItem> cams, int selectedIndex) {
    final grouped = groupWebcamIndexesByZone(cams);
    final theme = context.pal.acct;
    final collapsible = cams.length > _collapsedCamCount + 1;
    var budget = (collapsible && !_showAllCams) ? _collapsedCamCount : cams.length;
    // 접힌 상태에서도 현재 선택된 카메라는 항상 보이도록 보장
    final visible = <int>{};
    for (final entry in grouped.entries) {
      for (final i in entry.value) {
        if (budget <= 0) break;
        visible.add(i);
        budget--;
      }
    }
    visible.add(selectedIndex);

    final children = <Widget>[];
    for (final entry in grouped.entries) {
      final shown = entry.value.where(visible.contains).toList();
      if (shown.isEmpty) continue;
      children.add(
        Padding(
          padding: EdgeInsets.only(top: children.isEmpty ? 0 : 10, bottom: 6),
          child: Row(
            children: [
              Icon(entry.key.icon, size: 14, color: context.pal.sub),
              const SizedBox(width: 5),
              Text(
                entry.key.label,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: context.pal.text),
              ),
              const SizedBox(width: 4),
              Text(
                '${entry.value.length}',
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: context.pal.sub),
              ),
            ],
          ),
        ),
      );
      for (final idx in shown) {
        children.add(_buildCamRow(cams, idx, selected: idx == selectedIndex, theme: theme));
      }
    }

    if (collapsible) {
      children.add(
        Center(
          child: TextButton(
            key: const ValueKey('webcam_list_toggle'),
            onPressed: () => setState(() => _showAllCams = !_showAllCams),
            child: Text(
              _showAllCams ? '카메라 목록 접기' : '카메라 ${cams.length - visible.length}대 더 보기',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: theme),
            ),
          ),
        ),
      );
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
  }

  // ---------------------------------------------------------------------------
  // 📺 웹캠 탭(허브) 배치
  // ---------------------------------------------------------------------------
  Widget _buildHubLayout(List<LiveWebcamItem> cams, int safeIndex, LiveWebcamItem? activeCam) {
    final theme = context.pal.acct;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1) 상단 고정 플레이어
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: AspectRatio(
              aspectRatio: 16 / 9,
              child: Container(
                key: const ValueKey('in_app_webcam_player_box'),
                color: const Color(0xFF0F1012),
                child: activeCam != null ? _buildPlayerBody(activeCam) : _buildHubNoCamPlayer(),
              ),
            ),
          ),
        ),
        // 2) 스키장 선택 줄 (부모가 전달)
        if (widget.hubSelector != null) widget.hubSelector!,
        // 3) 선택한 스키장의 카메라 목록
        Expanded(
          child: ListView(
            key: const ValueKey('webcam_hub_cam_list'),
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 96),
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      widget.resort.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900),
                    ),
                  ),
                  const SizedBox(width: 6),
                  if (cams.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                      decoration: BoxDecoration(
                        color: context.pal.dangerSoft,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: context.pal.dangerLine),
                      ),
                      child: Text(
                        '인앱 라이브 ${cams.length}대',
                        style: TextStyle(color: context.pal.danger, fontSize: 10.5, fontWeight: FontWeight.bold),
                      ),
                    ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: widget.onOpenOfficialPage,
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      foregroundColor: context.pal.sub,
                    ),
                    icon: const Icon(Icons.open_in_new_rounded, size: 13),
                    label: const Text('공식 웹', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
              if (cams.isEmpty) ...[
                const SizedBox(height: 8),
                _buildOfficialLinkFallbackCard(),
              ] else ...[
                Text(
                  '카메라를 누르면 위 플레이어에서 바로 재생돼요 · 데이터 절약을 위해 '
                  '${activeCam == null ? _autoPauseSeconds : _pauseSecondsFor(activeCam)}초 후 자동 일시정지',
                  style: TextStyle(fontSize: 11, color: context.pal.sub),
                ),
                const SizedBox(height: 6),
                _buildZoneCamGrid(cams, safeIndex, theme),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildHubNoCamPlayer() {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: const [Color(0xFF0F1012), Color(0xFF1E2228)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.videocam_off_rounded, color: Colors.white60, size: 30),
            const SizedBox(height: 8),
            Text(
              '${widget.resort.shortName}는 앱에서 볼 수 있는 웹캠이 없어요',
              style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
            ),
          ],
        ),
      ),
    );
  }

  /// 구역별 2열 카메라 그리드 (웹캠 탭 전용 — 많은 카메라도 한눈에)
  Widget _buildZoneCamGrid(List<LiveWebcamItem> cams, int selectedIndex, Color theme) {
    final grouped = groupWebcamIndexesByZone(cams);
    final sections = <Widget>[];
    for (final entry in grouped.entries) {
      if (entry.value.isEmpty) continue;
      sections.add(
        Padding(
          padding: EdgeInsets.only(top: sections.isEmpty ? 4 : 12, bottom: 6),
          child: Row(
            children: [
              Icon(entry.key.icon, size: 14, color: context.pal.sub),
              const SizedBox(width: 5),
              Text(
                entry.key.label,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: context.pal.text),
              ),
              const SizedBox(width: 4),
              Text(
                '${entry.value.length}',
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: context.pal.sub),
              ),
            ],
          ),
        ),
      );
      sections.add(
        LayoutBuilder(
          builder: (context, constraints) {
            final tileWidth = (constraints.maxWidth - 8) / 2;
            return Wrap(
              spacing: 8,
              runSpacing: 8,
              children: entry.value
                  .map((idx) => SizedBox(
                        width: tileWidth,
                        child: _buildCamTile(cams, idx, selected: idx == selectedIndex, theme: theme),
                      ))
                  .toList(),
            );
          },
        ),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: sections);
  }

  Widget _buildCamTile(List<LiveWebcamItem> cams, int idx, {required bool selected, required Color theme}) {
    final cam = cams[idx];
    final watching = selected && (_isPlaying || _isLoading);
    return Material(
      color: selected ? context.pal.soft : context.pal.card,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        key: ValueKey('webcam_chip_${cam.id}'),
        borderRadius: BorderRadius.circular(12),
        onTap: () => _selectCam(cams, idx),
        child: Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: selected ? theme : context.pal.line, width: selected ? 1.3 : 1),
          ),
          child: Row(
            children: [
              Icon(
                watching ? Icons.videocam_rounded : Icons.play_circle_outline_rounded,
                size: 18,
                color: selected ? theme : context.pal.sub,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  cam.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.2,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    color: context.pal.text,
                  ),
                ),
              ),
              if (watching) ...[
                const SizedBox(width: 4),
                Container(
                  width: 7,
                  height: 7,
                  decoration: const BoxDecoration(color: Colors.redAccent, shape: BoxShape.circle),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCamRow(List<LiveWebcamItem> cams, int idx, {required bool selected, required Color theme}) {
    final cam = cams[idx];
    final watching = selected && (_isPlaying || _isLoading);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: selected ? context.pal.soft : context.pal.card,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          key: ValueKey('webcam_chip_${cam.id}'),
          borderRadius: BorderRadius.circular(12),
          onTap: () => _selectCam(cams, idx),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: selected ? theme : context.pal.line, width: selected ? 1.3 : 1),
            ),
            child: Row(
              children: [
                Icon(
                  watching ? Icons.videocam_rounded : Icons.videocam_outlined,
                  size: 17,
                  color: selected ? theme : context.pal.sub,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    cam.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                      color: context.pal.text,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                if (watching)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                    decoration: BoxDecoration(
                      color: theme,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '시청 중',
                      style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: context.pal.on),
                    ),
                  )
                else
                  Icon(
                    selected ? Icons.play_circle_fill_rounded : Icons.play_circle_outline_rounded,
                    size: 20,
                    color: selected ? theme : context.pal.sub,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPlayerBody(LiveWebcamItem cam) {
    // 1. 로딩 중
    if (_isLoading) {
      return Stack(
        fit: StackFit.expand,
        children: [
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(
                  width: 28,
                  height: 28,
                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
                ),
                const SizedBox(height: 10),
                Text(
                  '${cam.name} 실시간 영상 연결 중...',
                  style: const TextStyle(color: Colors.white70, fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
          Positioned(
            top: 8,
            right: 8,
            child: IconButton(
              onPressed: _stopAndDisposePlayer,
              icon: const Icon(Icons.close_rounded, color: Colors.white70, size: 20),
              tooltip: '취소',
            ),
          ),
        ],
      );
    }

    // 2. 재생 중 (HLS 또는 YouTube)
    if (_isPlaying) {
      return Stack(
        fit: StackFit.expand,
        children: [
          if (_videoController != null && _videoController!.value.isInitialized)
            FittedBox(
              fit: BoxFit.cover,
              clipBehavior: Clip.hardEdge,
              child: SizedBox(
                width: _videoController!.value.size.width > 0 ? _videoController!.value.size.width : 1280,
                height: _videoController!.value.size.height > 0 ? _videoController!.value.size.height : 720,
                child: VideoPlayer(_videoController!),
              ),
            )
          else if (_webViewController != null)
            WebViewWidget(controller: _webViewController!),

          // 상단 라이브 오버레이 바
          Positioned(
            top: 8,
            left: 10,
            right: 10,
            child: Row(
              children: [
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.fiber_manual_record, color: Colors.redAccent, size: 9),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            cam.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3.5),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${_remainingSeconds}s',
                    style: const TextStyle(color: Colors.white70, fontSize: 10.5, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          ),

          // 하단 컨트롤 오버레이
          Positioned(
            bottom: 8,
            right: 8,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_videoController != null)
                  _overlayIconButton(
                    icon: _isMuted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                    tooltip: _isMuted ? '소리 켜기' : '음소거',
                    onTap: _toggleMute,
                  ),
                const SizedBox(width: 6),
                _overlayIconButton(
                  icon: Icons.fullscreen_rounded,
                  tooltip: '전체화면',
                  onTap: () => _openFullScreen(cam),
                ),
                const SizedBox(width: 6),
                _overlayIconButton(
                  icon: Icons.stop_rounded,
                  tooltip: '정지',
                  onTap: _stopAndDisposePlayer,
                ),
              ],
            ),
          ),
        ],
      );
    }

    // 3. 오류 상태
    if (_errorMessage != null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.videocam_off_rounded, color: Colors.white60, size: 30),
            const SizedBox(height: 8),
            Text(
              _errorMessage!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70, fontSize: 12.5),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.center,
              children: [
                ElevatedButton.icon(
                  onPressed: () => _playCam(cam),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: widget.resort.themeColor,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  icon: const Icon(Icons.refresh_rounded, size: 15),
                  label: const Text('다시 시도', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                ),
                OutlinedButton.icon(
                  onPressed: widget.onOpenOfficialPage,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white38),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  icon: const Icon(Icons.open_in_new_rounded, size: 14),
                  label: const Text('공식 웹 열기', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
          ],
        ),
      );
    }

    // 4. 대기 / 45초 절전 일시정지 상태
    return InkWell(
      key: const ValueKey('webcam_play_trigger'),
      onTap: () => _playCam(cam),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: const [
                  Color(0xFF0F1012),
                  Color(0xFF1E2228),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
          ),
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 54,
                  height: 54,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.94),
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.3),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Icon(
                    Icons.play_arrow_rounded,
                    color: const Color(0xFF0F1012),
                    size: 34,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  _isAutoPaused ? '데이터 절약을 위해 일시정지됨 · 탭하여 계속 보기' : '${cam.name} 실시간 영상 재생',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 3),
                Text(
                  cam.isVivaldiWesp
                      ? '비발디 공식 WESP 실시간 스트리밍'
                      : (cam.isOfficialPage
                          ? '화면이 뜨면 가운데 재생 버튼을 한 번 더 눌러주세요'
                          : (cam.isYouTube ? 'YouTube Live 인앱 재생' : '공식 HLS 실시간 스트리밍')),
                  style: const TextStyle(color: Colors.white70, fontSize: 11),
                ),
              ],
            ),
          ),
          Positioned(
            top: 10,
            left: 10,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.videocam_rounded, color: Colors.redAccent, size: 13),
                  const SizedBox(width: 4),
                  Text(
                    widget.resort.shortName,
                    style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _overlayIconButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.black.withValues(alpha: 0.65),
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Tooltip(
          message: tooltip,
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Icon(icon, color: Colors.white, size: 18),
          ),
        ),
      ),
    );
  }

  Widget _buildOfficialLinkFallbackCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.pal.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.pal.line),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: context.pal.soft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.videocam_rounded, color: context.pal.acct, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${widget.resort.shortName} 공식 실시간 웹캠',
                      style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '리조트 공식 웹캠 뷰어로 슬로프 현장 영상을 확인합니다.',
                      style: TextStyle(fontSize: 11.5, color: context.pal.sub),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: context.pal.acc,
                foregroundColor: context.pal.on,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: widget.onOpenOfficialPage,
              icon: const Icon(Icons.open_in_new_rounded, size: 16),
              label: Text(
                '${widget.resort.shortName} 공식 웹캠 바로가기',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 🖥️ 전체화면 인앱 웹캠 뷰어
class WebcamFullScreenPlayer extends StatefulWidget {
  final String resortName;
  final LiveWebcamItem cam;
  final VoidCallback onOpenOfficialPage;

  const WebcamFullScreenPlayer({
    super.key,
    required this.resortName,
    required this.cam,
    required this.onOpenOfficialPage,
  });

  @override
  State<WebcamFullScreenPlayer> createState() => _WebcamFullScreenPlayerState();
}

class _WebcamFullScreenPlayerState extends State<WebcamFullScreenPlayer> {
  VideoPlayerController? _videoController;
  WebViewController? _webViewController;
  bool _isLoading = true;
  bool _isMuted = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_initPlayer());
  }

  @override
  void dispose() {
    unawaited(_videoController?.dispose());
    final oldWeb = _webViewController;
    _webViewController = null;
    if (oldWeb != null) {
      unawaited(oldWeb.loadHtmlString('<html><body style="background:#000000"></body></html>'));
    }
    super.dispose();
  }

  Future<void> _initPlayer() async {
    try {
      if (widget.cam.isVivaldiWesp) {
        final ctrl = createWebcamWebViewController(background: const Color(0xFF0F1012))
          ..loadHtmlString(
            WebcamLiveService.buildVivaldiWespHtml(widget.cam),
            baseUrl: 'https://www.sonohotelsresorts.com',
          );
        if (!mounted) return;
        setState(() {
          _webViewController = ctrl;
          _isLoading = false;
        });
        return;
      }

      if (widget.cam.isOfficialPage) {
        setState(() {
          _webViewController = createOfficialPageWebViewController(widget.cam);
          _isLoading = false;
        });
        return;
      }

      final url = await WebcamLiveService.instance.resolvePlayableUrl(widget.cam);
      if (!mounted) return;
      if (url == null || url.isEmpty) {
        setState(() {
          _isLoading = false;
          _error = '실시간 스트림 주소를 불러올 수 없습니다.';
        });
        return;
      }

      if (widget.cam.isYouTube) {
        final ctrl = createYouTubeWebViewController(widget.cam, url);
        if (!mounted) return;
        setState(() {
          _webViewController = ctrl;
          _isLoading = false;
        });
        return;
      }

      final ctrl = VideoPlayerController.networkUrl(
        Uri.parse(url),
        formatHint: VideoFormat.hls,
        httpHeaders: const {
          'User-Agent': 'Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X)',
        },
      );
      try {
        await ctrl.initialize().timeout(const Duration(seconds: 12));
      } catch (e) {
        unawaited(ctrl.dispose());
        if (!url.contains('.m3u8')) rethrow;
        // 🔁 기본 플레이어가 거부한 HLS는 hls.js WebView 플레이어로 자동 전환
        final webCtrl = await createHlsWebFallbackController(url);
        if (!mounted) return;
        setState(() {
          _webViewController = webCtrl;
          _isLoading = false;
        });
        return;
      }
      if (!mounted) {
        unawaited(ctrl.dispose());
        return;
      }
      await ctrl.setVolume(_isMuted ? 0.0 : 1.0);
      await ctrl.play();
      setState(() {
        _videoController = ctrl;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = '현재 웹캠 송출이 일시 중단되었습니다.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(
          '${widget.resortName} · ${widget.cam.name}',
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.white),
        ),
        actions: [
          if (_videoController != null)
            IconButton(
              icon: Icon(_isMuted ? Icons.volume_off_rounded : Icons.volume_up_rounded),
              onPressed: () {
                setState(() => _isMuted = !_isMuted);
                _videoController?.setVolume(_isMuted ? 0.0 : 1.0);
              },
            ),
          IconButton(
            icon: const Icon(Icons.open_in_new_rounded),
            tooltip: '공식 웹캠 열기',
            onPressed: widget.onOpenOfficialPage,
          ),
        ],
      ),
      body: Center(
        child: _isLoading
            ? const CircularProgressIndicator(color: Colors.white)
            : _error != null
                ? Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.videocam_off_rounded, color: Colors.white54, size: 42),
                        const SizedBox(height: 12),
                        Text(_error!, style: const TextStyle(color: Colors.white70)),
                      ],
                    ),
                  )
                : _videoController != null && _videoController!.value.isInitialized
                    ? InteractiveViewer(
                        minScale: 1.0,
                        maxScale: 4.0,
                        child: AspectRatio(
                          aspectRatio: _videoController!.value.aspectRatio,
                          child: VideoPlayer(_videoController!),
                        ),
                      )
                    : _webViewController != null
                        ? AspectRatio(
                            aspectRatio: 16 / 9,
                            child: WebViewWidget(controller: _webViewController!),
                          )
                        : const SizedBox.shrink(),
      ),
    );
  }
}
