part of '../main.dart';

// -------------------------------------------------------------
// 탭 3: 스키장 정보 (3열 그리드 + 실시간 날씨 API + 실시간 웹캠)
// -------------------------------------------------------------
class ResortInfoScreen extends StatefulWidget {
  final bool embeddedInHub;

  const ResortInfoScreen({super.key, this.embeddedInHub = false});

  @override
  State<ResortInfoScreen> createState() => _ResortInfoScreenState();
}

class _ResortInfoScreenState extends State<ResortInfoScreen> {
  // 스키장별 실시간 날씨 (전역 WeatherService 단일 소스 공유)
  Map<String, ResortWeather> get _weathers => WeatherService.weathersNotifier.value;

  @override
  void initState() {
    super.initState();
    WeatherService.weathersNotifier.addListener(_onWeatherUpdated);
    _loadAllWeathers();
    unawaited(_loadLiveSlopes());
    unawaited(WebcamLiveService.instance.fetchLiveWebcams());
  }

  @override
  void dispose() {
    WeatherService.weathersNotifier.removeListener(_onWeatherUpdated);
    super.dispose();
  }

  void _onWeatherUpdated() {
    if (mounted) setState(() {});
  }

  Future<void> _loadLiveSlopes({bool forceRefresh = false}) async {
    await SlopeLiveService.instance.fetchLiveSlopes(forceRefresh: forceRefresh);
    if (mounted) setState(() {});
  }

  Future<void> _loadAllWeathers({bool forceRefresh = false}) async {
    await Future.wait(kSkiResorts.map((resort) async {
      await WeatherService.fetchWeather(resort, forceRefresh: forceRefresh);
    }));
  }

  Future<void> _launchOfficialWebcamUrl(BuildContext context, SkiResort resort) =>
      launchResortOfficialWebcam(context, resort);

  /// 📺 스키장 상세 → 라운지 웹캠 탭 바로가기 카드
  Widget _buildWebcamShortcutCard(BuildContext context, SkiResort resort) {
    return ValueListenableBuilder<WebcamLiveSnapshot?>(
      valueListenable: WebcamLiveService.instance.snapshotNotifier,
      builder: (context, snapshot, _) {
        final camCount = snapshot?.resorts[resort.id]?.cams.length ?? 0;
        return Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            key: const ValueKey('resort_detail_webcam_shortcut'),
            borderRadius: BorderRadius.circular(14),
            onTap: () {
              if (camCount == 0) {
                unawaited(_launchOfficialWebcamUrl(context, resort));
                return;
              }
              Navigator.of(context).pop();
              requestWebcamHubFocus(resort.id);
            },
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: Colors.red.shade50,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.videocam_rounded, color: Colors.redAccent, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          camCount > 0 ? '실시간 웹캠 $camCount대 보기' : '공식 홈페이지에서 현장 확인',
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          camCount > 0 ? '라운지 > 웹캠 탭에서 크게 볼 수 있어요' : '앱에서 볼 수 있는 웹캠이 없어요',
                          style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, color: Colors.grey.shade400),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void _showFullScreenTrailMapImage(BuildContext context, SkiResort resort) {
    showDialog(
      context: context,
      builder: (context) {
        return Dialog(
          insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 24),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: resort.themeColor.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(Icons.map_rounded, color: resort.themeColor, size: 20),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${resort.name} 슬로프 맵',
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                const Text(
                  '💡 두 손가락으로 핀치 줌(확대/축소) 및 드래그 이동이 가능합니다.',
                  style: TextStyle(fontSize: 11, color: Color(0xFF2563EB), fontWeight: FontWeight.w500),
                ),
                const SizedBox(height: 10),
                Container(
                  height: 480,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: const Color(0xFF0F172A),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: InteractiveViewer(
                      minScale: 0.5,
                      maxScale: 6.0,
                      child: Image.asset(
                        resort.trailMapAsset,
                        fit: BoxFit.contain,
                        filterQuality: FilterQuality.high,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showResortDetailModal(BuildContext context, SkiResort resort) {
    final weather = _weathers[resort.id];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return DraggableScrollableSheet(
          initialChildSize: 0.75,
          maxChildSize: 0.92,
          minChildSize: 0.5,
          expand: false,
          builder: (context, scrollController) {
            return SingleChildScrollView(
              controller: scrollController,
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.grey.shade300,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // 상단 헤더
                  Row(
                    children: [
                      Container(
                        width: 72,
                        height: 50,
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: resort.themeColor.withValues(alpha: 0.25), width: 1.5),
                          boxShadow: [
                            BoxShadow(
                              color: resort.themeColor.withValues(alpha: 0.12),
                              blurRadius: 8,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Image.asset(
                          resort.logoAsset,
                          fit: BoxFit.contain,
                          errorBuilder: (context, error, stackTrace) => Icon(resort.icon, color: resort.themeColor, size: 30),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              resort.name,
                              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              resort.region,
                              style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),

                  // 1. 실시간 날씨 카드 (Open-Meteo 실시간 API 연동)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          resort.themeColor.withValues(alpha: 0.15),
                          resort.themeColor.withValues(alpha: 0.04),
                        ],
                      ),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: resort.themeColor.withValues(alpha: 0.2)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Text('🌤️ 실시간 날씨 & 설질 환경', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
                            const Spacer(),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Text('실시간 API', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF2563EB))),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        if (weather == null)
                          const Center(
                            child: Padding(
                              padding: EdgeInsets.symmetric(vertical: 16),
                              child: Text(
                                '날씨 정보를 불러올 수 없습니다',
                                style: TextStyle(fontSize: 12.5, color: Colors.grey, fontWeight: FontWeight.w500),
                              ),
                            ),
                          )
                        else
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceAround,
                            children: [
                              Column(
                                children: [
                                  Text(weather.iconEmoji, style: const TextStyle(fontSize: 28)),
                                  const SizedBox(height: 2),
                                  Text(weather.weatherDesc, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                                ],
                              ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('${weather.temp > 0 ? '+' : ''}${weather.temp}°C', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
                                  Text('체감 ${weather.apparentTemp}°C', style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
                                ],
                              ),
                              Container(height: 36, width: 1, color: Colors.grey.shade300),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('💨 풍속 ${weather.windSpeed}m/s', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                                  const SizedBox(height: 4),
                                  Text('💧 습도 ${weather.humidity}%', style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
                                ],
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // 1.5 향후 3~5일간 주간 날씨 & 눈(강설량) 예보 (숙박/원정 플래너)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.grey.shade200),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Text('📅 향후 5일간 날씨 & 강설 예보 ❄️', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: Colors.black87)),
                            const Spacer(),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.blue.shade50,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text('숙박/원정 참고', style: TextStyle(fontSize: 10.5, color: Colors.blue.shade800, fontWeight: FontWeight.bold)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        if (weather != null && weather.dailyForecasts.isNotEmpty)
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: weather.dailyForecasts.map((f) {
                                final isSnow = f.snowfall > 0;
                                return Container(
                                  margin: const EdgeInsets.only(right: 8),
                                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
                                  decoration: BoxDecoration(
                                    color: isSnow ? Colors.blue.shade50 : const Color(0xFFF8FAFC),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: isSnow ? Colors.blue.shade300 : Colors.grey.shade200,
                                      width: isSnow ? 1.2 : 1,
                                    ),
                                  ),
                                  child: Column(
                                    children: [
                                      Text(f.dayName, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                                      const SizedBox(height: 4),
                                      Text(f.iconEmoji, style: const TextStyle(fontSize: 22)),
                                      const SizedBox(height: 4),
                                      Text('${f.maxTemp.round()}° / ${f.minTemp.round()}°', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                                      if (isSnow) ...[
                                        const SizedBox(height: 4),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFF2563EB),
                                            borderRadius: BorderRadius.circular(6),
                                          ),
                                          child: Text(
                                            '❄️ ${f.snowfall}cm',
                                            style: const TextStyle(fontSize: 9.5, color: Colors.white, fontWeight: FontWeight.bold),
                                          ),
                                        ),
                                      ] else ...[
                                        const SizedBox(height: 4),
                                        Text(f.weatherDesc, style: TextStyle(fontSize: 10, color: Colors.grey.shade600)),
                                      ],
                                    ],
                                  ),
                                );
                              }).toList(),
                            ),
                          )
                        else
                          const Center(
                            child: Padding(
                              padding: EdgeInsets.symmetric(vertical: 14),
                              child: Text(
                                '주간 예보 정보를 불러올 수 없습니다',
                                style: TextStyle(fontSize: 12, color: Colors.grey),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // 2.0: 설질 한줄평은 라운지 맨 위 '오늘 설질'로 이동

                  // 2. 스키장 슬로프 맵 (코스 안내도)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('🗺️ 슬로프 맵 (코스 안내도)', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                      GestureDetector(
                        onTap: () => _showFullScreenTrailMapImage(context, resort),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.blue.shade50,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: Colors.blue.shade200),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.fullscreen_rounded, size: 14, color: Color(0xFF2563EB)),
                              SizedBox(width: 3),
                              Text('크게보기', style: TextStyle(fontSize: 11, color: Color(0xFF2563EB), fontWeight: FontWeight.bold)),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  GestureDetector(
                    onTap: () => _showFullScreenTrailMapImage(context, resort),
                    child: Container(
                      height: 200,
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: const Color(0xFF0F172A),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: Colors.grey.shade300),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.05),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(13),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Image.asset(
                              resort.trailMapAsset,
                              fit: BoxFit.contain,
                              filterQuality: FilterQuality.high,
                            ),
                            Positioned(
                              right: 8,
                              bottom: 8,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.65),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.touch_app_rounded, color: Colors.white70, size: 11),
                                    SizedBox(width: 3),
                                    Text('터치하여 전체화면 확대 (핀치줌)', style: TextStyle(fontSize: 10, color: Colors.white, fontWeight: FontWeight.w600)),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // 3. 실시간 웹캠 → 라운지 '웹캠' 탭으로 분리 (여기서는 바로가기만 제공)
                  _buildWebcamShortcutCard(context, resort),
                  const SizedBox(height: 18),

                  // 3. 26/27 시즌 운영 시간대
                  const Text('⏰ 26/27 시즌 운영 시간대', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: resort.availableTimeSlots.map((slot) {
                      return Chip(
                        label: Text(slot, style: const TextStyle(fontSize: 12)),
                        backgroundColor: Colors.grey.shade100,
                        side: BorderSide(color: Colors.grey.shade300),
                        visualDensity: VisualDensity.compact,
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 20),

                  // 4. 슬로프 코스 제원 & 난이도 안내
                  DetailedSlopeStatusWidget(resort: resort),
                  const SizedBox(height: 24),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final grid = RefreshIndicator(
      onRefresh: () async {
        await Future.wait([
          _loadAllWeathers(forceRefresh: true),
          _loadLiveSlopes(forceRefresh: true),
        ]);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('전체 스키장 실시간 날씨 및 슬로프 현황을 갱신했습니다.')),
          );
        }
      },
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          const SliverPadding(
            padding: EdgeInsets.fromLTRB(14, 12, 14, 2),
            sliver: SliverToBoxAdapter(child: LoungeSnowTodayCard()),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                crossAxisSpacing: 10,
                mainAxisSpacing: 12,
                childAspectRatio: 0.68,
              ),
              delegate: SliverChildBuilderDelegate(
                (context, index) {
                  final resort = kSkiResorts[index];
                  final weather = _weathers[resort.id];
                  return _buildResortGridCard(context, resort, weather);
                },
                childCount: kSkiResorts.length,
              ),
            ),
          ),
        ],
      ),
    );

    if (widget.embeddedInHub) {
      return grid;
    }

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 1,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: const Color(0xFF2563EB).withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.landscape_rounded,
                color: Color(0xFF2563EB),
                size: 20,
              ),
            ),
            const SizedBox(width: 8),
            const Text(
              '스키장 정보',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 20,
                letterSpacing: -0.5,
                color: Colors.black87,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: '날씨 정보 새로고침',
            onPressed: () {
              _loadAllWeathers(forceRefresh: true);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('전체 스키장 실시간 날씨를 갱신했습니다.')),
              );
            },
          ),
        ],
      ),
      body: grid,
    );
  }

  Widget _buildResortGridCard(BuildContext context, SkiResort resort, ResortWeather? weather) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Colors.grey.shade200, width: 1.2),
      ),
      color: Colors.white,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _showResortDetailModal(context, resort),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // 실시간 날씨 미니 배지
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  weather != null
                      ? '${weather.iconEmoji} ${weather.temp > 0 ? '+' : ''}${weather.temp.toStringAsFixed(1)}°'
                      : '❄️ 실시간',
                  style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold),
                ),
              ),
              const SizedBox(height: 6),

              // 리조트 공식 로고 이미지
              Container(
                width: 74,
                height: 48,
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.grey.shade200, width: 1),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.04),
                      blurRadius: 4,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Image.asset(
                  resort.logoAsset,
                  fit: BoxFit.contain,
                  errorBuilder: (context, error, stackTrace) => Center(
                    child: Icon(resort.icon, color: resort.themeColor, size: 28),
                  ),
                ),
              ),
              const SizedBox(height: 8),

              // 스키장 이름
              Text(
                resort.shortName,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.bold,
                  color: Colors.black87,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),

              // 지역
              Text(
                resort.region,
                style: TextStyle(
                  fontSize: 10.5,
                  color: Colors.grey.shade600,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 6),

              // 웹캠 & 슬로프 배지
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1.5),
                    decoration: BoxDecoration(
                      color: Colors.red.shade50,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.videocam, size: 10, color: Colors.red),
                        SizedBox(width: 2),
                        Text('웹캠', style: TextStyle(fontSize: 9, color: Colors.red, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 3),
                  ValueListenableBuilder<SlopeLiveSnapshot?>(
                    valueListenable: SlopeLiveService.instance.snapshotNotifier,
                    builder: (context, snapshot, _) {
                      final live = snapshot?.resorts[resort.id];
                      final hasLiveSlopes = live != null && live.hasLiveSlopes;
                      final hasLiveOpen = hasLiveSlopes && live.openCount > 0;

                      final String label;
                      final Color bgColor;
                      final Color textColor;
                      if (hasLiveOpen) {
                        label = '오픈 ${live.openCount}/${live.totalCount}';
                        bgColor = const Color(0xFFECFDF5);
                        textColor = const Color(0xFF047857);
                      } else if (live != null && live.isPreSeason) {
                        label = '오픈 준비중';
                        bgColor = const Color(0xFFFFF7ED);
                        textColor = const Color(0xFFC2410C);
                      } else if (hasLiveSlopes) {
                        label = '오픈 0/${live.totalCount}';
                        bgColor = Colors.grey.shade100;
                        textColor = Colors.grey.shade600;
                      } else {
                        label = '오픈 미제공';
                        bgColor = Colors.grey.shade100;
                        textColor = Colors.grey.shade500;
                      }

                      return Container(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: bgColor,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          label,
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.bold,
                            color: textColor,
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// -------------------------------------------------------------
// -------------------------------------------------------------
// 2.0 라운지 맨 위: 오늘 설질 (스키장 고르기 + 최신 한줄평 + 한줄평 쓰기)
// -------------------------------------------------------------
class LoungeSnowTodayCard extends StatefulWidget {
  const LoungeSnowTodayCard({super.key});

  @override
  State<LoungeSnowTodayCard> createState() => _LoungeSnowTodayCardState();
}

class _LoungeSnowTodayCardState extends State<LoungeSnowTodayCard> {
  String? _resortId;

  List<SkiResort> get _orderedResorts {
    final home = gCurrentUser?.homeResort ?? '';
    final list = List<SkiResort>.from(kSkiResorts);
    final idx = home.isEmpty ? -1 : list.indexWhere((r) => isSameSkiResortName(r.name, home));
    if (idx > 0) list.insert(0, list.removeAt(idx));
    return list;
  }

  void _openFullSheet(SkiResort resort) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.85,
        maxChildSize: 0.95,
        builder: (ctx, controller) => SingleChildScrollView(
          controller: controller,
          padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(ctx).viewInsets.bottom),
          child: ResortLiveSnowReviewSection(resort: resort),
        ),
      ),
    );
  }

  String _timeAgo(DateTime t) {
    final diff = DateTime.now().difference(t);
    if (diff.inMinutes < 1) return '방금 전';
    if (diff.inMinutes < 60) return '${diff.inMinutes}분 전';
    if (diff.inHours < 24) return '${diff.inHours}시간 전';
    return '${diff.inDays}일 전';
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final resorts = _orderedResorts;
    final resort = resorts.firstWhere((r) => r.id == _resortId, orElse: () => resorts.first);

    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('오늘 설질', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: pal.text)),
              const SizedBox(width: 7),
              Container(width: 6, height: 6, decoration: BoxDecoration(color: pal.danger, shape: BoxShape.circle)),
              const SizedBox(width: 4),
              Text('LIVE', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: pal.danger)),
              const Spacer(),
              Material(
                color: pal.soft,
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => _openFullSheet(resort),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.edit_rounded, size: 14, color: pal.acct),
                        const SizedBox(width: 4),
                        Text('한줄평 쓰기', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: pal.acct)),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 11),
          SizedBox(
            height: 36,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: resorts.length,
              separatorBuilder: (_, __) => const SizedBox(width: 6),
              itemBuilder: (context, i) {
                final r = resorts[i];
                return AppChip(
                  label: r.shortName,
                  selected: r.id == resort.id,
                  onTap: () => setState(() => _resortId = r.id),
                );
              },
            ),
          ),
          const SizedBox(height: 10),
          StreamBuilder<List<LiveSnowComment>>(
            stream: AppFirebaseService.instance.streamLiveSnowComments(resortId: resort.id),
            builder: (context, snapshot) {
              final comments = (snapshot.data ?? []).where((c) {
                if (c.shouldHide) return false;
                if (gCurrentUser != null && gCurrentUser!.isUserBlocked(c.authorUid ?? c.authorName)) return false;
                return true;
              }).toList();
              if (comments.isEmpty) {
                return Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: pal.card2, borderRadius: BorderRadius.circular(12)),
                  child: Text(
                    snapshot.connectionState == ConnectionState.waiting
                        ? '불러오는 중이에요'
                        : '아직 오늘 ${resort.shortName} 한줄평이 없어요. 첫 한줄평을 남겨보세요.',
                    style: TextStyle(fontSize: 12.5, color: pal.sub, height: 1.4),
                  ),
                );
              }
              final c = comments.first;
              return GestureDetector(
                onTap: () => _openFullSheet(resort),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(11),
                  decoration: BoxDecoration(color: pal.card2, borderRadius: BorderRadius.circular(12)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                            decoration: BoxDecoration(color: pal.soft, borderRadius: BorderRadius.circular(6)),
                            child: Text(c.snowCondition,
                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: pal.acct)),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(c.authorName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: pal.text)),
                          ),
                          const Spacer(),
                          Text(_timeAgo(c.createdAt), style: TextStyle(fontSize: 11, color: pal.sub)),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(c.content,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 13, color: pal.text, height: 1.4)),
                      if (comments.length > 1) ...[
                        const SizedBox(height: 6),
                        Text('한줄평 ${comments.length}개 모두 보기',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: pal.acct)),
                      ],
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

// -------------------------------------------------------------
// ❄️ 실시간 라이더 설질 한줄평 위젯 (2.0: 라운지 '오늘 설질'에서 시트로 열림)
// -------------------------------------------------------------
class ResortLiveSnowReviewSection extends StatefulWidget {
  final SkiResort resort;
  const ResortLiveSnowReviewSection({super.key, required this.resort});

  @override
  State<ResortLiveSnowReviewSection> createState() => _ResortLiveSnowReviewSectionState();
}

class _ResortLiveSnowReviewSectionState extends State<ResortLiveSnowReviewSection> {
  final TextEditingController _commentController = TextEditingController();
  String _selectedCondition = '파우더/건설';
  String _selectedEmoji = '❄️';
  bool _isSubmitting = false;

  final List<Map<String, String>> _conditions = const [
    {'label': '파우더/건설', 'emoji': '❄️'},
    {'label': '양호/양설', 'emoji': '✨'},
    {'label': '빙판/아이스', 'emoji': '🧊'},
    {'label': '감자/강설', 'emoji': '🥔'},
    {'label': '슬러시/봄눈', 'emoji': '☀️'},
  ];

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _submitComment() async {
    if (!ensureUserLoggedIn(context, actionName: '설질 한줄평을 등록')) return;
    if (checkUserSanctionAndAlert(context)) return;

    if (!AppFirebaseService.isSnowCommentWritable()) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: Color(0xFF1E293B),
          content: Row(
            children: [
              Icon(Icons.schedule_rounded, color: Colors.amberAccent, size: 20),
              SizedBox(width: 8),
              Expanded(
                child: Text('새벽 슬로프 정비 시간(03:00~08:00)에는 설질 한줄평을 작성할 수 없습니다. 오전 08:00 이후에 이용해주세요! ❄️'),
              ),
            ],
          ),
        ),
      );
      return;
    }

    final text = _commentController.text.trim();
    if (text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('설질 한줄평 내용을 입력해주세요.')),
      );
      return;
    }

    // 🛡️ 실시간 비속어/유해 콘텐츠 자동 필터링 (Apple Guideline 1.2)
    final filterError = ContentFilterService.validate(text);
    if (filterError != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: Colors.red.shade800, content: Text('⚠️ $filterError')),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final newComment = LiveSnowComment(
        id: '',
        resortId: widget.resort.id,
        resortName: widget.resort.name,
        authorName: gCurrentUser?.nickname ?? '익명의 라이더',
        authorUid: gCurrentUser?.id,
        content: text,
        snowCondition: _selectedCondition,
        snowConditionEmoji: _selectedEmoji,
        createdAt: DateTime.now(),
      );

      final awarded = await AppFirebaseService.instance.addLiveSnowComment(newComment);
      _commentController.clear();

      if (!mounted) return;
      FocusScope.of(context).unfocus();
      if (awarded) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFF1E3A8A),
            content: Row(
              children: [
                const Icon(Icons.bolt_rounded, color: Colors.amber, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('🎉 [${widget.resort.shortName}] 설질 한줄평이 등록되고 50P가 적립되었습니다!'),
                ),
              ],
            ),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFF1E293B),
            content: Row(
              children: [
                const Icon(Icons.check_circle_rounded, color: Colors.greenAccent, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('✅ [${widget.resort.shortName}] 설질 한줄평이 등록되었습니다. (오늘 설질 포인트는 이미 적립되었습니다)'),
                ),
              ],
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('한줄평 등록 실패: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  void _showBlockUserDialog(String nickname, {String? targetUid}) {
    final blockTarget = (targetUid != null && targetUid.isNotEmpty) ? targetUid : nickname;
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('사용자 차단', style: TextStyle(fontWeight: FontWeight.bold)),
        content: Text('\'$nickname\' 님을 차단하시겠습니까?\n\n차단 시 해당 사용자가 작성한 모든 글과 후기가 목록에서 즉시 숨김 처리됩니다.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('취소', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            onPressed: () {
              setState(() {
                if (gCurrentUser != null) {
                  gCurrentUser!.blockUser(blockTarget);
                  AppFirebaseService.instance.saveUserProfile(gCurrentUser!);
                }
              });
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  backgroundColor: const Color(0xFF1E3A8A),
                  content: Text('\'$nickname\' 님을 차단했습니다. 목록에서 즉시 숨김 처리되었습니다.'),
                ),
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade600,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text('차단하기'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<LiveSnowComment>>(
      stream: AppFirebaseService.instance.streamLiveSnowComments(resortId: widget.resort.id),
      builder: (context, snapshot) {
        final rawComments = snapshot.data ?? [];
        final comments = rawComments.where((c) {
          if (c.shouldHide) return false;
          if (gCurrentUser != null && gCurrentUser!.isUserBlocked(c.authorUid ?? c.authorName)) return false;
          return true;
        }).toList();

        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFDDD6FE).withValues(alpha: 0.8)),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF7C3AED).withValues(alpha: 0.04),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 헤더
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEDE9FE),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.downhill_skiing_rounded,
                      color: Color(0xFF7C3AED),
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Text(
                              '❄️ 실시간 라이더 설질 한줄평',
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.bold,
                                color: Colors.black87,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFEE2E2),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: const Color(0xFFFECACA)),
                              ),
                              child: Text(
                                'LIVE (${comments.length})',
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFFDC2626),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '매일 갱신되는 오늘 라이더들의 생생한 슬로프 평가',
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.grey.shade600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // 작성 영역 박스
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.grey.shade200),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Text(
                          '내 설질 평가 작성',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: Colors.black87,
                          ),
                        ),
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEF3C7),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: const Color(0xFFFDE68A)),
                          ),
                          child: const Text(
                            '⭐️ +50P 적립',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF92400E),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    if (!AppFirebaseService.isSnowCommentWritable()) ...[
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: const Row(
                          children: [
                            Icon(Icons.schedule_rounded, size: 16, color: Color(0xFF64748B)),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '새벽 슬로프 정비 시간(03:00~08:00)에는 작성이 잠시 중단됩니다. 오전 08:00에 새롭게 오픈됩니다! ❄️',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: Color(0xFF475569),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ] else ...[
                      // 태그 칩 선택
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: _conditions.map((item) {
                          final isSel = _selectedCondition == item['label'];
                          return Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: InkWell(
                              onTap: () {
                                setState(() {
                                  _selectedCondition = item['label']!;
                                  _selectedEmoji = item['emoji']!;
                                });
                              },
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(
                                  color: isSel ? const Color(0xFF2563EB) : Colors.white,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: isSel ? const Color(0xFF2563EB) : Colors.grey.shade300,
                                  ),
                                ),
                                child: Text(
                                  '${item['emoji']} ${item['label']}',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: isSel ? FontWeight.bold : FontWeight.w500,
                                    color: isSel ? Colors.white : Colors.black87,
                                  ),
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    const SizedBox(height: 10),

                    // 🛡️ Apple Guideline 1.2: 클린 커뮤니티 EULA 고지 배너
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF2F2),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFFCA5A5)),
                      ),
                      child: const Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.shield_outlined, size: 14, color: Color(0xFFDC2626)),
                          SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              '욕설, 비방, 허위 설질 작성 시 24시간 이내 즉시 삭제 및 계정 이용에 제한이 있을 수 있습니다.',
                              style: TextStyle(fontSize: 10.5, color: Color(0xFF991B1B), height: 1.35),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),

                    // 한줄평 입력 필드 + 등록 버튼
                    Row(
                      children: [
                        Expanded(
                          child: Container(
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: Colors.grey.shade300),
                            ),
                            child: TextField(
                              controller: _commentController,
                              maxLines: 1,
                              decoration: InputDecoration(
                                hintText: '지금 눈 상태는 어떤가요? (예: 얼음 살짝, 엣지 잘 먹음)',
                                hintStyle: TextStyle(fontSize: 12, color: Colors.grey.shade400),
                                border: InputBorder.none,
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          height: 38,
                          child: ElevatedButton(
                            onPressed: _isSubmitting ? null : _submitComment,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF2563EB),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              elevation: 0,
                            ),
                            child: _isSubmitting
                                ? const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                  )
                                : const Text(
                                    '등록',
                                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
              ),
              const SizedBox(height: 12),

              // 목록
              if (comments.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: Column(
                    children: [
                      Icon(Icons.ac_unit_rounded, size: 28, color: Colors.blue.shade200),
                      const SizedBox(height: 6),
                      Text(
                        '아직 오늘 등록된 ${widget.resort.shortName}의 실시간 설질 한줄평이 없습니다.\n첫 한줄평을 남기고 50P를 획득해보세요! ❄️',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, color: Colors.grey.shade600, height: 1.4),
                      ),
                    ],
                  ),
                )
              else
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: comments.length,
                  separatorBuilder: (context, idx) => const SizedBox(height: 8),
                  itemBuilder: (context, idx) {
                    final c = comments[idx];
                    final diff = DateTime.now().difference(c.createdAt);
                    final timeAgo = diff.inMinutes < 1
                        ? '방금 전'
                        : diff.inMinutes < 60
                            ? '${diff.inMinutes}분 전'
                            : diff.inHours < 24
                                ? '${diff.inHours}시간 전'
                                : '${diff.inDays}일 전';

                    return Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.grey.shade200),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFEFF6FF),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: const Color(0xFFBFDBFE)),
                                ),
                                child: Text(
                                  '${c.snowConditionEmoji} ${c.snowCondition}',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF1D4ED8),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                c.authorName,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.black87,
                                ),
                              ),
                              const Spacer(),
                              Text(
                                timeAgo,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Colors.grey.shade500,
                                ),
                              ),
                              const SizedBox(width: 4),
                              if (c.isMyComment)
                                IconButton(
                                  icon: const Icon(Icons.delete_outline_rounded, size: 16, color: Colors.grey),
                                  tooltip: '한줄평 삭제',
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(),
                                  onPressed: () {
                                    showDialog(
                                      context: context,
                                      builder: (ctx) => AlertDialog(
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                                        title: const Row(
                                          children: [
                                            Icon(Icons.delete_outline_rounded, color: Colors.red, size: 22),
                                            SizedBox(width: 8),
                                            Text('설질 한줄평 삭제', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
                                          ],
                                        ),
                                        content: const Text(
                                          '작성하신 실시간 설질 한줄평을 삭제하시겠습니까?\n삭제된 한줄평은 복구할 수 없습니다.',
                                          style: TextStyle(fontSize: 13.5, height: 1.45),
                                        ),
                                        actions: [
                                          TextButton(
                                            onPressed: () => Navigator.pop(ctx),
                                            child: const Text('취소', style: TextStyle(color: Colors.grey)),
                                          ),
                                          ElevatedButton(
                                            onPressed: () async {
                                              Navigator.pop(ctx);
                                              if (c.id.isNotEmpty) {
                                                await AppFirebaseService.instance.deleteLiveSnowComment(c.id);
                                              }
                                              if (!mounted) return;
                                              ScaffoldMessenger.of(context).showSnackBar(
                                                const SnackBar(content: Text('설질 한줄평이 삭제되었습니다.'), backgroundColor: Colors.black87),
                                              );
                                            },
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor: Colors.red.shade600,
                                              foregroundColor: Colors.white,
                                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                            ),
                                            child: const Text('삭제하기'),
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                )
                              else
                                PopupMenuButton<String>(
                                  icon: const Icon(Icons.more_vert, size: 16, color: Colors.grey),
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(),
                                  itemBuilder: (ctx) => [
                                    const PopupMenuItem(
                                      value: 'hide',
                                      child: Row(
                                        children: [
                                          Icon(Icons.visibility_off_outlined, size: 15, color: Colors.black87),
                                          SizedBox(width: 6),
                                          Text('이 한줄평 피드에서 즉시 숨기기', style: TextStyle(fontSize: 12.5)),
                                        ],
                                      ),
                                    ),
                                    const PopupMenuItem(
                                      value: 'report',
                                      child: Row(
                                        children: [
                                          Icon(Icons.flag_outlined, size: 15, color: Colors.orange),
                                          SizedBox(width: 6),
                                          Text('한줄평 신고하기 (24h 검토)', style: TextStyle(fontSize: 12.5)),
                                        ],
                                      ),
                                    ),
                                    const PopupMenuItem(
                                      value: 'block',
                                      child: Row(
                                        children: [
                                          Icon(Icons.block_rounded, size: 15, color: Colors.red),
                                          SizedBox(width: 6),
                                          Text('작성자 차단하기', style: TextStyle(fontSize: 12.5, color: Colors.red)),
                                        ],
                                      ),
                                    ),
                                  ],
                                  onSelected: (action) {
                                  if (action == 'hide') {
                                    setState(() {
                                      hideContentPermanently(c.id);
                                    });
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        backgroundColor: Color(0xFF1E3A8A),
                                        content: Text('한줄평이 회원님의 피드에서 즉시 숨김(삭제) 처리되었습니다.'),
                                      ),
                                    );
                                  } else if (action == 'block') {
                                    _showBlockUserDialog(c.authorName, targetUid: c.authorUid);
                                  } else if (action == 'report') {
                                    final currentUserId = gCurrentUser?.id ?? 'me';
                                    showReportContentDialog(
                                      context: context,
                                      targetType: '설질 한줄평',
                                      targetAuthor: c.authorName,
                                      targetUid: c.authorUid,
                                      targetId: c.id,
                                      contentSnippet: c.content,
                                      currentReportCount: c.reportCount,
                                      onReportSuccess: (catId, catName, details) {
                                        setState(() {
                                          hideContentPermanently(c.id);
                                          c.reportedUserIds.add(currentUserId);
                                          c.reportCount += 1;
                                          if (c.reportCount >= 3) {
                                            c.isBlinded = true;
                                          }
                                        });
                                        AppFirebaseService.instance.submitReport(
                                          reporterUid: currentUserId,
                                          reporterNickname: gCurrentUser?.nickname ?? '익명',
                                          targetUid: c.authorUid,
                                          targetNickname: c.authorName,
                                          targetType: 'snow_comment',
                                          targetId: c.id,
                                          category: catId,
                                          categoryName: catName,
                                          contentSnippet: c.content,
                                          additionalDetails: details,
                                        );
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          const SnackBar(
                                            backgroundColor: Color(0xFF1E3A8A),
                                            content: Text('🚨 신고가 접수되어 피드에서 즉시 숨김 처리되었습니다. 공정 검증을 거쳐 이용 제한 조치가 적용됩니다.'),
                                          ),
                                        );
                                      },
                                    );
                                  }
                                },
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            c.content,
                            style: const TextStyle(
                              fontSize: 13,
                              color: Colors.black87,
                              height: 1.35,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Align(
                            alignment: Alignment.centerRight,
                            child: InkWell(
                              onTap: () {
                                AppFirebaseService.instance.toggleLikeLiveSnowComment(
                                  c.id,
                                  gCurrentUser?.nickname ?? '',
                                );
                              },
                              borderRadius: BorderRadius.circular(6),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.thumb_up_alt_outlined,
                                      size: 13,
                                      color: Colors.grey.shade600,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      '${c.likes}',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: Colors.grey.shade700,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
            ],
          ),
        );
      },
    );
  }
}

// -------------------------------------------------------------
// -------------------------------------------------------------
// 슬로프 제원 & 코스 정보 위젯
// -------------------------------------------------------------
class DetailedSlopeStatusWidget extends StatefulWidget {
  final SkiResort resort;
  const DetailedSlopeStatusWidget({super.key, required this.resort});

  @override
  State<DetailedSlopeStatusWidget> createState() => _DetailedSlopeStatusWidgetState();
}

class _DetailedSlopeStatusWidgetState extends State<DetailedSlopeStatusWidget> {
  String _selectedSection = '전체';
  bool _onlyOpen = false;
  bool _isRefreshing = false;

  @override
  void initState() {
    super.initState();
    unawaited(SlopeLiveService.instance.fetchLiveSlopes());
  }

  Future<void> _refreshLiveSlopes() async {
    if (_isRefreshing) return;
    setState(() => _isRefreshing = true);
    await SlopeLiveService.instance.fetchLiveSlopes(forceRefresh: true);
    if (mounted) setState(() => _isRefreshing = false);
  }

  /// 📊 개방 슬로프 비율 진행 막대 (시즌 개장 전이면 '오픈 준비중' 안내)
  Widget _buildSlopeOpenProgress(ResortLiveSlopeData live) {
    final ratio = live.totalCount == 0 ? 0.0 : (live.openCount / live.totalCount).clamp(0.0, 1.0);
    final accent = live.openCount > 0 ? const Color(0xFF059669) : Colors.grey.shade500;
    final label = live.isPreSeason
        ? '시즌 오픈 준비중 · 전 슬로프 미운영'
        : '전체 ${live.totalCount}면 중 ${live.openCount}면 개방';
    return Container(
      key: const ValueKey('slope_open_progress'),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: live.isPreSeason ? const Color(0xFFFFF7ED) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: live.isPreSeason ? const Color(0xFFFED7AA) : Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: live.isPreSeason ? const Color(0xFFC2410C) : Colors.grey.shade800,
                  ),
                ),
              ),
              Text(
                '${(ratio * 100).round()}%',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: accent),
              ),
            ],
          ),
          const SizedBox(height: 7),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 6,
              backgroundColor: Colors.grey.shade200,
              color: accent,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSessionPill(String label, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: fg),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final slopes = widget.resort.detailedSlopes;
    final sections = ['전체', ...{for (var s in slopes) s.section}];

    return ValueListenableBuilder<SlopeLiveSnapshot?>(
      valueListenable: SlopeLiveService.instance.snapshotNotifier,
      builder: (context, snapshot, _) {
        final live = snapshot?.resorts[widget.resort.id];
        final hasLiveInfo = live != null && live.isOk;
        final hasSlopeStatuses = hasLiveInfo && live.hasLiveSlopes;

        final matchedOpenCount = hasSlopeStatuses
            ? slopes.where((s) => live.findSlopeStatus(s.name)?.isOpen ?? false).length
            : (hasLiveInfo ? live.openCount : 0);

        final sectionFiltered = _selectedSection == '전체'
            ? slopes
            : slopes.where((s) => s.section == _selectedSection).toList();

        final filteredSlopes = (_onlyOpen && hasSlopeStatuses)
            ? sectionFiltered.where((s) => live.findSlopeStatus(s.name)?.isOpen ?? false).toList()
            : sectionFiltered;

        // 운영 중인 슬로프가 상단에 먼저 오도록 부드럽게 정렬
        final displaySlopes = hasSlopeStatuses
            ? (List<DetailedSlope>.from(filteredSlopes)
              ..sort((a, b) {
                final aOpen = live.findSlopeStatus(a.name)?.isOpen ?? false;
                final bOpen = live.findSlopeStatus(b.name)?.isOpen ?? false;
                if (aOpen != bOpen) return aOpen ? -1 : 1;
                return 0;
              }))
            : filteredSlopes;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          hasLiveInfo ? '⛷️ 슬로프 실시간 운영 & 제원' : '⛷️ 슬로프 코스 제원 & 난이도 안내',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '총 ${slopes.length}개',
                        style: TextStyle(fontSize: 13, color: widget.resort.themeColor, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                if (hasLiveInfo)
                  InkWell(
                    onTap: _refreshLiveSlopes,
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: (hasSlopeStatuses && live.openCount > 0)
                            ? const Color(0xFFECFDF5)
                            : Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: (hasSlopeStatuses && live.openCount > 0)
                              ? const Color(0xFFA7F3D0)
                              : Colors.grey.shade300,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _isRefreshing ? Icons.sync_rounded : Icons.circle,
                            size: _isRefreshing ? 12 : 8,
                            color: (hasSlopeStatuses && live.openCount > 0)
                                ? const Color(0xFF059669)
                                : Colors.grey.shade500,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            hasSlopeStatuses
                                ? '오픈 ${live.openCount}/${live.totalCount}'
                                : '개별 오픈 미제공',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: (hasSlopeStatuses && live.openCount > 0)
                                  ? const Color(0xFF047857)
                                  : Colors.grey.shade700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade100,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.grey.shade300),
                    ),
                    child: Text('개별 오픈 미제공', style: TextStyle(fontSize: 10.5, color: Colors.grey.shade700, fontWeight: FontWeight.bold)),
                  ),
              ],
            ),
            if (hasLiveInfo) ...[
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (live.dayHours.isNotEmpty)
                    Text(
                      '☀️ 주간 ${live.dayHours}',
                      style: TextStyle(fontSize: 11.5, color: Colors.grey.shade700, fontWeight: FontWeight.w600),
                    ),
                  if (live.nightHours.isNotEmpty)
                    Text(
                      '🌙 야간 ${live.nightHours}',
                      style: TextStyle(fontSize: 11.5, color: Colors.grey.shade700, fontWeight: FontWeight.w600),
                    ),
                  if (!hasSlopeStatuses)
                    Text(
                      '공식 사이트에 개별 오픈 슬로프 미등록',
                      style: TextStyle(fontSize: 11, color: Colors.orange.shade800, fontWeight: FontWeight.w600),
                    )
                  else if (snapshot != null && snapshot.formattedUpdatedTime.isNotEmpty)
                    Text(
                      '공식 홈페이지 ${snapshot.formattedUpdatedTime}',
                      style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
                    ),
                ],
              ),
              if (hasSlopeStatuses && live.totalCount > 0) ...[
                const SizedBox(height: 8),
                _buildSlopeOpenProgress(live),
              ],
            ],
            const SizedBox(height: 12),

            // 구역(Section) + 운영중만 보기 필터 칩
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  if (hasSlopeStatuses)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: FilterChip(
                        key: const ValueKey('slope_only_open_chip'),
                        label: Text('운영중만 ($matchedOpenCount)'),
                        selected: _onlyOpen,
                        selectedColor: const Color(0xFF059669),
                        checkmarkColor: Colors.white,
                        labelStyle: TextStyle(
                          fontSize: 12,
                          fontWeight: _onlyOpen ? FontWeight.bold : FontWeight.w600,
                          color: _onlyOpen ? Colors.white : const Color(0xFF047857),
                        ),
                        backgroundColor: const Color(0xFFECFDF5),
                        side: BorderSide(color: const Color(0xFF059669).withValues(alpha: 0.3)),
                        visualDensity: VisualDensity.compact,
                        onSelected: (val) => setState(() => _onlyOpen = val),
                      ),
                    ),
                  ...sections.map((sec) {
                    final isSelected = _selectedSection == sec;
                    final count = sec == '전체' ? slopes.length : slopes.where((s) => s.section == sec).length;
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text('$sec ($count)'),
                        selected: isSelected,
                        selectedColor: widget.resort.themeColor,
                        labelStyle: TextStyle(
                          fontSize: 12,
                          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                          color: isSelected ? Colors.white : Colors.black87,
                        ),
                        visualDensity: VisualDensity.compact,
                        onSelected: (val) {
                          if (val) setState(() => _selectedSection = sec);
                        },
                      ),
                    );
                  }),
                ],
              ),
            ),
            const SizedBox(height: 12),

            if (displaySlopes.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
                decoration: BoxDecoration(
                  color: Colors.grey.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.grey.shade200),
                ),
                child: Column(
                  children: [
                    Icon(Icons.ac_unit_rounded, color: Colors.grey.shade400, size: 28),
                    const SizedBox(height: 8),
                    Text(
                      '현재 조건에 해당하는 운영 중 슬로프가 없습니다.',
                      style: TextStyle(fontSize: 13, color: Colors.grey.shade600, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              )
            else
              // 깔끔한 슬로프 제원 + 실시간 운영 상태 카드 목록
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: displaySlopes.length,
                separatorBuilder: (context, idx) => const SizedBox(height: 8),
                itemBuilder: (context, idx) {
                  final slope = displaySlopes[idx];
                  final liveStatus = hasSlopeStatuses ? live.findSlopeStatus(slope.name) : null;
                  final isOpen = liveStatus?.isOpen ?? false;
                  final isClosedKnown = liveStatus != null && !liveStatus.isOpen;

                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: isClosedKnown ? Colors.grey.shade50 : Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isOpen
                            ? const Color(0xFF10B981).withValues(alpha: 0.45)
                            : Colors.grey.shade200,
                        width: isOpen ? 1.3 : 1,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.02),
                          blurRadius: 4,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        // 난이도 배지
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: slope.difficulty.color.withValues(alpha: isClosedKnown ? 0.07 : 0.12),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: slope.difficulty.color.withValues(alpha: isClosedKnown ? 0.2 : 0.3)),
                          ),
                          child: Text(
                            slope.difficulty.label,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: isClosedKnown
                                  ? slope.difficulty.color.withValues(alpha: 0.7)
                                  : slope.difficulty.color,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        // 슬로프 이름 및 상세 제원
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      slope.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.bold,
                                        color: isClosedKnown ? Colors.grey.shade600 : Colors.black87,
                                      ),
                                    ),
                                  ),
                                  if (liveStatus != null) ...[
                                    const SizedBox(width: 6),
                                    if (liveStatus.isOpen)
                                      Wrap(
                                        spacing: 4,
                                        children: [
                                          if (liveStatus.day)
                                            _buildSessionPill('주간', const Color(0xFFECFDF5), const Color(0xFF047857)),
                                          if (liveStatus.night)
                                            _buildSessionPill('야간', const Color(0xFFEEF2FF), const Color(0xFF4338CA)),
                                          if (liveStatus.late)
                                            _buildSessionPill('심야', const Color(0xFFF5F3FF), const Color(0xFF6D28D9)),
                                        ],
                                      )
                                    else
                                      _buildSessionPill('미운영', Colors.grey.shade200, Colors.grey.shade600),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 4),
                              Wrap(
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  if (slope.length.isNotEmpty) ...[
                                    Icon(Icons.straighten_rounded, size: 13, color: Colors.grey.shade500),
                                    const SizedBox(width: 3),
                                    Text(slope.length, style: TextStyle(fontSize: 11.5, color: Colors.grey.shade700, fontWeight: FontWeight.w600)),
                                    Text('  •  ', style: TextStyle(color: Colors.grey.shade400, fontSize: 11)),
                                  ],
                                  if (slope.slopeDegree.isNotEmpty) ...[
                                    Icon(Icons.trending_up_rounded, size: 13, color: Colors.grey.shade600),
                                    const SizedBox(width: 3),
                                    Text('평균경사 ${slope.slopeDegree}', style: TextStyle(fontSize: 11.5, color: Colors.grey.shade700, fontWeight: FontWeight.w600)),
                                    Text('  •  ', style: TextStyle(color: Colors.grey.shade400, fontSize: 11)),
                                  ],
                                  Icon(Icons.location_on_outlined, size: 13, color: Colors.grey.shade500),
                                  const SizedBox(width: 2),
                                  Text(slope.section, style: TextStyle(fontSize: 11.5, color: Colors.blueGrey.shade600)),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
          ],
        );
      },
    );
  }
}
