import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show IconData, Icons;
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

/// 📹 개별 공식 실시간 웹캠 항목
class LiveWebcamItem {
  final String id;
  final String name;
  final String type; // 'hls' | 'hls_dynamic' | 'youtube' | 'vivaldi_wesp' | 'official_page'
  final String url;
  final String resolveUrl;
  final String videoId;
  final int channel;
  final String serial;
  final String wespText;

  const LiveWebcamItem({
    required this.id,
    required this.name,
    required this.type,
    this.url = '',
    this.resolveUrl = '',
    this.videoId = '',
    this.channel = 0,
    this.serial = '',
    this.wespText = '',
  });

  bool get isHls => type == 'hls' || type == 'hls_dynamic';
  bool get isYouTube => type == 'youtube';

  /// 스트림을 따로 열 수 없어 리조트 공식 웹캠 페이지를 앱 안에서 그대로 여는 카메라 ([channel]번째 화면만 크게)
  bool get isOfficialPage => type == 'official_page' && url.isNotEmpty;
  bool get isVivaldiWesp => type == 'vivaldi_wesp' && channel > 0 && serial.isNotEmpty && wespText.isNotEmpty;

  factory LiveWebcamItem.fromJson(Map<String, dynamic> json) {
    return LiveWebcamItem(
      id: (json['id'] ?? '').toString().trim(),
      name: (json['name'] ?? '').toString().trim(),
      type: (json['type'] ?? 'hls').toString().trim(),
      url: (json['url'] ?? '').toString().trim(),
      resolveUrl: (json['resolveUrl'] ?? '').toString().trim(),
      videoId: (json['videoId'] ?? '').toString().trim(),
      channel: (json['channel'] as num?)?.toInt() ?? 0,
      serial: (json['serial'] ?? '').toString().trim(),
      wespText: (json['wespText'] ?? '').toString().trim(),
    );
  }
}

/// 🗂️ 웹캠 구역 분류 (카메라 이름 기반)
/// - 슬로프: 이름에 '슬로프/코스'가 있거나 다른 구역 키워드가 없는 카메라 (대부분 슬로프명으로 명명됨)
/// - 베이스·정상: 정상·베이스·광장·하우스·휴게소 등 거점 시설
/// - 진입로·주변: 진입로·도로·주차장 등 이동 경로와 리조트 주변 시설
enum WebcamZone { slope, baseSummit, around }

extension WebcamZoneLabel on WebcamZone {
  String get label {
    switch (this) {
      case WebcamZone.slope:
        return '슬로프';
      case WebcamZone.baseSummit:
        return '베이스·정상';
      case WebcamZone.around:
        return '진입로·주변';
    }
  }

  IconData get icon {
    switch (this) {
      case WebcamZone.slope:
        return Icons.downhill_skiing_rounded;
      case WebcamZone.baseSummit:
        return Icons.landscape_rounded;
      case WebcamZone.around:
        return Icons.directions_car_filled_rounded;
    }
  }
}

WebcamZone classifyWebcamZone(String camName) {
  final n = camName.replaceAll(' ', '');
  if (n.contains('슬로프') || n.contains('코스')) return WebcamZone.slope;
  const aroundKeys = ['진입로', '도로', '주차', '입구', '톨게이트', '스카이워크', '숲길', '마을', '호수', '워터', '눈썰매', '골프'];
  if (aroundKeys.any(n.contains)) return WebcamZone.around;
  const baseKeys = [
    '정상', '베이스', '광장', '하우스', '휴게소', '센터', '플라자', '콘도', '호텔', '곤돌라', '매표', '전경',
    '빌리지', '몽블랑', '불새마루', '하이원탑',
  ];
  if (baseKeys.any(n.contains)) return WebcamZone.baseSummit;
  return WebcamZone.slope;
}

/// 구역 순서(슬로프 → 베이스·정상 → 진입로·주변)대로 카메라 인덱스를 묶음 (원본 순서 유지)
Map<WebcamZone, List<int>> groupWebcamIndexesByZone(List<LiveWebcamItem> cams) {
  final grouped = <WebcamZone, List<int>>{
    for (final z in WebcamZone.values) z: <int>[],
  };
  for (var i = 0; i < cams.length; i++) {
    grouped[classifyWebcamZone(cams[i].name)]!.add(i);
  }
  grouped.removeWhere((_, v) => v.isEmpty);
  return grouped;
}

/// 🏔️ 스키장별 웹캠 묶음
class ResortWebcamsData {
  final String resortId;
  final String status;
  final List<LiveWebcamItem> cams;

  const ResortWebcamsData({
    required this.resortId,
    required this.status,
    required this.cams,
  });

  bool get hasCams => status == 'ok' && cams.isNotEmpty;

  factory ResortWebcamsData.fromJson(String resortId, Map<String, dynamic> json) {
    final rawCams = (json['cams'] as List<dynamic>?) ?? const [];
    final parsed = rawCams
        .whereType<Map<String, dynamic>>()
        .map(LiveWebcamItem.fromJson)
        .where((c) => c.name.isNotEmpty && (c.url.isNotEmpty || c.resolveUrl.isNotEmpty || c.isVivaldiWesp))
        .toList();

    return ResortWebcamsData(
      resortId: resortId,
      status: (json['status'] ?? 'error').toString(),
      cams: parsed,
    );
  }
}

const String _edenvalleyWebcamPage = 'https://golf.edenvalley.co.kr/Customer/webcam.asp';

/// 공식 페이지로 여는 웹캠. 수집 JSON 에 넣으면 이 방식을 모르는 예전 앱에서 재생 오류가 나므로 앱에만 둠
/// (JSON 에 같은 스키장의 카메라가 생기면 그쪽을 우선)
const Map<String, List<LiveWebcamItem>> kOfficialPageCams = {
  'edenvalley': [
    LiveWebcamItem(id: 'ev_1', name: '베이스 (캠 1)', type: 'official_page', url: _edenvalleyWebcamPage, channel: 1),
    LiveWebcamItem(id: 'ev_2', name: '슬로프 (캠 2)', type: 'official_page', url: _edenvalleyWebcamPage, channel: 2),
  ],
};

/// 📡 전국 스키장 공식 웹캠 스냅샷
class WebcamLiveSnapshot {
  final DateTime? updatedAt;
  final Map<String, ResortWebcamsData> resorts;

  const WebcamLiveSnapshot({
    this.updatedAt,
    required this.resorts,
  });

  factory WebcamLiveSnapshot.fromJson(Map<String, dynamic> json) {
    DateTime? parsedTime;
    final rawTime = json['updatedAt']?.toString();
    if (rawTime != null && rawTime.isNotEmpty) {
      parsedTime = DateTime.tryParse(rawTime)?.toLocal();
    }

    final map = <String, ResortWebcamsData>{};
    final rawResorts = json['resorts'];
    if (rawResorts is Map<String, dynamic>) {
      rawResorts.forEach((key, value) {
        if (value is Map<String, dynamic>) {
          map[key] = ResortWebcamsData.fromJson(key, value);
        }
      });
    }

    kOfficialPageCams.forEach((id, cams) {
      if (map[id]?.hasCams != true) map[id] = ResortWebcamsData(resortId: id, status: 'ok', cams: cams);
    });

    return WebcamLiveSnapshot(updatedAt: parsedTime, resorts: map);
  }
}

/// 🚀 0원($0) 원격 JSON 기반 인앱 실시간 웹캠 서비스 (10분 캐시 + 번들 Fallback + 동적 토큰 리졸버)
class WebcamLiveService {
  static final WebcamLiveService _instance = WebcamLiveService._internal();
  factory WebcamLiveService() => _instance;
  WebcamLiveService._internal();

  static WebcamLiveService get instance => _instance;

  static const String defaultFeedUrl =
      'https://raw.githubusercontent.com/tlskals/eatSleepRide/main/docs/live_webcams.json';

  static const Duration _cacheTtl = Duration(minutes: 10);

  final ValueNotifier<WebcamLiveSnapshot?> snapshotNotifier = ValueNotifier<WebcamLiveSnapshot?>(null);

  DateTime? _lastFetchedAt;
  Future<WebcamLiveSnapshot?>? _inFlight;

  void setSnapshotForTest(WebcamLiveSnapshot? snapshot) {
    snapshotNotifier.value = snapshot;
    _lastFetchedAt = snapshot != null ? DateTime.now() : null;
  }

  List<LiveWebcamItem> getCamsForResort(String resortId) {
    return snapshotNotifier.value?.resorts[resortId]?.cams ?? const [];
  }

  Future<WebcamLiveSnapshot?> fetchLiveWebcams({
    bool forceRefresh = false,
    String feedUrl = defaultFeedUrl,
  }) async {
    final now = DateTime.now();
    if (!forceRefresh &&
        snapshotNotifier.value != null &&
        _lastFetchedAt != null &&
        now.difference(_lastFetchedAt!) < _cacheTtl) {
      return snapshotNotifier.value;
    }

    if (!forceRefresh && _inFlight != null) {
      return _inFlight;
    }

    final future = _doFetch(feedUrl);
    _inFlight = future;
    try {
      return await future;
    } finally {
      if (_inFlight == future) {
        _inFlight = null;
      }
    }
  }

  Future<WebcamLiveSnapshot?> _doFetch(String feedUrl) async {
    try {
      final resp = await http.get(
        Uri.parse(feedUrl),
        headers: const {'Accept': 'application/json', 'Cache-Control': 'no-cache'},
      ).timeout(const Duration(seconds: 5));

      if (resp.statusCode == 200) {
        final decoded = jsonDecode(utf8.decode(resp.bodyBytes));
        if (decoded is Map<String, dynamic>) {
          final remote = WebcamLiveSnapshot.fromJson(decoded);
          final snapshot = await _fillMissingFromBundle(remote);
          snapshotNotifier.value = snapshot;
          _lastFetchedAt = DateTime.now();
          return snapshot;
        }
      }
    } catch (e) {
      debugPrint('📹 [WebcamLiveService] remote fetch failed: $e');
    }

    // 🛡️ 원격 JSON 미배포/오프라인 시 번들된 docs/live_webcams.json 즉시 Fallback
    if (snapshotNotifier.value == null) {
      try {
        final raw = await rootBundle.loadString('docs/live_webcams.json');
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          final snapshot = WebcamLiveSnapshot.fromJson(decoded);
          snapshotNotifier.value = snapshot;
          _lastFetchedAt = DateTime.now();
          return snapshot;
        }
      } catch (e) {
        debugPrint('📹 [WebcamLiveService] bundled fallback skipped: $e');
      }
    }
    return snapshotNotifier.value;
  }

  WebcamLiveSnapshot? _bundledSnapshot;

  /// 원격 JSON에 카메라가 없는 스키장(새로 추가된 리조트 등)은 앱에 번들된 목록으로 보완
  Future<WebcamLiveSnapshot> _fillMissingFromBundle(WebcamLiveSnapshot remote) async {
    try {
      if (_bundledSnapshot == null) {
        final decoded = jsonDecode(await rootBundle.loadString('docs/live_webcams.json'));
        if (decoded is Map<String, dynamic>) {
          _bundledSnapshot = WebcamLiveSnapshot.fromJson(decoded);
        }
      }
    } catch (e) {
      debugPrint('📹 [WebcamLiveService] bundled merge skipped: $e');
    }
    final bundled = _bundledSnapshot;
    if (bundled == null) return remote;
    final merged = Map<String, ResortWebcamsData>.from(remote.resorts);
    var changed = false;
    bundled.resorts.forEach((id, data) {
      final remoteCams = merged[id]?.cams ?? const <LiveWebcamItem>[];
      if (remoteCams.isEmpty && data.cams.isNotEmpty) {
        merged[id] = data;
        changed = true;
      }
    });
    return changed ? WebcamLiveSnapshot(updatedAt: remote.updatedAt, resorts: merged) : remote;
  }

  /// 🔑 재생 직전 동적 토큰 HLS URL 실시간 추출 (예: 무주덕유산 1시간 만료 토큰)
  Future<String?> resolvePlayableUrl(LiveWebcamItem cam) async {
    if (cam.type == 'hls' || cam.type == 'youtube') {
      return cam.url.isNotEmpty ? cam.url : null;
    }
    if (cam.type == 'hls_dynamic' && cam.resolveUrl.isNotEmpty) {
      try {
        final resp = await http.get(
          Uri.parse(cam.resolveUrl),
          headers: const {'User-Agent': 'Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X)'},
        ).timeout(const Duration(seconds: 6));
        if (resp.statusCode == 200) {
          final body = utf8.decode(resp.bodyBytes, allowMalformed: true);
          return extractM3u8FromHtml(body);
        }
      } catch (e) {
        debugPrint('📹 [WebcamLiveService] dynamic resolve failed: $e');
      }
    }
    return null;
  }

  /// HTML 응답에서 첫 번째 `.m3u8` 스트림 URL 추출 (순수 함수 — 단위 테스트 가능)
  static String? extractM3u8FromHtml(String html) {
    final match = RegExp(r'''https?://[^\s'"<>]+\.m3u8[^\s'"<>]*''').firstMatch(html);
    return match?.group(0);
  }

  /// 공식 웹캠 페이지에서 [index]번째 카메라만 화면에 꽉 차게 보이도록 하는 스크립트
  /// (페이지 구조가 바뀌어 못 찾으면 아무것도 하지 않아 원래 페이지가 그대로 보임)
  static String buildOfficialPageFocusJs(int index) => '''
(function () {
  var wraps = document.querySelectorAll('.cam-iframe-wrap');
  var wrap = wraps[${index - 1}];
  if (!wrap || wrap.dataset.appFocused) return;
  wrap.dataset.appFocused = '1';
  if (!document.querySelector('meta[name=viewport]')) {
    var m = document.createElement('meta');
    m.name = 'viewport';
    m.content = 'width=device-width,initial-scale=1';
    document.head.appendChild(m);
  }
  wraps.forEach(function (w) {
    if (w !== wrap) { var f = w.querySelector('iframe'); if (f) f.remove(); }
  });
  for (var p = wrap.parentElement; p && p !== document.body; p = p.parentElement) {
    p.style.transform = 'none';
    p.style.transition = 'none';
  }
  document.documentElement.style.overflow = 'hidden';
  document.body.style.background = '#000';
  wrap.style.cssText = 'position:fixed;left:0;top:0;width:100vw;height:100vh;padding:0;z-index:9999;background:#000';
})();
''';

  /// 🎬 비발디파크 공식 WESP SDK 인앱 WebView HTML 생성
  static String buildVivaldiWespHtml(LiveWebcamItem cam) {
    final safeSerial = jsonEncode(cam.serial);
    final safeText = jsonEncode(cam.wespText);
    final chn = cam.channel;
    return '''
<!doctype html>
<html>
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no" />
  <style>
    * { box-sizing: border-box; }
    html, body, #video-viewport {
      margin: 0;
      padding: 0;
      width: 100%;
      height: 100%;
      background: #0F172A;
      overflow: hidden;
    }
    #video-viewport canvas,
    #video-viewport video,
    #video-viewport img {
      width: 100% !important;
      height: 100% !important;
      object-fit: cover !important;
      display: block;
    }
    #cam-status {
      position: fixed; inset: 0; z-index: 10;
      display: flex; align-items: center; justify-content: center;
      padding: 0 24px; text-align: center; line-height: 1.5;
      color: #CBD5E1; background: #0F172A;
      font: 14px -apple-system, Roboto, sans-serif;
      pointer-events: none;
    }
  </style>
  <script>
    // 📱 아이폰 WebKit에는 MediaSource가 없고 ManagedMediaSource(iOS 17.1+)만 있어 SDK 영상 재생이 오류로 멈춤 → 이름을 연결
    var NEEDS_NEWER_IOS = false;
    if (!window.MediaSource) {
      if (window.ManagedMediaSource) { window.MediaSource = window.ManagedMediaSource; }
      else { NEEDS_NEWER_IOS = true; }
    }
    // 영상 연결 직전에 전체화면 전환·원격재생을 막아야 웹뷰 안에서 재생됨
    (function() {
      var original = URL.createObjectURL;
      URL.createObjectURL = function(obj) {
        if (window.MediaSource && obj instanceof window.MediaSource) {
          var vids = document.querySelectorAll('video');
          for (var i = 0; i < vids.length; i++) {
            vids[i].disableRemotePlayback = true;
            vids[i].muted = true;
            vids[i].playsInline = true;
            vids[i].setAttribute('webkit-playsinline', '');
          }
        }
        return original.call(URL, obj);
      };
    })();
  </script>
  <script src="https://www.sonohotelsresorts.com/wespJSSDKEncV4.min.js"></script>
</head>
<body>
  <div id="video-viewport"></div>
  <div id="cam-status">실시간 영상 연결 중...</div>
  <script>
    (function() {
      var ctrl = null;
      var retries = 0;
      // SDK는 아이폰에서 항상 사진(JPEG) 방식을 고르지만, XU 장비(전경·테크노·정상)는 사진을 보내지 않아
      // 처음부터 영상 방식으로 연결. 다른 장비도 4초간 화면이 없으면 영상 방식으로 다시 연결
      // (안드로이드는 SDK가 원래 모든 장비를 영상 방식으로 연결하므로 4초 만에 끊지 않도록 함께 포함)
      var sdkUsesJpeg = /iphone|ipad|ipod|mac/i.test(navigator.userAgent);
      var videoMode = !sdkUsesJpeg || $safeSerial.indexOf('XU') === 0;
      var attempt = 1;
      var attemptAt = Date.now();
      var probe = document.createElement('canvas');
      probe.width = 16;
      probe.height = 9;
      // SDK가 먼저 새까만 이미지를 깔아두므로, 크기가 아니라 실제로 밝은 픽셀이 있는지로 판단
      function isLit(el) {
        try {
          var g = probe.getContext('2d', { willReadFrequently: true });
          g.drawImage(el, 0, 0, 16, 9);
          var px = g.getImageData(0, 0, 16, 9).data;
          for (var i = 0; i < px.length; i += 4) {
            if (px[i] > 12 || px[i + 1] > 12 || px[i + 2] > 12) return true;
          }
          return false;
        } catch (_) { return true; }
      }
      function hasFrame() {
        var els = document.querySelectorAll('#video-viewport img, #video-viewport video');
        for (var i = 0; i < els.length; i++) {
          var el = els[i];
          var ready = el.tagName === 'VIDEO' ? el.readyState >= 2 : el.naturalWidth > 0;
          if (ready && isLit(el)) return true;
        }
        return false;
      }
      var watch = setInterval(function() {
        var status = document.getElementById('cam-status');
        if (hasFrame()) {
          clearInterval(watch);
          status.style.display = 'none';
          return;
        }
        if (Date.now() - attemptAt < (videoMode ? 14000 : 4000)) return;
        if (attempt === 1 && typeof WespJSSDK !== 'undefined') {
          attempt = 2;
          attemptAt = Date.now();
          videoMode = true;
          try { if (ctrl) ctrl.dispose(); } catch (_) {}
          ctrl = null;
          document.getElementById('video-viewport').innerHTML = '';
          boot();
          return;
        }
        // 늦게라도 화면이 들어오면 안내가 사라지도록 감시는 계속함
        status.textContent = NEEDS_NEWER_IOS
            ? '이 카메라는 iOS 17.1 이상에서 볼 수 있어요.'
            : '지금 영상을 불러오지 못했어요. 잠시 후 다시 재생해 주세요.';
      }, 300);
      // 영상 조각이 중간중간 빠져서 오면 플레이어가 기다리며 멈추므로, 빈 구간을 건너뛰고 이어서 재생
      setInterval(function() {
        var v = document.querySelector('#video-viewport video');
        if (!v || v.readyState < 1 || !v.buffered.length) return;
        var now = v.currentTime;
        var remaining = 0;
        var next = -1;
        for (var i = 0; i < v.buffered.length; i++) {
          var start = v.buffered.start(i);
          var end = v.buffered.end(i);
          if (start <= now + 0.05 && now < end) remaining = end - now;
          else if (start > now && next < 0) next = start;
        }
        if (remaining < 0.15 && next >= 0) v.currentTime = next + 0.01;
        if (v.paused) {
          var p = v.play();
          if (p && p.catch) p.catch(function() {});
        }
      }, 250);
      function syncSize() {
        var el = document.getElementById('video-viewport');
        if (!el) return;
        var w = Math.max(window.innerWidth || 0, document.documentElement.clientWidth || 0, 320);
        var h = Math.max(window.innerHeight || 0, document.documentElement.clientHeight || 0, 180);
        el.style.width = w + 'px';
        el.style.height = h + 'px';
      }
      function boot() {
        syncSize();
        if (typeof WespJSSDK === 'undefined' || !WespJSSDK.MonitorUIController) {
          if (retries++ < 50) {
            setTimeout(boot, 150);
          }
          return;
        }
        try {
          var mine = ctrl = new WespJSSDK.MonitorUIController('video-viewport', {
            channel: $chn,
            serial: $safeSerial,
            stream: 'sub',
            text: $safeText
          });
          if (videoMode) mine.isIos = false;
          // ⚠️ init()은 비동기 연결 — 연결 완료 콜백 이후에 채널을 지정해야 함
          //    (바로 changeLayout을 호출하면 SDK 내부 오류로 영상 요소가 생성되지 않아 검은 화면만 보임)
          var laidOut = false;
          var showChannel = function() {
            if (laidOut || ctrl !== mine) return;
            laidOut = true;
            try { ctrl.changeLayout(1, ${chn - 1}); } catch (_) { laidOut = false; }
          };
          ctrl.init(showChannel);
          // 콜백이 오지 않는 SDK 버전 대비 안전장치
          setTimeout(showChannel, 6000);
        } catch (e) {}
      }
      window.addEventListener('resize', syncSize);
      window.addEventListener('beforeunload', function() {
        try { if (ctrl) ctrl.dispose(); } catch (_) {}
      });
      boot();
    })();
  </script>
</body>
</html>
''';
  }

  /// 📦 앱에 번들된 hls.js (AVPlayer가 거부하는 일부 공식 HLS를 WebView에서 재생할 때 사용)
  static String? _hlsJsSource;
  static Future<String> loadBundledHlsJs() async {
    return _hlsJsSource ??= await rootBundle.loadString('assets/webcam/hls.min.js');
  }

  /// 스트림 URL의 origin (예: http://59.30.12.195:1935) — WebView baseUrl로 써서 CORS 없이 같은 출처로 로드
  static String streamOrigin(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.host.isEmpty) return url;
    return uri.hasPort ? '${uri.scheme}://${uri.host}:${uri.port}' : '${uri.scheme}://${uri.host}';
  }

  /// 🎞️ hls.js 기반 인앱 WebView HLS 플레이어 HTML
  /// 일부 리조트 송출 서버(예: 하이원)는 프레임마다 메타데이터를 넣어 AVPlayer가 재생을 거부(-12971)하므로
  /// 브라우저 쪽에서 직접 변환해 재생하는 hls.js로 대신 재생합니다.
  static String buildHlsWebPlayerHtml(String streamUrl, String hlsJs) {
    final safeUrl = jsonEncode(streamUrl);
    return '''
<!doctype html>
<html>
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no" />
  <style>
    html, body { margin: 0; padding: 0; width: 100%; height: 100%; background: #000; overflow: hidden; }
    video { width: 100%; height: 100%; object-fit: contain; display: block; background: #000; }
  </style>
  <script>$hlsJs</script>
</head>
<body>
  <video id="cam" muted autoplay playsinline webkit-playsinline></video>
  <script>
    (function() {
      var src = $safeUrl;
      var video = document.getElementById('cam');
      try { video.disableRemotePlayback = true; } catch (_) {}
      function tryPlay() { var p = video.play(); if (p && p.catch) p.catch(function() {}); }
      if (window.Hls && Hls.isSupported()) {
        var hls = new Hls({ liveSyncDurationCount: 2, maxBufferLength: 20, backBufferLength: 10 });
        hls.on(Hls.Events.MANIFEST_PARSED, tryPlay);
        hls.on(Hls.Events.ERROR, function(_, data) {
          if (!data || !data.fatal) return;
          if (data.type === Hls.ErrorTypes.NETWORK_ERROR) { hls.startLoad(); }
          else if (data.type === Hls.ErrorTypes.MEDIA_ERROR) { hls.recoverMediaError(); }
        });
        hls.loadSource(src);
        hls.attachMedia(video);
        window.addEventListener('pagehide', function() { try { hls.destroy(); } catch (_) {} });
      } else {
        video.src = src;
        video.addEventListener('loadedmetadata', tryPlay);
      }
    })();
  </script>
</body>
</html>
''';
  }

  /// ▶️ YouTube 라이브 임베드용 출처(origin) — 출처 없이 embed URL을 WebView에 직접 열면
  /// YouTube가 '동영상 플레이어 구성 오류(오류 153)'를 띄우므로, 이 출처의 페이지 안에서 공식 IFrame API로 재생
  static const String youTubeEmbedOrigin = 'https://tlskals.github.io';

  /// URL(embed/watch/youtu.be)에서 videoId 추출
  static String? extractYouTubeVideoId(String url) {
    final m = RegExp(r'(?:embed/|watch\?v=|youtu\.be/|live/)([A-Za-z0-9_-]{11})').firstMatch(url);
    return m?.group(1);
  }

  /// 🎬 YouTube 공식 IFrame Player API 기반 인앱 플레이어 HTML (음소거 자동재생 + 인라인)
  static String buildYouTubeEmbedHtml(String videoId) {
    final safeId = jsonEncode(videoId);
    final safeOrigin = jsonEncode(youTubeEmbedOrigin);
    return '''
<!doctype html>
<html>
<head>
  <meta charset="utf-8" />
  <meta name="referrer" content="strict-origin-when-cross-origin" />
  <meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no" />
  <style>
    html, body { margin: 0; padding: 0; width: 100%; height: 100%; background: #000; overflow: hidden; }
    #player { width: 100%; height: 100%; }
  </style>
</head>
<body>
  <div id="player"></div>
  <script>
    var tag = document.createElement('script');
    tag.src = 'https://www.youtube.com/iframe_api';
    document.head.appendChild(tag);
    function onYouTubeIframeAPIReady() {
      new YT.Player('player', {
        videoId: $safeId,
        playerVars: { autoplay: 1, mute: 1, playsinline: 1, rel: 0, modestbranding: 1, origin: $safeOrigin },
        events: {
          onReady: function(e) { try { e.target.mute(); e.target.playVideo(); } catch (_) {} }
        }
      });
    }
  </script>
</body>
</html>
''';
  }
}
