import 'package:flutter_test/flutter_test.dart';
import 'package:project_t/main.dart';

void main() {
  group('ContentFilterService 성별/유료강습 차단 정밀 검증', () {
    test('성별 관련 단어는 모두 차단된다', () {
      final blockedSamples = [
        '남성분 같이 타요',
        '여성 초보 구합니다',
        '남자 보더입니다',
        '여자분만 환영',
        '여보더 같이 타실 분',
        '남스키어 일일제자 구해요',
        '20대여 낙엽 탈출 도와주세요',
        '30대남 일일스승 합니다',
        '여 구함 비발디',
        '남 환영 지산',
        '초보녀 같이 가요',
      ];
      for (final sample in blockedSamples) {
        final result = ContentFilterService.validate(sample);
        expect(result, isNotNull, reason: '차단되어야 할 문장이 통과함: $sample');
        expect(result, contains('성별'));
      }
    });

    test('유료 강습 및 금전 유도 문구는 차단된다', () {
      for (final sample in ['강습비 5만원 받습니다', '시간당 3만원 레슨', '계좌이체 선입금']) {
        final result = ContentFilterService.validate(sample);
        expect(result, isNotNull, reason: '유료 강습 문장이 통과함: $sample');
      }
    });

    test('정상적인 스키/보드 문장(경남, 강남, 여유, 남은 등)은 오탐 없이 통과한다', () {
      final allowedSamples = [
        '경남 양산 에덴밸리 초보끼리 으쌰으쌰해요!',
        '강남 출발 비발디 낙엽 탈출 도와주실 일일스승님 구합니다',
        '여유롭게 초급 슬로프 완주하면서 남은 시간 같이 연습해요',
        '여러 명 같이 가면 재밌을 것 같아요! 여름부터 기다린 시즌입니다',
        '혼자 리프트 타기 무서운데 일일제자 신청하고 싶어요',
      ];
      for (final sample in allowedSamples) {
        final result = ContentFilterService.validate(sample);
        expect(result, isNull, reason: '정상 문장이 오탐으로 차단됨: $sample -> $result');
      }
    });
  });

  group('RidePost 뉴비존 7일 일정 만료 검증', () {
    test('3일 뒤 예정된 뉴비존 글은 숨겨지지 않고 활성 유지된다', () {
      final target = DateTime.now().add(const Duration(days: 3));
      final post = RidePost(
        id: 'newbie_test_1',
        title: '주말 비발디 일일스승 구해요',
        content: '낙엽 탈출 목표',
        resortName: '비발디파크 (홍천)',
        slopes: const ['초급 슬로프 위주'],
        discipline: '스노보드',
        style: '일일제자 입문',
        skillLevel: '입문/초급',
        purpose: '일일제자 (도움 요청)',
        dateText: '${target.month}월 ${target.day}일',
        timeSlot: '주간 (09~17)',
        maxMembers: 1,
        authorName: '익명의라이더 A',
        chatMessages: [],
        isNewbiePost: true,
        newbieMode: 'mentee',
        currentAbility: '낙엽(힐·토) 가능',
        growthGoal: '낙엽 탈출 & 첫 S턴 연결',
        targetDate: target,
      );

      expect(post.isExpired, isFalse);
      expect(post.shouldHide, isFalse);
    });

    test('지난 날짜의 뉴비존 글은 정상 만료 처리된다', () {
      final past = DateTime.now().subtract(const Duration(days: 2));
      final post = RidePost(
        id: 'newbie_test_2',
        title: '지난 글',
        content: '테스트',
        resortName: '지산포레스트 (이천)',
        slopes: const ['초급'],
        discipline: '스노보드',
        style: '뉴비 연습',
        skillLevel: '입문/초급',
        purpose: '뉴비끼리 으쌰으쌰',
        dateText: '${past.month}월 ${past.day}일',
        timeSlot: '주간',
        maxMembers: 2,
        authorName: '익명의라이더 A',
        chatMessages: [],
        isNewbiePost: true,
        newbieMode: 'buddy',
        targetDate: past,
      );

      expect(post.isExpired, isTrue);
      expect(post.shouldHide, isTrue);
    });
  });
}
