import 'package:flutter_test/flutter_test.dart';
import 'package:project_t/main.dart';

List<String> _top(RideStats s) => [for (final b in s.topBadges) b.title];

RidePost _post(String mode, List<String> uids, {bool newbie = true}) => RidePost(
      id: 'r',
      authorUid: 'host',
      title: 't',
      content: 'c',
      resortName: '하이원리조트 (정선)',
      slopes: const [],
      discipline: '보드',
      style: '무관',
      skillLevel: '무관',
      timeSlot: '주간 (09~16)',
      dateText: '12월 30일(수)',
      purpose: '같이타요',
      maxMembers: 3,
      currentMembers: uids.length,
      authorName: 'A',
      participantNames: [...uids],
      participantUids: uids,
      chatMessages: [],
      isNewbiePost: newbie,
      newbieMode: mode,
    );

void main() {
  test('종류마다 가장 높은 뱃지 하나만 다른 사람에게 보인다', () {
    expect(_top(const RideStats()), isEmpty);
    expect(_top(const RideStats(count: 9)), isEmpty); // 뉴비존에서 배우기만 한 사람
    expect(_top(const RideStats(postCount: 4, teachCount: 9, resortCount: 2)), ['첫 동행 성사', '뉴비 수집가']);
    expect(_top(const RideStats(postCount: 10, teachCount: 10, resortCount: 13)), ['슬로프 마스터', '뉴비 학살자', '전국 제패']);
    expect(_top(const RideStats(resortCount: 12)), ['전국구 라이더']);
    expect(const RideStats().badges.map((b) => b.id).toSet().length, 9);
  });

  test('2,500P 뱃지는 1~3위인 동안 순위 뱃지로 바뀌고, 내려오면 돌아온다', () {
    expect(_top(const RideStats(point2500: true)), ['파우더 레전드']);
    expect(_top(const RideStats(point2500: true, pointRank: 2, postCount: 1)), ['포인트 2위', '첫 동행 성사']);
    expect(_top(const RideStats(pointRank: 3)), ['포인트 3위']);
    // 익명 글에서는 순위를 숨김
    List<String> anon(RideStats s) => [for (final b in s.topBadgesFor(anonymous: true)) b.title];
    expect(anon(const RideStats(point2500: true, pointRank: 1)), ['파우더 레전드']);
    expect(anon(const RideStats(pointRank: 1)), isEmpty);
    final mine = const RideStats(count: 4).withMyPoints(rank: 1, points: 1950);
    expect([mine.pointRank, mine.point2500, mine.count], [1, false, 4]);
    expect(mine.withMyPoints(rank: 7, points: 2600).topBadges.single.title, '파우더 레전드');
    expect(RideStats.fromMap({'pointRank': 2, 'point2500': true}).pointRank, 2);
  });

  test('서버 기록이 없거나 일부만 있어도 0으로 읽는다', () {
    expect(RideStats.fromMap(null).count, 0);
    final s = RideStats.fromMap({'count': 2, 'postCount': 1});
    expect([s.count, s.postCount, s.teachCount, s.resortCount], [2, 1, 0, 0]);
  });

  test('뉴비존 방의 스승', () {
    expect(_post('mentor', ['host', 'a', 'b', 'c']).teacherUid, 'host');
    expect(_post('mentee', ['host', 'a']).teacherUid, 'a');
    expect(_post('mentee', ['host']).teacherUid, isNull);
    expect(_post('mentee', ['host', 'a', 'b']).teacherUid, isNull);
    expect(_post('buddy', ['host', 'a']).teacherUid, isNull);
    expect(_post('mentor', ['host', 'a'], newbie: false).teacherUid, isNull);
  });
}
