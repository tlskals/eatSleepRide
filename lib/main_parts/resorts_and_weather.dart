part of '../main.dart';

const List<SkiResort> kSkiResorts = [
  SkiResort(
    id: 'gonjiam',
    name: '곤지암리조트 (광주)',
    shortName: '곤지암',
    region: '경기 광주',
    lat: 37.3378,
    lng: 127.2934,
    icon: Icons.snowboarding_rounded,
    themeColor: Color(0xFF1E40AF),
    detailedSlopes: [
      DetailedSlope(name: '휘센', section: '초급 구역', difficulty: SlopeDifficulty.beginner, length: '497m', slopeDegree: '7.0°'),
      DetailedSlope(name: 'CNP1', section: '초중급 구역', difficulty: SlopeDifficulty.novice, length: '549m', slopeDegree: '10.9°'),
      DetailedSlope(name: '씽큐2', section: '초중급 구역', difficulty: SlopeDifficulty.novice, length: '1,049m', slopeDegree: '12.9°'),
      DetailedSlope(name: '익시오', section: '초중급 구역', difficulty: SlopeDifficulty.novice, length: '757m', slopeDegree: '10.4°'),
      DetailedSlope(name: '그램2', section: '중급 구역', difficulty: SlopeDifficulty.intermediate, length: '828m', slopeDegree: '13.6°'),
      DetailedSlope(name: '씽큐1', section: '중상급 구역', difficulty: SlopeDifficulty.advanced, length: '380m', slopeDegree: '14.2°'),
      DetailedSlope(name: '씽큐3', section: '중상급 구역', difficulty: SlopeDifficulty.advanced, length: '462m', slopeDegree: '14.2°'),
      DetailedSlope(name: 'CNP2', section: '상급 구역', difficulty: SlopeDifficulty.expert, length: '1,087m', slopeDegree: '14.0°'),
      DetailedSlope(name: '그램1', section: '상급 구역', difficulty: SlopeDifficulty.expert, length: '548m', slopeDegree: '17.3°'),
      DetailedSlope(name: '씽큐Br', section: '상급 구역', difficulty: SlopeDifficulty.expert, length: '204m', slopeDegree: '10.9°'),
    ],
    availableTimeSlots: ['주간 (08~18)', '오후 (13~18)', '야간 (19~01)'],
    operatingHours: '주중 08:00~익일 01:00, 주말·공휴일 07:00부터 (정설 18~19시)',
    officialWebcamUrl: 'https://www.konjiamresort.co.kr/ski/liveCam.dev',
  ),
  SkiResort(
    id: 'vivaldi',
    name: '비발디파크 (홍천)',
    shortName: '비발디',
    region: '강원 홍천',
    lat: 37.6449,
    lng: 127.6837,
    icon: Icons.downhill_skiing_rounded,
    themeColor: Color(0xFF7C3AED),
    detailedSlopes: [
      DetailedSlope(name: '발라드', section: '초급 구역', difficulty: SlopeDifficulty.beginner, length: '508m', slopeDegree: '8.0°'),
      DetailedSlope(name: '블루스', section: '초급 구역', difficulty: SlopeDifficulty.beginner, length: '365m', slopeDegree: '4.0°'),
      DetailedSlope(name: '재즈', section: '중급 구역', difficulty: SlopeDifficulty.intermediate, length: '900m', slopeDegree: '12.0°'),
      DetailedSlope(name: '레게', section: '중상급 구역', difficulty: SlopeDifficulty.advanced, length: '570m', slopeDegree: '14.0°'),
      DetailedSlope(name: '클래식', section: '중상급 구역', difficulty: SlopeDifficulty.advanced, length: '450m', slopeDegree: '12.0°'),
      DetailedSlope(name: '테크노 1', section: '중상급 구역', difficulty: SlopeDifficulty.advanced, length: '480m', slopeDegree: '11.0°'),
      DetailedSlope(name: '펑키', section: '중상급 구역', difficulty: SlopeDifficulty.advanced, length: '575m', slopeDegree: '16.0°'),
      DetailedSlope(name: '힙합 1', section: '중상급 구역', difficulty: SlopeDifficulty.advanced, length: '240m', slopeDegree: '11.0°'),
      DetailedSlope(name: '힙합 2', section: '중상급 구역', difficulty: SlopeDifficulty.advanced, length: '620m', slopeDegree: '15.0°'),
      DetailedSlope(name: '테크노 2', section: '상급 구역', difficulty: SlopeDifficulty.expert, length: '680m', slopeDegree: '17.0°'),
      DetailedSlope(name: '락', section: '최상급 구역', difficulty: SlopeDifficulty.extreme, length: '610m', slopeDegree: '21.0°'),
    ],
    availableTimeSlots: ['주간 (09~17:30)', '오후 (13~17:30)', '야간 (19~23)', '심야 (23~03)'],
    operatingHours: '09:00~익일 03:00 (정설 17:30~19시)',
    officialWebcamUrl: 'https://www.sonohotelsresorts.com/skiboard/status',
  ),
  SkiResort(
    id: 'yongpyong',
    name: '모나용평 (평창)',
    shortName: '모나용평',
    region: '강원 평창',
    lat: 37.644,
    lng: 128.6797,
    icon: Icons.landscape_rounded,
    themeColor: Color(0xFF0D9488),
    detailedSlopes: [
      DetailedSlope(name: '뉴옐로우', section: '초급 구역', difficulty: SlopeDifficulty.beginner, length: '350m', slopeDegree: '6.3°'),
      DetailedSlope(name: '옐로우', section: '초급 구역', difficulty: SlopeDifficulty.beginner, length: '600m', slopeDegree: '6.8°'),
      DetailedSlope(name: '메가그린', section: '초중급 구역', difficulty: SlopeDifficulty.novice, length: '1,000m', slopeDegree: '8.5°'),
      DetailedSlope(name: '핑크', section: '초중급 구역', difficulty: SlopeDifficulty.novice, length: '600m', slopeDegree: '8.0°'),
      DetailedSlope(name: '골드파라다이스', section: '중급 구역', difficulty: SlopeDifficulty.intermediate, length: '1,520m', slopeDegree: '8.0°'),
      DetailedSlope(name: '레드파라다이스', section: '중급 구역', difficulty: SlopeDifficulty.intermediate, length: '1,000m', slopeDegree: '12.4°'),
      DetailedSlope(name: '레인보우파라다이스', section: '중급 구역', difficulty: SlopeDifficulty.intermediate, length: '5,600m', slopeDegree: '7.4°'),
      DetailedSlope(name: '실버파라다이스', section: '중급 구역', difficulty: SlopeDifficulty.intermediate, length: '1,460m', slopeDegree: '10.2°'),
      DetailedSlope(name: '골드 환타스틱', section: '중상급 구역', difficulty: SlopeDifficulty.advanced, length: '1,850m', slopeDegree: '10.2°'),
      DetailedSlope(name: '골드밸리', section: '상급 구역', difficulty: SlopeDifficulty.expert, length: '1,850m', slopeDegree: '11.3°'),
      DetailedSlope(name: '뉴레드', section: '상급 구역', difficulty: SlopeDifficulty.expert, length: '500m', slopeDegree: '19.8°'),
      DetailedSlope(name: '레인보우 4', section: '상급 구역', difficulty: SlopeDifficulty.expert, length: '635m', slopeDegree: '15.6°'),
      DetailedSlope(name: '블루', section: '상급 구역', difficulty: SlopeDifficulty.expert, length: '300m', slopeDegree: '16.2°'),
      DetailedSlope(name: '뉴골드', section: '최상급 구역', difficulty: SlopeDifficulty.extreme, length: '650m', slopeDegree: '17.2°'),
      DetailedSlope(name: '레드', section: '최상급 구역', difficulty: SlopeDifficulty.extreme, length: '1,000m', slopeDegree: '11.9°'),
      DetailedSlope(name: '레인보우 1', section: '최상급 구역', difficulty: SlopeDifficulty.extreme, length: '1,607m', slopeDegree: '17.2°'),
      DetailedSlope(name: '레인보우 2', section: '최상급 구역', difficulty: SlopeDifficulty.extreme, length: '752m', slopeDegree: '21.3°'),
      DetailedSlope(name: '레인보우 3', section: '최상급 구역', difficulty: SlopeDifficulty.extreme, length: '1,046m', slopeDegree: '18.3°'),
      DetailedSlope(name: '실버', section: '최상급 구역', difficulty: SlopeDifficulty.extreme, length: '1,000m', slopeDegree: '16.2°'),
      DetailedSlope(name: '드래곤파크', section: '파크 구역', difficulty: SlopeDifficulty.park, status: SlopeStatus.park, length: '1,046m', slopeDegree: '18.3°'),
    ],
    availableTimeSlots: ['주간 (08:30~16:30)', '오후 (12:30~16:30)', '야간 (18~22)'],
    operatingHours: '08:30~22:00 (정설 16:30~18시)',
    officialWebcamUrl: 'https://www.yongpyong.co.kr/kor/guide/realTimeNews/ypResortWebcam.do',
  ),
  SkiResort(
    id: 'phoenix',
    name: '휘닉스파크 (평창)',
    shortName: '휘닉스',
    region: '강원 평창',
    lat: 37.581,
    lng: 128.3262,
    icon: Icons.ac_unit_rounded,
    themeColor: Color(0xFF2563EB),
    detailedSlopes: [
      DetailedSlope(name: '도도(강습전용)', section: '초급 구역', difficulty: SlopeDifficulty.beginner, length: '350m', slopeDegree: '6.7°'),
      DetailedSlope(name: '스패로우', section: '초급 구역', difficulty: SlopeDifficulty.beginner, length: '978m', slopeDegree: '7.0°'),
      DetailedSlope(name: '펭귄', section: '초급 구역', difficulty: SlopeDifficulty.beginner, length: '665m', slopeDegree: '8.3°'),
      DetailedSlope(name: '키위', section: '중급 구역', difficulty: SlopeDifficulty.intermediate, length: '550m', slopeDegree: '13.0°'),
      DetailedSlope(name: '파노라마', section: '중급 구역', difficulty: SlopeDifficulty.intermediate, length: '1,450m', slopeDegree: '10.0°'),
      DetailedSlope(name: '호크', section: '중급 구역', difficulty: SlopeDifficulty.intermediate, length: '643m', slopeDegree: '11.3°'),
      DetailedSlope(name: '듀크(이상호)', section: '중상급 구역', difficulty: SlopeDifficulty.advanced, length: '818m', slopeDegree: '13.8°'),
      DetailedSlope(name: '밸리', section: '중상급 구역', difficulty: SlopeDifficulty.advanced, length: '1,110m', slopeDegree: '15.4°'),
      DetailedSlope(name: '슬로프스타일(SS/SBS)', section: '중상급 구역', difficulty: SlopeDifficulty.advanced, length: '602m', slopeDegree: '14.9°'),
      DetailedSlope(name: '챔피온', section: '상급 구역', difficulty: SlopeDifficulty.expert, length: '960m', slopeDegree: '16.1°'),
      DetailedSlope(name: '환타지', section: '상급 구역', difficulty: SlopeDifficulty.expert, length: '503m', slopeDegree: '10.1°'),
      DetailedSlope(name: '디지', section: '최상급 구역', difficulty: SlopeDifficulty.extreme, length: '866m', slopeDegree: '15.4°'),
      DetailedSlope(name: '모글', section: '최상급 구역', difficulty: SlopeDifficulty.extreme, length: '319m', slopeDegree: '19.0°'),
      DetailedSlope(name: '파라다이스', section: '최상급 구역', difficulty: SlopeDifficulty.extreme, length: '912m', slopeDegree: '15.7°'),
      DetailedSlope(name: '익스트림파크(상단)', section: '파크 구역', difficulty: SlopeDifficulty.park, status: SlopeStatus.park, length: '765m', slopeDegree: '9.3°'),
      DetailedSlope(name: '익스트림파크(하단)', section: '파크 구역', difficulty: SlopeDifficulty.park, status: SlopeStatus.park, length: '765m', slopeDegree: '9.3°'),
      DetailedSlope(name: '하프파이프', section: '파크 구역', difficulty: SlopeDifficulty.park, status: SlopeStatus.park, length: '168m', slopeDegree: '16.7°'),
    ],
    availableTimeSlots: ['주간 (09~16)', '오후 (12~16)', '야간 (18~22)', '심야 (금·토 22~23:40)'],
    operatingHours: '09:00~22:00, 금·토 23:40까지 (정설 16~18시)',
    officialWebcamUrl: 'https://phoenixhnr.co.kr/m/page/pyeongchang/guide/operation/sketchMovie',
  ),
  SkiResort(
    id: 'high1',
    name: '하이원리조트 (정선)',
    shortName: '하이원',
    region: '강원 정선',
    lat: 37.2064,
    lng: 128.8373,
    icon: Icons.nordic_walking_rounded,
    themeColor: Color(0xFF4F46E5),
    detailedSlopes: [
      DetailedSlope(name: '아테나 3', section: '초급 구역', difficulty: SlopeDifficulty.beginner, length: '1,862m', slopeDegree: '7.3°'),
      DetailedSlope(name: '아테나 3-1', section: '초급 구역', difficulty: SlopeDifficulty.beginner, length: '1,162m', slopeDegree: '6.8°'),
      DetailedSlope(name: '제우스 1', section: '초급 구역', difficulty: SlopeDifficulty.beginner, length: '2,328m', slopeDegree: '9.5°'),
      DetailedSlope(name: '제우스 2', section: '초급 구역', difficulty: SlopeDifficulty.beginner, length: '2,198m', slopeDegree: '7.5°'),
      DetailedSlope(name: '제우스 3', section: '초급 구역', difficulty: SlopeDifficulty.beginner, length: '1,835m', slopeDegree: '8.7°'),
      DetailedSlope(name: '제우스 3-1', section: '초급 구역', difficulty: SlopeDifficulty.beginner, length: '1,023m', slopeDegree: '6.8°'),
      DetailedSlope(name: '아테나 2', section: '중급 구역', difficulty: SlopeDifficulty.intermediate, length: '1,666m', slopeDegree: '10.7°'),
      DetailedSlope(name: '헤라 1', section: '중급 구역', difficulty: SlopeDifficulty.intermediate, length: '1,508m', slopeDegree: '14.9°'),
      DetailedSlope(name: '헤라 2', section: '중상급 구역', difficulty: SlopeDifficulty.advanced, length: '1,301m', slopeDegree: '17.4°'),
      DetailedSlope(name: '빅토리아 1', section: '상급 구역', difficulty: SlopeDifficulty.expert, length: '1,439m', slopeDegree: '15.6°'),
      DetailedSlope(name: '빅토리아 2', section: '상급 구역', difficulty: SlopeDifficulty.expert, length: '1,382m', slopeDegree: '18.7°'),
      DetailedSlope(name: '아폴로 1', section: '상급 구역', difficulty: SlopeDifficulty.expert, length: '1,506m', slopeDegree: '11.3°'),
      DetailedSlope(name: '아폴로 2', section: '상급 구역', difficulty: SlopeDifficulty.expert, length: '863m', slopeDegree: '20.3°'),
      DetailedSlope(name: '아폴로 3', section: '상급 구역', difficulty: SlopeDifficulty.expert, length: '754m', slopeDegree: '15.8°'),
      DetailedSlope(name: '아폴로 4', section: '상급 구역', difficulty: SlopeDifficulty.expert, length: '1,569m', slopeDegree: '15.4°'),
      DetailedSlope(name: '아폴로 6', section: '상급 구역', difficulty: SlopeDifficulty.expert, length: '1,543m', slopeDegree: '18.0°'),
      DetailedSlope(name: '헤라 3', section: '상급 구역', difficulty: SlopeDifficulty.expert, length: '1,278m', slopeDegree: '19.8°'),
      DetailedSlope(name: '빅토리아 3', section: '최상급 구역', difficulty: SlopeDifficulty.extreme, length: '1,311m', slopeDegree: '17.0°'),
      DetailedSlope(name: '아폴로 5', section: '최상급 구역', difficulty: SlopeDifficulty.extreme, length: '1,239m', slopeDegree: '22.1°'),
    ],
    availableTimeSlots: ['주간 (09~16)', '오후 (12~16)', '야간 (18~22)'],
    operatingHours: '09:00~22:00 (정설 16~18시)',
    officialWebcamUrl: 'https://www.high1.com/ski/slopeView.do?key=748&mode=p',
  ),
  SkiResort(
    id: 'wellihilli',
    name: '웰리힐리파크 (횡성)',
    shortName: '웰리힐리',
    region: '강원 횡성',
    lat: 37.4877,
    lng: 128.2497,
    icon: Icons.snowing,
    themeColor: Color(0xFFEA580C),
    detailedSlopes: [
      DetailedSlope(name: 'A2', section: '초급 구역', difficulty: SlopeDifficulty.beginner, length: '598m', slopeDegree: ''),
      DetailedSlope(name: 'D1', section: '초급 구역', difficulty: SlopeDifficulty.beginner, length: '620m', slopeDegree: ''),
      DetailedSlope(name: 'S2', section: '초급 구역', difficulty: SlopeDifficulty.beginner, length: '814m', slopeDegree: ''),
      DetailedSlope(name: 'B1', section: '중급 구역', difficulty: SlopeDifficulty.intermediate, length: '1,112m', slopeDegree: ''),
      DetailedSlope(name: 'B2', section: '중급 구역', difficulty: SlopeDifficulty.intermediate, length: '1,038m', slopeDegree: ''),
      DetailedSlope(name: 'D+', section: '중급 구역', difficulty: SlopeDifficulty.intermediate, length: '1,000m', slopeDegree: ''),
      DetailedSlope(name: 'S1', section: '중급 구역', difficulty: SlopeDifficulty.intermediate, length: '1,786m', slopeDegree: ''),
      DetailedSlope(name: 'C1', section: '상급 구역', difficulty: SlopeDifficulty.expert, length: '370m', slopeDegree: ''),
      DetailedSlope(name: 'C2', section: '상급 구역', difficulty: SlopeDifficulty.expert, length: '275m', slopeDegree: ''),
      DetailedSlope(name: 'C4', section: '상급 구역', difficulty: SlopeDifficulty.expert, length: '827m', slopeDegree: ''),
      DetailedSlope(name: 'C5', section: '상급 구역', difficulty: SlopeDifficulty.expert, length: '661m', slopeDegree: ''),
      DetailedSlope(name: 'E2', section: '상급 구역', difficulty: SlopeDifficulty.expert, length: '650m', slopeDegree: ''),
      DetailedSlope(name: 'C3', section: '최상급 구역', difficulty: SlopeDifficulty.extreme, length: '504m', slopeDegree: ''),
      DetailedSlope(name: 'E1', section: '최상급 구역', difficulty: SlopeDifficulty.extreme, length: '625m', slopeDegree: ''),
      DetailedSlope(name: 'E3', section: '최상급 구역', difficulty: SlopeDifficulty.extreme, length: '321m', slopeDegree: ''),
      DetailedSlope(name: 'A1', section: '파크 구역', difficulty: SlopeDifficulty.park, status: SlopeStatus.park, length: '450m', slopeDegree: ''),
      DetailedSlope(name: 'A3', section: '파크 구역', difficulty: SlopeDifficulty.park, status: SlopeStatus.park, length: '539m', slopeDegree: ''),
      DetailedSlope(name: 'D2', section: '파크 구역', difficulty: SlopeDifficulty.park, status: SlopeStatus.park, length: '150m', slopeDegree: ''),
    ],
    availableTimeSlots: ['주간 (09~16:30)', '오후 (12:30~16:30)', '야간 (18:30~22)', '심야 (22~24)'],
    operatingHours: '09:00~24:00 (정설 16:30~18:30)',
    officialWebcamUrl: 'https://m.wellihillipark.com/customer/webcam',
  ),
  SkiResort(
    id: 'jisan',
    name: '지산포레스트 (이천)',
    shortName: '지산',
    region: '경기 이천',
    lat: 37.2144,
    lng: 127.3486,
    icon: Icons.forest_rounded,
    themeColor: Color(0xFF16A34A),
    detailedSlopes: [
      DetailedSlope(name: '1번 슬로프', section: '초급 구역', difficulty: SlopeDifficulty.beginner, length: '300m', slopeDegree: '7.0°'),
      DetailedSlope(name: '1-1번 슬로프', section: '초급 구역', difficulty: SlopeDifficulty.beginner, length: '300m', slopeDegree: '5.0°'),
      DetailedSlope(name: '2번 슬로프', section: '중급 구역', difficulty: SlopeDifficulty.intermediate, length: '700m', slopeDegree: '9.0°'),
      DetailedSlope(name: '뉴 오렌지', section: '중급 구역', difficulty: SlopeDifficulty.intermediate),
      DetailedSlope(name: '3번 슬로프', section: '중급 구역', difficulty: SlopeDifficulty.intermediate, length: '720m', slopeDegree: '9.0°'),
      DetailedSlope(name: '5번 슬로프', section: '상급 구역', difficulty: SlopeDifficulty.expert, length: '870m', slopeDegree: '21.0°'),
      DetailedSlope(name: '6번 슬로프', section: '최상급 구역', difficulty: SlopeDifficulty.extreme, length: '900m', slopeDegree: '24.0°'),
      DetailedSlope(name: '7번 슬로프', section: '중상급 구역', difficulty: SlopeDifficulty.advanced, length: '1,200m', slopeDegree: '13.0°'),
    ],
    availableTimeSlots: ['주간 (09~17)', '오후 (13~17)', '야간 (18:30~23)', '심야 (23~02)'],
    operatingHours: '09:00~23:00, 심야 운영일은 익일 02:00까지 (정설 17~18:30)',
    officialWebcamUrl: 'https://www.jisanresort.co.kr/m/ski/slopes/webcam.asp',
  ),
  SkiResort(
    id: 'o2',
    name: '오투리조트 (태백)',
    shortName: '오투',
    region: '강원 태백',
    lat: 37.1772,
    lng: 128.9463,
    icon: Icons.cloud_rounded,
    themeColor: Color(0xFF0284C7),
    detailedSlopes: [
      DetailedSlope(name: '드림1', section: '초급 구역', difficulty: SlopeDifficulty.beginner, length: '556m', slopeDegree: '5.1°'),
      DetailedSlope(name: '드림2', section: '초급 구역', difficulty: SlopeDifficulty.beginner, length: '963m', slopeDegree: '6.8°'),
      DetailedSlope(name: '해피', section: '중급 구역', difficulty: SlopeDifficulty.intermediate, length: '2,144m', slopeDegree: '10.2°'),
      DetailedSlope(name: '헤드', section: '중급 구역', difficulty: SlopeDifficulty.intermediate, length: '1,155m', slopeDegree: '8.5°'),
      DetailedSlope(name: '글로리1', section: '상급 구역', difficulty: SlopeDifficulty.expert, length: '561m', slopeDegree: '17.2°'),
      DetailedSlope(name: '글로리2', section: '상급 구역', difficulty: SlopeDifficulty.expert, length: '628m', slopeDegree: '15.1°'),
      DetailedSlope(name: '글로리3', section: '상급 구역', difficulty: SlopeDifficulty.expert, length: '3,256m', slopeDegree: '10.8°'),
      DetailedSlope(name: '첼린지1', section: '최상급 구역', difficulty: SlopeDifficulty.extreme, length: '582m', slopeDegree: '17.7°'),
      DetailedSlope(name: '첼린지2', section: '최상급 구역', difficulty: SlopeDifficulty.extreme, length: '807m', slopeDegree: '22.3°'),
      DetailedSlope(name: '첼린지3', section: '최상급 구역', difficulty: SlopeDifficulty.extreme, length: '753m', slopeDegree: '21.8°'),
      DetailedSlope(name: '패션1', section: '최상급 구역', difficulty: SlopeDifficulty.extreme, length: '1,057m', slopeDegree: '19.8°'),
      DetailedSlope(name: '패션2', section: '최상급 구역', difficulty: SlopeDifficulty.extreme, length: '735m', slopeDegree: '17.7°'),
      DetailedSlope(name: '하프파이프', section: '파크 구역', difficulty: SlopeDifficulty.park, status: SlopeStatus.park, length: '345m', slopeDegree: '13.5°'),
    ],
    availableTimeSlots: ['주간 (09~16:30)', '오후 (12:30~16:30)', '야간 (18~21:30)'],
    operatingHours: '09:00~16:30, 금·토·공휴일 전날은 21:30까지 (정설 16:30~18시)',
    officialWebcamUrl: 'https://www.o2resort.com/GDE/webcam.jsp',
  ),
  SkiResort(
    id: 'elysian',
    name: '엘리시안 강촌 (춘천)',
    shortName: '엘리시안',
    region: '강원 춘천',
    lat: 37.8197,
    lng: 127.5878,
    icon: Icons.train_rounded,
    themeColor: Color(0xFF9333EA),
    detailedSlopes: [
      DetailedSlope(name: '래빗', section: '초급 구역', difficulty: SlopeDifficulty.beginner, length: '436m', slopeDegree: ''),
      DetailedSlope(name: '팬더', section: '초급 구역', difficulty: SlopeDifficulty.beginner, length: '306m', slopeDegree: '5.1°'),
      DetailedSlope(name: '드래곤/래빗', section: '중급 구역', difficulty: SlopeDifficulty.intermediate, length: '1,500m', slopeDegree: ''),
      DetailedSlope(name: '디어', section: '중급 구역', difficulty: SlopeDifficulty.intermediate, length: '945m', slopeDegree: ''),
      DetailedSlope(name: '퓨마', section: '중급 구역', difficulty: SlopeDifficulty.intermediate, length: '1,175m', slopeDegree: ''),
      DetailedSlope(name: '호스/제브라', section: '중급 구역', difficulty: SlopeDifficulty.intermediate, length: '1,032m', slopeDegree: ''),
      DetailedSlope(name: '호스/페가수스', section: '중급 구역', difficulty: SlopeDifficulty.intermediate, length: '1,045m', slopeDegree: ''),
      DetailedSlope(name: '레퍼드', section: '상급 구역', difficulty: SlopeDifficulty.expert, length: '518m', slopeDegree: ''),
      DetailedSlope(name: '재규어', section: '상급 구역', difficulty: SlopeDifficulty.expert, length: '524m', slopeDegree: ''),
    ],
    availableTimeSlots: ['주간 (09~17)', '오후 (13~17)', '야간 (18:30~24)', '심야 (24~02)'],
    operatingHours: '09:00~익일 02:00 (정설 17~18:30)',
    officialWebcamUrl: 'https://www.elysian.co.kr/about-gangchon/ski#guide-to-using-slopes',
  ),
  SkiResort(
    id: 'muju',
    name: '무주 덕유산 (무주)',
    shortName: '무주',
    region: '전북 무주',
    lat: 35.8906,
    lng: 127.7397,
    icon: Icons.filter_hdr_rounded,
    themeColor: Color(0xFFDC2626),
    detailedSlopes: [
      DetailedSlope(name: '서역기행', section: '초급 구역', difficulty: SlopeDifficulty.beginner, length: '3,413m', slopeDegree: '7.8°'),
      DetailedSlope(name: '스피츠 하단', section: '초급 구역', difficulty: SlopeDifficulty.beginner, length: '720m', slopeDegree: '10.0°'),
      DetailedSlope(name: '이스턴', section: '초급 구역', difficulty: SlopeDifficulty.beginner, length: '374m', slopeDegree: '10.1°'),
      DetailedSlope(name: '루키힐', section: '중급 구역', difficulty: SlopeDifficulty.intermediate, length: '721m', slopeDegree: '12.0°'),
      DetailedSlope(name: '실크로드 상단', section: '중급 구역', difficulty: SlopeDifficulty.intermediate, length: '4,386m', slopeDegree: '8.3°'),
      DetailedSlope(name: '실크로드 하단', section: '중급 구역', difficulty: SlopeDifficulty.intermediate, length: '1,714m', slopeDegree: '10.1°'),
      DetailedSlope(name: '썬다운', section: '중급 구역', difficulty: SlopeDifficulty.intermediate, length: '577m', slopeDegree: '15.4°'),
      DetailedSlope(name: '웨스턴', section: '중급 구역', difficulty: SlopeDifficulty.intermediate, length: '305m', slopeDegree: '9.5°'),
      DetailedSlope(name: '커넥션', section: '중급 구역', difficulty: SlopeDifficulty.intermediate, length: '1,078m', slopeDegree: '11.8°'),
      DetailedSlope(name: '터보', section: '중급 구역', difficulty: SlopeDifficulty.intermediate, length: '1,430m', slopeDegree: '10.6°'),
      DetailedSlope(name: '레이더스 하단', section: '상급 구역', difficulty: SlopeDifficulty.expert, length: '473m', slopeDegree: '17.1°'),
      DetailedSlope(name: '미뉴에트', section: '상급 구역', difficulty: SlopeDifficulty.expert, length: '1,339m', slopeDegree: '17.0°'),
      DetailedSlope(name: '야마가', section: '상급 구역', difficulty: SlopeDifficulty.expert, length: '1,039m', slopeDegree: '14.8°'),
      DetailedSlope(name: '파노라마', section: '상급 구역', difficulty: SlopeDifficulty.expert, length: '737m', slopeDegree: '13.9°'),
      DetailedSlope(name: '프리웨이', section: '상급 구역', difficulty: SlopeDifficulty.expert, length: '879m', slopeDegree: '13.0°'),
      DetailedSlope(name: '레이더스 상단', section: '최상급 구역', difficulty: SlopeDifficulty.extreme, length: '480m', slopeDegree: '21.3°'),
      DetailedSlope(name: '모차르트', section: '최상급 구역', difficulty: SlopeDifficulty.extreme, length: '520m', slopeDegree: '21.4°'),
      DetailedSlope(name: '알레그로', section: '최상급 구역', difficulty: SlopeDifficulty.extreme, length: '467m', slopeDegree: '20.8°'),
      DetailedSlope(name: '왈츠', section: '최상급 구역', difficulty: SlopeDifficulty.extreme, length: '111m', slopeDegree: '7.2°'),
      DetailedSlope(name: '카덴자', section: '최상급 구역', difficulty: SlopeDifficulty.extreme, length: '252m', slopeDegree: '16.4°'),
      DetailedSlope(name: '폴카', section: '최상급 구역', difficulty: SlopeDifficulty.extreme, length: '428m', slopeDegree: '21.0°'),
    ],
    availableTimeSlots: ['주간 (09~16)', '오후 (12~16)', '야간 (18~22)', '심야 (주말 22~24)', '새벽 (주말 07~09)'],
    operatingHours: '평일 09:00~22:00, 주말·공휴일 07:00~24:00 (정설 16~18시)',
    officialWebcamUrl: 'https://www.mdysresort.com/guide/webcam.asp',
  ),
  SkiResort(
    id: 'alpensia',
    name: '알펜시아 (평창)',
    shortName: '알펜시아',
    region: '강원 평창',
    lat: 37.6542,
    lng: 128.6713,
    icon: Icons.villa_rounded,
    themeColor: Color(0xFF059669),
    detailedSlopes: [
      DetailedSlope(name: '알파', section: '초급 구역', difficulty: SlopeDifficulty.beginner, length: '648m', slopeDegree: '3.9°'),
      DetailedSlope(name: '브라보', section: '중급 구역', difficulty: SlopeDifficulty.intermediate, length: '1,351m', slopeDegree: '4.9°'),
      DetailedSlope(name: '델타', section: '상급 구역', difficulty: SlopeDifficulty.expert, length: '634m', slopeDegree: '9.4°'),
      DetailedSlope(name: '에코', section: '상급 구역', difficulty: SlopeDifficulty.expert, length: '762m', slopeDegree: '9.0°'),
      DetailedSlope(name: '찰리', section: '최상급 구역', difficulty: SlopeDifficulty.extreme, length: '374m', slopeDegree: '11.9°'),
      DetailedSlope(name: '폭스트롯', section: '최상급 구역', difficulty: SlopeDifficulty.extreme, length: '826m', slopeDegree: '8.2°'),
    ],
    availableTimeSlots: ['주간 (09~17)', '오후 (13~17)', '야간 (18:30~21:30)'],
    operatingHours: '09:00~21:30, 야간은 2월 13일까지 (정설 17~18:30)',
    officialWebcamUrl: 'https://www.alpensia.com/guide/web-cam.do',
  ),
  SkiResort(
    id: 'oakvalley',
    name: '오크밸리 (원주)',
    shortName: '오크밸리',
    region: '강원 원주',
    lat: 37.4045,
    lng: 127.8188,
    icon: Icons.nature_people_rounded,
    themeColor: Color(0xFF0369A1),
    detailedSlopes: [
      DetailedSlope(name: 'H', section: '초급 구역', difficulty: SlopeDifficulty.beginner, length: '625m', slopeDegree: '6.3°'),
      DetailedSlope(name: 'I', section: '초급 구역', difficulty: SlopeDifficulty.beginner, length: '550m', slopeDegree: '5.1°'),
      DetailedSlope(name: 'A', section: '중급 구역', difficulty: SlopeDifficulty.intermediate, length: '1,610m', slopeDegree: '9.1°'),
      DetailedSlope(name: 'D', section: '중급 구역', difficulty: SlopeDifficulty.intermediate, length: '885m', slopeDegree: '16.2°'),
      DetailedSlope(name: 'D-1', section: '중급 구역', difficulty: SlopeDifficulty.intermediate, length: '240m', slopeDegree: '15.1°'),
      DetailedSlope(name: 'E', section: '중급 구역', difficulty: SlopeDifficulty.intermediate, length: '485m', slopeDegree: '11.3°'),
      DetailedSlope(name: 'F', section: '중급 구역', difficulty: SlopeDifficulty.intermediate, length: '604m', slopeDegree: '14.0°'),
      DetailedSlope(name: 'G', section: '중급 구역', difficulty: SlopeDifficulty.intermediate, length: '724m', slopeDegree: '10.8°'),
      DetailedSlope(name: 'B', section: '상급 구역', difficulty: SlopeDifficulty.expert, length: '885m', slopeDegree: '13.0°'),
      DetailedSlope(name: 'C', section: '상급 구역', difficulty: SlopeDifficulty.expert, length: '375m', slopeDegree: '17.7°'),
    ],
    availableTimeSlots: ['주간 (09~17)', '오후 (13~17)', '야간 (18:30~22)', '심야 (금·토 22~23)'],
    operatingHours: '09:00~22:00, 금·토는 2월 6일까지 23:00 마감 (정설 17~18:30)',
    officialWebcamUrl: 'https://oakvalley.co.kr/ski/introduction/realtime',
  ),
  SkiResort(
    id: 'edenvalley',
    name: '에덴밸리 리조트 (양산)',
    shortName: '에덴밸리',
    region: '경남 양산',
    lat: 35.4285,
    lng: 128.9836,
    icon: Icons.terrain_rounded,
    themeColor: Color(0xFF0D9488),
    detailedSlopes: [
      DetailedSlope(name: '베이직', section: '초급 구역', difficulty: SlopeDifficulty.beginner, length: '587m', slopeDegree: '6.8°'),
      DetailedSlope(name: '메인', section: '초급 구역', difficulty: SlopeDifficulty.beginner, length: '454m', slopeDegree: '5.7°'),
      DetailedSlope(name: '쥬피터', section: '중급 구역', difficulty: SlopeDifficulty.intermediate, length: '1,023m', slopeDegree: '9.6°'),
      DetailedSlope(name: '우라누스', section: '중급 구역', difficulty: SlopeDifficulty.intermediate, length: '1,495m', slopeDegree: '9.1°'),
      DetailedSlope(name: '비너스', section: '상급 구역', difficulty: SlopeDifficulty.expert, length: '862m', slopeDegree: '16.7°'),
      DetailedSlope(name: '머큐리', section: '상급 구역', difficulty: SlopeDifficulty.expert, length: '949m', slopeDegree: '15.1°'),
    ],
    availableTimeSlots: ['주간 (10~16:30)', '오후 (13~16:30)', '야간 (18~22)'],
    operatingHours: '10:00~22:00 (정설 16:30~18시)',
    officialWebcamUrl: 'https://golf.edenvalley.co.kr/Board/view.asp?location=04',
  ),
];

// -------------------------------------------------------------
// 실시간 날씨 API 서비스 (Open-Meteo + wttr.in 듀얼 백업 고신뢰 연동)
// -------------------------------------------------------------

class WeatherService {
  static final ValueNotifier<Map<String, ResortWeather>> weathersNotifier =
      ValueNotifier<Map<String, ResortWeather>>(<String, ResortWeather>{});
  static final Map<String, ResortWeather> _cache = {};
  static final Map<String, DateTime> _cacheTime = {};
  static final Map<String, Future<ResortWeather?>> _inFlight = {};
  static bool _isOpenMeteoDegraded = false;
  static DateTime? _lastOpenMeteoCheck;

  static void clearCache() {
    _cache.clear();
    _cacheTime.clear();
    _inFlight.clear();
    weathersNotifier.value = const <String, ResortWeather>{};
  }

  static void _publishWeather(String resortId, ResortWeather weather, DateTime fetchedAt) {
    _cache[resortId] = weather;
    _cacheTime[resortId] = fetchedAt;
    final next = Map<String, ResortWeather>.from(weathersNotifier.value);
    next[resortId] = weather;
    weathersNotifier.value = next;
  }

  static Future<ResortWeather?> fetchWeather(SkiResort resort, {bool forceRefresh = false}) async {
    final now = DateTime.now();

    // 1. 유효 캐시 확인 (15분 이내 유지)
    if (!forceRefresh && _cache.containsKey(resort.id) && _cacheTime.containsKey(resort.id)) {
      if (now.difference(_cacheTime[resort.id]!) < const Duration(minutes: 15)) {
        return _cache[resort.id];
      }
    }

    // 2. 동일 스키장 동시 중복 요청 합치기 (홈·스키장정보 동시 호출 시 엔진 불일치·트래픽 2배 방지)
    if (!forceRefresh && _inFlight.containsKey(resort.id)) {
      return _inFlight[resort.id];
    }

    final future = _fetchWeatherInternal(resort, now);
    _inFlight[resort.id] = future;
    try {
      return await future;
    } finally {
      if (_inFlight[resort.id] == future) {
        _inFlight.remove(resort.id);
      }
    }
  }

  static Future<ResortWeather?> _fetchWeatherInternal(SkiResort resort, DateTime now) async {
    // Open-Meteo 장애 상태 확인 (장애 감지 시 5분간 wttr.in 우선 사용)
    bool tryOpenMeteo = true;
    if (_isOpenMeteoDegraded && _lastOpenMeteoCheck != null) {
      if (now.difference(_lastOpenMeteoCheck!) < const Duration(minutes: 5)) {
        tryOpenMeteo = false;
      }
    }

    if (tryOpenMeteo) {
      final om = await _fetchFromOpenMeteo(resort);
      if (om != null) {
        _isOpenMeteoDegraded = false;
        _publishWeather(resort.id, om, now);
        return om;
      } else {
        _isOpenMeteoDegraded = true;
        _lastOpenMeteoCheck = now;
      }
    }

    // Fallback: wttr.in 초고속 백업 엔진 호출
    final wttr = await _fetchFromWttr(resort);
    if (wttr != null) {
      _publishWeather(resort.id, wttr, now);
      return wttr;
    }

    // 만약 둘 다 일시 실패했지만 기존 캐시가 있다면 이전 날씨 반환
    if (_cache.containsKey(resort.id)) {
      return _cache[resort.id];
    }

    return null;
  }

  static Future<ResortWeather?> _fetchFromOpenMeteo(SkiResort resort) async {
    try {
      final url = Uri.parse(
        'https://api.open-meteo.com/v1/forecast?latitude=${resort.lat}&longitude=${resort.lng}&current=temperature_2m,relative_humidity_2m,apparent_temperature,weather_code,wind_speed_10m&daily=weather_code,temperature_2m_max,temperature_2m_min,snowfall_sum&forecast_days=5&timezone=Asia%2FSeoul',
      );
      final response = await http.get(url).timeout(const Duration(seconds: 5)); // 1.8초는 짧아서 3일짜리 백업으로 자주 넘어갔음
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        return ResortWeather.fromJson(data);
      }
    } catch (_) {}
    return null;
  }

  static Future<ResortWeather?> _fetchFromWttr(SkiResort resort) async {
    try {
      final url = Uri.parse(
        'https://wttr.in/${resort.lat},${resort.lng}?format=j1',
      );
      final response = await http.get(
        url,
        headers: {'User-Agent': 'eatSleepRide/${gAppVersion.value.isEmpty ?'1': gAppVersion.value} (Flutter App)'},
      ).timeout(const Duration(seconds: 4));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        return ResortWeather.fromWttrJson(data);
      }
    } catch (_) {}
    return null;
  }
}

// -------------------------------------------------------------
// 전역 반응형 상태 (Firestore 실시간 스트림과 직접 바인딩)
// -------------------------------------------------------------

final ValueNotifier<List<RidePost>> gRidePostsNotifier = ValueNotifier<List<RidePost>>([]);

/// 🏔️ 라운지 하위 탭 순서
/// 📦 설치된 앱 버전 (예: 1.3.0) — 앱 시작 시 기기에서 읽어 채움
final ValueNotifier<String> gAppVersion = ValueNotifier<String>('');

Future<void> loadAppVersion() async {
  try {
    final info = await PackageInfo.fromPlatform();
    gAppVersion.value = info.version;
  } catch (e) {
    debugPrint('App version load failed: $e');
  }
}

const int kLoungeTabResortInfo = 0;
const int kLoungeTabWebcam = 1;
const int kLoungeTabFreeBoard = 2;
const int kLoungeTabCount = 3;

/// 📺 '이 스키장 웹캠 보기' 요청 — 라운지가 웹캠 탭으로 전환하고 해당 스키장을 선택
final ValueNotifier<String?> gWebcamHubFocusRequest = ValueNotifier<String?>(null);

void requestWebcamHubFocus(String resortId) {
  // 같은 스키장을 연달아 요청해도 리스너가 반응하도록 한 번 비웠다가 설정
  gWebcamHubFocusRequest.value = null;
  gWebcamHubFocusRequest.value = resortId;
}

/// 🌐 스키장 공식 웹캠/홈페이지를 인앱 브라우저로 열기 (실패 시 외부 브라우저)
Future<void> launchResortOfficialWebcam(BuildContext context, SkiResort resort) async {
  final uri = Uri.parse(resort.officialWebcamUrl);
  try {
    bool launched = await launchUrl(uri, mode: LaunchMode.inAppBrowserView);
    if (!launched) {
      launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
    if (!launched && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${resort.name} 웹캠 페이지를 열 수 없습니다.')),
      );
    }
  } catch (e) {
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (e2) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('웹캠 연결 실패: $e2')),
        );
      }
    }
  }
}
List<RidePost> get gRidePosts => gRidePostsNotifier.value;
set gRidePosts(List<RidePost> posts) {
  gRidePostsNotifier.value = List<RidePost>.from(posts);
}

final ValueNotifier<List<RideReview>> gRideReviewsNotifier = ValueNotifier<List<RideReview>>([]);
List<RideReview> get gRideReviews => gRideReviewsNotifier.value;
set gRideReviews(List<RideReview> reviews) {
  gRideReviewsNotifier.value = List<RideReview>.from(reviews);
}

// -------------------------------------------------------------
// -------------------------------------------------------------
// 메인 화면 (4개 탭)
// -------------------------------------------------------------
