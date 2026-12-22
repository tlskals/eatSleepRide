import 'dart:io';

import 'package:gal/gal.dart';
import 'package:http/http.dart' as http;

/// 💾 대화방 사진·동영상을 휴대폰 사진첩에 저장
class MediaSaveService {
  const MediaSaveService._();

  static const Map<String, String> _extensionByMime = {
    'video/mp4': 'mp4',
    'video/quicktime': 'mov',
    'image/jpeg': 'jpg',
    'image/png': 'png',
    'image/heic': 'heic',
    'image/webp': 'webp',
    'image/gif': 'gif',
  };

  /// 저장할 파일 확장자: 서버가 알려준 형식 우선, 없으면 URL의 파일명, 그래도 없으면 기본값
  static String fileExtension({required String url, required bool isVideo, String? contentType}) {
    final mime = (contentType ?? '').split(';').first.trim().toLowerCase();
    final byMime = _extensionByMime[mime];
    if (byMime != null) return byMime;
    final segments = Uri.tryParse(url)?.pathSegments ?? const <String>[];
    final match = RegExp(r'\.([A-Za-z0-9]{2,5})$').firstMatch(segments.isEmpty ? '' : segments.last);
    return match?.group(1)?.toLowerCase() ?? (isVideo ? 'mp4' : 'jpg');
  }

  /// 내려받아 사진첩에 저장. [onProgress]는 0~1 (전체 크기를 모르면 호출되지 않음)
  static Future<void> save({
    required String url,
    required bool isVideo,
    void Function(double progress)? onProgress,
  }) async {
    // 큰 파일을 받은 뒤에 거절되지 않도록 권한부터 확인
    if (!await Gal.requestPermission()) {
      throw const MediaSaveAccessDenied();
    }

    final client = http.Client();
    Directory? tempDir;
    try {
      final response = await client.send(http.Request('GET', Uri.parse(url))).timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) {
        throw HttpException('status ${response.statusCode}');
      }

      tempDir = await Directory.systemTemp.createTemp('chat_media_');
      final ext = fileExtension(url: url, isVideo: isVideo, contentType: response.headers['content-type']);
      final file = File('${tempDir.path}/eatsleepride_${DateTime.now().millisecondsSinceEpoch}.$ext');

      final total = response.contentLength ?? 0;
      var received = 0;
      final sink = file.openWrite();
      try {
        // 영상 전체를 메모리에 올리지 않고 받는 대로 파일에 기록 (30초간 멈추면 실패 처리)
        await for (final chunk in response.stream.timeout(const Duration(seconds: 30))) {
          sink.add(chunk);
          received += chunk.length;
          if (total > 0) onProgress?.call((received / total).clamp(0.0, 1.0));
        }
      } finally {
        await sink.close();
      }

      if (isVideo) {
        await Gal.putVideo(file.path);
      } else {
        await Gal.putImage(file.path);
      }
    } on GalException catch (e) {
      if (e.type == GalExceptionType.permissionDenied) throw const MediaSaveAccessDenied();
      rethrow;
    } finally {
      client.close();
      try {
        await tempDir?.delete(recursive: true);
      } catch (_) {}
    }
  }
}

class MediaSaveAccessDenied implements Exception {
  const MediaSaveAccessDenied();
}
