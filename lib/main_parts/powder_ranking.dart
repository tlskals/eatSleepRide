part of '../main.dart';

// -------------------------------------------------------------
// ❄️ 파우더 포인트 순위 (서버가 10분마다 집계: functions/powder_ranking.js)
// -------------------------------------------------------------
class PowderRankEntry {
  final int rank, points;
  final String name; // 이름을 숨긴 사람은 빈 문자열
  final int post, newbie, match, snow; // 같이 탄 횟수(모집글·뉴비존·매칭), 설질 한마디 쓴 횟수
  const PowderRankEntry({
    required this.rank,
    required this.points,
    this.name = '',
    this.post = 0,
    this.newbie = 0,
    this.match = 0,
    this.snow = 0,
  });

  /// '모집 3 · 설질 12' (0회는 빼고, 하나도 없으면 빈 문자열)
  String get activity => [
        for (final (label, n) in [('모집', post), ('뉴비존', newbie), ('매칭', match), ('설질', snow)])
          if (n > 0) '$label\u00A0$n', // 항목 중간에서 줄이 바뀌지 않게
      ].join('\u00A0· ');
}

class PowderRanking {
  final List<PowderRankEntry> top;
  final int? myRank;
  const PowderRanking({required this.top, this.myRank});

  static List<PowderRankEntry> parse(Map<String, dynamic>? data) => [
        for (final e in (data?['top'] as List? ?? const []).whereType<Map>())
          PowderRankEntry(
            rank: (e['rank'] as num?)?.toInt() ?? 0,
            points: (e['points'] as num?)?.toInt() ?? 0,
            name: '${e['name'] ?? ''}',
            post: (e['post'] as num?)?.toInt() ?? 0,
            newbie: (e['newbie'] as num?)?.toInt() ?? 0,
            match: (e['match'] as num?)?.toInt() ?? 0,
            snow: (e['snow'] as num?)?.toInt() ?? 0,
          ),
      ];
}

/// 1~50위와 내 순위 팝업
void showPowderRankingDialog(BuildContext context, {@visibleForTesting Future<PowderRanking>? ranking}) {
  final future = ranking ?? AppFirebaseService.instance.fetchPowderRanking();
  showDialog<void>(
    context: context,
    builder: (ctx) {
      final pal = ctx.pal;
      Widget message(String text) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 48),
            child: Center(child: Text(text, textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: pal.sub))),
          );
      return Dialog(
        backgroundColor: pal.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 8, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text('파우더 포인트 순위', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: pal.text)),
                  ),
                  IconButton(
                    tooltip: '닫기',
                    onPressed: () => Navigator.pop(ctx),
                    icon: Icon(Icons.close_rounded, color: pal.sub),
                  ),
                ],
              ),
            ),
            Flexible(
              child: FutureBuilder<PowderRanking>(
                future: future,
                builder: (context, snap) {
                  if (snap.hasError) return message('순위를 불러오지 못했어요.\n잠시 후 다시 열어 주세요.');
                  final data = snap.data;
                  if (data == null) {
                    return const Padding(padding: EdgeInsets.all(48), child: Center(heightFactor: 1, child: CircularProgressIndicator()));
                  }
                  if (data.top.isEmpty) return message('아직 집계된 순위가 없어요.');
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (data.myRank != null)
                        Container(
                          margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          decoration: BoxDecoration(color: pal.acc, borderRadius: BorderRadius.circular(12)),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text('내 순위 ${data.myRank}위',
                                    style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: pal.on)),
                              ),
                              Text('${gCurrentUser?.snowPoints ?? 0}P',
                                  style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: pal.on)),
                            ],
                          ),
                        ),
                      Flexible(
                        child: ListView.separated(
                          shrinkWrap: true,
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                          itemCount: data.top.length,
                          separatorBuilder: (_, _) => Divider(height: 1, color: pal.line),
                          itemBuilder: (context, i) => _row(pal, data.top[i]),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
                        child: Text(
                          '모집·뉴비존·매칭은 같이 탄 횟수, 설질은 한마디를 쓴 횟수예요.\n10분마다 갱신돼요. 내 이름은 설정의 \'랭킹에 내 이름 숨기기\'를 끄면 보여요.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 11.5, height: 1.4, color: pal.sub),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      );
    },
  );
}

Widget _row(AppPalette pal, PowderRankEntry e) {
  final hidden = e.name.isEmpty;
  const medals = {1: '🥇', 2: '🥈', 3: '🥉'};
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 11),
    child: Row(
      children: [
        SizedBox(
          width: 38,
          child: Text(
            medals[e.rank] ?? '${e.rank}',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: medals.containsKey(e.rank) ? 18 : 14, fontWeight: FontWeight.w700, color: pal.sub),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                hidden ? '이름을 숨긴 라이더' : e.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 14, fontWeight: hidden ? FontWeight.w400 : FontWeight.w700, color: hidden ? pal.sub : pal.text),
              ),
              if (e.activity.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(e.activity, style: TextStyle(fontSize: 12, color: pal.sub)),
              ],
            ],
          ),
        ),
        const SizedBox(width: 8),
        Text('${e.points}P', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: pal.acct)),
      ],
    ),
  );
}
