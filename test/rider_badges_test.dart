import 'package:flutter_test/flutter_test.dart';
import 'package:project_t/main.dart';

List<String> _top(RideStats s) => [for (final b in s.earnedBadges(anonymous: false)) b.title];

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
  test('획득한 뱃지를 높은 단계부터 모두 나열한다', () {
    expect(_top(const RideStats()), isEmpty);
    expect(_top(const RideStats(count: 9)), isEmpty); // 뉴비존에서 배우기만 한 사람
    expect(_top(const RideStats(postCount: 4, teachCount: 9, resortCount: 2)), ['첫 동행 성사', '뉴비 수집가', '뉴비 키우기']);
    expect(_top(const RideStats(postCount: 10, teachCount: 10, resortCount: 13)), ['슬로프 마스터', '동행 베테랑', '첫 동행 성사', '뉴비 학살자', '뉴비 수집가', '뉴비 키우기', '전국 제패', '전국구 라이더', '원정 라이더']);
    expect(_top(const RideStats(resortCount: 12)), ['전국구 라이더', '원정 라이더']);
    expect(const RideStats().badges.map((b) => b.id).toSet().length, 9);
  });

  test('2,500P 뱃지는 1~3위인 동안 순위 뱃지로 바뀌고, 내려오면 돌아온다', () {
    expect(_top(const RideStats(point2500: true)), ['파우더 레전드']);
    expect(_top(const RideStats(point2500: true, pointRank: 2, postCount: 1)), ['포인트 2위', '첫 동행 성사']);
    expect(_top(const RideStats(pointRank: 3)), ['포인트 3위']);
    // 익명 글에서는 순위를 숨김
    List<String> anon(RideStats s) => [for (final b in s.earnedBadges(anonymous: true)) b.title];
    expect(anon(const RideStats(point2500: true, pointRank: 1)), ['파우더 레전드']);
    expect(anon(const RideStats(pointRank: 1)), isEmpty);
    final mine = const RideStats(count: 4).withMyPoints(rank: 1, points: 1950);
    expect([mine.pointRank, mine.point2500, mine.count], [1, false, 4]);
    expect(_top(mine.withMyPoints(rank: 7, points: 2600)), ['파우더 레전드', '설질 앰버서더', '파우더 수집가', '설질 새싹']);
    expect(RideStats.fromMap({'pointRank': 2, 'point2500': true}).pointRank, 2);
  });

  test('칭호는 획득한 뱃지만 보이고, 순위 칭호는 익명에서 숨긴다', () {
    String? title(RideStats s, {bool anonymous = false}) => s.titleBadge(anonymous: anonymous)?.title;
    expect(title(const RideStats(postCount: 5)), isNull);
    expect(title(const RideStats(postCount: 5, titleId: 'ride_veteran')), '동행 베테랑');
    expect(title(const RideStats(postCount: 5, titleId: 'ride_veteran'), anonymous: true), '동행 베테랑');
    expect(title(const RideStats(postCount: 4, titleId: 'ride_veteran')), isNull);
    expect(title(const RideStats(titleId: 'nope')), isNull);
    expect(title(const RideStats(pointRank: 1, titleId: kPointRankBadgeId)), '포인트 1위');
    expect(title(const RideStats(pointRank: 1, titleId: kPointRankBadgeId), anonymous: true), isNull);
    expect(title(RideStats.fromMap({'snowTier': 2, 'title': 'powder_collector'})), '파우더 수집가');
    // 내 순위가 바뀌어도 고른 칭호는 유지
    expect(const RideStats(titleId: 'teach_1').withMyPoints(rank: 1, points: 10).titleId, 'teach_1');
    final me = UserProfile(id: 'me', provider: SocialAuthProvider.kakao, email: '', nickname: 'n', snowPoints: 60, joinedAt: DateTime(2026), titleBadgeId: 'powder_sprout');
    expect(UserProfile.fromJson(me.toJson()).titleBadge?.title, '설질 새싹');
  });

  test('숨기면 칭호와 뱃지가 다른 사람에게 보이지 않고, 다시 켜면 돌아온다', () {
    const s = RideStats(count: 5, postCount: 5, pointRank: 1, titleId: 'ride_veteran');
    final me = UserProfile(id: 'me', provider: SocialAuthProvider.kakao, email: '', nickname: 'n', snowPoints: 160, joinedAt: DateTime(2026), titleBadgeId: 'ride_veteran', badgesHidden: true);
    final hidden = s.withMySettings(me);
    expect([hidden.earnedBadges(anonymous: false), hidden.titleBadge(anonymous: false), hidden.count], [isEmpty, isNull, 5]);
    expect(RideStats.fromMap({'postCount': 5, 'badgesHidden': true}).earnedBadges(anonymous: false), isEmpty);
    expect(UserProfile.fromJson(me.toJson()).badgesHidden, isTrue);
    me.badgesHidden = false;
    final shown = RideStats.fromMap({'postCount': 5, 'badgesHidden': true}).withMySettings(me);
    expect([shown.titleBadge(anonymous: false)?.title, shown.snowTier], ['동행 베테랑', 2]);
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
