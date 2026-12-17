part of '../main.dart';

class WriteRidePostScreen extends StatefulWidget {
  final String? initialResortName;

  const WriteRidePostScreen({super.key, this.initialResortName});

  @override
  State<WriteRidePostScreen> createState() => _WriteRidePostScreenState();
}

class _WriteRidePostScreenState extends State<WriteRidePostScreen> {
  SkiResort? _selectedResort;
  final List<String> _selectedSlopes = [];
  String _selectedDiscipline = '스키';
  String _selectedSkiStyle = '인터스키';
  String _selectedBoardStyle = '덕스탠스';
  String _selectedSkillLevel = '초급';
  String _selectedPurpose = '같이타요';

  DateTime _selectedDate = DateTime.now();
  String _selectedTimeSlot = '주간 (09~17)';
  int _selectedMemberCount = 1;
  bool _isAnonymous = true; // 🛡️ 익명 모드 (디폴트: ON)

  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _contentController = TextEditingController();

  final List<String> _skiStyles = ['인터스키', '프리스키'];
  final List<String> _boardStyles = ['덕스탠스', '테크니컬라이딩', '알파인'];

  final List<Map<String, String>> _skillLevels = const [
    {'level': '입문', 'desc': '관광~0년차'},
    {'level': '초급', 'desc': '1~2년차'},
    {'level': '중급', 'desc': '3~5년차'},
    {'level': '상급', 'desc': '6년차 이상'},
  ];

  final List<String> _purposes = ['같이타요', '팔로잉', '원포인트'];

  List<String> get _availableTimeSlots {
    if (_selectedResort != null && _selectedResort!.availableTimeSlots.isNotEmpty) {
      return _selectedResort!.availableTimeSlots;
    }
    return const ['주간 (09~17)', '오후 (13~17)', '야간 (18~22)', '심야 (22~02)'];
  }

  @override
  void initState() {
    super.initState();
    if (widget.initialResortName != null && widget.initialResortName!.isNotEmpty && widget.initialResortName != '전체') {
      final match = kSkiResorts.cast<SkiResort?>().firstWhere(
        (r) => r!.shortName == widget.initialResortName || r.name.contains(widget.initialResortName!),
        orElse: () => null,
      );
      if (match != null) {
        _selectedResort = match;
      }
    }
    _selectedTimeSlot = _availableTimeSlots.first;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _contentController.dispose();
    super.dispose();
  }

  /// 📅 같이타요 일정 선택 가능 범위: 오늘 ~ 7일 후 (총 8일) — 당일 모집이 어려워 미리 모집할 수 있도록
  static const int kRidePostScheduleDays = 8;

  DateTime get _today {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  void _selectDayOffset(int offset) {
    setState(() {
      _selectedDate = _today.add(Duration(days: offset));
    });
  }

  Widget _buildScheduleDayChips() {
    const accent = Color(0xFF2563EB);
    final today = _today;
    final selectedDay = DateTime(_selectedDate.year, _selectedDate.month, _selectedDate.day);
    return SizedBox(
      height: 58,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: kRidePostScheduleDays,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, idx) {
          final dt = today.add(Duration(days: idx));
          final sel = selectedDay == dt;
          final topLabel = idx == 0 ? '오늘' : (idx == 1 ? '내일' : (idx == 7 ? '7일 후' : '${_getWeekDayName(dt.weekday)}요일'));
          return GestureDetector(
            key: ValueKey('ride_schedule_day_$idx'),
            onTap: () => _selectDayOffset(idx),
            child: Container(
              width: 72,
              decoration: BoxDecoration(
                color: sel ? accent : Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: sel ? accent : Colors.grey.shade300, width: sel ? 1.5 : 1),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    topLabel,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: sel ? Colors.white.withValues(alpha: 0.9) : Colors.grey.shade600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${dt.month}/${dt.day}',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: sel ? Colors.white : Colors.black87,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _onResortChanged(SkiResort? resort) {
    setState(() {
      _selectedResort = resort;
      _selectedSlopes.clear();

      final slots = _availableTimeSlots;
      if (!slots.contains(_selectedTimeSlot)) {
        _selectedTimeSlot = slots.first;
      }
    });
  }

  void _showFilterErrorDialog(String errorMsg) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.amber, size: 24),
            SizedBox(width: 8),
            Text('등록 제한 안내', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16.5)),
          ],
        ),
        content: Text(errorMsg, style: const TextStyle(fontSize: 13.5, height: 1.45)),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(context),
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

  void _submit() {
    if (gPostBanUntil != null && DateTime.now().isBefore(gPostBanUntil!)) {
      final remainingMin = gPostBanUntil!.difference(DateTime.now()).inMinutes;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.red.shade800,
          content: Text('🚨 슬로프 파티 중도 퇴장 페널티로 인해 앞으로 ${remainingMin + 1}분 동안 모집글 작성이 제한됩니다.'),
        ),
      );
      return;
    }

    final title = _titleController.text.trim();
    final content = _contentController.text.trim();

    if (_selectedResort == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('스키장을 선택해주세요.')));
      return;
    }
    if (_selectedSlopes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('슬로프를 1개 이상 선택해주세요.')));
      return;
    }
    if (title.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('제목을 입력해주세요.')));
      return;
    }

    // 🛡️ 금칙어 & 외부 링크 실시간 필터링
    final titleError = ContentFilterService.validate(title);
    if (titleError != null) {
      _showFilterErrorDialog(titleError);
      return;
    }
    final contentError = ContentFilterService.validate(content);
    if (contentError != null) {
      _showFilterErrorDialog(contentError);
      return;
    }

    final String formattedDate =
        '${_selectedDate.month}월 ${_selectedDate.day}일(${_getWeekDayName(_selectedDate.weekday)})';

    final author = _isAnonymous ? '익명의라이더 A' : (gCurrentUser?.nickname ?? '나 (방장)');
    final newPost = RidePost(
      id: '',
      authorUid: gCurrentUser?.id,
      title: title,
      content: _contentController.text.trim(),
      resortName: _selectedResort!.name,
      slopes: List.from(_selectedSlopes),
      discipline: _selectedDiscipline,
      style: _selectedDiscipline == '스키' ? _selectedSkiStyle : _selectedBoardStyle,
      skillLevel: _selectedSkillLevel,
      purpose: _selectedPurpose,
      dateText: formattedDate,
      targetDate: DateTime(_selectedDate.year, _selectedDate.month, _selectedDate.day),
      timeSlot: _selectedTimeSlot,
      maxMembers: _selectedMemberCount,
      currentMembers: 1,
      authorName: author,
      participantNames: [author],
      isAuthor: true,
      isJoined: true,
      isAnonymous: _isAnonymous,
      chatMessages: [
        ChatMessage(
          sender: '시스템',
          text: '[${_selectedResort!.name.split(' ')[0]} / ${_selectedSlopes.join(', ')}] 슬로프 메이트 대화방이 개설되었습니다.\n참가자들과 만남 위치나 착장(헬멧/자켓 색상)을 이곳에서 편하게 조율해보세요!',
          time: DateTime.now(),
          isSystem: true,
        ),
      ],
    );


    // 🚀 Firestore 클라우드에 실시간 저장
    AppFirebaseService.instance.createRidePost(newPost);
    gRidePosts.insert(0, newPost);

    Navigator.pop(context, true);

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('모집글이 클라우드에 성공적으로 등록되었습니다!')),
    );
  }

  String _getWeekDayName(int weekday) {
    const days = ['월', '화', '수', '목', '금', '토', '일'];
    return days[weekday - 1];
  }

  @override
  Widget build(BuildContext context) {
    final String formattedDate =
        '${_selectedDate.month}월 ${_selectedDate.day}일(${_getWeekDayName(_selectedDate.weekday)})';

    final List<String> currentSlots = _availableTimeSlots;
    final String safeTimeSlot = currentSlots.contains(_selectedTimeSlot)
        ? _selectedTimeSlot
        : currentSlots.first;

    return Scaffold(
      appBar: AppBar(
        title: const Text('같이타요 글쓰기'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12.0),
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF2563EB),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              ),
              onPressed: _submit,
              child: const Text('등록', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 🛡️ Apple Guideline 1.2: 안전 수칙 및 무관용(Zero-Tolerance) 원칙 고지 카드
            Container(
              margin: const EdgeInsets.only(bottom: 16),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFFCA5A5)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.shield_rounded, color: Color(0xFFDC2626), size: 18),
                      SizedBox(width: 6),
                      Text(
                        '커뮤니티 안전 정책 및 무관용(Zero-Tolerance) 원칙',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Color(0xFF991B1B)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    '• 본 서비스는 만 19세(18+) 이상 성인 라이더 전용 커뮤니티입니다.\n'
                    '• 부적절한 콘텐츠(욕설, 비방, 음란물, 불법 정보) 게시 시 사전 경고 없이 즉각 삭제 처리됩니다.\n'
                    '• 악성 이용자는 무관용 원칙에 따라 24시간 이내 영구 퇴출(계정 이용 정지) 조치됩니다.\n'
                    '• 게시글 등록 시 서비스 이용약관(EULA)에 동의한 것으로 간주됩니다.',
                    style: TextStyle(fontSize: 11, color: Color(0xFF7F1D1D), height: 1.4),
                  ),
                  const SizedBox(height: 6),
                  InkWell(
                    onTap: () => showAppTermsDialog(context),
                    child: const Text(
                      '📜 서비스 이용약관(EULA) 전문 확인하기 >',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF2563EB), decoration: TextDecoration.underline),
                    ),
                  ),
                ],
              ),
            ),
            const Text('1. 스키장 선택', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
              decoration: BoxDecoration(border: Border.all(color: Colors.grey.shade300), borderRadius: BorderRadius.circular(10)),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<SkiResort>(
                  isExpanded: true,
                  hint: const Text('스키장 선택', style: TextStyle(fontSize: 14)),
                  value: _selectedResort,
                  items: kSkiResorts.map((resort) {
                    return DropdownMenuItem<SkiResort>(
                      value: resort,
                      child: Text(resort.name, style: const TextStyle(fontSize: 14)),
                    );
                  }).toList(),
                  onChanged: _onResortChanged,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                const Text('2. 내가 탈 슬로프 선택', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
                const SizedBox(width: 6),
                Text('(다중 선택 가능)', style: TextStyle(fontSize: 12, color: Colors.blue.shade700, fontWeight: FontWeight.w500)),
                if (_selectedSlopes.isNotEmpty) ...[
                  const Spacer(),
                  Text('${_selectedSlopes.length}개 선택됨', style: const TextStyle(fontSize: 12, color: Color(0xFF2563EB), fontWeight: FontWeight.bold)),
                ],
              ],
            ),
            const SizedBox(height: 6),
            if (_selectedResort == null)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                decoration: BoxDecoration(color: Colors.grey.shade100, borderRadius: BorderRadius.circular(10)),
                child: const Text('스키장을 먼저 선택해주세요.', style: TextStyle(color: Colors.grey, fontSize: 13)),
              )
            else ...[
              // 구역별 세부 슬로프 선택 칩 리스트
              ...() {
                final sections = {for (var s in _selectedResort!.detailedSlopes) s.section}.toList();
                return sections.map((sec) {
                  final sectionSlopes = _selectedResort!.detailedSlopes.where((s) => s.section == sec).toList();
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('📍 $sec', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Colors.blueGrey.shade800)),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: sectionSlopes.map((detailedSlope) {
                            final slope = detailedSlope.displayName;
                            final isSelected = _selectedSlopes.contains(slope);
                            return FilterChip(
                              avatar: CircleAvatar(
                                radius: 4,
                                backgroundColor: detailedSlope.difficulty.color,
                              ),
                              label: Text(
                                detailedSlope.name,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                                  color: isSelected ? const Color(0xFF1E3A8A) : Colors.black87,
                                ),
                              ),
                              selected: isSelected,
                              selectedColor: const Color(0xFF2563EB).withValues(alpha: 0.15),
                              visualDensity: VisualDensity.compact,
                              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0),
                              checkmarkColor: const Color(0xFF2563EB),
                              side: BorderSide(
                                color: isSelected ? const Color(0xFF2563EB) : Colors.grey.shade300,
                              ),
                              onSelected: (selected) {
                                setState(() {
                                  if (selected) {
                                    _selectedSlopes.add(slope);
                                  } else {
                                    _selectedSlopes.remove(slope);
                                  }
                                });
                              },
                            );
                          }).toList(),
                        ),
                      ],
                    ),
                  );
                });
              }(),
            ],
            const SizedBox(height: 16),
            const Text('3. 종목 및 스타일 선택', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
              decoration: BoxDecoration(border: Border.all(color: Colors.grey.shade300), borderRadius: BorderRadius.circular(10)),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _buildDisciplineRadio('스키', '스키'),
                      _buildDisciplineRadio('보드 (스노보드)', '보드'),
                    ],
                  ),
                  const Divider(height: 10),
                  if (_selectedDiscipline == '스키')
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2.0),
                      child: Row(
                        children: [
                          const SizedBox(width: 6),
                          const Text('스키:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF2563EB))),
                          const Spacer(),
                          ..._skiStyles.map((style) {
                            return Padding(
                              padding: const EdgeInsets.only(right: 6.0),
                              child: _buildStyleChip(
                                label: style,
                                isSelected: _selectedSkiStyle == style,
                                onSelected: () => setState(() => _selectedSkiStyle = style),
                              ),
                            );
                          }).toList(),
                        ],
                      ),
                    ),
                  if (_selectedDiscipline == '보드')
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2.0),
                      child: Row(
                        children: [
                          const SizedBox(width: 6),
                          const Text('보드:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF2563EB))),
                          const Spacer(),
                          ..._boardStyles.map((style) {
                            return Padding(
                              padding: const EdgeInsets.only(right: 6.0),
                              child: _buildStyleChip(
                                label: style,
                                isSelected: _selectedBoardStyle == style,
                                onSelected: () => setState(() => _selectedBoardStyle = style),
                              ),
                            );
                          }).toList(),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                const Text('4. 나의 실력', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
                const SizedBox(width: 6),
                Text('(시즌권 연차 기준)', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: _skillLevels.map((skill) {
                final isSelected = _selectedSkillLevel == skill['level'];
                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2.0),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => setState(() => _selectedSkillLevel = skill['level']!),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
                        decoration: BoxDecoration(
                          color: isSelected ? const Color(0xFF2563EB).withValues(alpha: 0.12) : Colors.white,
                          border: Border.all(
                            color: isSelected ? const Color(0xFF2563EB) : Colors.grey.shade300,
                            width: isSelected ? 1.5 : 1.0,
                          ),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Column(
                          children: [
                            Text(
                              skill['level']!,
                              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: isSelected ? const Color(0xFF2563EB) : Colors.black87),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              skill['desc']!,
                              style: TextStyle(fontSize: 10, color: isSelected ? const Color(0xFF1E40AF) : Colors.grey.shade600),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 16),
            const Text('5. 목적 설정', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 6),
              decoration: BoxDecoration(border: Border.all(color: Colors.grey.shade300), borderRadius: BorderRadius.circular(10)),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: _purposes.map((purpose) {
                  final isSelected = _selectedPurpose == purpose;
                  return InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => setState(() => _selectedPurpose = purpose),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Radio<String>(
                            value: purpose,
                            groupValue: _selectedPurpose,
                            activeColor: const Color(0xFF2563EB),
                            visualDensity: VisualDensity.compact,
                            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            onChanged: (val) {
                              if (val != null) setState(() => _selectedPurpose = val);
                            },
                          ),
                          const SizedBox(width: 4),
                          Text(
                            purpose,
                            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: isSelected ? const Color(0xFF2563EB) : Colors.black87),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 16),
            const Text('6. 일정 (오늘 ~ 7일 후) 및 시간대', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            _buildScheduleDayChips(),
            const SizedBox(height: 10),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.grey.shade300),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.calendar_today_rounded, size: 16, color: Color(0xFF2563EB)),
                      const SizedBox(width: 6),
                      Text(formattedDate, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.black87)),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
                    decoration: BoxDecoration(border: Border.all(color: Colors.grey.shade300), borderRadius: BorderRadius.circular(10)),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        isExpanded: true,
                        value: safeTimeSlot,
                        items: currentSlots.map((slot) {
                          return DropdownMenuItem(value: slot, child: Text(slot, style: const TextStyle(fontSize: 12.5), overflow: TextOverflow.ellipsis));
                        }).toList(),
                        onChanged: (val) {
                          if (val != null) setState(() => _selectedTimeSlot = val);
                        },
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                // 좁은 화면에서 칩 3개와 겹쳐 오른쪽으로 넘치지 않도록 안내 문구는 남는 폭만 사용
                const Expanded(
                  child: Row(
                    children: [
                      Text('7. 모집 인원', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
                      SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          '(본인 제외, 최대 3명)',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, color: Colors.grey),
                        ),
                      ),
                    ],
                  ),
                ),
                Row(
                  children: [1, 2, 3].map((count) {
                    final isSelected = _selectedMemberCount == count;
                    return Padding(
                      padding: const EdgeInsets.only(left: 6.0),
                      child: ChoiceChip(
                        label: Text('$count명', style: const TextStyle(fontSize: 12.5)),
                        selected: isSelected,
                        selectedColor: const Color(0xFF2563EB).withValues(alpha: 0.15),
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        side: BorderSide(color: isSelected ? const Color(0xFF2563EB) : Colors.grey.shade300),
                        onSelected: (selected) {
                          if (selected) setState(() => _selectedMemberCount = count);
                        },
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Text('8. 제목 및 상세 설명', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            TextField(
              controller: _titleController,
              decoration: InputDecoration(
                hintText: '제목을 직접 입력해주세요',
                hintStyle: TextStyle(fontSize: 13.5, color: Colors.grey.shade400),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: Colors.grey.shade300)),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: Colors.grey.shade300)),
              ),
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _contentController,
              maxLines: 3,
              decoration: InputDecoration(
                hintText: '간단한 라이딩 소개를 적어주세요. (구체적인 만남 위치/착장은 참여 승인 후 전용 대화방에서 조율합니다)',
                hintStyle: TextStyle(fontSize: 12.5, color: Colors.grey.shade400),
                contentPadding: const EdgeInsets.all(12),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: Colors.grey.shade300)),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: Colors.grey.shade300)),
              ),
              style: const TextStyle(fontSize: 13.5),
            ),
            const SizedBox(height: 16),
            const Text('9. 익명 모드 설정', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: _isAnonymous ? const Color(0xFF2563EB).withValues(alpha: 0.06) : Colors.grey.shade50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: _isAnonymous ? const Color(0xFF2563EB).withValues(alpha: 0.3) : Colors.grey.shade300,
                  width: _isAnonymous ? 1.5 : 1.0,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: _isAnonymous ? const Color(0xFF2563EB).withValues(alpha: 0.15) : Colors.grey.shade200,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      _isAnonymous ? Icons.shield_rounded : Icons.person_outline_rounded,
                      color: _isAnonymous ? const Color(0xFF2563EB) : Colors.grey.shade700,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      '익명 모드로 등록',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                    ),
                  ),
                  Switch.adaptive(
                    value: _isAnonymous,
                    activeTrackColor: const Color(0xFF2563EB),
                    activeThumbColor: Colors.white,
                    onChanged: (val) {
                      setState(() {
                        _isAnonymous = val;
                      });
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              '* 익명 모드로 등록하더라도 고유 식별자(UID)를 통해 신고/차단 및 24시간 이내 운영자 무관용(Zero-Tolerance) 제재 조치가 엄격히 적용됩니다.',
              style: TextStyle(fontSize: 11, color: Colors.grey, height: 1.3),
            ),
            const SizedBox(height: 32),

          ],
        ),
      ),
    );
  }

  Widget _buildDisciplineRadio(String label, String value) {
    final isSelected = _selectedDiscipline == value;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => setState(() => _selectedDiscipline = value),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Radio<String>(
              value: value,
              groupValue: _selectedDiscipline,
              activeColor: const Color(0xFF2563EB),
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              onChanged: (val) {
                if (val != null) setState(() => _selectedDiscipline = val);
              },
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                color: isSelected ? const Color(0xFF2563EB) : Colors.black87,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStyleChip({
    required String label,
    required bool isSelected,
    required VoidCallback onSelected,
  }) {
    return ChoiceChip(
      label: Text(label, style: const TextStyle(fontSize: 11.5)),
      selected: isSelected,
      selectedColor: const Color(0xFF2563EB).withValues(alpha: 0.15),
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0),
      side: BorderSide(color: isSelected ? const Color(0xFF2563EB) : Colors.grey.shade300),
      onSelected: (_) => onSelected(),
    );
  }
}
