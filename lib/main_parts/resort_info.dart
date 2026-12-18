part of '../main.dart';

// -------------------------------------------------------------
// 라운지 > 스키장 정보 (오픈 슬로프 많은 순 목록 + 상세 시트)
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
                Text(
                  '두 손가락으로 핀치 줌(확대/축소) 및 드래그 이동이 가능합니다.',
                  style: TextStyle(fontSize: 11, color: context.pal.acct, fontWeight: FontWeight.w500),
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
    final mapKey = GlobalKey();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.pal.bg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return DraggableScrollableSheet(
          initialChildSize: 0.94,
          maxChildSize: 0.94,
          minChildSize: 0.5,
          expand: false,
          builder: (context, scrollController) {
            return ValueListenableBuilder<Map<String, ResortWeather>>(
              valueListenable: WeatherService.weathersNotifier,
              builder: (context, weathers, _) {
                return ValueListenableBuilder<SlopeLiveSnapshot?>(
                  valueListenable: SlopeLiveService.instance.snapshotNotifier,
                  builder: (context, slopeSnap, _) {
                    final pal = context.pal;
                    final weather = weathers[resort.id];
                    final live = slopeSnap?.resorts[resort.id];
                    return ListView(
                      controller: scrollController,
                      padding: const EdgeInsets.fromLTRB(20, 10, 20, 40),
                      children: [
                        Center(
                          child: Container(
                            width: 40,
                            height: 4,
                            decoration: BoxDecoration(
                              color: pal.line,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        // 헤더: 로고 · 이름 · 지역 · 닫기
                        Row(
                          children: [
                            buildResortLogoTile(context, resort, size: 64),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    resort.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, letterSpacing: -0.5, color: pal.text),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(resort.region, style: TextStyle(fontSize: 13.5, color: pal.sub)),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: '닫기',
                              icon: Icon(Icons.close_rounded, color: pal.sub, size: 26),
                              onPressed: () => Navigator.of(sheetContext).pop(),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        // 지금 날씨 · 오픈 슬로프
                        IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(child: _buildNowWeatherCard(context, weather)),
                              const SizedBox(width: 10),
                              Expanded(child: _buildOpenSlopeCard(context, live)),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        _buildInfoStrip(context, resort, weather),
                        const SizedBox(height: 10),
                        _buildForecastCard(context, weather),
                        const SizedBox(height: 10),
                        // 바로가기: 슬로프 맵 · 웹캠
                        Row(
                          children: [
                            Expanded(
                              child: _buildQuickButton(
                                context,
                                icon: Icons.map_outlined,
                                label: '슬로프 맵',
                                onTap: () {
                                  final target = mapKey.currentContext;
                                  if (target != null) {
                                    Scrollable.ensureVisible(
                                      target,
                                      duration: const Duration(milliseconds: 350),
                                      curve: Curves.easeOutCubic,
                                    );
                                  }
                                },
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: ValueListenableBuilder<WebcamLiveSnapshot?>(
                                valueListenable: WebcamLiveService.instance.snapshotNotifier,
                                builder: (context, camSnap, _) {
                                  final camCount = camSnap?.resorts[resort.id]?.cams.length ?? 0;
                                  return _buildQuickButton(
                                    context,
                                    key: const ValueKey('resort_detail_webcam_shortcut'),
                                    icon: Icons.videocam_outlined,
                                    label: camCount > 0 ? '웹캠 $camCount' : '공식 웹캠',
                                    onTap: () {
                                      if (camCount == 0) {
                                        unawaited(_launchOfficialWebcamUrl(context, resort));
                                        return;
                                      }
                                      Navigator.of(sheetContext).pop();
                                      requestWebcamHubFocus(resort.id);
                                    },
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 28),
                        // 슬로프 맵
                        Row(
                          key: mapKey,
                          children: [
                            Text('슬로프 맵', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: pal.text)),
                            const Spacer(),
                            TextButton.icon(
                              onPressed: () => _showFullScreenTrailMapImage(context, resort),
                              style: TextButton.styleFrom(
                                foregroundColor: pal.acct,
                                padding: const EdgeInsets.symmetric(horizontal: 6),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              icon: const Icon(Icons.open_in_full_rounded, size: 16),
                              label: const Text('크게 보기', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        GestureDetector(
                          onTap: () => _showFullScreenTrailMapImage(context, resort),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(16),
                            child: SizedBox(
                              height: 190,
                              width: double.infinity,
                              child: Image.asset(
                                resort.trailMapAsset,
                                fit: BoxFit.cover,
                                filterQuality: FilterQuality.high,
                                errorBuilder: (_, _, _) => Container(color: pal.card2),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 26),
                        DetailedSlopeStatusWidget(resort: resort),
                      ],
                    );
                  },
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _detailCard(BuildContext context, {required Widget child, EdgeInsetsGeometry padding = const EdgeInsets.all(16)}) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: context.pal.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: context.pal.line),
      ),
      child: child,
    );
  }

  Widget _buildNowWeatherCard(BuildContext context, ResortWeather? weather) {
    final pal = context.pal;
    return _detailCard(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('지금 날씨', style: TextStyle(fontSize: 13, color: pal.sub)),
          const SizedBox(height: 8),
          Text(
            weather != null ? '${weather.temp.toStringAsFixed(1)}°' : '-',
            style: TextStyle(fontSize: 34, fontWeight: FontWeight.w800, letterSpacing: -1.2, height: 1.1, color: pal.text),
          ),
          const SizedBox(height: 8),
          Text(
            weather != null
                ? '${weather.weatherDesc} · 체감 ${weather.apparentTemp.toStringAsFixed(1)}°'
                : '날씨 정보를 불러오지 못했어요',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12.5, color: pal.sub),
          ),
        ],
      ),
    );
  }

  Widget _buildOpenSlopeCard(BuildContext context, ResortLiveSlopeData? live) {
    final pal = context.pal;
    final hasLive = live != null && live.hasLiveSlopes && live.totalCount > 0;
    final ratio = hasLive ? (live.openCount / live.totalCount).clamp(0.0, 1.0) : 0.0;
    return _detailCard(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('오픈 슬로프', style: TextStyle(fontSize: 13, color: pal.sub)),
          const SizedBox(height: 8),
          if (hasLive)
            Text.rich(
              TextSpan(children: [
                TextSpan(
                  text: '${live.openCount}',
                  style: TextStyle(fontSize: 34, fontWeight: FontWeight.w800, letterSpacing: -1.2, color: pal.acct),
                ),
                TextSpan(
                  text: ' / ${live.totalCount}',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: pal.sub),
                ),
              ]),
              style: const TextStyle(height: 1.1),
            )
          else
            Text(
              (live != null && live.isPreSeason) ? '준비중' : '미제공',
              style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, height: 1.25, color: pal.sub),
            ),
          const Spacer(),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              key: const ValueKey('slope_open_progress'),
              value: ratio,
              minHeight: 7,
              backgroundColor: pal.card2,
              color: pal.acct,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoStrip(BuildContext context, SkiResort resort, ResortWeather? weather) {
    final pal = context.pal;
    final slots = resort.availableTimeSlots.map((s) => s.split(' ').first).join(' · ');
    Widget kv(String k, String v) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(k, style: TextStyle(fontSize: 13, color: pal.sub)),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                v,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: pal.text),
              ),
            ),
          ],
        );
    Widget bar() => Container(
          width: 1,
          height: 16,
          margin: const EdgeInsets.symmetric(horizontal: 12),
          color: pal.line,
        );
    return _detailCard(
      context,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          kv('바람', weather != null ? '${weather.windSpeed.toStringAsFixed(1)}m/s' : '-'),
          bar(),
          kv('습도', weather != null ? '${weather.humidity}%' : '-'),
          bar(),
          Expanded(child: kv('운영', slots)),
        ],
      ),
    );
  }

  Widget _buildForecastCard(BuildContext context, ResortWeather? weather) {
    final pal = context.pal;
    final days = weather?.dailyForecasts.take(5).toList() ?? const <DailyWeatherForecast>[];
    String dayLabel(String raw) {
      if (raw.startsWith('오늘')) return '오늘';
      final m = RegExp(r'\((.)\)').firstMatch(raw);
      return m?.group(1) ?? raw;
    }

    return _detailCard(
      context,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('5일 예보', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: pal.text)),
              const Spacer(),
              Text('최고 / 최저', style: TextStyle(fontSize: 12, color: pal.sub)),
            ],
          ),
          const SizedBox(height: 12),
          if (days.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text('예보 정보를 불러오지 못했어요', style: TextStyle(fontSize: 12.5, color: pal.sub)),
            )
          else
            Row(
              children: [
                for (var i = 0; i < days.length; i++)
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: i == 0 ? pal.card2 : Colors.transparent,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        children: [
                          Text(dayLabel(days[i].dayName), style: TextStyle(fontSize: 12.5, color: pal.sub)),
                          const SizedBox(height: 8),
                          Icon(
                            weatherIconFor(days[i].weatherDesc),
                            size: 22,
                            color: days[i].snowfall > 0 ? pal.acct : pal.sub,
                          ),
                          const SizedBox(height: 8),
                          Text.rich(
                            TextSpan(children: [
                              TextSpan(
                                text: '${days[i].maxTemp.round()}°',
                                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: pal.text),
                              ),
                              TextSpan(
                                text: ' ${days[i].minTemp.round()}°',
                                style: TextStyle(fontSize: 13, color: pal.sub),
                              ),
                            ]),
                          ),
                          if (days[i].snowfall > 0) ...[
                            const SizedBox(height: 4),
                            Text(
                              '${days[i].snowfall}cm',
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: pal.acct),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildQuickButton(
    BuildContext context, {
    Key? key,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    final pal = context.pal;
    return Material(
      key: key,
      color: pal.card,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 20),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: pal.line),
          ),
          child: Column(
            children: [
              Icon(icon, size: 24, color: pal.acct),
              const SizedBox(height: 10),
              Text(label, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: pal.text)),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final list = RefreshIndicator(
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
      child: ValueListenableBuilder<SlopeLiveSnapshot?>(
        valueListenable: SlopeLiveService.instance.snapshotNotifier,
        builder: (context, slopeSnap, _) {
          return ValueListenableBuilder<WebcamLiveSnapshot?>(
            valueListenable: WebcamLiveService.instance.snapshotNotifier,
            builder: (context, camSnap, _) {
              final pal = context.pal;
              int openOf(SkiResort r) {
                final l = slopeSnap?.resorts[r.id];
                return (l != null && l.hasLiveSlopes) ? l.openCount : -1;
              }

              // 오픈 슬로프 많은 순 (같으면 기존 순서 유지)
              final order = {for (var i = 0; i < kSkiResorts.length; i++) kSkiResorts[i].id: i};
              final resorts = List<SkiResort>.from(kSkiResorts)
                ..sort((a, b) {
                  final c = openOf(b).compareTo(openOf(a));
                  return c != 0 ? c : order[a.id]!.compareTo(order[b.id]!);
                });
              final updated = slopeSnap?.formattedUpdatedTime ?? '';

              return CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  const SliverPadding(
                    padding: EdgeInsets.fromLTRB(14, 12, 14, 2),
                    sliver: SliverToBoxAdapter(child: LoungeSnowTodayCard()),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 4),
                    sliver: SliverToBoxAdapter(
                      child: Row(
                        children: [
                          Text('오픈 슬로프 많은 순', style: TextStyle(fontSize: 13, color: pal.sub)),
                          const Spacer(),
                          if (updated.isNotEmpty) Text(updated, style: TextStyle(fontSize: 13, color: pal.sub)),
                        ],
                      ),
                    ),
                  ),
                  SliverList.separated(
                    itemCount: resorts.length,
                    itemBuilder: (context, index) {
                      final resort = resorts[index];
                      return _buildResortRow(
                        context,
                        resort,
                        _weathers[resort.id],
                        slopeSnap?.resorts[resort.id],
                        camSnap?.resorts[resort.id]?.cams.length ?? 0,
                      );
                    },
                    separatorBuilder: (context, index) => Divider(height: 1, thickness: 1, color: pal.line),
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: 96)),
                ],
              );
            },
          );
        },
      ),
    );

    if (widget.embeddedInHub) {
      return list;
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('스키장 정보'),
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
      body: list,
    );
  }

  Widget _buildResortRow(
    BuildContext context,
    SkiResort resort,
    ResortWeather? weather,
    ResortLiveSlopeData? live,
    int camCount,
  ) {
    final pal = context.pal;
    final hasLive = live != null && live.hasLiveSlopes && live.totalCount > 0;
    final ratio = hasLive ? (live.openCount / live.totalCount).clamp(0.0, 1.0) : 0.0;
    final String statusLabel;
    if (hasLive) {
      statusLabel = '오픈 슬로프';
    } else if (live != null && live.isPreSeason) {
      statusLabel = '오픈 준비중';
    } else {
      statusLabel = '오픈 미제공';
    }
    return InkWell(
      onTap: () => _showResortDetailModal(context, resort),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
        child: Row(
          children: [
            buildResortLogoTile(context, resort, size: 60),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Text.rich(
                          TextSpan(children: [
                            TextSpan(
                              text: resort.shortName,
                              style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, color: pal.text),
                            ),
                            TextSpan(
                              text: ' ${resort.region}',
                              style: TextStyle(fontSize: 12.5, color: pal.sub),
                            ),
                          ]),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text.rich(
                        TextSpan(children: [
                          TextSpan(
                            text: hasLive ? '${live.openCount}' : '-',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: hasLive ? pal.acct : pal.sub,
                            ),
                          ),
                          if (hasLive)
                            TextSpan(
                              text: ' / ${live.totalCount}',
                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: pal.sub),
                            ),
                        ]),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(weather != null ? weatherIconFor(weather.weatherDesc) : Icons.cloud_outlined, size: 15, color: pal.sub),
                      const SizedBox(width: 4),
                      Text(
                        weather != null ? '${weather.temp.toStringAsFixed(1)}°' : '-',
                        style: TextStyle(fontSize: 12.5, color: pal.sub),
                      ),
                      const SizedBox(width: 12),
                      Icon(Icons.videocam_outlined, size: 15, color: pal.sub),
                      const SizedBox(width: 4),
                      Text('웹캠 $camCount', style: TextStyle(fontSize: 12.5, color: pal.sub)),
                      const Spacer(),
                      Text(statusLabel, style: TextStyle(fontSize: 12, color: pal.sub)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      value: ratio,
                      minHeight: 4,
                      backgroundColor: pal.card2,
                      color: pal.acct,
                    ),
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

/// 스키장 로고 칸 (다크 모드에서도 로고가 보이도록 항상 흰 바탕)
Widget buildResortLogoTile(BuildContext context, SkiResort resort, {double size = 60}) {
  return Container(
    width: size,
    height: size,
    padding: EdgeInsets.all(size * 0.08),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(size * 0.24),
      border: Border.all(color: context.pal.line),
    ),
    child: Image.asset(
      resort.logoAsset,
      fit: BoxFit.contain,
      errorBuilder: (_, _, _) => Icon(resort.icon, color: resort.themeColor, size: size * 0.45),
    ),
  );
}

/// 날씨 설명 → 단색 아이콘 (이모지 대신)
IconData weatherIconFor(String desc) {
  if (desc.contains('눈')) return Icons.ac_unit_rounded;
  if (desc.contains('비')) return Icons.water_drop_outlined;
  if (desc.contains('흐림')) return Icons.cloud_rounded;
  if (desc.contains('구름')) return Icons.wb_cloudy_outlined;
  if (desc.contains('안개')) return Icons.dehaze_rounded;
  return Icons.wb_sunny_outlined;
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
      showDragHandle: true,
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
        SnackBar(
          backgroundColor: Color(0xFF1E293B),
          content: Row(
            children: [
              Icon(Icons.schedule_rounded, color: context.pal.warn, size: 20),
              SizedBox(width: 8),
              Expanded(
                child: Text('새벽 슬로프 정비 시간(03:00~08:00)에는 설질 한줄평을 작성할 수 없습니다. 오전 08:00 이후에 이용해주세요!'),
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
        SnackBar(backgroundColor: context.pal.danger, content: Text('$filterError')),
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
            backgroundColor: context.pal.text,
            content: Row(
              children: [
                Icon(Icons.bolt_rounded, color: context.pal.warn, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('[${widget.resort.shortName}] 설질 한줄평이 등록되고 50P가 적립되었습니다!'),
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
                Icon(Icons.check_circle_rounded, color: context.pal.acc2, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('[${widget.resort.shortName}] 설질 한줄평이 등록되었습니다. (오늘 설질 포인트는 이미 적립되었습니다)'),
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
            child: Text('취소', style: TextStyle(color: context.pal.sub)),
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
                  backgroundColor: context.pal.text,
                  content: Text('\'$nickname\' 님을 차단했습니다. 목록에서 즉시 숨김 처리되었습니다.'),
                ),
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: context.pal.danger,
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
            color: context.pal.card,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: context.pal.line.withValues(alpha: 0.8)),
            boxShadow: [
              BoxShadow(
                color: context.pal.acct.withValues(alpha: 0.04),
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
                      color: context.pal.soft,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.downhill_skiing_rounded,
                      color: context.pal.acct,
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
                            Text(
                              '실시간 라이더 설질 한줄평',
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.bold,
                                color: context.pal.text,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: context.pal.dangerSoft,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: context.pal.dangerLine),
                              ),
                              child: Text(
                                'LIVE (${comments.length})',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: context.pal.danger,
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
                            color: context.pal.sub,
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
                  color: context.pal.bg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: context.pal.line),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          '내 설질 평가 작성',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: context.pal.text,
                          ),
                        ),
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                          decoration: BoxDecoration(
                            color: context.pal.warnSoft,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: context.pal.warn.withValues(alpha: 0.4)),
                          ),
                          child: Text(
                            '+50P 적립',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: context.pal.warn,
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
                          color: context.pal.card2,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: context.pal.line),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.schedule_rounded, size: 16, color: context.pal.sub),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '새벽 슬로프 정비 시간(03:00~08:00)에는 작성이 잠시 중단됩니다. 오전 08:00에 새롭게 오픈됩니다!',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: context.pal.sub,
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
                                  color: isSel ? context.pal.acc : context.pal.card,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: isSel ? context.pal.acct : context.pal.line,
                                  ),
                                ),
                                child: Text(
                                  '${item['emoji']} ${item['label']}',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: isSel ? FontWeight.bold : FontWeight.w500,
                                    color: isSel ? context.pal.on : context.pal.text,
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
                        color: context.pal.dangerSoft,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: context.pal.dangerLine),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.shield_outlined, size: 14, color: context.pal.danger),
                          SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              '욕설, 비방, 허위 설질 작성 시 24시간 이내 즉시 삭제 및 계정 이용에 제한이 있을 수 있습니다.',
                              style: TextStyle(fontSize: 10.5, color: context.pal.danger, height: 1.35),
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
                              color: context.pal.card,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: context.pal.line),
                            ),
                            child: TextField(
                              controller: _commentController,
                              maxLines: 1,
                              decoration: InputDecoration(
                                hintText: '지금 눈 상태는 어떤가요? (예: 얼음 살짝, 엣지 잘 먹음)',
                                hintStyle: TextStyle(fontSize: 12, color: context.pal.sub),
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
                              backgroundColor: context.pal.acc,
                              foregroundColor: context.pal.on,
                              padding: const EdgeInsets.symmetric(horizontal: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              elevation: 0,
                            ),
                            child: _isSubmitting
                                ? SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(strokeWidth: 2, color: context.pal.on),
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
                    color: context.pal.bg,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: context.pal.line),
                  ),
                  child: Column(
                    children: [
                      Icon(Icons.ac_unit_rounded, size: 28, color: context.pal.acct),
                      const SizedBox(height: 6),
                      Text(
                        '아직 오늘 등록된 ${widget.resort.shortName}의 실시간 설질 한줄평이 없습니다.\n첫 한줄평을 남기고 50P를 획득해보세요!',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, color: context.pal.sub, height: 1.4),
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
                        color: context.pal.bg,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: context.pal.line),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                                decoration: BoxDecoration(
                                  color: context.pal.soft,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: context.pal.line),
                                ),
                                child: Text(
                                  '${c.snowConditionEmoji} ${c.snowCondition}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: context.pal.acct,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                c.authorName,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.bold,
                                  color: context.pal.text,
                                ),
                              ),
                              const Spacer(),
                              Text(
                                timeAgo,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: context.pal.sub,
                                ),
                              ),
                              const SizedBox(width: 4),
                              if (c.isMyComment)
                                IconButton(
                                  icon: Icon(Icons.delete_outline_rounded, size: 16, color: context.pal.sub),
                                  tooltip: '한줄평 삭제',
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(),
                                  onPressed: () {
                                    showDialog(
                                      context: context,
                                      builder: (ctx) => AlertDialog(
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                                        title: Row(
                                          children: [
                                            Icon(Icons.delete_outline_rounded, color: context.pal.danger, size: 22),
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
                                            child: Text('취소', style: TextStyle(color: context.pal.sub)),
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
                                              backgroundColor: context.pal.danger,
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
                                  icon: Icon(Icons.more_vert, size: 16, color: context.pal.sub),
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(),
                                  itemBuilder: (ctx) => [
                                    PopupMenuItem(
                                      value: 'hide',
                                      child: Row(
                                        children: [
                                          Icon(Icons.visibility_off_outlined, size: 15, color: context.pal.text),
                                          SizedBox(width: 6),
                                          Text('이 한줄평 피드에서 즉시 숨기기', style: TextStyle(fontSize: 12.5)),
                                        ],
                                      ),
                                    ),
                                    PopupMenuItem(
                                      value: 'report',
                                      child: Row(
                                        children: [
                                          Icon(Icons.flag_outlined, size: 15, color: context.pal.warn),
                                          SizedBox(width: 6),
                                          Text('한줄평 신고하기 (24h 검토)', style: TextStyle(fontSize: 12.5)),
                                        ],
                                      ),
                                    ),
                                    PopupMenuItem(
                                      value: 'block',
                                      child: Row(
                                        children: [
                                          Icon(Icons.block_rounded, size: 15, color: context.pal.danger),
                                          SizedBox(width: 6),
                                          Text('작성자 차단하기', style: TextStyle(fontSize: 12.5, color: context.pal.danger)),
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
                                      SnackBar(
                                        backgroundColor: context.pal.text,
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
                                          SnackBar(
                                            backgroundColor: context.pal.text,
                                            content: Text('신고가 접수되어 피드에서 즉시 숨김 처리되었습니다. 공정 검증을 거쳐 이용 제한 조치가 적용됩니다.'),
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
                            style: TextStyle(
                              fontSize: 13,
                              color: context.pal.text,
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
                                      color: context.pal.sub,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      '${c.likes}',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: context.pal.sub,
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
  static const String _kOpen = '운영 중';
  static const String _kAll = '전체';

  String? _filter;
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

  /// 최상급(검정)은 다크 모드에서 안 보이므로 회색으로
  Color _diffColor(SlopeDifficulty d) =>
      d == SlopeDifficulty.extreme ? const Color(0xFF9CA3AF) : d.color;

  Widget _filterChip(String label, int count, bool selected) {
    final pal = context.pal;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: selected ? pal.acc : pal.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: selected ? pal.acc : pal.line),
        ),
        child: InkWell(
          key: label == _kOpen ? const ValueKey('slope_only_open_chip') : null,
          borderRadius: BorderRadius.circular(22),
          onTap: () => setState(() => _filter = label),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 9),
            child: Text(
              '$label $count',
              style: TextStyle(
                fontSize: 14,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                color: selected ? pal.on : pal.text,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _sessionPill(String label) {
    final pal = context.pal;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: pal.card2,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(label, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: pal.sub)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final slopes = widget.resort.detailedSlopes;

    return ValueListenableBuilder<SlopeLiveSnapshot?>(
      valueListenable: SlopeLiveService.instance.snapshotNotifier,
      builder: (context, snapshot, _) {
        final live = snapshot?.resorts[widget.resort.id];
        final hasLiveInfo = live != null && live.isOk;
        final hasStatuses = hasLiveInfo && live.hasLiveSlopes;
        LiveSlopeStatus? statusOf(DetailedSlope s) => hasStatuses ? live.findSlopeStatus(s.name) : null;
        bool isOpen(DetailedSlope s) => statusOf(s)?.isOpen ?? false;

        final openCount = slopes.where(isOpen).length;
        final diffs = [
          for (final d in SlopeDifficulty.values)
            if (slopes.any((s) => s.difficulty == d)) d,
        ];
        final filters = [if (hasStatuses) _kOpen, _kAll, ...diffs.map((d) => d.label)];
        var filter = _filter ?? (hasStatuses && openCount > 0 ? _kOpen : _kAll);
        if (!filters.contains(filter)) filter = _kAll;

        int countFor(String f) {
          if (f == _kOpen) return openCount;
          if (f == _kAll) return slopes.length;
          return slopes.where((s) => s.difficulty.label == f).length;
        }

        final shown = filter == _kOpen
            ? slopes.where(isOpen).toList()
            : filter == _kAll
                ? List<DetailedSlope>.from(slopes)
                : slopes.where((s) => s.difficulty.label == filter).toList();
        if (hasStatuses) {
          final idx = {for (var i = 0; i < shown.length; i++) shown[i]: i};
          shown.sort((a, b) {
            final ao = isOpen(a), bo = isOpen(b);
            if (ao != bo) return ao ? -1 : 1;
            return idx[a]!.compareTo(idx[b]!);
          });
        }

        final updated = snapshot?.formattedUpdatedTime ?? '';
        final String caption;
        if (hasStatuses && updated.isNotEmpty) {
          caption = '${updated.replaceAll(' 기준', '')} 공식 홈페이지 기준';
        } else if (hasLiveInfo) {
          caption = '공식 사이트에 개별 오픈 정보 없음';
        } else {
          caption = '실시간 운영 정보 미제공';
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text.rich(
                  TextSpan(children: [
                    TextSpan(text: '슬로프', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: pal.text)),
                    TextSpan(text: ' ${slopes.length}', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: pal.sub)),
                  ]),
                ),
                const Spacer(),
                InkWell(
                  onTap: hasLiveInfo ? _refreshLiveSlopes : null,
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_isRefreshing) ...[
                          SizedBox(
                            width: 11,
                            height: 11,
                            child: CircularProgressIndicator(strokeWidth: 1.6, color: pal.sub),
                          ),
                          const SizedBox(width: 6),
                        ],
                        Text(caption, style: TextStyle(fontSize: 12.5, color: pal.sub)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            if (live != null && live.isPreSeason) ...[
              const SizedBox(height: 6),
              Text('시즌 오픈 준비중이라 아직 운영하는 슬로프가 없어요.',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: pal.warn)),
            ],
            const SizedBox(height: 14),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [for (final f in filters) _filterChip(f, countFor(f), f == filter)],
              ),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 14,
              runSpacing: 6,
              children: [
                for (final d in diffs)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(color: _diffColor(d), borderRadius: BorderRadius.circular(3)),
                      ),
                      const SizedBox(width: 5),
                      Text(d.label, style: TextStyle(fontSize: 12.5, color: pal.sub)),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Divider(height: 1, thickness: 1, color: pal.line),
            if (shown.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 28),
                child: Center(
                  child: Text(
                    filter == _kOpen ? '지금 운영 중인 슬로프가 없어요.' : '해당하는 슬로프가 없어요.',
                    style: TextStyle(fontSize: 13.5, color: pal.sub, fontWeight: FontWeight.w600),
                  ),
                ),
              )
            else
              for (final slope in shown) ...[
                _buildSlopeRow(slope, statusOf(slope), hasStatuses),
                Divider(height: 1, thickness: 1, color: pal.line),
              ],
          ],
        );
      },
    );
  }

  Widget _buildSlopeRow(DetailedSlope slope, LiveSlopeStatus? status, bool hasStatuses) {
    final pal = context.pal;
    final open = status?.isOpen ?? false;
    final dim = hasStatuses && !open;
    final color = _diffColor(slope.difficulty);
    final specs = [
      if (slope.length.isNotEmpty) slope.length,
      if (slope.slopeDegree.isNotEmpty) '평균 ${slope.slopeDegree}',
    ].join(' · ');

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        children: [
          Container(
            width: 4,
            height: specs.isEmpty ? 24 : 42,
            decoration: BoxDecoration(
              color: dim ? color.withValues(alpha: 0.45) : color,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 7,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      slope.name,
                      style: TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                        color: dim ? pal.sub : pal.text,
                      ),
                    ),
                    Text(
                      slope.difficulty.label,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: dim ? color.withValues(alpha: 0.6) : color,
                      ),
                    ),
                    if (open) ...[
                      if (status!.day) _sessionPill('주간'),
                      if (status.night) _sessionPill('야간'),
                      if (status.late) _sessionPill('심야'),
                    ],
                  ],
                ),
                if (specs.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(specs, style: TextStyle(fontSize: 13, color: pal.sub)),
                ],
              ],
            ),
          ),
          if (hasStatuses) ...[
            const SizedBox(width: 10),
            if (open)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: pal.soft,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text('운영 중', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: pal.acct)),
              )
            else
              Text('미운영', style: TextStyle(fontSize: 13, color: pal.sub)),
          ],
        ],
      ),
    );
  }
}
