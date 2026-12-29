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
    await Future.wait(
      kSkiResorts.map((resort) async {
        await WeatherService.fetchWeather(resort, forceRefresh: forceRefresh);
      }),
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
                      decoration: BoxDecoration(color: resort.themeColor.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(8)),
                      child: Icon(Icons.map_rounded, color: resort.themeColor, size: 20),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text('${resort.name} 슬로프 맵', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                    ),
                    IconButton(icon: const Icon(Icons.close), visualDensity: VisualDensity.compact, onPressed: () => Navigator.of(context).pop()),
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
                  decoration: BoxDecoration(color: const Color(0xFF0F172A), borderRadius: BorderRadius.circular(12)),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: InteractiveViewer(
                      minScale: 0.5,
                      maxScale: 6.0,
                      child: Image.asset(resort.trailMapAsset, fit: BoxFit.contain, filterQuality: FilterQuality.high),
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
    // 옆에서 밀려 들어오는 페이지 + 상단 고정 헤더(뒤로가기 · 로고 · 이름)
    Navigator.of(context).push(
      CupertinoPageRoute(
        builder: (sheetContext) {
          final pal = sheetContext.pal;
          return Scaffold(
            backgroundColor: pal.bg,
            appBar: AppBar(
              backgroundColor: pal.bg,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              scrolledUnderElevation: 0.5,
              titleSpacing: 0,
              leading: IconButton(
                tooltip: '뒤로',
                icon: Icon(Icons.arrow_back_ios_new_rounded, color: pal.text, size: 22),
                onPressed: () => Navigator.of(sheetContext).pop(),
              ),
              title: Row(
                children: [
                  buildResortLogoTile(sheetContext, resort, size: 36),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          resort.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, letterSpacing: -0.4, color: pal.text),
                        ),
                        Text(resort.region, style: TextStyle(fontSize: 12, color: pal.sub)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            body: Builder(
              builder: (context) {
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
                          padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
                          children: [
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
                  const SizedBox(height: 18),
                            // 슬로프 맵
                            Row(
                              key: mapKey,
                              children: [
                                Text(
                                  '슬로프 맵',
                                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: pal.text),
                                ),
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
            ),
          );
        },
      ),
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
            weather != null ? '${weather.weatherDesc} · 체감 ${weather.apparentTemp.toStringAsFixed(1)}°' : '날씨 정보를 불러오지 못했어요',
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
          Text(
            live != null && live.isBySchedule ? '오픈 슬로프 · 공지 기준' : '오픈 슬로프',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 13, color: pal.sub),
          ),
          const SizedBox(height: 8),
          if (hasLive)
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '${live.openCount}',
                    style: TextStyle(fontSize: 34, fontWeight: FontWeight.w800, letterSpacing: -1.2, color: pal.acct),
                  ),
                  TextSpan(
                    text: ' / ${live.totalCount}',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: pal.sub),
                  ),
                ],
              ),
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
            child: LinearProgressIndicator(key: const ValueKey('slope_open_progress'), value: ratio, minHeight: 7, backgroundColor: pal.card2, color: pal.acct),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoStrip(BuildContext context, SkiResort resort, ResortWeather? weather) {
    final pal = context.pal;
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
    Widget bar() => Container(width: 1, height: 16, margin: const EdgeInsets.symmetric(horizontal: 12), color: pal.line);
    return _detailCard(
      context,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              kv('바람', weather != null ? '${weather.windSpeed.toStringAsFixed(1)}m/s' : '-'),
              bar(),
              kv('습도', weather != null ? '${weather.humidity}%' : '-'),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('운영', style: TextStyle(fontSize: 13, height: 1.4, color: pal.sub)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  resort.operatingHours,
                  style: TextStyle(fontSize: 13.5, height: 1.4, fontWeight: FontWeight.w700, color: pal.text),
                ),
              ),
            ],
          ),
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
              Text(
                days.isEmpty ? '예보' : '${days.length}일 예보',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: pal.text),
              ),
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
                      decoration: BoxDecoration(color: i == 0 ? pal.card2 : Colors.transparent, borderRadius: BorderRadius.circular(12)),
                      child: Column(
                        children: [
                          Text(dayLabel(days[i].dayName), style: TextStyle(fontSize: 12.5, color: pal.sub)),
                          const SizedBox(height: 8),
                          Icon(weatherIconFor(days[i].weatherDesc), size: 22, color: days[i].snowfall > 0 ? pal.acct : pal.sub),
                          const SizedBox(height: 8),
                          Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: '${days[i].maxTemp.round()}°',
                                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: pal.text),
                                ),
                                TextSpan(
                                  text: ' ${days[i].minTemp.round()}°',
                                  style: TextStyle(fontSize: 13, color: pal.sub),
                                ),
                              ],
                            ),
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

  @override
  Widget build(BuildContext context) {
    final list = RefreshIndicator(
      onRefresh: () async {
        await Future.wait([_loadAllWeathers(forceRefresh: true), _loadLiveSlopes(forceRefresh: true)]);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('전체 스키장 실시간 날씨 및 슬로프 현황을 갱신했습니다.')));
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
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('전체 스키장 실시간 날씨를 갱신했습니다.')));
            },
          ),
        ],
      ),
      body: list,
    );
  }

  Widget _buildResortRow(BuildContext context, SkiResort resort, ResortWeather? weather, ResortLiveSlopeData? live, int camCount) {
    final pal = context.pal;
    final hasLive = live != null && live.hasLiveSlopes && live.totalCount > 0;
    final ratio = hasLive ? (live.openCount / live.totalCount).clamp(0.0, 1.0) : 0.0;
    final String statusLabel;
    if (live != null && live.isPreSeason) {
      statusLabel = live.preSeasonLabel;
    } else if (hasLive) {
      statusLabel = live.isBySchedule ? '공지 일정 기준' : '오픈 슬로프';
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
                          TextSpan(
                            children: [
                              TextSpan(
                                text: resort.shortName,
                                style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, color: pal.text),
                              ),
                              TextSpan(
                                text: ' ${resort.region}',
                                style: TextStyle(fontSize: 12.5, color: pal.sub),
                              ),
                            ],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: hasLive ? '${live.openCount}' : '-',
                              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: hasLive ? pal.acct : pal.sub),
                            ),
                            if (hasLive)
                              TextSpan(
                                text: ' / ${live.totalCount}',
                                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: pal.sub),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(weather != null ? weatherIconFor(weather.weatherDesc) : Icons.cloud_outlined, size: 15, color: pal.sub),
                      const SizedBox(width: 4),
                      Text(weather != null ? '${weather.temp.toStringAsFixed(1)}°' : '-', style: TextStyle(fontSize: 12.5, color: pal.sub)),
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
                    child: LinearProgressIndicator(value: ratio, minHeight: 4, backgroundColor: pal.card2, color: pal.acct),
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
// 라운지 맨 위: 오늘 설질 (한 번 눌러 남기기 + 스키장별 요약 + 다른 스키장 소식)
// -------------------------------------------------------------
class SnowConditionOption {
  final String label; // 서버 저장값
  final String short; // 버튼 표시
  final String emoji;
  final String sentence; // 요약 문장
  const SnowConditionOption(this.label, this.short, this.emoji, this.sentence);
}

const List<SnowConditionOption> kSnowConditions = [
  SnowConditionOption('파우더/건설', '파우더', '❄️', '파우더예요'),
  SnowConditionOption('양호/양설', '좋아요', '✨', '눈이 좋아요'),
  SnowConditionOption('빙판/아이스', '빙판', '🧊', '빙판이에요'),
  SnowConditionOption('감자/강설', '감자', '🥔', '감자밭이에요'),
  SnowConditionOption('슬러시/봄눈', '슬러시', '☀️', '슬러시예요'),
];

/// 스키장 한 곳의 최근 설질 요약 (가장 최근에 소식이 있던 하루 기준, 한 사람은 마지막 의견 한 번만 집계)
class SnowSummary {
  final SnowConditionOption top;
  final int topVotes;
  final int voters;
  final Map<String, int> votes; // 설질별 인원
  final int daysAgo; // 0 = 오늘 (새벽 3시 기준)
  final LiveSnowComment latest;
  final LiveSnowComment? latestText; // 글이 있는 최신 한줄평
  final List<LiveSnowComment> comments;
  const SnowSummary({
    required this.top,
    required this.topVotes,
    required this.voters,
    required this.votes,
    required this.daysAgo,
    required this.latest,
    required this.latestText,
    required this.comments,
  });

  bool get isToday => daysAgo == 0;

  /// 1등이 동점이라 하나로 말할 수 없는 상태
  bool get isSplit => votes.values.where((v) => v == topVotes).length > 1;

  static DateTime _sessionDay(DateTime t) {
    final d = t.subtract(const Duration(hours: 3));
    return DateTime.utc(d.year, d.month, d.day);
  }

  /// [comments]는 같은 스키장의 최신순 목록
  static SnowSummary? of(List<LiveSnowComment> comments, DateTime now) {
    if (comments.isEmpty) return null;
    final day = _sessionDay(comments.first.createdAt);
    final sameDay = comments.where((c) => _sessionDay(c.createdAt) == day).toList();
    final seen = <String>{};
    final votes = <String, int>{};
    for (final c in sameDay) {
      if (!seen.add(c.authorUid ?? c.authorName)) continue;
      votes[c.snowCondition] = (votes[c.snowCondition] ?? 0) + 1;
    }
    // 동점이면 더 최근 의견 (votes는 최신순으로 채워짐)
    final top = votes.entries.reduce((a, b) => b.value > a.value ? b : a);
    return SnowSummary(
      top: kSnowConditions.firstWhere(
        (o) => o.label == top.key,
        orElse: () => SnowConditionOption(top.key, top.key, sameDay.first.snowConditionEmoji, top.key),
      ),
      topVotes: top.value,
      voters: seen.length,
      votes: votes,
      daysAgo: _sessionDay(now).difference(day).inDays,
      latest: sameDay.first,
      latestText: sameDay.where((c) => c.content.trim().isNotEmpty).firstOrNull,
      comments: sameDay,
    );
  }
}

class LoungeSnowTodayCard extends StatefulWidget {
  final Stream<List<LiveSnowComment>>? customStream; // 테스트용
  final Future<void> Function(String action)? customSave; // 테스트용: 서버 대신 호출
  const LoungeSnowTodayCard({super.key, this.customStream, this.customSave});

  @override
  State<LoungeSnowTodayCard> createState() => _LoungeSnowTodayCardState();
}

class _LoungeSnowTodayCardState extends State<LoungeSnowTodayCard> {
  String? _resortId;
  bool _busy = false;
  late final Stream<List<LiveSnowComment>> _stream =
      widget.customStream ?? AppFirebaseService.instance.streamLiveSnowComments(includePast: true);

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

  String _whenLabel(SnowSummary s) =>
      s.isToday ? _timeAgo(s.latest.createdAt) : (s.daysAgo == 1 ? '어제' : '${s.daysAgo}일 전');

  void _snack(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _run(Future<void> Function() job) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await job();
    } catch (e) {
      debugPrint('snow vote error: $e');
      if (mounted) {
        _snack(
          '$e'.contains('permission-denied')
              ? '로그인 연결이 만료됐어요. 로그아웃 후 다시 로그인해 주세요.'
              : '등록하지 못했어요. 인터넷 연결을 확인하고 다시 시도해 주세요.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// 한 번 눌러 설질 남기기 ([mine]: 오늘 이 스키장에 내가 남긴 것, 최신순)
  /// - 다른 버튼: 바꾸기. 써둔 한마디가 있으면 새 설질에 맞게 고칠지 먼저 확인
  /// - 같은 버튼: 취소. 써둔 한마디가 있으면 함께 지워진다고 먼저 확인
  Future<void> _vote(SkiResort resort, SnowConditionOption o, List<LiveSnowComment> mine) async {
    if (!ensureUserLoggedIn(context, actionName: '오늘 설질 남기기')) return;
    if (checkUserSanctionAndAlert(context)) return;
    HapticFeedback.selectionClick();
    final current = mine.firstOrNull;

    if (current == null) {
      await _run(() async {
        if (widget.customSave != null) return widget.customSave!('add ${o.label}');
        final awarded = await AppFirebaseService.instance.addLiveSnowComment(
          LiveSnowComment(
            id: '',
            resortId: resort.id,
            resortName: resort.name,
            authorName: gCurrentUser?.nickname ?? '익명의 라이더',
            authorUid: gCurrentUser?.id,
            content: '',
            snowCondition: o.label,
            snowConditionEmoji: o.emoji,
            createdAt: DateTime.now(),
          ),
        );
        if (mounted) _snack(awarded ? '알려줘서 고마워요! 50P가 적립됐어요.' : '알려줘서 고마워요!');
      });
      return;
    }

    if (current.snowCondition != o.label) {
      String? text;
      if (current.content.trim().isNotEmpty) {
        text = await showDialog<String>(
          context: context,
          builder: (_) => _SnowTextDialog(
            initial: current.content,
            title: '${o.emoji} ${o.short}${o.short == '빙판' ? '으로' : '로'} 바꿀까요?',
            note: '전에 쓴 한마디가 지금 설질과 맞는지 확인해 주세요. 비워두면 한마디는 지워져요.',
            saveLabel: '바꾸기',
          ),
        );
        if (text == null || !mounted) return; // 취소하면 설질도 그대로
      }
      await _run(() => _update(current, option: o, content: text));
      return;
    }

    final texts = mine.where((c) => c.content.trim().isNotEmpty).length;
    if (texts > 0) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('오늘 설질을 취소할까요?', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          content: Text(texts > 1 ? '오늘 ${resort.shortName}에 쓴 한마디 $texts개도 함께 지워져요.' : '써둔 한마디도 함께 지워져요.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text('그대로 두기', style: TextStyle(color: context.pal.sub)),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text('모두 지우기', style: TextStyle(fontWeight: FontWeight.w800, color: context.pal.danger)),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    await _run(() async {
      final ids = mine.map((c) => c.id).toList();
      if (widget.customSave != null) return widget.customSave!('delete ${ids.join(',')}');
      await AppFirebaseService.instance.deleteMyLiveSnowComments(ids);
      if (mounted) _snack('취소했어요.');
    });
  }

  Future<void> _update(LiveSnowComment c, {SnowConditionOption? option, String? content}) =>
      widget.customSave?.call('update ${c.id} ${option?.label} $content') ??
      AppFirebaseService.instance.updateLiveSnowComment(
        c.id,
        condition: option?.label,
        emoji: option?.emoji,
        content: content,
      );

  Future<void> _addText(LiveSnowComment mine) async {
    final text = await showDialog<String>(
      context: context,
      builder: (_) => _SnowTextDialog(
        initial: mine.content,
        title: mine.content.trim().isEmpty ? '한마디 덧붙이기' : '한마디 고치기',
        note: mine.content.trim().isEmpty ? null : '비워두면 한마디만 지워지고 설질은 남아요.',
      ),
    );
    if (text == null || !mounted || text == mine.content.trim()) return;
    await _run(() => _update(mine, content: text));
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<List<LiveSnowComment>>(
    stream: _stream,
    builder: (context, snapshot) {
      final now = DateTime.now();
      final byResort = <String, List<LiveSnowComment>>{};
      for (final c in snapshot.data ?? const <LiveSnowComment>[]) {
        if (c.shouldHide || (gCurrentUser?.isUserBlocked(c.authorUid ?? c.authorName) ?? false)) continue;
        (byResort[c.resortId] ??= []).add(c);
      }
      final summaries = {
        for (final e in byResort.entries) e.key: SnowSummary.of(e.value, now)!,
      };
      return _card(summaries, now, loading: !snapshot.hasData && !snapshot.hasError);
    },
  );

  Widget _card(Map<String, SnowSummary> summaries, DateTime now, {required bool loading}) {
    final pal = context.pal;
    final home = gCurrentUser?.homeResort ?? '';
    bool isHome(SkiResort r) => home.isNotEmpty && isSameSkiResortName(r.name, home);
    int todayVoters(SkiResort r) => (summaries[r.id]?.isToday ?? false) ? summaries[r.id]!.voters : 0;

    // 내 베이스 → 오늘 소식이 많은 곳 → 원래 순서
    final resorts = List<SkiResort>.from(kSkiResorts);
    final order = {for (var i = 0; i < kSkiResorts.length; i++) kSkiResorts[i].id: i};
    resorts.sort((a, b) {
      if (isHome(a) != isHome(b)) return isHome(a) ? -1 : 1;
      final d = todayVoters(b) - todayVoters(a);
      return d != 0 ? d : order[a.id]! - order[b.id]!;
    });
    final resort = resorts.firstWhere((r) => r.id == _resortId, orElse: () => resorts.first);
    final summary = summaries[resort.id];
    final myToday = (summary?.isToday ?? false)
        ? summary!.comments.where((c) => gCurrentUser != null && c.authorUid == gCurrentUser!.id).toList()
        : <LiveSnowComment>[];
    final mine = myToday.firstOrNull;
    final writable = AppFirebaseService.isSnowCommentWritable(now);

    return AppCard(
      padding: const EdgeInsets.fromLTRB(0, 10, 0, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
            children: [
              Text('오늘 설질', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: pal.text)),
              const SizedBox(width: 6),
              Container(width: 5, height: 5, decoration: BoxDecoration(color: pal.danger, shape: BoxShape.circle)),
              const Spacer(),
              if (mine != null && writable) ...[
                _link(mine.content.trim().isEmpty ? '한마디 덧붙이기' : '한마디 고치기', () => _addText(mine)),
                const SizedBox(width: 6),
              ],
              _link('한줄평 보기', () => _openFullSheet(resort)),
            ],
          ),
          ),
          const SizedBox(height: 4),
          SizedBox(
            // 폰 글씨 크기를 키워도 잘리지 않게 글씨에 맞춰 높이 조절
            height: 20 + MediaQuery.textScalerOf(context).scale(16),
            // 카드 끝까지 스크롤되게 해 글자가 여백에서 끊겨 보이지 않게 함
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              itemCount: resorts.length,
              separatorBuilder: (_, __) => const SizedBox(width: 6),
              itemBuilder: (context, i) {
                final r = resorts[i];
                final n = todayVoters(r);
                // 오늘 소식이 있는 곳은 인원 표시 (이모지는 줄 높이를 키워 글자가 잘려서 쓰지 않음)
                return AppChip(
                  label: n > 0 ? '${r.shortName} $n' : r.shortName,
                  selected: r.id == resort.id,
                  onTap: () => setState(() => _resortId = r.id),
                );
              },
            ),
          ),
          const SizedBox(height: 9),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: _summaryLine(resort, summary, loading, writable),
          ),
          if (summary != null && summary.isToday && summary.latestText != null) _textLine(resort, summary),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
            children: [
              for (final o in kSnowConditions) ...[
                if (o != kSnowConditions.first) const SizedBox(width: 5),
                Expanded(child: _voteButton(resort, o, myToday, writable, (summary?.isToday ?? false) ? summary!.votes[o.label] ?? 0 : 0)),
              ],
            ],
          ),
          ),
        ],
      ),
    );
  }

  Widget _link(String label, VoidCallback onTap) => InkWell(
    borderRadius: BorderRadius.circular(8),
    onTap: _busy ? null : onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      child: Text(
        label,
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: context.pal.acct),
      ),
    ),
  );

  /// 요약 한 줄: 오늘 소식 → 없으면 질문과 지난 소식
  Widget _summaryLine(SkiResort resort, SnowSummary? s, bool loading, bool writable) {
    final pal = context.pal;
    final String strong;
    final String weak;
    if (loading) {
      strong = '';
      weak = '불러오는 중이에요';
    } else if (s != null && s.isToday) {
      strong = s.isSplit ? '의견이 갈려요' : '${s.top.emoji} ${s.top.sentence}';
      weak = [
        if (s.isSplit) '${s.voters}명 참여' else if (s.voters > 1) '${s.voters}명 중 ${s.topVotes}명',
        _whenLabel(s),
      ].join(' · ');
    } else {
      strong = writable ? '지금 ${resort.shortName} 눈 어때요?' : '오전 8시부터 남길 수 있어요';
      weak = s == null ? '첫 소식을 남겨주세요' : s.isSplit ? '${_whenLabel(s)} 의견 갈림' : '${_whenLabel(s)} ${s.top.short}';
    }
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: s != null && s.isToday ? () => _openFullSheet(resort) : null,
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: strong,
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: pal.text),
            ),
            TextSpan(
              text: strong.isEmpty ? weak : '  $weak',
              style: TextStyle(fontSize: 12.5, color: pal.sub),
            ),
          ],
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }

  /// 오늘 한마디 한 줄: 쓴 사람과 최신 글, 더 있으면 "외 N개". 누르면 전체 목록
  Widget _textLine(SkiResort resort, SnowSummary s) {
    final pal = context.pal;
    final c = s.latestText!;
    final more = s.comments.where((e) => e.content.trim().isNotEmpty).length - 1;
    return InkWell(
      onTap: () => _openFullSheet(resort),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 5, 14, 1),
        child: Row(
          children: [
            Expanded(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: '${c.snowConditionEmoji} ${c.authorName}  ',
                      style: TextStyle(fontWeight: FontWeight.w700, color: pal.sub),
                    ),
                    TextSpan(text: c.content.trim().replaceAll('\n', ' ')),
                  ],
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12.5, color: pal.text),
              ),
            ),
            if (more > 0) ...[
              const SizedBox(width: 8),
              Text('외 $more개', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: pal.acct)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _voteButton(SkiResort resort, SnowConditionOption o, List<LiveSnowComment> mine, bool writable, int count) {
    final pal = context.pal;
    final sel = mine.firstOrNull?.snowCondition == o.label;
    return Semantics(
      button: true,
      selected: sel,
      child: Material(
        color: sel ? pal.acc : pal.card2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: sel ? pal.acc : pal.line),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: writable && !_busy ? () => _vote(resort, o, mine) : null,
          child: Opacity(
            opacity: writable ? 1 : 0.45,
            child: Container(
              height: 32 + MediaQuery.textScalerOf(context).scale(16),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: FittedBox(
                child: Text(
                  // 윗줄: 이모지와 오늘 누른 인원, 아랫줄: 설질
                  '${o.emoji}${count > 0 ? ' $count' : ''}\n${o.short}',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: sel ? pal.on : pal.text,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 설질을 누른 뒤 한마디 덧붙이기
class _SnowTextDialog extends StatefulWidget {
  final String initial;
  final String title;
  final String? note;
  final String saveLabel;
  const _SnowTextDialog({required this.initial, required this.title, this.note, this.saveLabel = '저장'});

  @override
  State<_SnowTextDialog> createState() => _SnowTextDialogState();
}

class _SnowTextDialogState extends State<_SnowTextDialog> {
  late final TextEditingController _text = TextEditingController(text: widget.initial);
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _save() {
    final t = _text.text.trim();
    final error = t.isEmpty ? null : ContentFilterService.validate(t);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.pop(context, t);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    title: Text(widget.title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
    scrollable: true,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.note != null) ...[
          Text(widget.note!, style: TextStyle(fontSize: 13, height: 1.45, color: context.pal.sub)),
          const SizedBox(height: 10),
        ],
    TextField(
      controller: _text,
      autofocus: true,
      maxLength: 60,
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => _save(),
      decoration: InputDecoration(
        hintText: '예: 상단은 얼었고 하단은 괜찮아요',
        errorText: _error,
        errorMaxLines: 3,
        suffixIcon: IconButton(
          tooltip: '한마디 비우기',
          icon: Icon(Icons.close_rounded, size: 18, color: context.pal.sub),
          onPressed: _text.clear,
        ),
      ),
    ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text('취소', style: TextStyle(color: context.pal.sub)),
      ),
      TextButton(
        onPressed: _save,
        child: Text(widget.saveLabel, style: TextStyle(fontWeight: FontWeight.w800, color: context.pal.acct)),
      ),
    ],
  );
}

// -------------------------------------------------------------
// ❄️ 실시간 라이더 설질 한줄평 위젯 (2.0: 라운지 '오늘 설질'에서 시트로 열림)
// -------------------------------------------------------------
class ResortLiveSnowReviewSection extends StatefulWidget {
  final SkiResort resort;
  final Stream<List<LiveSnowComment>>? customStream; // 테스트용
  const ResortLiveSnowReviewSection({super.key, required this.resort, this.customStream});

  @override
  State<ResortLiveSnowReviewSection> createState() => _ResortLiveSnowReviewSectionState();
}

class _ResortLiveSnowReviewSectionState extends State<ResortLiveSnowReviewSection> {
  final TextEditingController _commentController = TextEditingController();
  String _selectedCondition = '파우더/건설';
  String _selectedEmoji = '❄️';
  bool _isSubmitting = false;
  LiveSnowComment? _mine; // 오늘 이 스키장에 이미 남긴 것 (있으면 새 글 대신 고치기)
  String? _filledId;

  /// 내가 남긴 것을 작성 칸에 한 번만 채워둠
  void _syncMine(List<LiveSnowComment> comments) {
    _mine = comments.where((c) => gCurrentUser != null && c.authorUid == gCurrentUser!.id).firstOrNull;
    if (_mine == null) {
      _filledId = null;
      return;
    }
    if (_filledId == _mine!.id || _isSubmitting) return;
    _filledId = _mine!.id;
    if (_conditions.any((o) => o['label'] == _mine!.snowCondition)) {
      _selectedCondition = _mine!.snowCondition;
      _selectedEmoji = _mine!.snowConditionEmoji;
    }
    if (_commentController.text.isEmpty) {
      final text = _mine!.content;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _commentController.text.isEmpty) _commentController.text = text;
      });
    }
  }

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
              Expanded(child: Text('새벽 슬로프 정비 시간(03:00~08:00)에는 설질 한줄평을 작성할 수 없습니다. 오전 08:00 이후에 이용해주세요!')),
            ],
          ),
        ),
      );
      return;
    }

    final text = _commentController.text.trim();
    final mine = _mine;
    if (text.isEmpty && mine == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('설질 한줄평 내용을 입력해주세요.')));
      return;
    }

    // 🛡️ 실시간 비속어/유해 콘텐츠 자동 필터링 (Apple Guideline 1.2)
    final filterError = text.isEmpty ? null : ContentFilterService.validate(text);
    if (filterError != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(backgroundColor: context.pal.danger, content: Text('$filterError')));
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      if (mine != null) {
        await AppFirebaseService.instance.updateLiveSnowComment(
          mine.id,
          condition: _selectedCondition == mine.snowCondition ? null : _selectedCondition,
          emoji: _selectedEmoji,
          content: text,
        );
        if (!mounted) return;
        FocusScope.of(context).unfocus();
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('오늘 설질을 고쳤어요.')));
        return;
      }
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
                Expanded(child: Text('[${widget.resort.shortName}] 설질 한줄평이 등록되고 50P가 적립되었습니다!')),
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
                Expanded(child: Text('[${widget.resort.shortName}] 설질 한줄평이 등록되었습니다. (오늘 설질 포인트는 이미 적립되었습니다)')),
              ],
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        // 서버 로그인 연결이 풀린 경우 (보안 규칙에서 거부) 해결 방법을 안내
        final message = '$e'.contains('permission-denied')
            ? '로그인 연결이 만료됐어요. 로그아웃 후 다시 로그인해 주세요.'
            : '한줄평을 등록하지 못했어요. 인터넷 연결을 확인하고 다시 시도해 주세요.';
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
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
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(SnackBar(backgroundColor: context.pal.text, content: Text('\'$nickname\' 님을 차단했습니다. 목록에서 즉시 숨김 처리되었습니다.')));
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
      stream: widget.customStream ?? AppFirebaseService.instance.streamLiveSnowComments(resortId: widget.resort.id),
      builder: (context, snapshot) {
        final rawComments = snapshot.data ?? [];
        final all = rawComments.where((c) {
          if (c.shouldHide) return false;
          if (gCurrentUser != null && gCurrentUser!.isUserBlocked(c.authorUid ?? c.authorName)) return false;
                if (isBlockedByUser(c.authorUid)) return false;
          return true;
        }).toList();
        _syncMine(all);
        // 목록은 글을 쓴 것만, 버튼만 누른 사람은 인원수로만 표시
        final comments = all.where((c) => c.content.trim().isNotEmpty).toList();
        final voters = all.map((c) => c.authorUid ?? c.authorName).toSet().length;

        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: context.pal.card,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: context.pal.line.withValues(alpha: 0.8)),
            boxShadow: [BoxShadow(color: context.pal.acct.withValues(alpha: 0.04), blurRadius: 10, offset: const Offset(0, 3))],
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
                    decoration: BoxDecoration(color: context.pal.soft, borderRadius: BorderRadius.circular(10)),
                    child: Icon(Icons.downhill_skiing_rounded, color: context.pal.acct, size: 20),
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
                              style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold, color: context.pal.text),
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
                                style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: context.pal.danger),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(voters > 0 ? '오늘 $voters명이 설질을 남겼어요' : '매일 갱신되는 오늘 라이더들의 생생한 슬로프 평가', style: TextStyle(fontSize: 11, color: context.pal.sub)),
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
                          _mine == null ? '내 설질 평가 작성' : '내가 남긴 설질 고치기',
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: context.pal.text),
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
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: context.pal.warn),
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
                                style: TextStyle(fontSize: 11.5, color: context.pal.sub, fontWeight: FontWeight.w500),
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
                                    border: Border.all(color: isSel ? context.pal.acct : context.pal.line),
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
                                  ? SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: context.pal.on))
                                  : Text(_mine == null ? '등록' : '수정', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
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
                        voters > 0
                            ? '아직 한마디를 쓴 사람은 없어요.\n눈 상태를 한마디로 알려주세요!'
                            : '아직 오늘 등록된 ${widget.resort.shortName}의 실시간 설질 한줄평이 없습니다.\n첫 한줄평을 남기고 50P를 획득해보세요!',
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
                                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: context.pal.acct),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                c.authorName,
                                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: context.pal.text),
                              ),
                              const Spacer(),
                              Text(timeAgo, style: TextStyle(fontSize: 11, color: context.pal.sub)),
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
                                        content: const Text('작성하신 실시간 설질 한줄평을 삭제하시겠습니까?\n삭제된 한줄평은 복구할 수 없습니다.', style: TextStyle(fontSize: 13.5, height: 1.45)),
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
                                              ScaffoldMessenger.of(
                                                context,
                                              ).showSnackBar(const SnackBar(content: Text('설질 한줄평이 삭제되었습니다.'), backgroundColor: Colors.black87));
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
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(SnackBar(backgroundColor: context.pal.text, content: Text('한줄평이 회원님의 피드에서 즉시 숨김(삭제) 처리되었습니다.')));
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
                          if (c.content.trim().isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(c.content, style: TextStyle(fontSize: 13, color: context.pal.text, height: 1.35)),
                          ],
                          const SizedBox(height: 4),
                          Align(
                            alignment: Alignment.centerRight,
                            child: InkWell(
                              onTap: () {
                                AppFirebaseService.instance.toggleLikeLiveSnowComment(c.id, gCurrentUser?.nickname ?? '');
                              },
                              borderRadius: BorderRadius.circular(6),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.thumb_up_alt_outlined, size: 13, color: context.pal.sub),
                                    const SizedBox(width: 4),
                                    Text(
                                      '${c.likes}',
                                      style: TextStyle(fontSize: 11.5, color: context.pal.sub, fontWeight: FontWeight.w600),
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
/// 슬로프 목록 한 줄. [slope]는 앱에 등록된 제원이며, 공식 목록에만 있는 슬로프면 null
class SlopeRowData {
  final String name;
  final DetailedSlope? slope;
  final LiveSlopeStatus? status;
  const SlopeRowData({required this.name, this.slope, this.status});

  bool get isOpen => status?.isOpen ?? false;
}

/// 실시간 정보가 있으면 공식 목록을 기준으로 줄을 만들어 '오픈 슬로프' 카드와 항상 같은 수가 되게 함
List<SlopeRowData> buildSlopeRows(SkiResort resort, ResortLiveSlopeData? live) {
  if (live == null || !live.hasLiveSlopes) {
    return [for (final s in resort.detailedSlopes) SlopeRowData(name: s.name, slope: s)];
  }
  final matched = <LiveSlopeStatus, DetailedSlope>{};
  for (final s in resort.detailedSlopes) {
    final status = live.findSlopeStatus(s.name);
    if (status != null) matched.putIfAbsent(status, () => s);
  }
  return [for (final st in live.slopes) SlopeRowData(name: matched[st]?.name ?? st.name, slope: matched[st], status: st)];
}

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
  Color _diffColor(SlopeDifficulty d) => d == SlopeDifficulty.extreme ? const Color(0xFF9CA3AF) : d.color;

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
              style: TextStyle(fontSize: 14, fontWeight: selected ? FontWeight.w800 : FontWeight.w600, color: selected ? pal.on : pal.text),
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
      decoration: BoxDecoration(color: pal.card2, borderRadius: BorderRadius.circular(6)),
      child: Text(
        label,
        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: pal.sub),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return ValueListenableBuilder<SlopeLiveSnapshot?>(
      valueListenable: SlopeLiveService.instance.snapshotNotifier,
      builder: (context, snapshot, _) {
        final live = snapshot?.resorts[widget.resort.id];
        final hasLiveInfo = live != null && live.isOk;
        final hasStatuses = hasLiveInfo && live.hasLiveSlopes;
        final slopes = buildSlopeRows(widget.resort, live);

        final openCount = slopes.where((s) => s.isOpen).length;
        final diffs = [
          for (final d in SlopeDifficulty.values)
            if (slopes.any((s) => s.slope?.difficulty == d)) d,
        ];
        final filters = [if (hasStatuses) _kOpen, _kAll, ...diffs.map((d) => d.label)];
        var filter = _filter ?? (hasStatuses && openCount > 0 ? _kOpen : _kAll);
        if (!filters.contains(filter)) filter = _kAll;

        int countFor(String f) {
          if (f == _kOpen) return openCount;
          if (f == _kAll) return slopes.length;
          return slopes.where((s) => s.slope?.difficulty.label == f).length;
        }

        final shown = filter == _kOpen
            ? slopes.where((s) => s.isOpen).toList()
            : filter == _kAll
            ? List<SlopeRowData>.from(slopes)
            : slopes.where((s) => s.slope?.difficulty.label == filter).toList();
        if (hasStatuses) {
          final idx = {for (var i = 0; i < shown.length; i++) shown[i]: i};
          shown.sort((a, b) {
            final ao = a.isOpen, bo = b.isOpen;
            if (ao != bo) return ao ? -1 : 1;
            return idx[a]!.compareTo(idx[b]!);
          });
        }

        final updated = snapshot?.formattedUpdatedTime ?? '';
        final String caption;
        if (hasStatuses && live.isBySchedule) {
          caption = '리조트 공지 일정 기준';
        } else if (hasStatuses && updated.isNotEmpty) {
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
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '슬로프',
                        style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: pal.text),
                      ),
                      TextSpan(
                        text: ' ${slopes.length}',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: pal.sub),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(child: Align(alignment: Alignment.centerRight, child: InkWell(
                  onTap: hasLiveInfo ? _refreshLiveSlopes : null,
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_isRefreshing) ...[
                          SizedBox(width: 11, height: 11, child: CircularProgressIndicator(strokeWidth: 1.6, color: pal.sub)),
                          const SizedBox(width: 6),
                        ],
                        Flexible(
                          child: Text(
                            caption,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12.5, color: pal.sub),
                          ),
                        ),
                      ],
                    ),
                  ),
                ))),
              ],
            ),
            if (live != null && live.isPreSeason) ...[
              const SizedBox(height: 6),
              Text(
                live.preSeasonLabel == '오픈 준비중'
                    ? '시즌 오픈 준비중이라 아직 운영하는 슬로프가 없어요.'
                    : '${live.preSeasonLabel} 예정이라 아직 운영하는 슬로프가 없어요.',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: pal.warn),
              ),
            ],
            if (hasStatuses && live.isBySchedule) ...[
              const SizedBox(height: 6),
              Text(
                [
                  if (live.upcomingOpenings.isNotEmpty) live.upcomingOpenings,
                  '실시간 정보가 아니에요. 강풍이나 제설 상황에 따라 실제와 다를 수 있어요.',
                ].join('\n'),
                style: TextStyle(fontSize: 12.5, height: 1.45, color: pal.sub),
              ),
            ],
            const SizedBox(height: 14),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [for (final f in filters) _filterChip(f, countFor(f), f == filter)]),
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
              for (final slope in shown) ...[_buildSlopeRow(slope, hasStatuses), Divider(height: 1, thickness: 1, color: pal.line)],
          ],
        );
      },
    );
  }

  Widget _buildSlopeRow(SlopeRowData row, bool hasStatuses) {
    final pal = context.pal;
    final slope = row.slope;
    final status = row.status;
    final open = row.isOpen;
    final dim = hasStatuses && !open;
    final color = slope == null ? pal.sub : _diffColor(slope.difficulty);
    final specs = [
      if (slope != null && slope.length.isNotEmpty) slope.length,
      if (slope != null && slope.slopeDegree.isNotEmpty) '평균 ${slope.slopeDegree}',
    ].join(' · ');

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        children: [
          Container(
            width: 4,
            height: specs.isEmpty ? 24 : 42,
            decoration: BoxDecoration(color: dim ? color.withValues(alpha: 0.45) : color, borderRadius: BorderRadius.circular(2)),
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
                      row.name,
                      style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, color: dim ? pal.sub : pal.text),
                    ),
                    if (slope != null) Text(
                      slope.difficulty.label,
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: dim ? color.withValues(alpha: 0.6) : color),
                    ),
                    if (open) ...[if (status!.day) _sessionPill('주간'), if (status.night) _sessionPill('야간'), if (status.late) _sessionPill('심야')],
                  ],
                ),
                if (specs.isNotEmpty) ...[const SizedBox(height: 4), Text(specs, style: TextStyle(fontSize: 13, color: pal.sub))],
              ],
            ),
          ),
          if (hasStatuses) ...[
            const SizedBox(width: 10),
            if (open)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(color: pal.soft, borderRadius: BorderRadius.circular(8)),
                child: Text(
                  '운영 중',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: pal.acct),
                ),
              )
            else
              Text('미운영', style: TextStyle(fontSize: 13, color: pal.sub)),
          ],
        ],
      ),
    );
  }
}
