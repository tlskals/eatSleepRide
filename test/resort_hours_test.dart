import 'package:flutter_test/flutter_test.dart';
import 'package:project_t/main.dart';

void main() {
  SkiResort resort(String id) => kSkiResorts.firstWhere((r) => r.id == id);

  test('모든 스키장: 운영시간이 있고, 시간대는 주간부터 시작하며 목록 필터로 찾을 수 있다', () {
    for (final r in kSkiResorts) {
      expect(r.operatingHours, isNotEmpty, reason: r.name);
      expect(r.availableTimeSlots.first, startsWith('주간'), reason: r.name);
      expect(r.availableTimeSlots.toSet().length, r.availableTimeSlots.length);
      for (final s in r.availableTimeSlots) {
        expect(const ['주간', '오후', '야간', '심야', '새벽'], contains(s.split(' ').first), reason: '${r.name} $s');
      }
    }
  });

  test('무주: 평일 9~22시, 주말·공휴일 7~24시', () {
    expect(resort('muju').operatingHours, '평일 09:00~22:00, 주말·공휴일 07:00~24:00 (정설 16~18시)');
    expect(resort('muju').availableTimeSlots, contains('새벽 (주말 07~09)'));
  });

  test('운영시간이 바뀌기 전에 쓴 글을 수정해도 시간대가 멋대로 바뀌지 않는다', () {
    final muju = resort('muju');
    expect(muju.timeSlotsWith('야간 (18:30~22:00)').first, '야간 (18:30~22:00)');
    expect(muju.timeSlotsWith('야간 (18~22)'), muju.availableTimeSlots);
    expect(muju.timeSlotsWith(null), muju.availableTimeSlots);
    expect(muju.sameTimeSlot('야간 (19~01)'), '야간 (18~22)'); // 스키장을 바꾸면 같은 시간대로
    expect(resort('o2').sameTimeSlot('심야 (23~03)'), startsWith('주간'));
  });
}
