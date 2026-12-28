import 'package:flutter_test/flutter_test.dart';
import 'package:project_t/main.dart';

NewbieApplication _app(String status, {bool reapplied = false}) => NewbieApplication(
      id: 'u1',
      applicantUid: 'u1',
      applicantName: '라이더',
      discipline: '스노보드',
      ability: '초급',
      message: '같이 타고 싶어요',
      status: status,
      reapplied: reapplied,
      createdAt: DateTime(2026, 12, 27),
    );

void main() {
  test('거절된 신청자는 한 번만 다시 신청할 수 있다', () {
    expect(_app('rejected').canReapply, isTrue);
    expect(_app('rejected', reapplied: true).canReapply, isFalse);
    expect(_app('pending').canReapply, isFalse);
    expect(_app('accepted').canReapply, isFalse);
  });

  test('저장할 재신청 표시: 첫 신청 → 거절 후 재신청 → 두 번째 거절 뒤에는 불가', () {
    expect(NewbieApplication.nextReapplied(null), isFalse);
    expect(NewbieApplication.nextReapplied({'status': 'rejected'}), isTrue);
    expect(NewbieApplication.nextReapplied({'status': 'rejected', 'reapplied': true}), isNull);
  });

  test('재신청을 취소하거나 방에서 나가도 재신청 횟수는 처음으로 돌아가지 않는다', () {
    expect(NewbieApplication.nextReapplied({'status': 'canceled', 'reapplied': true}), isTrue);
    expect(NewbieApplication.nextReapplied({'status': 'left', 'reapplied': true}), isTrue);
    expect(NewbieApplication.nextReapplied({'status': 'left'}), isFalse);
  });
}
