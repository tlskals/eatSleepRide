import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import '../core/theme/app_theme.dart';
import '../services/media_save_service.dart';

/// 📎 대화방 말풍선 안의 사진/동영상 미리보기
/// - 사진: 탭하면 전체화면(핀치 줌) 뷰어
/// - 동영상: 데이터 절약을 위해 말풍선에서는 재생하지 않고, 탭하면 전체화면 플레이어에서 스트리밍
class ChatMediaBubbleContent extends StatelessWidget {
  final String mediaUrl;
  final bool isVideo;
  final double maxWidth;

  const ChatMediaBubbleContent({
    super.key,
    required this.mediaUrl,
    required this.isVideo,
    this.maxWidth = 220,
  });

  void _open(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => isVideo
            ? ChatVideoViewerScreen(videoUrl: mediaUrl)
            : ChatImageViewerScreen(imageUrl: mediaUrl),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final width = maxWidth;
    return GestureDetector(
      key: ValueKey('chat_media_$mediaUrl'),
      onTap: () => _open(context),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: isVideo
            ? Container(
                width: width,
                height: width * 0.62,
                color: const Color(0xFF0F172A),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Icon(Icons.movie_outlined, size: 42, color: Colors.white.withValues(alpha: 0.18)),
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.92),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(Icons.play_arrow_rounded, size: 30, color: context.pal.text),
                    ),
                    Positioned(
                      left: 8,
                      bottom: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.55),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text(
                          '동영상',
                          style: TextStyle(fontSize: 10.5, color: Colors.white, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ],
                ),
              )
            : ConstrainedBox(
                constraints: BoxConstraints(maxWidth: width, maxHeight: width * 1.4, minWidth: 80, minHeight: 80),
                child: Image.network(
                  mediaUrl,
                  fit: BoxFit.cover,
                  loadingBuilder: (context, child, progress) {
                    if (progress == null) return child;
                    return Container(
                      width: width,
                      height: width * 0.75,
                      color: context.pal.card2,
                      alignment: Alignment.center,
                      child: const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)),
                    );
                  },
                  errorBuilder: (context, error, stack) => Container(
                    width: width,
                    height: width * 0.6,
                    color: context.pal.card2,
                    alignment: Alignment.center,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.broken_image_outlined, color: context.pal.sub),
                        const SizedBox(height: 4),
                        Text('사진을 불러오지 못했어요', style: TextStyle(fontSize: 11, color: context.pal.sub)),
                      ],
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}

/// 🖼️ 대화방 사진 전체화면 뷰어 (핀치 줌)
class ChatImageViewerScreen extends StatelessWidget {
  final String imageUrl;

  const ChatImageViewerScreen({super.key, required this.imageUrl});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [ChatMediaSaveButton(mediaUrl: imageUrl, isVideo: false)],
      ),
      body: Center(
        child: InteractiveViewer(
          minScale: 1,
          maxScale: 4,
          child: Image.network(
            imageUrl,
            fit: BoxFit.contain,
            errorBuilder: (context, error, stack) => const Text(
              '사진을 불러오지 못했어요',
              style: TextStyle(color: Colors.white70),
            ),
          ),
        ),
      ),
    );
  }
}

/// 🎬 대화방 동영상 전체화면 플레이어
class ChatVideoViewerScreen extends StatefulWidget {
  final String videoUrl;

  const ChatVideoViewerScreen({super.key, required this.videoUrl});

  @override
  State<ChatVideoViewerScreen> createState() => _ChatVideoViewerScreenState();
}

class _ChatVideoViewerScreenState extends State<ChatVideoViewerScreen> {
  late final VideoPlayerController _controller;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.networkUrl(Uri.parse(widget.videoUrl))
      ..addListener(_onTick);
    _controller.initialize().then((_) {
      if (!mounted) return;
      setState(() {});
      _controller.play();
    }).catchError((Object e) {
      if (mounted) setState(() => _failed = true);
    });
  }

  void _onTick() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _controller.removeListener(_onTick);
    _controller.dispose();
    super.dispose();
  }

  String _fmt(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final ready = _controller.value.isInitialized;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [ChatMediaSaveButton(mediaUrl: widget.videoUrl, isVideo: true)],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: _failed
                    ? const Text('동영상을 재생할 수 없어요', style: TextStyle(color: Colors.white70))
                    : (!ready
                        ? const CircularProgressIndicator(color: Colors.white)
                        : GestureDetector(
                            onTap: () {
                              _controller.value.isPlaying ? _controller.pause() : _controller.play();
                            },
                            child: AspectRatio(
                              aspectRatio: _controller.value.aspectRatio,
                              child: VideoPlayer(_controller),
                            ),
                          )),
              ),
            ),
            if (ready && !_failed)
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 16, 12),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () {
                        _controller.value.isPlaying ? _controller.pause() : _controller.play();
                      },
                      icon: Icon(
                        _controller.value.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                        color: Colors.white,
                      ),
                    ),
                    Expanded(
                      child: VideoProgressIndicator(
                        _controller,
                        allowScrubbing: true,
                        colors: const VideoProgressColors(
                          playedColor: Colors.white,
                          bufferedColor: Colors.white38,
                          backgroundColor: Colors.white12,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      '${_fmt(_controller.value.position)} / ${_fmt(_controller.value.duration)}',
                      style: const TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// 💾 전체화면 뷰어 오른쪽 위 저장 버튼 (받는 동안 진행률 표시, 중복 탭 방지)
class ChatMediaSaveButton extends StatefulWidget {
  final String mediaUrl;
  final bool isVideo;

  const ChatMediaSaveButton({super.key, required this.mediaUrl, required this.isVideo});

  @override
  State<ChatMediaSaveButton> createState() => _ChatMediaSaveButtonState();
}

class _ChatMediaSaveButtonState extends State<ChatMediaSaveButton> {
  bool _saving = false;
  double? _progress;

  Future<void> _save() async {
    if (_saving) return;
    // 저장 중 화면을 닫아도 결과를 알려줄 수 있도록 미리 보관
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _saving = true;
      _progress = null;
    });

    String message;
    try {
      await MediaSaveService.save(
        url: widget.mediaUrl,
        isVideo: widget.isVideo,
        onProgress: (p) {
          // 1% 단위로만 다시 그림
          if (mounted && (_progress == null || p - _progress! >= 0.01 || p >= 1)) {
            setState(() => _progress = p);
          }
        },
      );
      message = widget.isVideo ? '동영상을 사진첩에 저장했어요.' : '사진을 사진첩에 저장했어요.';
    } on MediaSaveAccessDenied {
      message = '사진첩 권한이 없어 저장하지 못했어요. 휴대폰 설정에서 같이타요의 사진 권한을 켜 주세요.';
    } catch (e) {
      debugPrint('ChatMediaSaveButton error: $e');
      message = '저장하지 못했어요. 인터넷 연결과 저장 공간을 확인해 주세요.';
    }

    if (mounted) setState(() => _saving = false);
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    if (_saving) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Center(
          child: SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(value: _progress, strokeWidth: 2.5, color: Colors.white),
          ),
        ),
      );
    }
    return IconButton(
      tooltip: '사진첩에 저장',
      onPressed: _save,
      icon: const Icon(Icons.download_rounded),
    );
  }
}
