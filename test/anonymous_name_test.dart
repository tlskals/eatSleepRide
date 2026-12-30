import 'package:flutter_test/flutter_test.dart';
import 'package:project_t/main.dart';

RidePost _post(List<String> names, List<String> uids, {bool anonymous = true}) => RidePost(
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
      currentMembers: names.length,
      authorName: names.first,
      participantNames: names,
      participantUids: uids,
      chatMessages: [],
      isAnonymous: anonymous,
    );

void main() {
  const a = '익명의라이더 A', b = '익명의라이더 B', c = '익명의라이더 C', d = '익명의라이더 D';

  test('새 참여자의 익명 이름은 지금 있는 사람과 겹치지 않는다', () {
    expect(RidePost.nextAnonymousName([a]), b);
    expect(RidePost.nextAnonymousName([a, b]), c);
    expect(RidePost.nextAnonymousName([a, c]), d); // B가 나간 뒤 (예전에는 C가 또 생김)
    expect(RidePost.nextAnonymousName(['익명의라이더 A (방장)', b]), c);
    expect(RidePost.nextAnonymousName(['익명의라이더 F']), '익명의라이더 G');
    expect(RidePost.nextAnonymousName([a, '익명의라이더 Z']), b);
  });

  test('메시지에 저장된 이름이 틀려도 계정으로 배정된 이름을 찾는다', () {
    final post = _post([a, b, c], ['host', 'u1', 'u2']);
    expect(post.assignedAnonymousName('u1'), b);
    expect(post.assignedAnonymousName('u2'), c);
    expect(post.assignedAnonymousName('host'), isNull); // 방장은 저장된 'A (방장)' 그대로
    expect(post.assignedAnonymousName('gone'), isNull);
    // 실제 닉네임이 드러날 수 있는 경우는 쓰지 않음
    expect(_post([a, '닉네임'], ['host', 'u1']).assignedAnonymousName('u1'), isNull);
    expect(_post(['방장', '닉네임'], ['host', 'u1'], anonymous: false).assignedAnonymousName('u1'), isNull);
  });
}
