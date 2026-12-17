part of '../main.dart';

// -------------------------------------------------------------
// 소묶음 2: 초고속 4인 랜덤 매칭 화면
// -------------------------------------------------------------
class RandomMatchingView extends StatefulWidget {
  const RandomMatchingView({super.key});

  @override
  State<RandomMatchingView> createState() => _RandomMatchingViewState();
}

class _RandomMatchingViewState extends State<RandomMatchingView> with SingleTickerProviderStateMixin {
  SkiResort _selectedResort = kSkiResorts.first;
  bool _isMatching = false;
  int _matchedCount = 1;
  int _elapsedSeconds = 0;
  Timer? _tickerTimer;
  Timer? _cooldownUiTimer;
  StreamSubscription<List<Map<String, dynamic>>>? _queueSubscription;
  StreamSubscription<Map<String, dynamic>?>? _statusSubscription;

  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  final List<String> _currentQueue = [];

  // 🎯 맞춤 조건 매칭 상태 변수
  bool _currentIsCustomMatch = false;
  String _currentFilterDiscipline = '상관없음';
  List<String> _currentFilterStyles = ['상관없음'];
  List<String> _currentFilterLevels = ['상관없음'];
  List<String> _currentFilterAgeGroups = ['상관없음'];

  @override
  void initState() {
    super.initState();
    // 새벽 03:00 ~ 06:00 접속 시 야간 잔여 대기열 자동 플러시
    final now = DateTime.now();
    if (now.hour >= 3 && now.hour < 6) {
      AppFirebaseService.instance.flushAllMatchQueues();
    }
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);
    _pulseAnimation = Tween<double>(begin: 0.95, end: 1.08).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    loadMatchPenaltyState().then((_) async {
      await loadDailyMatchCount();
      if (mounted) {
        _syncCooldownTimer();
        setState(() {});
      }
    });
    _syncCooldownTimer();
  }

  void _syncCooldownTimer() {
    _cooldownUiTimer?.cancel();
    if (getRemainingSkipCooldown() > Duration.zero) {
      _cooldownUiTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!mounted) {
          timer.cancel();
          return;
        }
        setState(() {});
        if (getRemainingSkipCooldown() == Duration.zero) {
          timer.cancel();
        }
      });
    }
  }

  @override
  void dispose() {
    _tickerTimer?.cancel();
    _cooldownUiTimer?.cancel();
    _queueSubscription?.cancel();
    _statusSubscription?.cancel();
    if (_isMatching && gCurrentUser != null) {
      AppFirebaseService.instance.leaveMatchQueue(_selectedResort.id, gCurrentUser!.id);
    }
    _pulseController.dispose();
    super.dispose();
  }

  void _showSkipCooldownDialog(Duration remaining) {
    final totalSec = remaining.inSeconds.clamp(1, 300);
    final min = totalSec ~/ 60;
    final sec = totalSec % 60;
    final timeStr = min > 0 ? '$min분 $sec초' : '$sec초';

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: const Row(
          children: [
            Icon(Icons.hourglass_bottom_rounded, color: Colors.orange, size: 24),
            SizedBox(width: 8),
            Text('매칭 일시 제한 (5분 페널티)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.orange.shade50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.orange.shade200),
              ),
              child: Row(
                children: [
                  Icon(Icons.timer_outlined, color: Colors.orange.shade800, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '남은 제한 시간: $timeStr',
                      style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: Colors.orange.shade900),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              '직전 매칭에서 [다음에 하기]를 선택하셨거나 수락 없이 이탈하여, 반복 매칭 악용 방지를 위해 5분간 재매칭이 제한됩니다.\n\n앱을 종료 후 다시 실행해도 남은 제한 시간은 동일하게 유지됩니다.',
              style: TextStyle(fontSize: 13, color: Colors.black87, height: 1.45),
            ),
          ],
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2563EB),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text('확인'),
          ),
        ],
      ),
    );
  }

  void _showDailyLimitExceededDialog() {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: const Row(
            children: [
              Icon(Icons.lock_clock_rounded, color: Colors.red, size: 24),
              SizedBox(width: 8),
              Text('오늘 매칭 횟수 소진', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.red.shade200),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.info_outline_rounded, color: Colors.red, size: 18),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '오늘의 4인 파티 매칭 기회(2회)를 모두 사용하셨습니다.',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Colors.red),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                '무분별한 매칭 방지와 쾌적한 슬로프 만남을 위해 4인 슬로프 파티 매칭은 1일 2회로 운영됩니다.\n\n매일 자정(00:00)에 2회가 다시 충전됩니다.',
                style: TextStyle(fontSize: 13, color: Colors.black87, height: 1.45),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('닫기', style: TextStyle(color: Colors.grey)),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(context);
                final tabController = DefaultTabController.of(context);
                tabController.animateTo(0);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF2563EB),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: const Text('일반 같이타요 글 보기'),
            ),
          ],
        );
      },
    );
  }

  void _showMidnightClosedDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: const Row(
          children: [
            Icon(Icons.nightlight_round, color: Colors.indigo, size: 24),
            SizedBox(width: 8),
            Text('심야 정설 및 휴장 시간', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
          ],
        ),
        content: const Text(
          '새벽 03:00 ~ 06:00은 슬로프 정설 및 심야 휴장 시간입니다.\n\n안전한 라이딩을 위해 이 시간대에는 슬로프 파티 매칭이 제한됩니다. 오전 슬로프 오픈 시 다시 이용해 주세요 ⛷️',
          style: TextStyle(fontSize: 13.5, color: Colors.black87, height: 1.45),
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2563EB),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text('확인'),
          ),
        ],
      ),
    );
  }

  void _handleMidnightShutdown() {
    _cancelMatching(leaveQueue: true);
    // 03:00 정각 전 스키장 대기열 일괄 플러시
    AppFirebaseService.instance.flushAllMatchQueues();

    if (!mounted) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: const Row(
          children: [
            Icon(Icons.nightlight_round, color: Colors.indigo, size: 24),
            SizedBox(width: 8),
            Text('심야 운영 마감 (03:00)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
          ],
        ),
        content: const Text(
          '새벽 03:00 심야 슬로프 운영이 마감되어 모든 매칭 대기열이 종료되었습니다.\n\n매칭 기회는 차감되지 않으며, 오전 슬로프 오픈 시 다시 매칭에 참여하실 수 있습니다 ⛷️',
          style: TextStyle(fontSize: 13.5, color: Colors.black87, height: 1.45),
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2563EB),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text('확인'),
          ),
        ],
      ),
    );
  }

  void _onMatchingButtonPressed() {
    if (!ensureUserLoggedIn(context, actionName: '4인 슬로프 파티')) return;
    if (checkUserSanctionAndAlert(context)) return;

    // 0. 🌙 새벽 03:00 ~ 06:00 슬로프 정설/휴장 시간 체크
    final now = DateTime.now();
    if (now.hour >= 3 && now.hour < 6) {
      _showMidnightClosedDialog();
      return;
    }

    // 0-1. ⏱️ '다음에 하기' 거절 페널티 (5분 매칭 제한) 검사
    final remainingCooldown = getRemainingSkipCooldown();
    if (remainingCooldown > Duration.zero) {
      _syncCooldownTimer();
      _showSkipCooldownDialog(remainingCooldown);
      return;
    }

    if (gDailyRandomMatchRemaining <= 0) {
      _showDailyLimitExceededDialog();
      return;
    }

    _showMatchingModeSelectionSheet();
  }

  void _showMatchingModeSelectionSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF2563EB).withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.groups_rounded, color: Color(0xFF2563EB), size: 24),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '[${_selectedResort.shortName}] 파티 매칭 방식 선택',
                          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, letterSpacing: -0.3),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '원하는 매칭 방식을 선택하세요',
                          style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // 1. 일반 매칭 카드
                InkWell(
                  onTap: () {
                    Navigator.pop(ctx);
                    _startMatching(isCustomMatch: false);
                  },
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.blue.shade50.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.blue.shade200, width: 1.2),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFF2563EB),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(Icons.bolt_rounded, color: Colors.white, size: 24),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Text(
                                    '일반 매칭',
                                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.black87),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF2563EB),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: const Text('빠른 매칭', style: TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.bold)),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '조건 없이 실시간 접속 중인 슬로프 라이더들과 가장 빠르게 4인 파티를 구성합니다.',
                                style: TextStyle(fontSize: 12, color: Colors.grey.shade700, height: 1.3),
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_right_rounded, color: Colors.grey),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                // 2. 조건 매칭 카드
                InkWell(
                  onTap: () {
                    Navigator.pop(ctx);
                    _showCustomConditionSheet();
                  },
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.purple.shade50.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.purple.shade200, width: 1.2),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.purple.shade600,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(Icons.tune_rounded, color: Colors.white, size: 24),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Text(
                                    '조건 매칭',
                                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.black87),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: Colors.purple.shade600,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: const Text('취향/연령 필터', style: TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.bold)),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '종목, 라이딩 레벨, 연령대를 설정하여 나와 딱 맞는 메이트들을 찾습니다.',
                                style: TextStyle(fontSize: 12, color: Colors.grey.shade700, height: 1.3),
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_right_rounded, color: Colors.grey),
                      ],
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

  void _showCustomConditionSheet() {
    String selectedDiscipline = '상관없음';
    Set<String> selectedStyles = {'상관없음'};
    Set<String> selectedLevels = {'상관없음'};
    Set<String> selectedAgeGroups = {'상관없음'};

    final disciplineOptions = ['상관없음', '보드', '스키'];
    final boardStyleOptions = ['상관없음', '프리라이딩', '테크니컬라이딩', '그라운드트릭', '알파인'];
    final skiStyleOptions = ['상관없음', '인터스키', '프리스키', '모글'];
    final levelOptions = ['상관없음', '초급', '초중급', '중급', '상급'];
    final ageOptions = ['상관없음', '20대', '30대', '40대'];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return SafeArea(
              child: Padding(
                padding: EdgeInsets.fromLTRB(20, 16, 20, 24 + MediaQuery.of(context).viewInsets.bottom),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 38,
                          height: 4,
                          decoration: BoxDecoration(
                            color: Colors.grey.shade300,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: Colors.purple.shade100,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(Icons.tune_rounded, color: Colors.purple.shade700, size: 24),
                          ),
                          const SizedBox(width: 12),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                '맞춤 조건 매칭 설정',
                                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, letterSpacing: -0.3),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '원하는 메이트의 조건을 지정하세요',
                                style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),

                      // 1. 종목 (단일 선택)
                      const Text(
                        '종목 (단일 선택)',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.black87),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: disciplineOptions.map((disc) {
                          final isSelected = selectedDiscipline == disc;
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(
                                disc == '스키' ? '스키 🎿' : (disc == '보드' ? '보드 🏂' : '상관없음'),
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                                  color: isSelected ? Colors.white : Colors.black87,
                                ),
                              ),
                              selected: isSelected,
                              selectedColor: const Color(0xFF2563EB),
                              backgroundColor: Colors.grey.shade100,
                              onSelected: (val) {
                                if (val) {
                                  setModalState(() {
                                    selectedDiscipline = disc;
                                    selectedStyles = {'상관없음'};
                                  });
                                }
                              },
                            ),
                          );
                        }).toList(),
                      ),

                      // 1-1. 세부 종목 스타일 (보드: 덕스탠스, 테크니컬라이딩, 그라운드트릭 등 / 스키: 인터스키, 프리스키 등)
                      if (selectedDiscipline != '상관없음') ...[
                        const SizedBox(height: 18),
                        Text(
                          selectedDiscipline == '보드'
                              ? '보드 세부 스타일 (다중 선택)'
                              : '스키 세부 스타일 (다중 선택)',
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.black87),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: (selectedDiscipline == '보드' ? boardStyleOptions : skiStyleOptions).map((style) {
                            final isSelected = selectedStyles.contains(style);
                            return FilterChip(
                              label: Text(
                                style,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                                  color: isSelected ? Colors.white : Colors.black87,
                                ),
                              ),
                              selected: isSelected,
                              selectedColor: const Color(0xFF2563EB),
                              backgroundColor: Colors.grey.shade100,
                              checkmarkColor: Colors.white,
                              onSelected: (val) {
                                setModalState(() {
                                  if (style == '상관없음') {
                                    selectedStyles = {'상관없음'};
                                  } else {
                                    selectedStyles.remove('상관없음');
                                    if (val) {
                                      selectedStyles.add(style);
                                    } else {
                                      selectedStyles.remove(style);
                                    }
                                    if (selectedStyles.isEmpty) {
                                      selectedStyles.add('상관없음');
                                    }
                                  }
                                });
                              },
                            );
                          }).toList(),
                        ),
                      ],
                      const SizedBox(height: 18),

                      // 2. 라이딩 레벨 (다중 선택 가능)
                      const Text(
                        '라이딩 레벨 (다중 선택 가능)',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.black87),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: levelOptions.map((lvl) {
                          final isSelected = selectedLevels.contains(lvl);
                          return FilterChip(
                            label: Text(
                              lvl,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                                color: isSelected ? Colors.white : Colors.black87,
                              ),
                            ),
                            selected: isSelected,
                            selectedColor: const Color(0xFF2563EB),
                            backgroundColor: Colors.grey.shade100,
                            checkmarkColor: Colors.white,
                            onSelected: (val) {
                              setModalState(() {
                                if (lvl == '상관없음') {
                                  selectedLevels = {'상관없음'};
                                } else {
                                  selectedLevels.remove('상관없음');
                                  if (val) {
                                    selectedLevels.add(lvl);
                                  } else {
                                    selectedLevels.remove(lvl);
                                  }
                                  if (selectedLevels.isEmpty) {
                                    selectedLevels.add('상관없음');
                                  }
                                }
                              });
                            },
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 18),

                      // 3. 연령대 (다중 선택 가능)
                      const Text(
                        '연령대 (다중 선택 가능)',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.black87),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: ageOptions.map((age) {
                          final isSelected = selectedAgeGroups.contains(age);
                          return FilterChip(
                            label: Text(
                              age,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                                color: isSelected ? Colors.white : Colors.black87,
                              ),
                            ),
                            selected: isSelected,
                            selectedColor: Colors.purple.shade600,
                            backgroundColor: Colors.grey.shade100,
                            checkmarkColor: Colors.white,
                            onSelected: (val) {
                              setModalState(() {
                                if (age == '상관없음') {
                                  selectedAgeGroups = {'상관없음'};
                                } else {
                                  selectedAgeGroups.remove('상관없음');
                                  if (val) {
                                    selectedAgeGroups.add(age);
                                  } else {
                                    selectedAgeGroups.remove(age);
                                  }
                                  if (selectedAgeGroups.isEmpty) {
                                    selectedAgeGroups.add('상관없음');
                                  }
                                }
                              });
                            },
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 24),

                      // 조건으로 매칭 시작 버튼
                      SizedBox(
                        width: double.infinity,
                        height: 52,
                        child: ElevatedButton(
                          onPressed: () {
                            Navigator.pop(ctx);
                            _startMatching(
                              isCustomMatch: true,
                              filterDiscipline: selectedDiscipline,
                              filterStyles: selectedStyles.toList(),
                              filterLevels: selectedLevels.toList(),
                              filterAgeGroups: selectedAgeGroups.toList(),
                            );
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.purple.shade600,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            elevation: 2,
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.tune_rounded, size: 20),
                              const SizedBox(width: 8),
                              Text(
                                '[${_selectedResort.shortName}] 조건으로 매칭 시작',
                                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _startMatching({
    bool isCustomMatch = false,
    String filterDiscipline = '상관없음',
    List<String> filterStyles = const ['상관없음'],
    List<String> filterLevels = const ['상관없음'],
    List<String> filterAgeGroups = const ['상관없음'],
  }) {
    if (!ensureUserLoggedIn(context, actionName: '4인 슬로프 파티')) return;
    if (checkUserSanctionAndAlert(context)) return;

    // 0. 🌙 새벽 03:00 ~ 06:00 슬로프 정설/휴장 시간 체크
    final now = DateTime.now();
    if (now.hour >= 3 && now.hour < 6) {
      _showMidnightClosedDialog();
      return;
    }

    // 0-1. ⏱️ '다음에 하기' 거절 페널티 (5분 매칭 제한) 검사
    final remainingCooldown = getRemainingSkipCooldown();
    if (remainingCooldown > Duration.zero) {
      _syncCooldownTimer();
      _showSkipCooldownDialog(remainingCooldown);
      return;
    }

    if (gDailyRandomMatchRemaining <= 0) {
      _showDailyLimitExceededDialog();
      return;
    }

    final currentUser = gCurrentUser;
    if (currentUser == null) return;

    setState(() {
      _isMatching = true;
      _matchedCount = 1;
      _elapsedSeconds = 0;
      _currentIsCustomMatch = isCustomMatch;
      _currentFilterDiscipline = filterDiscipline;
      _currentFilterStyles = List.from(filterStyles);
      _currentFilterLevels = List.from(filterLevels);
      _currentFilterAgeGroups = List.from(filterAgeGroups);
      _currentQueue.clear();
      _currentQueue.add(currentUser.nickname);
    });

    _tickerTimer?.cancel();
    _tickerTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      setState(() {
        _elapsedSeconds++;
      });

      final tickNow = DateTime.now();
      // 1) ⚡️ 새벽 03:00 정각 세션 종료 감지 시 강제 튕김 및 대기열 플러시
      if (tickNow.hour >= 3 && tickNow.hour < 6) {
        _handleMidnightShutdown();
        return;
      }

      // 2) ⚡️ 15분 (900초) 대기 시간 초과 시 자동 퇴장 및 알림 모달
      if (_elapsedSeconds >= 900) {
        _handleMatchTimeout();
        return;
      }
    });

    // 1. 실제 Firestore 실시간 대기 큐 등록
    AppFirebaseService.instance.joinMatchQueue(
      resortId: _selectedResort.id,
      resortName: _selectedResort.name,
      shortName: _selectedResort.shortName,
      uid: currentUser.id,
      nickname: currentUser.nickname,
      discipline: currentUser.preferredDiscipline,
      level: currentUser.level,
      ageGroup: currentUser.ageGroup,
      isCustomMatch: isCustomMatch,
      filterDiscipline: filterDiscipline,
      filterStyles: filterStyles,
      filterLevels: filterLevels,
      filterAgeGroups: filterAgeGroups,
    );

    // 2. 대기열 인원 실시간 구독
    _queueSubscription?.cancel();
    _queueSubscription = AppFirebaseService.instance.streamMatchQueue(_selectedResort.id).listen((riders) {
      if (!mounted || !_isMatching) return;
      final myId = currentUser.id;
      final stillInQueue = riders.any((r) => r['uid'] == myId || r['id'] == myId);
      if (!stillInQueue && _elapsedSeconds > 10) {
        _handleMatchTimeout();
        return;
      }
      setState(() {
        _currentQueue.clear();
        for (final r in riders) {
          final nick = r['nickname'] as String? ?? '익명 라이더';
          _currentQueue.add(nick);
        }
        if (!_currentQueue.contains(currentUser.nickname)) {
          _currentQueue.insert(0, currentUser.nickname);
        }
        _matchedCount = _currentQueue.length.clamp(1, 4);
      });
    });

    // 3. 나의 매칭 성사 상태 구독
    _statusSubscription?.cancel();
    _statusSubscription = AppFirebaseService.instance.streamUserMatchStatus(currentUser.id).listen((data) async {
      if (!mounted || !_isMatching || data == null) return;
      if (data['status'] == 'matched' && data['matchedPostId'] != null) {
        final matchedPostId = data['matchedPostId'] as String;
        _cancelMatching(leaveQueue: false);

        // Firestore 실제 매칭 글 조회 (로컬에 없으면 서버에서 직접 조회)
        RidePost? post = gRidePosts.where((p) => p.id == matchedPostId).firstOrNull;
        post ??= await AppFirebaseService.instance.getRidePostById(matchedPostId);
        if (!mounted || post == null) return;
        final validPost = post;

        // 🌟 Apple Guideline 1.2 안전 규정: 대화방 입장 전 상대방 프로필 확인 및 [수락(Accept)] / [거절(Decline)] 선택 모달
        await _showPreChatAcceptanceDialog(validPost);
      }
    });
  }

  // -------------------------------------------------------------
  // 🌟 Apple Guideline 1.2 필수: 대화방 입장 전 프로필 사전 확인 및 수락/거절 모달
  // -------------------------------------------------------------
  Future<void> _showPreChatAcceptanceDialog(RidePost post) async {
    final currentUser = gCurrentUser;
    if (currentUser == null || !mounted) return;

    // 🛡️ 모달이 열린 상태에서 앱을 강제 종료(스와이프 킬)해 페널티를 우회하는 악용 차단
    await markPendingPartyAcceptance(post.id, currentUser.id);

    // 참가자 프로필 비동기 로딩 (서버 + 로컬)
    final participantsList = <UserProfile>[];
    for (int i = 0; i < post.participantUids.length; i++) {
      final uid = post.participantUids[i];
      if (uid == currentUser.id) {
        participantsList.add(currentUser);
      } else {
        UserProfile? prof = await AppFirebaseService.instance.fetchUserProfile(uid);
        prof ??= UserProfile(
          id: uid,
          email: '',
          joinedAt: DateTime.now(),
          nickname: i < post.participantNames.length ? post.participantNames[i] : '라이더 $i',
          homeResort: post.resortName,
          level: '중급',
          ageGroup: '20대',
          preferredDiscipline: '보드 🏂',
          provider: uid.startsWith('apple') ? SocialAuthProvider.apple : SocialAuthProvider.kakao,
        );
        participantsList.add(prof);
      }
    }

    if (!mounted) return;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          contentPadding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFF2563EB).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.groups_rounded, color: Color(0xFF2563EB), size: 24),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '4인 슬로프 파티 매칭 완료!',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17, letterSpacing: -0.3),
                    ),
                    SizedBox(height: 2),
                    Text(
                      '대화방 입장 전 함께할 라이더를 확인하세요',
                      style: TextStyle(fontSize: 11.5, color: Colors.grey),
                    ),
                  ],
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 상단 스키장 파티 안내 배너
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: post.isCustomMatch ? Colors.purple.shade50 : Colors.blue.shade50,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: post.isCustomMatch ? Colors.purple.shade200 : Colors.blue.shade100),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        post.isCustomMatch ? Icons.tune_rounded : Icons.downhill_skiing_rounded,
                        color: post.isCustomMatch ? Colors.purple.shade700 : Colors.blue.shade700,
                        size: 16,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          post.isCustomMatch
                              ? '[${post.resortName}] 맞춤 조건 파티 매칭 완료 🎯'
                              : '[${post.resortName}] 동일 스키장 실시간 동행 파티',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: post.isCustomMatch ? Colors.purple.shade900 : Colors.blue.shade900,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                const Text(
                  '함께할 라이더 프로필',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.black87),
                ),
                const SizedBox(height: 8),

                // 4인 라이더 프로필 카드 리스트 (소셜 인증 배지 제거)
                ...participantsList.map((rider) {
                  final isMe = rider.id == currentUser.id;
                  final bool showAgeBadge = post.isCustomMatch &&
                      post.matchFilterAgeGroups.isNotEmpty &&
                      !post.matchFilterAgeGroups.contains('상관없음');

                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: isMe ? const Color(0xFF2563EB).withValues(alpha: 0.05) : Colors.grey.shade50,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isMe ? const Color(0xFF2563EB).withValues(alpha: 0.3) : Colors.grey.shade200,
                      ),
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 18,
                          backgroundColor: isMe ? const Color(0xFF2563EB) : Colors.indigo.shade400,
                          child: Text(
                            rider.nickname.isNotEmpty ? rider.nickname.characters.first : '?',
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      rider.nickname,
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.bold,
                                        color: isMe ? const Color(0xFF2563EB) : Colors.black87,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  if (isMe) ...[
                                    const SizedBox(width: 4),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF2563EB),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: const Text('나', style: TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold)),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 3),
                              Wrap(
                                spacing: 4,
                                runSpacing: 4,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                                    decoration: BoxDecoration(
                                      color: Colors.blue.shade50,
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(color: Colors.blue.shade200, width: 0.8),
                                    ),
                                    child: Text(
                                      '${rider.preferredDiscipline} • ${rider.level}',
                                      style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Colors.blue.shade800),
                                    ),
                                  ),
                                  if (showAgeBadge)
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                                      decoration: BoxDecoration(
                                        color: Colors.purple.shade50,
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(color: Colors.purple.shade200, width: 0.8),
                                      ),
                                      child: Text(
                                        rider.ageGroup.isNotEmpty ? rider.ageGroup : '20대',
                                        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Colors.purple.shade800),
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                }),

                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.amber.shade50,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.amber.shade200),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.shield_outlined, color: Colors.amber.shade900, size: 16),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '프로필 확인 후 [파티 참여하기]를 눌러야 대화방에 연결됩니다.\n[다음에 하기] 선택 시 악용 방지를 위해 5분간 재매칭이 제한됩니다.',
                          style: TextStyle(fontSize: 11, color: Colors.amber.shade900, height: 1.35),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          actions: [
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () async {
                      Navigator.pop(ctx);
                      await applyPartySkipCooldown(
                        postIdToLeave: post.id,
                        userId: currentUser.id,
                      );
                      if (!mounted) return;
                      _syncCooldownTimer();
                      setState(() {});
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          backgroundColor: Colors.orange.shade900,
                          content: const Text('⏱️ 파티 참여를 건너뛰어 5분간 매칭이 제한됩니다. (앱 재실행 시에도 유지)'),
                        ),
                      );
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.grey.shade700,
                      side: BorderSide(color: Colors.grey.shade300),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: const Text('다음에 하기\n(5분 매칭 제한)', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, height: 1.2)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () async {
                      Navigator.pop(ctx);
                      await clearPendingPartyAcceptance();
                      await consumeMatchTicket();
                      if (!mounted) return;
                      setState(() {});
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => ChatRoomScreen(post: post),
                        ),
                      );
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF2563EB),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: const Text('파티 참여하기\n(수락)', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, height: 1.2)),
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  void _handleMatchTimeout() {
    final targetResort = _selectedResort;
    _cancelMatching(leaveQueue: true);

    if (!mounted) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: const Row(
            children: [
              Icon(Icons.timer_off_rounded, color: Colors.orange, size: 24),
              SizedBox(width: 8),
              Text('대기 시간 종료', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '대기 시간이 초과되어 매칭이 종료되었습니다.',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.black87),
              ),
              const SizedBox(height: 8),
              Text(
                '15분 동안 [${targetResort.shortName}] 대기 인원(4명)이 모이지 않아 안전하게 대기열에서 퇴장되었습니다.\n\n동일한 스키장으로 바로 다시 매칭을 시작하시겠습니까?',
                style: TextStyle(fontSize: 13, color: Colors.grey.shade700, height: 1.4),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('닫기', style: TextStyle(color: Colors.grey)),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(ctx);
                _selectedResort = targetResort;
                _startMatching();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF2563EB),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: const Text('재매칭'),
            ),
          ],
        );
      },
    );
  }

  void _cancelMatching({bool leaveQueue = true}) {
    _tickerTimer?.cancel();
    _queueSubscription?.cancel();
    _statusSubscription?.cancel();

    if (leaveQueue && gCurrentUser != null) {
      AppFirebaseService.instance.leaveMatchQueue(_selectedResort.id, gCurrentUser!.id);
    }

    if (mounted) {
      setState(() {
        _isMatching = false;
        _matchedCount = 1;
        _elapsedSeconds = 0;
        _currentQueue.clear();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isMatching) {
      return _buildMatchingQueueView();
    }

    return _buildResortSelectionView();
  }

  // -------------------------------------------------------------
  // 화면 1: 스키장 선택 및 매칭 시작 화면
  // -------------------------------------------------------------
  Widget _buildResortSelectionView() {
    final bool hasTicket = gDailyRandomMatchRemaining > 0;
    final Duration cooldownRemaining = getRemainingSkipCooldown();
    final bool isInCooldown = cooldownRemaining > Duration.zero;
    final int cdSecTotal = cooldownRemaining.inSeconds.clamp(0, 300);
    final String cdMm = (cdSecTotal ~/ 60).toString().padLeft(2, '0');
    final String cdSs = (cdSecTotal % 60).toString().padLeft(2, '0');

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 상단 안내 배너
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF1E3A8A), Color(0xFF2563EB)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF2563EB).withValues(alpha: 0.3),
                  blurRadius: 12,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.bolt_rounded, color: Colors.amber, size: 16),
                          SizedBox(width: 4),
                          Text('초고속 4인 파티', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: isInCooldown
                            ? Colors.orange.shade700
                            : (hasTicket ? Colors.green.shade600 : Colors.red.shade600),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        isInCooldown
                            ? '페널티 $cdMm:$cdSs ⏱️'
                            : (hasTicket ? '1일 2회 가능 ($gDailyRandomMatchRemaining/2) 🟢' : '오늘 기회 소진 🔴'),
                        style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Text(
                  '같은 스키장 라이더들과\n프로필 확인 후 안전한 동행 파티!',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  '상대방 프로필을 확인하고 직접 수락해야 대화방이 열리는 안전한 동행 시스템입니다.',
                  style: TextStyle(fontSize: 12.5, color: Colors.white70, height: 1.3),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // 상단 매칭 시작 버튼 영역 (스키장 선택 바로 위로 이동)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFF2563EB).withValues(alpha: 0.2), width: 1.5),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF2563EB).withValues(alpha: 0.08),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.grey.shade200),
                      ),
                      child: Image.asset(
                        _selectedResort.logoAsset,
                        fit: BoxFit.contain,
                        errorBuilder: (context, error, stackTrace) => Icon(_selectedResort.icon, color: _selectedResort.themeColor, size: 22),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                _selectedResort.shortName,
                                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.black87),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                _selectedResort.region,
                                style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            isInCooldown
                                ? '⏱️ 매칭 제한 페널티 적용 중 ($cdMm:$cdSs 남음)'
                                : (hasTicket ? '⚡️ 오늘 남은 매칭 기회: $gDailyRandomMatchRemaining회' : '🔒 오늘 매칭 기회를 모두 사용했습니다'),
                            style: TextStyle(
                              fontSize: 12,
                              color: isInCooldown
                                  ? Colors.orange.shade800
                                  : (hasTicket ? Colors.blue.shade700 : Colors.red.shade600),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton(
                    onPressed: _onMatchingButtonPressed,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: (hasTicket && !isInCooldown) ? const Color(0xFF2563EB) : Colors.grey.shade400,
                      foregroundColor: Colors.white,
                      elevation: 2,
                      shadowColor: const Color(0xFF2563EB).withValues(alpha: 0.3),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(isInCooldown ? Icons.hourglass_bottom_rounded : Icons.groups_rounded, size: 20),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            isInCooldown
                                ? '매칭 제한 중 ($cdMm:$cdSs 후 재시도 가능)'
                                : (hasTicket
                                    ? '[${_selectedResort.shortName}] 4인 슬로프 파티 찾기 ($gDailyRandomMatchRemaining/2회)'
                                    : '오늘의 2회 파티 매칭 완료됨 (내일 자정 초기화)'),
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // 스키장 변경/선택 타이틀
          Row(
            children: [
              const Text(
                '스키장 변경',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.black87),
              ),
              const SizedBox(width: 8),
              Text(
                '다른 스키장으로 매칭하려면 터치하세요',
                style: TextStyle(fontSize: 12.5, color: Colors.grey.shade500),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // 스키장 선택 그리드 (12개 스키장 공식 로고 카드)
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: 0.82,
            ),
            itemCount: kSkiResorts.length,
            itemBuilder: (context, index) {
              final resort = kSkiResorts[index];
              final isSelected = _selectedResort.id == resort.id;

              return GestureDetector(
                onTap: () {
                  setState(() {
                    _selectedResort = resort;
                  });
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                  decoration: BoxDecoration(
                    color: isSelected ? const Color(0xFF2563EB).withValues(alpha: 0.06) : Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isSelected ? const Color(0xFF2563EB) : Colors.grey.shade200,
                      width: isSelected ? 2.2 : 1.2,
                    ),
                    boxShadow: isSelected
                        ? [
                            BoxShadow(
                              color: const Color(0xFF2563EB).withValues(alpha: 0.18),
                              blurRadius: 8,
                              offset: const Offset(0, 3),
                            ),
                          ]
                        : [],
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Stack(
                        alignment: Alignment.topRight,
                        children: [
                          Container(
                            width: 60,
                            height: 40,
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: Colors.grey.shade100),
                            ),
                            child: Image.asset(
                              resort.logoAsset,
                              fit: BoxFit.contain,
                              errorBuilder: (context, error, stackTrace) => Icon(resort.icon, color: resort.themeColor, size: 24),
                            ),
                          ),
                          if (isSelected)
                            Container(
                              padding: const EdgeInsets.all(2),
                              decoration: const BoxDecoration(
                                color: Color(0xFF2563EB),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.check, size: 12, color: Colors.white),
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        resort.shortName,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                          color: isSelected ? const Color(0xFF2563EB) : Colors.black87,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        resort.region.split(' ').last,
                        style: TextStyle(fontSize: 10, color: Colors.grey.shade500),
                        maxLines: 1,
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  // -------------------------------------------------------------
  // 화면 2: 4인 실시간 대기 큐 화면
  // -------------------------------------------------------------
  Widget _buildMatchingQueueView() {
    final minutes = (_elapsedSeconds ~/ 60).toString().padLeft(2, '0');
    final seconds = (_elapsedSeconds % 60).toString().padLeft(2, '0');

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: Column(
        children: [
          // 상단 상태 배지
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFF2563EB).withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              '${_selectedResort.shortName} 대기열 탐색 중 ($minutes:$seconds)',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: Color(0xFF2563EB),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: _currentIsCustomMatch ? Colors.purple.shade50 : Colors.blue.shade50,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: _currentIsCustomMatch ? Colors.purple.shade200 : Colors.blue.shade200,
                width: 0.8,
              ),
            ),
            child: Text(
              _currentIsCustomMatch
                  ? '🎯 맞춤 조건: $_currentFilterDiscipline${_currentFilterStyles.contains("상관없음") ? "" : "(${_currentFilterStyles.join("/")})"} • ${_currentFilterLevels.join(", ")} • ${_currentFilterAgeGroups.join(", ")}'
                  : '⚡ 일반 빠른 매칭 모드',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: _currentIsCustomMatch ? Colors.purple.shade800 : Colors.blue.shade800,
              ),
            ),
          ),
          const SizedBox(height: 24),

          // 레이더 펄스 애니메이션
          ScaleTransition(
            scale: _pulseAnimation,
            child: Container(
              width: 140,
              height: 140,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white,
                border: Border.all(color: const Color(0xFF2563EB).withValues(alpha: 0.3), width: 3),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF2563EB).withValues(alpha: 0.2),
                    blurRadius: 24,
                    spreadRadius: 6,
                  ),
                ],
              ),
              padding: const EdgeInsets.all(16),
              child: Center(
                child: Image.asset(
                  _selectedResort.logoAsset,
                  fit: BoxFit.contain,
                  errorBuilder: (context, error, stackTrace) => Icon(_selectedResort.icon, size: 50, color: const Color(0xFF2563EB)),
                ),
              ),
            ),
          ),
          const SizedBox(height: 24),

          // 매칭 인원 카운트
          Text(
            '$_matchedCount / 4명 모임',
            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: Colors.black87),
          ),
          const SizedBox(height: 6),
          Text(
            _matchedCount == 4
                ? '🎉 4인 파티 매칭 완료! 프로필 확인 창이 열립니다...'
                : '실시간 접속 중인 ${_selectedResort.shortName} 슬로프 메이트를 찾는 중...',
            style: TextStyle(
              fontSize: 14,
              color: _matchedCount == 4 ? Colors.green.shade700 : Colors.grey.shade600,
              fontWeight: _matchedCount == 4 ? FontWeight.bold : FontWeight.normal,
            ),
          ),
          const SizedBox(height: 28),

          // 4인 슬롯 카드 그리드 (군더더기 없는 깔끔한 카드)
          Column(
            children: List.generate(4, (index) {
              final name = index < _currentQueue.length ? _currentQueue[index] : null;
              final isFilled = name != null;

              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: BoxDecoration(
                  color: isFilled ? Colors.white : Colors.grey.shade50,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isFilled ? const Color(0xFF2563EB).withValues(alpha: 0.4) : Colors.grey.shade200,
                    width: isFilled ? 1.5 : 1,
                  ),
                  boxShadow: isFilled
                      ? [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.04),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : [],
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 18,
                      backgroundColor: isFilled ? const Color(0xFF2563EB) : Colors.grey.shade300,
                      child: Icon(
                        isFilled ? Icons.person_rounded : Icons.hourglass_empty_rounded,
                        color: Colors.white,
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        isFilled ? name : '대기열 탐색 중...',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: isFilled ? Colors.black87 : Colors.grey.shade400,
                        ),
                      ),
                    ),
                    if (isFilled)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.green.shade50,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '참여완료',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.green.shade700),
                        ),
                      )
                    else
                      const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF2563EB)),
                      ),
                  ],
                ),
              );
            }),
          ),
          const SizedBox(height: 24),

          // 매칭 취소 버튼
          SizedBox(
            width: double.infinity,
            height: 50,
            child: OutlinedButton(
              onPressed: _cancelMatching,
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.red,
                side: BorderSide(color: Colors.red.shade300),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              child: const Text('매칭 취소하기', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
            ),
          ),
        ],
      ),
    );
  }
}
