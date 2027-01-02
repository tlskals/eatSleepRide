part of '../main.dart';

// -------------------------------------------------------------
// 탭 4: 개인설정 화면 (OAuth 계정 연동 & 라이딩 성향 & 익명성 보안)
// -------------------------------------------------------------
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> with WidgetsBindingObserver {
  bool _matchNotification = true;
  bool _chatNotification = true;
  bool _baseResortNotification = false;
  bool _eventNotification = true;
  String _osNotificationStatus = 'authorized'; // 'authorized' | 'provisional' | 'denied' | 'notDetermined'

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _syncNotificationFlagsFromUser();
    unawaited(_refreshOsNotificationStatus());
    unawaited(AppUpdateService.refreshLatestVersion());
    if (gCurrentUser != null) {
      unawaited(AppFirebaseService.instance.refreshUserProfile(gCurrentUser!.id).then((_) {
        if (mounted) {
          setState(_syncNotificationFlagsFromUser);
        }
      }));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_refreshOsNotificationStatus());
      unawaited(AppUpdateService.refreshLatestVersion());
    }
  }

  void _syncNotificationFlagsFromUser() {
    _matchNotification = gCurrentUser?.matchNotification ?? true;
    _chatNotification = gCurrentUser?.chatNotification ?? true;
    _baseResortNotification = gCurrentUser?.baseResortNotification ?? false;
    _eventNotification = gCurrentUser?.eventNotification ?? true;
  }

  Future<void> _refreshOsNotificationStatus() async {
    final status = await NotificationService.instance.getNotificationPermissionStatus();
    if (mounted) {
      setState(() => _osNotificationStatus = status);
    }
  }

  Future<void> _openSystemNotificationSettings() async {
    try {
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        final uri = Uri.parse('app-settings:');
        if (await canLaunchUrl(uri)) {
          await launchUrl(uri);
          return;
        }
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('기기 설정 > 알림 > 같이타요에서 알림을 허용해 주세요.'),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('기기 설정 > 알림 > 같이타요에서 알림을 허용해 주세요.'),
        ),
      );
    }
  }

  Future<void> _persistNotificationSetting({
    required String label,
    required bool enabled,
    bool? match,
    bool? chat,
    bool? baseResort,
  }) async {
    setState(() {
      if (match != null) {
        _matchNotification = match;
        if (gCurrentUser != null) gCurrentUser!.matchNotification = match;
      }
      if (chat != null) {
        _chatNotification = chat;
        if (gCurrentUser != null) gCurrentUser!.chatNotification = chat;
      }
      if (baseResort != null) {
        _baseResortNotification = baseResort;
        if (gCurrentUser != null) gCurrentUser!.baseResortNotification = baseResort;
      }
    });

    if (enabled) {
      if (_osNotificationStatus == 'notDetermined') {
        final newStatus = await NotificationService.instance.requestNotificationPermission(
          userId: gCurrentUser?.id,
        );
        if (mounted) setState(() => _osNotificationStatus = newStatus);
      } else {
        await NotificationService.instance.syncTokenForUser(gCurrentUser?.id);
      }
    }

    if (baseResort != null) {
      await NotificationService.instance.syncBaseResortTopicSubscription(
        enabled: baseResort,
        resortName: gCurrentUser?.homeResort ?? '',
      );
    }

    if (gCurrentUser != null) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('saved_user_profile_json', jsonEncode(gCurrentUser!.toJson()));
      await AppFirebaseService.instance.saveUserProfile(gCurrentUser!);
    }

    if (!mounted) return;
    if (enabled && _osNotificationStatus == 'denied') {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: context.pal.warn,
          content: const Text('앱 내 알림은 켰지만 기기 알림 권한이 꺼져 있어요. 기기 설정에서 허용해 주세요.'),
          action: SnackBarAction(
            label: '설정 열기',
            textColor: Colors.white,
            onPressed: _openSystemNotificationSettings,
          ),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: enabled ? context.pal.acc2 : context.pal.sub,
          duration: const Duration(seconds: 2),
          content: Text(enabled ? '$label을 켰습니다.' : '$label을 껐습니다.'),
        ),
      );
    }
  }

  // -------------------------------------------------------------
  // 닉네임 변경 및 서버 실시간 중복 체크 다이얼로그
  // -------------------------------------------------------------
  void _showEditNicknameDialog() {
    final user = gCurrentUser;
    if (user == null) return;

    final controller = TextEditingController(text: user.nickname);
    bool isDuplicateChecked = false;
    bool isChecking = false;
    bool isAvailable = false;
    String statusMessage = '';
    Color statusColor = context.pal.sub;

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
              title: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: context.pal.acct.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(Icons.badge_outlined, color: context.pal.acct, size: 20),
                  ),
                  const SizedBox(width: 8),
                  const Text('익명 닉네임 변경', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '슬로프 메이트들에게 표시될 익명 닉네임입니다.\n(해시태그 없이 2~10자 한글/영문/숫자 가능)',
                      style: TextStyle(fontSize: 12, color: context.pal.sub, height: 1.35),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: controller,
                            maxLength: 10,
                            onChanged: (_) {
                              if (isDuplicateChecked || isAvailable) {
                                setDialogState(() {
                                  isDuplicateChecked = false;
                                  isAvailable = false;
                                  statusMessage = '닉네임이 변경되었습니다. 다시 중복 확인을 눌러주세요.';
                                  statusColor = context.pal.warn;
                                });
                              }
                            },
                            decoration: InputDecoration(
                              hintText: '새로운 닉네임 입력 (2~10자)',
                              counterText: '',
                              filled: true,
                              fillColor: context.pal.card2,
                              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide.none,
                              ),
                              prefixIcon: Icon(Icons.person_outline, size: 18, color: context.pal.acct),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          height: 48,
                          child: ElevatedButton(
                            onPressed: isChecking
                                ? null
                                : () async {
                                    final input = controller.text.trim();
                                    if (input.length < 2) {
                                      setDialogState(() {
                                        isDuplicateChecked = true;
                                        isAvailable = false;
                                        statusMessage = '2글자 이상 입력해주세요.';
                                        statusColor = context.pal.danger;
                                      });
                                      return;
                                    }

                                    if (input == user.nickname) {
                                      setDialogState(() {
                                        isDuplicateChecked = true;
                                        isAvailable = true;
                                        statusMessage = '현재 사용 중인 본인의 닉네임입니다.';
                                        statusColor = context.pal.acc2;
                                      });
                                      return;
                                    }

                                    setDialogState(() {
                                      isChecking = true;
                                      statusMessage = '서버에서 중복 확인 중...';
                                      statusColor = context.pal.sub;
                                    });

                                    final available = await AppFirebaseService.instance.isNicknameAvailable(input, excludeUid: user.id);

                                    setDialogState(() {
                                      isChecking = false;
                                      isDuplicateChecked = true;
                                      isAvailable = available;
                                      if (available) {
                                        statusMessage = '사용 가능한 닉네임입니다.';
                                        statusColor = context.pal.acc2;
                                      } else {
                                        statusMessage = '이미 다른 라이더가 사용 중인 닉네임입니다.';
                                        statusColor = context.pal.danger;
                                      }
                                    });
                                  },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: context.pal.acc,
                              foregroundColor: context.pal.on,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(horizontal: 12),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            child: isChecking
                                ? SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: context.pal.on))
                                : const Text('중복 확인', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                          ),
                        ),
                      ],
                    ),
                    if (statusMessage.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        statusMessage,
                        style: TextStyle(fontSize: 11.5, color: statusColor, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text('취소', style: TextStyle(color: context.pal.sub)),
                ),
                ElevatedButton(
                  onPressed: (isAvailable && !isChecking)
                      ? () async {
                          final newName = controller.text.trim();
                          setState(() {
                            user.nickname = newName;
                          });
                          await AppFirebaseService.instance.saveUserProfile(user);
                          if (context.mounted) {
                            Navigator.pop(context);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                backgroundColor: context.pal.text,
                                content: Text('익명 닉네임이 "$newName"으로 안전하게 변경되었습니다.'),
                              ),
                            );
                          }
                        }
                      : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: context.pal.acc,
                    foregroundColor: context.pal.on,
                    disabledBackgroundColor: context.pal.line,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  child: const Text('변경 완료', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // -------------------------------------------------------------
  // 파우더 포인트 적립 방법 & 이용 안내 바텀시트
  // -------------------------------------------------------------
  void _showPowderPointGuide() {
    final user = gCurrentUser;
    if (user == null) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (context) {
        return Padding(
          padding: const EdgeInsets.all(22.0),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(color: context.pal.card2, borderRadius: BorderRadius.circular(2)),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: context.pal.acct.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Text('❄️', style: TextStyle(fontSize: 22)),
                    ),
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('파우더 포인트 적립 안내', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                        Text('현재 보유 포인트: ${user.snowPoints}P', style: TextStyle(fontSize: 13, color: context.pal.acct, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Text('포인트 적립 방법', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: context.pal.text)),
                const SizedBox(height: 10),
                _buildPointEarnRow(emoji: '📅', title: '매일 첫 앱 접속 (출석체크)', points: '+10P', desc: '하루 1회 앱 접속 시 자동 적립'),
                _buildPointEarnRow(emoji: '✍️', title: '모집글 작성', points: '+50P', desc: '같이타요·뉴비존 글, 하루 1회'),
                _buildPointEarnRow(emoji: '🏂', title: '동행 성사', points: '+50P', desc: '같이 탄 다음 날 새벽 적립 (같은 사람과는 30일에 1회)'),
                _buildPointEarnRow(emoji: '❄️', title: '설질 한마디', points: '+50P', desc: '라운지 오늘 설질, 하루 1회'),
                const SizedBox(height: 18),
                const Divider(height: 1),
                const SizedBox(height: 14),
                Text('라이더 칭호 안내', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold, color: context.pal.text)),
                const SizedBox(height: 8),
                Text(
                  '• 슬로프 라이더: 50P 또는 동행 1회\n'
                  '• 실버 라이더: 150P 또는 동행 3회\n'
                  '• 골드 마스터: 300P 또는 동행 5회',
                  style: TextStyle(fontSize: 12.5, color: context.pal.sub, height: 1.5),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(context),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: context.pal.acc,
                      foregroundColor: context.pal.on,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: const Text('확인', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildPointEarnRow({
    required String emoji,
    required String title,
    required String points,
    required String desc,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: context.pal.bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.pal.line),
      ),
      child: Row(
        children: [
          Text(emoji, style: const TextStyle(fontSize: 20)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: context.pal.text)),
                Text(desc, style: TextStyle(fontSize: 11, color: context.pal.sub)),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: context.pal.acct.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(points, style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: context.pal.acct)),
          ),
        ],
      ),
    );
  }

  void _showHomeResortPicker() {
    final user = gCurrentUser;
    if (user == null) return;

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (context) {
        return Container(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('홈 스키장 선택', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text('가장 자주 이용하는 스키장을 선택하세요.', style: TextStyle(fontSize: 12.5, color: context.pal.sub)),
              const SizedBox(height: 16),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: kSkiResorts.length,
                  separatorBuilder: (context, index) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final resort = kSkiResorts[index];
                    final isSelected = user.homeResort == resort.shortName || user.homeResort == resort.name;

                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      leading: Container(
                        width: 36,
                        height: 24,
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: context.pal.line),
                        ),
                        child: Image.asset(
                          resort.logoAsset,
                          fit: BoxFit.contain,
                          errorBuilder: (context, error, stackTrace) => Icon(resort.icon, color: resort.themeColor, size: 16),
                        ),
                      ),
                      title: Text(
                        resort.name,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                          color: isSelected ? context.pal.acct : context.pal.text,
                        ),
                      ),
                      trailing: isSelected ? Icon(Icons.check_circle_rounded, color: context.pal.acct) : null,
                      onTap: () {
                        setState(() {
                          user.homeResort = resort.shortName;
                        });
                        AppFirebaseService.instance.saveUserProfile(user);
                        unawaited(NotificationService.instance.syncBaseResortTopicSubscription(
                          enabled: user.baseResortNotification,
                          resortName: user.homeResort,
                        ));
                        Navigator.pop(context);
                      },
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

  void _showPrivacyPolicyModal() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (context) {
        return DraggableScrollableSheet(
          initialChildSize: 0.65,
          maxChildSize: 0.85,
          minChildSize: 0.4,
          expand: false,
          builder: (context, scrollController) {
            return SingleChildScrollView(
              controller: scrollController,
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(color: context.pal.card2, borderRadius: BorderRadius.circular(2)),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Icon(Icons.verified_user_rounded, color: context.pal.acct, size: 24),
                      SizedBox(width: 8),
                      Text('100% 익명성 보호 정책', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: context.pal.acct.withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: context.pal.acct.withValues(alpha: 0.2)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('개인정보 비공개 철칙', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: context.pal.text)),
                        SizedBox(height: 6),
                        Text(
                          '• 카카오, Apple, Google OAuth는 오직 안전한 본인 인증 및 어뷰징 방지 목적으로만 사용됩니다.\n'
                          '• 실명, 전화번호, 이메일은 다른 사용자 및 슬로프 메이트에게 절대 공개되지 않습니다.\n'
                          '• 모든 매칭 및 대화방은 익명 닉네임으로 안전하게 진행됩니다.',
                          style: TextStyle(fontSize: 12.5, color: context.pal.text, height: 1.5),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  const Text('안전한 슬로프 만남 가이드', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Text(
                    '1. 슬로프 만남 조율 시 개인 연락처(카톡 ID, 전화번호 등)를 공유하지 마세요.\n'
                    '2. 만남 장소는 사람이 많은 베이스 광장, 시계탑, 리프트 탑승장 등을 이용하세요.\n'
                    '3. 불쾌감을 주는 행위나 비매너 사용자는 즉시 신고/차단해 주세요.',
                    style: TextStyle(fontSize: 12.5, color: context.pal.sub, height: 1.5),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showInquiryModal() {
    final titleController = TextEditingController();
    final contentController = TextEditingController();
    final emailController = TextEditingController(text: gCurrentUser?.email ?? '');
    String selectedCategory = '일반 문의';
    bool isSubmitting = false;

    final categories = ['일반 문의', '버그 제보', '기능 제안', '불량 유저 신고'];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            final bottomInset = MediaQuery.of(context).viewInsets.bottom;
            return Container(
              decoration: BoxDecoration(
                color: context.pal.card,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              padding: EdgeInsets.only(
                top: 16,
                left: 20,
                right: 20,
                bottom: bottomInset + 20,
              ),
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.88,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: context.pal.card2,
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
                            color: context.pal.acct.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(Icons.support_agent_rounded, color: context.pal.acct, size: 24),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '고객지원 및 문의 / 제보',
                                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                              ),
                              SizedBox(height: 2),
                              Text(
                                '개발자 메일(ridetogetherrr@gmail.com)로 즉시 전송',
                                style: TextStyle(fontSize: 11.5, color: context.pal.sub),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: Icon(Icons.close, color: context.pal.sub),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: context.pal.soft2,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: context.pal.acc2.withValues(alpha: 0.35)),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.flash_on_rounded, size: 18, color: context.pal.acc2),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '작성 후 전송하시면 개발자에게 즉시 메일이 발송되며, 24시간 이내 검토 및 조치됩니다.',
                              style: TextStyle(fontSize: 11.5, color: context.pal.acc2, height: 1.35),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      '문의 유형',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: context.pal.text),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: categories.map((cat) {
                        final isSelected = selectedCategory == cat;
                        return ChoiceChip(
                          label: Text(
                            cat,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                              color: isSelected ? context.pal.on : context.pal.text,
                            ),
                          ),
                          selected: isSelected,
                          selectedColor: context.pal.acc,
                          backgroundColor: context.pal.card,
                          showCheckmark: false,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                            side: BorderSide(
                              color: isSelected ? context.pal.acct : context.pal.line,
                            ),
                          ),
                          onSelected: (val) {
                            if (val) {
                              setModalState(() => selectedCategory = cat);
                            }
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      '제목',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: context.pal.text),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: titleController,
                      maxLength: 50,
                      decoration: InputDecoration(
                        counterText: '',
                        hintText: '문의 또는 제보 제목',
                        hintStyle: TextStyle(fontSize: 13, color: context.pal.sub),
                        filled: true,
                        fillColor: context.pal.card2,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: context.pal.line),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: context.pal.line),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: context.pal.acct, width: 1.5),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      '상세 내용',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: context.pal.text),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: contentController,
                      maxLines: 4,
                      maxLength: 1000,
                      decoration: InputDecoration(
                        hintText: '문의 사항이나 불량 이용자 닉네임, 상황을 자세히 적어주세요.',
                        hintStyle: TextStyle(fontSize: 13, color: context.pal.sub),
                        filled: true,
                        fillColor: context.pal.card2,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: context.pal.line),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: context.pal.line),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: context.pal.acct, width: 1.5),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      '답변받을 이메일 (선택)',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: context.pal.text),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: emailController,
                      keyboardType: TextInputType.emailAddress,
                      decoration: InputDecoration(
                        hintText: '답변을 원하시면 이메일을 남겨주세요',
                        hintStyle: TextStyle(fontSize: 13, color: context.pal.sub),
                        prefixIcon: Icon(Icons.email_outlined, size: 20, color: context.pal.sub),
                        filled: true,
                        fillColor: context.pal.card2,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: context.pal.line),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: context.pal.line),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: context.pal.acct, width: 1.5),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: context.pal.acc,
                          foregroundColor: context.pal.on,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          elevation: 0,
                        ),
                        onPressed: isSubmitting
                            ? null
                            : () async {
                                final title = titleController.text.trim();
                                final content = contentController.text.trim();
                                if (title.isEmpty) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('문의 제목을 입력해 주세요.')),
                                  );
                                  return;
                                }
                                if (content.isEmpty) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('문의 내용을 입력해 주세요.')),
                                  );
                                  return;
                                }

                                setModalState(() => isSubmitting = true);
                                final messenger = ScaffoldMessenger.of(context);

                                try {
                                  final success = await AppFirebaseService.instance.submitInquiry(
                                    category: selectedCategory,
                                    title: title,
                                    content: content,
                                    replyEmail: emailController.text.trim(),
                                  );

                                  if (ctx.mounted) {
                                    Navigator.pop(ctx);
                                  }
                                  if (mounted) {
                                    messenger.showSnackBar(
                                      SnackBar(
                                        backgroundColor: success ? context.pal.text : context.pal.danger,
                                        content: Text(
                                          success
                                              ? '문의가 개발자에게 전달되었습니다. 신속히 확인하겠습니다!'
                                              : '전송에 실패했습니다. 다시 시도해 주세요.',
                                        ),
                                      ),
                                    );
                                  }
                                } catch (e) {
                                  if (ctx.mounted) {
                                    setModalState(() => isSubmitting = false);
                                    ScaffoldMessenger.of(ctx).showSnackBar(
                                      SnackBar(content: Text('전송 중 오류 발생: $e')),
                                    );
                                  }
                                }
                              },
                        child: isSubmitting
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                  strokeWidth: 2.5,
                                ),
                              )
                            : const Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.send_rounded, size: 18),
                                  SizedBox(width: 8),
                                  Text(
                                    '문의 / 제보 전송하기',
                                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                                  ),
                                ],
                              ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Center(
                      child: TextButton.icon(
                        style: TextButton.styleFrom(
                          foregroundColor: context.pal.sub,
                        ),
                        onPressed: () async {
                          final title = titleController.text.trim();
                          final content = contentController.text.trim();
                          final subject = Uri.encodeComponent('[같이타요 $selectedCategory] ${title.isEmpty ? "문의사항" : title}');
                          final body = Uri.encodeComponent(
                            '문의 내용:\n${content.isEmpty ? "(내용을 입력하세요)" : content}\n\n'
                            '---\n'
                            '발신자: ${gCurrentUser?.nickname ?? "익명"} (${gCurrentUser?.id ?? "anonymous"})\n'
                            '회신 이메일: ${emailController.text.trim()}',
                          );
                          final uri = Uri.parse('mailto:ridetogetherrr@gmail.com?subject=$subject&body=$body');
                          try {
                            if (await canLaunchUrl(uri)) {
                              await launchUrl(uri);
                            } else {
                              await launchUrl(uri, mode: LaunchMode.externalApplication);
                            }
                          } catch (e) {
                            debugPrint('mailto launch error: $e');
                          }
                        },
                        icon: const Icon(Icons.mail_rounded, size: 16),
                        label: const Text(
                          '직접 기본 메일 앱으로 작성하기',
                          style: TextStyle(fontSize: 12, decoration: TextDecoration.underline),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _logout() {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('로그아웃', style: TextStyle(fontWeight: FontWeight.bold)),
          content: const Text('정말 로그아웃 하시겠습니까?\n로그아웃 시 소셜 로그인 화면으로 이동합니다.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text('취소', style: TextStyle(color: context.pal.sub)),
            ),
            ElevatedButton(
              onPressed: () async {
                Navigator.pop(context);
                await AppFirebaseService.instance.signOut();
                for (final p in gRidePosts) {
                  p.isJoined = false;
                  p.unreadCount = 0;
                }
                gRidePostsNotifier.value = List<RidePost>.from(gRidePosts);
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('로그아웃되었습니다.'),
                    backgroundColor: Colors.black87,
                  ),
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: context.pal.acc,
                foregroundColor: context.pal.on,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: const Text('로그아웃'),
            ),
          ],
        );
      },
    );
  }

  /// 🔒 Apple App Store 심사 필수 항목 (가이드라인 5.1.1(v)): 회원탈퇴 및 개인 활동 데이터 영구 파기
  void _deleteAccount() {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: context.pal.danger, size: 24),
              SizedBox(width: 8),
              Text('회원탈퇴', style: TextStyle(fontWeight: FontWeight.bold)),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '정말 회원탈퇴 하시겠습니까?\n\n'
                '탈퇴 시 계정 정보, 작성한 모집글·게시글·후기·한줄평, 보낸 대화와 사진·영상, 보유 파우더 포인트가 영구 삭제되며 복구할 수 없습니다.\n\n'
                '내가 방장이고 다른 사람이 함께 있던 대화방은 이름과 사진·영상을 바로 지우고, 남은 글은 상대방이 확인할 수 있게 24시간 동안 보였다가 삭제됩니다.\n\n'
                '다른 사람 글에 남긴 댓글은 답글 흐름 유지를 위해 내용 없이 \'탈퇴한 라이더의 삭제된 댓글\'로 남으며, 신고 기록은 운영 목적으로 닉네임 없이 보관됩니다.\n\n'
                '제재나 신고를 받은 적이 있으면 재가입 시 이어서 적용하기 위해, 알아볼 수 없게 바꾼 로그인 식별값과 제재 기록을 1년간 보관합니다.',
                style: TextStyle(fontSize: 13.5, height: 1.45, color: context.pal.text),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: context.pal.dangerSoft,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: context.pal.dangerLine),
                ),
                child: Row(
                  children: [
                    Icon(Icons.security_rounded, color: context.pal.danger, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Apple 개인정보 보호 규정에 따라 클라우드 데이터 및 알림 토큰이 즉시 영구 파기됩니다.',
                        style: TextStyle(fontSize: 11.5, color: context.pal.danger, height: 1.35),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text('취소', style: TextStyle(color: context.pal.sub)),
            ),
            ElevatedButton(
              onPressed: () async {
                Navigator.pop(context);
                final currentUser = gCurrentUser;
                if (currentUser == null) return;
                final messenger = ScaffoldMessenger.of(this.context);
                // ⏳ 서버에서 데이터를 모두 지우는 동안 진행 표시 (되돌리기 방지)
                showDialog(
                  context: this.context,
                  barrierDismissible: false,
                  builder: (_) => const PopScope(
                    canPop: false,
                    child: AlertDialog(
                      content: Row(
                        children: [
                          SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4)),
                          SizedBox(width: 16),
                          Expanded(child: Text('탈퇴 처리 중이에요...\n작성한 글과 대화, 사진을 삭제하고 있어요.')),
                        ],
                      ),
                    ),
                  ),
                );
                final error = await AppFirebaseService.instance.deleteUserAccount(currentUser.id);
                if (!mounted) return;
                Navigator.of(this.context, rootNavigator: true).pop();
                if (error != null) {
                  messenger.showSnackBar(
                    SnackBar(content: Text(error), backgroundColor: context.pal.danger),
                  );
                  return;
                }
                setState(() {
                  gCurrentUser = null;
                });
                notifyCurrentUserChanged();
                // 확인 대화상자는 이미 닫혔으므로 화면(State)의 context로 안내·이동
                messenger.showSnackBar(
                  const SnackBar(
                    content: Text('회원탈퇴 및 모든 데이터 파기가 완료되었습니다.'),
                    backgroundColor: Colors.black87,
                  ),
                );
                Navigator.pushAndRemoveUntil(
                  this.context,
                  MaterialPageRoute(builder: (_) => const LoginScreen()),
                  (route) => false,
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: context.pal.danger,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: const Text('탈퇴 및 데이터 파기', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<UserProfile?>(
      valueListenable: gCurrentUserNotifier,
      builder: (context, user, _) {
        final pal = context.pal;
        return Scaffold(
          backgroundColor: pal.bg,
          appBar: AppBar(
            titleSpacing: 18,
            title: Row(
              children: [
                const AppLogoMark(size: 22),
                const SizedBox(width: 9),
                const Text('설정'),
              ],
            ),
          ),
          body: user == null
              ? _buildLoggedOutView()
              : CustomScrollView(
                  physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
                  slivers: [
                    CupertinoSliverRefreshControl(
                      refreshTriggerPullDistance: 60.0,
                      refreshIndicatorExtent: 45.0,
                      onRefresh: () async {
                        unawaited(HapticFeedback.mediumImpact());
                        unawaited(AppUpdateService.refreshLatestVersion());
                        if (gCurrentUser != null) {
                          await AppFirebaseService.instance.refreshUserProfile(gCurrentUser!.id);
                          if (mounted) setState(() {});
                        }
                      },
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                      sliver: SliverToBoxAdapter(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // 새 버전이 있을 때만 보임
                            AppVersionBanner(current: gAppVersion),

                            // 1. 소셜 로그인 계정 프로필 카드
                            _buildProfileCard(user),

                            const SizedBox(height: 24),

                            // 3. 라이딩 프로필
                            _buildSectionTitle('라이딩 프로필'),
                            const SizedBox(height: 8),
                            _buildRidingPreferenceCard(user),

                            const SizedBox(height: 24),

                            // 4. 활동 지표 · 배지
                            _buildSectionTitle('나의 활동'),
                            const SizedBox(height: 8),
                            _buildActivityDashboardCard(user),
                            const SizedBox(height: 10),
                            _buildBadgeCollectionCard(user),

                            const SizedBox(height: 24),

                            // 앱 설정 (화면 모드)
                            _buildSectionTitle('앱 설정'),
                            const SizedBox(height: 8),
                            _buildAppSettingsCard(),

                            const SizedBox(height: 24),

                            // 5. 알림 · 안전
                            _buildSectionTitle('알림 · 안전'),
                            const SizedBox(height: 8),
                            _buildSecurityCard(),

                            const SizedBox(height: 24),

                            // 6. 계정
                            _buildSectionTitle('계정'),
                            const SizedBox(height: 8),
                            _buildAccountCard(user),

                            const SizedBox(height: 30),
                            Center(
                              // 📦 설치된 앱의 실제 버전(pubspec version)을 그대로 표시
                              child: ListenableBuilder(
                                listenable: Listenable.merge([gAppVersion, AppUpdateService.latestVersion]),
                                builder: (context, _) => Text(
                                  appVersionLabel(gAppVersion.value, AppUpdateService.latestVersion.value),
                                  key: const ValueKey('settings_app_version_label'),
                                  textAlign: TextAlign.center,
                                  style: TextStyle(fontSize: 11.5, color: context.pal.sub, height: 1.4),
                                ),
                              ),
                            ),
                            const SizedBox(height: 20),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
        );
      },
    );
  }

  // -------------------------------------------------------------
  // 위젯 2: 나의 슬로프 활동 지표 대시보드 (매너온도/후기수 제거 & 포인트 적립안내 연동)
  // -------------------------------------------------------------
  Widget _buildActivityDashboardCard(UserProfile user) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: context.pal.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: context.pal.line, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: _buildStatItem(
                  icon: Icons.handshake_rounded,
                  iconColor: context.pal.acct,
                  label: '성사된 동행',
                  value: '${user.completedRidesCount}회',
                  subText: '성공적인 만남',
                ),
              ),
              Container(width: 1, height: 48, color: context.pal.card2),
              Expanded(
                child: _buildStatItem(
                  icon: Icons.military_tech_rounded,
                  iconColor: context.pal.acct,
                  label: '라이더 칭호',
                  value: user.titleBadge == null ? user.effectiveRiderTitle : '${user.titleBadge!.emoji} ${user.titleBadge!.title}',
                  subText: '배지를 눌러 변경',
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(height: 1),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildStatItem(
                      icon: Icons.ac_unit_rounded,
                      iconColor: context.pal.acct,
                      label: '파우더 포인트',
                      value: '${user.snowPoints}P',
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _buildPointButton('적립방법', _showPowderPointGuide),
                        _buildPointButton('순위', () => showPowderRankingDialog(context)),
                      ],
                    ),
                  ],
                ),
              ),
              Container(width: 1, height: 48, color: context.pal.card2),
              Expanded(
                child: _buildStatItem(
                  icon: Icons.workspace_premium_rounded,
                  iconColor: context.pal.acct,
                  label: '획득 배지',
                  value: '${user.badges.where((b) => b.isUnlocked).length}개',
                  subText: '슬로프 퀘스트 완료',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPointButton(String label, VoidCallback onTap) => Padding(
        padding: const EdgeInsets.only(left: 2),
        child: Material(
          color: context.pal.soft,
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: context.pal.acct)),
            ),
          ),
        ),
      );

  Widget _buildStatItem({
    required IconData icon,
    required Color iconColor,
    required String label,
    required String value,
    String? subText,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: iconColor),
              const SizedBox(width: 6),
              Text(label, style: TextStyle(fontSize: 12, color: context.pal.sub)),
            ],
          ),
          const SizedBox(height: 4),
          Text(value, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: context.pal.text)),
          if (subText != null) ...[
            const SizedBox(height: 2),
            Text(subText, style: TextStyle(fontSize: 10.5, color: context.pal.sub)),
          ],
        ],
      ),
    );
  }

  // -------------------------------------------------------------
  // 위젯 3: 나의 슬로프 배지 보관함
  // -------------------------------------------------------------
  bool _badgesOpen = false;

  Widget _buildBadgeCollectionCard(UserProfile user) {
    final unlockedCount = user.badges.where((b) => b.isUnlocked).length;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: context.pal.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: context.pal.line, width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            key: const ValueKey('badge_toggle'),
            onTap: () => setState(() => _badgesOpen = !_badgesOpen),
            borderRadius: BorderRadius.circular(8),
            child: Row(
            children: [
              const Expanded(child: Text('획득한 슬로프 배지', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold))),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: context.pal.soft,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '$unlockedCount / ${user.badges.length}개 획득',
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: context.pal.acct),
                ),
              ),
              const SizedBox(width: 6),
              Icon(_badgesOpen ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: context.pal.sub),
            ],
          ),
          ),
          if (_badgesOpen) const SizedBox(height: 14),
          if (_badgesOpen) GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: user.badges.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 0.92,
            ),
            itemBuilder: (context, index) {
              final badge = user.badges[index];
              return GestureDetector(
                onTap: () => _showBadgeDetailDialog(badge),
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: badge.isUnlocked ? context.pal.card2 : context.pal.card2,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: badge.isUnlocked ? context.pal.acct.withValues(alpha: user.titleBadge?.id == badge.id ? 1 : 0.3) : context.pal.line,
                      width: user.titleBadge?.id == badge.id ? 1.8 : 1,
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        badge.isUnlocked ? badge.emoji : '🔒',
                        style: const TextStyle(fontSize: 26),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        badge.title,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                          color: badge.isUnlocked ? context.pal.text : context.pal.sub,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        user.titleBadge?.id == badge.id ? '내 칭호' : (badge.isUnlocked ? badge.unlockedDate : '미획득'),
                        style: user.titleBadge?.id == badge.id
                            ? TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: context.pal.acct)
                            : TextStyle(fontSize: 9.5, color: context.pal.sub),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Future<void> _changeTitleBadge(RiderBadge badge) async {
    final remove = gCurrentUser?.titleBadge?.id == badge.id;
    final ok = await AppFirebaseService.instance.updateBadgeSettings(titleId: remove ? '' : badge.id);
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(!ok
          ? '칭호를 바꾸지 못했어요. 잠시 후 다시 시도해주세요.'
          : remove
              ? '칭호를 해제했어요.'
              : gCurrentUser?.badgesHidden == true
                  ? '칭호를 바꿨어요. 지금은 칭호와 뱃지를 숨긴 상태예요.'
              : badge.id == kPointRankBadgeId
                  ? '칭호를 바꿨어요. 순위 칭호는 익명 글에서는 보이지 않아요.'
                  : '\'${badge.title}\' 칭호를 달았어요!'),
    ));
  }

  void _showBadgeDetailDialog(RiderBadge badge) {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: badge.isUnlocked ? context.pal.soft : context.pal.card2,
                  shape: BoxShape.circle,
                ),
                child: Text(badge.isUnlocked ? badge.emoji : '🔒', style: const TextStyle(fontSize: 44)),
              ),
              const SizedBox(height: 14),
              Text(badge.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Text(
                badge.description,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13.5, color: context.pal.sub, height: 1.4),
              ),
              const SizedBox(height: 12),
              if (badge.isUnlocked)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: context.pal.soft2,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text('획득일: ${badge.unlockedDate}', style: TextStyle(fontSize: 11.5, color: context.pal.acc2, fontWeight: FontWeight.bold)),
                )
              else
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: context.pal.card2,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text('아직 획득하지 못한 배지입니다', style: TextStyle(fontSize: 11.5, color: context.pal.sub)),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text('닫기', style: TextStyle(color: context.pal.sub)),
            ),
            if (badge.isUnlocked)
              TextButton(
                key: const ValueKey('badge_title_button'),
                onPressed: () {
                  Navigator.pop(context);
                  _changeTitleBadge(badge);
                },
                child: Text(
                  gCurrentUser?.titleBadge?.id == badge.id ? '칭호 해제' : '칭호로 쓰기',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildLoggedOutView() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
      children: [
        AppVersionBanner(current: gAppVersion),
        _buildSectionTitle('앱 설정'),
        const SizedBox(height: 8),
        _buildAppSettingsCard(),
        const SizedBox(height: 40),
        Column(
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: context.pal.acct.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.lock_outline_rounded, size: 48, color: context.pal.acct),
            ),
            const SizedBox(height: 18),
            const Text(
              '로그인이 필요합니다',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              '카카오, Apple, Google 소셜 계정으로\n3초 만에 안전하게 시작해보세요.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13.5, color: context.pal.sub, height: 1.4),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const LoginScreen()),
                  ).then((_) {
                    if (mounted) setState(() {});
                  });
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: context.pal.acc,
                  foregroundColor: context.pal.on,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: const Text('소셜 로그인 시작하기', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildAppSettingsCard() {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: context.pal.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: context.pal.line, width: 1.2),
      ),
      child: const Material(type: MaterialType.transparency, child: ThemeModeMenuTile()),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        title,
        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: context.pal.sub),
      ),
    );
  }

  Widget _buildProfileCard(UserProfile user) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: context.pal.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: context.pal.line, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              // 프로필 사진 (없으면 주종목에 따라 스키/보드 펭귄)
              Stack(
                alignment: Alignment.bottomRight,
                children: [
                  Semantics(
                    button: true,
                    label: '프로필 사진 바꾸기',
                    child: GestureDetector(
                      key: const ValueKey('profile_photo_btn'),
                      onTap: _isPhotoSaving ? null : _showProfilePhotoSheet,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          ProfileAvatar(photoUrl: user.photoUrl, discipline: user.preferredDiscipline, size: 64),
                          if (_isPhotoSaving) const SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 2.5)),
                        ],
                      ),
                    ),
                  ),
                  // 눌러서 사진을 바꿀 수 있다는 표시 (로그인 방식은 오른쪽 글자로 나옴)
                  IgnorePointer(
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: context.pal.acc,
                        shape: BoxShape.circle,
                        border: Border.all(color: context.pal.card, width: 2),
                      ),
                      child: Icon(Icons.photo_camera_rounded, size: 12, color: context.pal.on),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            user.nickname,
                            style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: context.pal.text),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        GestureDetector(
                          onTap: _showEditNicknameDialog,
                          child: Icon(Icons.edit_outlined, size: 16, color: context.pal.acct),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: context.pal.card2,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '${user.providerDisplayName} · ${user.email}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: context.pal.sub,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(height: 1),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _buildMiniInfo('홈 스키장', user.homeResort),
              _buildMiniInfo('주 종목', user.preferredDiscipline),
              _buildMiniInfo('라이딩 레벨', user.level),
              _buildMiniInfo('연령대', user.ageGroup),
            ],
          ),
          const SizedBox(height: 10),
          const Divider(height: 1),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('라이딩 정보 공개', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: context.pal.text)),
                    const SizedBox(height: 2),
                    Text(
                      user.profilePublic
                          ? '대화방에서 내 사진을 누르면 위 정보가 보여요'
                          : '대화방에서 내 정보가 비공개로 보여요 (사진은 보여요)',
                      style: TextStyle(fontSize: 12, color: context.pal.sub, height: 1.35),
                    ),
                  ],
                ),
              ),
              Switch(
                key: const ValueKey('profile_public_switch'),
                value: user.profilePublic,
                onChanged: (v) async {
                  // 저장 함수가 값을 바로 바꾸고, 실패하면 되돌림
                  final saving = AppFirebaseService.instance.updateProfileCard(isPublic: v);
                  setState(() {});
                  final ok = await saving;
                  if (!mounted) return;
                  setState(() {});
                  if (!ok) _showProfileSaveError();
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  bool _isPhotoSaving = false;

  void _showProfileSaveError() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('저장하지 못했어요. 네트워크를 확인하고 다시 시도해 주세요.')),
    );
  }

  Future<void> _showProfilePhotoSheet() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: context.pal.card,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('앨범에서 고르기'),
              onTap: () => Navigator.pop(ctx, 'gallery'),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('사진 찍기'),
              onTap: () => Navigator.pop(ctx, 'camera'),
            ),
            if (gCurrentUser?.photoUrl != null)
              ListTile(
                leading: Icon(Icons.delete_outline_rounded, color: ctx.pal.danger),
                title: Text('기본 이미지로 바꾸기', style: TextStyle(color: ctx.pal.danger)),
                onTap: () => Navigator.pop(ctx, 'remove'),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
              child: Text(
                '닉네임으로 대화하는 방에서만 보이고, 익명방·매칭방에서는 보이지 않아요.',
                style: TextStyle(fontSize: 12, color: ctx.pal.sub),
              ),
            ),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;

    Uint8List? bytes;
    if (choice != 'remove') {
      try {
        final picked = await ImagePicker().pickImage(
          source: choice == 'camera' ? ImageSource.camera : ImageSource.gallery,
          maxWidth: 800,
          maxHeight: 800,
          imageQuality: 85,
        );
        bytes = await picked?.readAsBytes();
      } catch (e) {
        debugPrint('프로필 사진 선택 실패: $e');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('사진을 불러오지 못했어요. 사진·카메라 권한을 확인해 주세요.')),
          );
        }
        return;
      }
      if (bytes == null || !mounted) return;
    }

    setState(() => _isPhotoSaving = true);
    final service = AppFirebaseService.instance;
    final url = bytes == null ? null : await service.uploadProfilePhoto(bytes);
    final ok = bytes == null
        ? await service.updateProfileCard(clearPhoto: true)
        : (url != null && await service.updateProfileCard(photoUrl: url));
    if (!mounted) return;
    setState(() => _isPhotoSaving = false);
    if (!ok) _showProfileSaveError();
  }

  Widget _buildMiniInfo(String label, String value) {
    return Column(
      children: [
        Text(label, style: TextStyle(fontSize: 11, color: context.pal.sub)),
        const SizedBox(height: 2),
        Text(value, style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: context.pal.text)),
      ],
    );
  }

  Widget _buildRidingPreferenceCard(UserProfile user) {
    return Container(
      decoration: BoxDecoration(
        color: context.pal.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: context.pal.line, width: 1.2),
      ),
      child: Column(
        children: [
          ListTile(
            leading: const Icon(Icons.landscape_rounded, color: Color(0xFF2563EB)),
            title: const Text('홈 스키장 변경', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(user.homeResort, style: TextStyle(fontSize: 13.5, color: context.pal.acct, fontWeight: FontWeight.bold)),
                Icon(Icons.chevron_right, size: 18, color: context.pal.sub),
              ],
            ),
            onTap: _showHomeResortPicker,
          ),
          const Divider(height: 1, indent: 16, endIndent: 16),
          ListTile(
            leading: const Icon(Icons.downhill_skiing_rounded, color: Color(0xFF2563EB)),
            title: const Text('주 종목', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
            trailing: DropdownButton<String>(
              value: user.preferredDiscipline,
              underline: const SizedBox(),
              icon: Icon(Icons.arrow_drop_down, color: context.pal.acct),
              style: TextStyle(fontSize: 13.5, color: context.pal.acct, fontWeight: FontWeight.bold),
              items: const [
                DropdownMenuItem(value: '스노보드', child: Text('스노보드')),
                DropdownMenuItem(value: '스키', child: Text('스키')),
                DropdownMenuItem(value: '스키/보드 혼합', child: Text('둘 다')),
              ],
              onChanged: (val) {
                if (val != null) {
                  setState(() {
                    user.preferredDiscipline = val;
                  });
                  AppFirebaseService.instance.saveUserProfile(user);
                }
              },
            ),
          ),
          const Divider(height: 1, indent: 16, endIndent: 16),
          ListTile(
            leading: const Icon(Icons.speed_rounded, color: Color(0xFF2563EB)),
            title: const Text('라이딩 레벨', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
            trailing: DropdownButton<String>(
              value: user.level,
              underline: const SizedBox(),
              icon: Icon(Icons.arrow_drop_down, color: context.pal.acct),
              style: TextStyle(fontSize: 13.5, color: context.pal.acct, fontWeight: FontWeight.bold),
              items: const [
                DropdownMenuItem(value: '초급', child: Text('초급')),
                DropdownMenuItem(value: '초중급', child: Text('초중급')),
                DropdownMenuItem(value: '중급', child: Text('중급')),
                DropdownMenuItem(value: '상급', child: Text('상급')),
              ],
              onChanged: (val) {
                if (val != null) {
                  setState(() {
                    user.level = val;
                  });
                  AppFirebaseService.instance.saveUserProfile(user);
                }
              },
            ),
          ),
          const Divider(height: 1, indent: 16, endIndent: 16),
          ListTile(
            leading: const Icon(Icons.cake_rounded, color: Color(0xFF2563EB)),
            title: const Text('연령대', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
            trailing: DropdownButton<String>(
              value: ['20대', '30대', '40대'].contains(user.ageGroup) ? user.ageGroup : '20대',
              underline: const SizedBox(),
              icon: Icon(Icons.arrow_drop_down, color: context.pal.acct),
              style: TextStyle(fontSize: 13.5, color: context.pal.acct, fontWeight: FontWeight.bold),
              items: const [
                DropdownMenuItem(value: '20대', child: Text('20대')),
                DropdownMenuItem(value: '30대', child: Text('30대')),
                DropdownMenuItem(value: '40대', child: Text('40대')),
              ],
              onChanged: (val) {
                if (val != null) {
                  setState(() {
                    user.ageGroup = val;
                  });
                  AppFirebaseService.instance.saveUserProfile(user);
                }
              },
            ),
          ),
        ],
      ),
    );
  }

  void _showBlockedUsersModal() {
    final user = gCurrentUser;
    if (user == null) return;

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(color: context.pal.card2, borderRadius: BorderRadius.circular(2)),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Icon(Icons.block_rounded, color: context.pal.danger, size: 22),
                      const SizedBox(width: 8),
                      const Text('차단된 사용자 관리', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                      const Spacer(),
                      Text('${user.blockedUsers.length}명', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: context.pal.danger)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text('차단된 사용자의 모집글과 후기는 숨김 처리되며, 향후 참가 시 알림이 제공됩니다.', style: TextStyle(fontSize: 12, color: context.pal.sub)),
                  const SizedBox(height: 16),
                  if (user.blockedUsers.isEmpty)
                    Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Center(
                        child: Text('현재 차단된 사용자가 없습니다.', style: TextStyle(color: context.pal.sub, fontSize: 13)),
                      ),
                    )
                  else
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: user.blockedUsers.length,
                        separatorBuilder: (context, index) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final name = user.blockedUsers[index];
                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                            leading: CircleAvatar(
                              backgroundColor: context.pal.dangerSoft,
                              child: Icon(Icons.person_off_rounded, color: context.pal.danger, size: 18),
                            ),
                            title: Text(name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                            trailing: TextButton(
                              onPressed: () {
                                setModalState(() {
                                  user.unblockUser(name);
                                });
                                AppFirebaseService.instance.saveUserProfile(user);
                                setState(() {});
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    backgroundColor: context.pal.text,
                                    content: Text('\'$name\' 님의 차단을 해제했습니다.'),
                                  ),
                                );
                              },
                              child: Text('차단 해제', style: TextStyle(color: context.pal.acct, fontWeight: FontWeight.bold)),
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildSecurityCard() {
    final isOsDenied = _osNotificationStatus == 'denied';
    final isOsNotDetermined = _osNotificationStatus == 'notDetermined';

    return Container(
      decoration: BoxDecoration(
        color: context.pal.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: context.pal.line, width: 1.2),
      ),
      child: Column(
        children: [
          if (isOsDenied || isOsNotDetermined) ...[
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(14, 14, 14, 6),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: isOsDenied ? context.pal.warnSoft : context.pal.soft2,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isOsDenied
                      ? context.pal.warn.withValues(alpha: 0.4)
                      : context.pal.acc2.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    isOsDenied ? Icons.notifications_off_rounded : Icons.notifications_active_rounded,
                    color: isOsDenied ? context.pal.warn : context.pal.acc2,
                    size: 22,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isOsDenied ? '기기 알림 권한이 꺼져 있어요' : '실시간 알림 권한을 허용해 주세요',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: isOsDenied ? context.pal.warn : context.pal.acc2,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          isOsDenied
                              ? '뉴비존 수락·채팅 알림을 받으려면 기기 설정에서 알림을 켜주세요.'
                              : '허용 시 뉴비존 신청·수락 및 채팅 푸시를 바로 받을 수 있어요.',
                          style: TextStyle(fontSize: 11.5, color: context.pal.sub, height: 1.3),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: () async {
                      if (isOsDenied) {
                        await _openSystemNotificationSettings();
                      } else {
                        final newStatus = await NotificationService.instance.requestNotificationPermission(
                          userId: gCurrentUser?.id,
                        );
                        if (mounted) setState(() => _osNotificationStatus = newStatus);
                      }
                    },
                    style: TextButton.styleFrom(
                      backgroundColor: isOsDenied ? context.pal.warn : context.pal.acc2,
                      foregroundColor: context.pal.on2,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    child: Text(
                      isOsDenied ? '설정 열기' : '허용하기',
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
            ),
          ],
          SwitchListTile(
            secondary: const Icon(Icons.eco_rounded, color: Color(0xFF059669)),
            title: const Text('뉴비존 · 동행 매칭 알림', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
            subtitle: Text('뉴비존 신청·수락, 동행 참가 및 매칭 알림', style: TextStyle(fontSize: 11.5, color: context.pal.sub)),
            value: _matchNotification,
            onChanged: (val) => _persistNotificationSetting(
              label: '뉴비존 · 동행 매칭 알림',
              enabled: val,
              match: val,
            ),
          ),
          const Divider(height: 1, indent: 16, endIndent: 16),
          SwitchListTile(
            secondary: const Icon(Icons.chat_bubble_outline_rounded, color: Color(0xFF2563EB)),
            title: const Text('새 채팅 메시지 알림', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
            subtitle: Text('대화방 새 메시지 실시간 푸시 알림', style: TextStyle(fontSize: 11.5, color: context.pal.sub)),
            value: _chatNotification,
            onChanged: (val) => _persistNotificationSetting(
              label: '새 채팅 메시지 알림',
              enabled: val,
              chat: val,
            ),
          ),
          const Divider(height: 1, indent: 16, endIndent: 16),
          SwitchListTile(
            secondary: const Icon(Icons.landscape_rounded, color: Color(0xFF7C3AED)),
            title: const Text('내 베이스 스키장 새 글 알림', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
            subtitle: Text(
              '설정한 홈 스키장에 새 모집글이 등록되면 푸시 알림',
              style: TextStyle(fontSize: 11.5, color: context.pal.sub),
            ),
            value: _baseResortNotification,
            onChanged: (val) => _persistNotificationSetting(
              label: '내 베이스 스키장 새 글 알림',
              enabled: val,
              baseResort: val,
            ),
          ),
          const Divider(height: 1, indent: 16, endIndent: 16),
          SwitchListTile(
            secondary: const Icon(Icons.card_giftcard_rounded, color: Color(0xFFE11D48)),
            title: const Text('시즌 이벤트 및 혜택 알림 (선택)', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
            subtitle: Text('이벤트 푸시 수신', style: TextStyle(fontSize: 11.5, color: context.pal.sub)),
            value: _eventNotification,
            onChanged: (val) async {
              setState(() {
                _eventNotification = val;
                if (gCurrentUser != null) {
                  gCurrentUser!.eventNotification = val;
                  gCurrentUser!.eventConsentDate = DateTime.now();
                }
              });
              await NotificationService.instance.setEventNotificationEnabled(val);
              if (gCurrentUser != null) {
                AppFirebaseService.instance.saveUserProfile(gCurrentUser!);
              }
              final now = DateTime.now();
              final dateStr = '${now.year}년 ${now.month}월 ${now.day}일';
              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  backgroundColor: val ? context.pal.text : context.pal.sub,
                  content: Text(
                    val
                        ? '이벤트 및 혜택 알림 수신에 동의하셨습니다. ($dateStr)'
                        : '이벤트 및 혜택 알림 수신이 해제되었습니다. ($dateStr)',
                  ),
                ),
              );
            },
          ),
          const Divider(height: 1, indent: 16, endIndent: 16),
          SwitchListTile(
            key: const ValueKey('ranking_name_switch'),
            secondary: const Icon(Icons.leaderboard_rounded, color: Color(0xFF0EA5E9)),
            title: const Text('랭킹에 내 이름 숨기기', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
            subtitle: Text(
              '파우더 포인트 순위에 이름 대신 \'이름을 숨긴 라이더\'로 표시 (최대 10분 뒤 반영)',
              style: TextStyle(fontSize: 11.5, color: context.pal.sub),
            ),
            value: !(gCurrentUser?.rankingNamePublic ?? false),
            onChanged: (hide) async {
              final saving = AppFirebaseService.instance.updateRankingNamePublic(!hide);
              setState(() {});
              final ok = await saving;
              if (!mounted) return;
              setState(() {});
              if (!ok) _showProfileSaveError();
            },
          ),
          const Divider(height: 1, indent: 16, endIndent: 16),
          SwitchListTile(
            key: const ValueKey('badges_hidden_switch'),
            secondary: const Icon(Icons.workspace_premium_rounded, color: Color(0xFFF59E0B)),
            title: const Text('내 칭호와 뱃지 숨기기', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
            subtitle: Text(
              '모집글과 프로필에서 다른 사람에게 보이지 않아요 (최대 10분 뒤 반영)',
              style: TextStyle(fontSize: 11.5, color: context.pal.sub),
            ),
            value: gCurrentUser?.badgesHidden ?? false,
            onChanged: (hide) async {
              final saving = AppFirebaseService.instance.updateBadgeSettings(hidden: hide);
              setState(() {});
              final ok = await saving;
              if (!mounted) return;
              setState(() {});
              if (!ok) _showProfileSaveError();
            },
          ),
          const Divider(height: 1, indent: 16, endIndent: 16),
          ListTile(
            leading: const Icon(Icons.block_rounded, color: Color(0xFFFF5252)),
            title: const Text('차단된 사용자 관리', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
            subtitle: Text('현재 ${gCurrentUser?.blockedUsers.length ?? 0}명의 사용자를 차단 중입니다', style: TextStyle(fontSize: 11.5, color: context.pal.sub)),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('${gCurrentUser?.blockedUsers.length ?? 0}명', style: TextStyle(fontSize: 13, color: context.pal.sub, fontWeight: FontWeight.bold)),
                Icon(Icons.chevron_right, size: 18, color: context.pal.sub),
              ],
            ),
            onTap: _showBlockedUsersModal,
          ),
          const Divider(height: 1, indent: 16, endIndent: 16),
          ListTile(
            leading: const Icon(Icons.shield_outlined, color: Color(0xFF4CAF50)),
            title: const Text('100% 익명성 보호 정책', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
            subtitle: Text('개인정보 노출 방지 및 보안 가이드', style: TextStyle(fontSize: 11.5, color: context.pal.sub)),
            trailing: Icon(Icons.chevron_right, size: 18, color: context.pal.sub),
            onTap: _showPrivacyPolicyModal,
          ),
        ],
      ),
    );
  }

  Widget _buildAccountCard(UserProfile user) {
    return Container(
      decoration: BoxDecoration(
        color: context.pal.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: context.pal.line, width: 1.2),
      ),
      child: Column(
        children: [
          if (isOperatorAccount) ...[
            ListTile(
              key: const ValueKey('operator_inbox_tile'),
              leading: Icon(Icons.inbox_outlined, color: context.pal.acct),
              title: const Text('문의함', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
              subtitle: Text('운영자 계정에만 보이는 메뉴', style: TextStyle(fontSize: 11.5, color: context.pal.sub)),
              trailing: Icon(Icons.chevron_right, size: 18, color: context.pal.sub),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const OperatorInboxScreen()),
              ),
            ),
            const Divider(height: 1, indent: 16, endIndent: 16),
            ListTile(
              key: const ValueKey('operator_message_tile'),
              leading: Icon(Icons.forum_outlined, color: context.pal.acct),
              title: const Text('사용자에게 메시지 보내기', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
              subtitle: Text('운영자 계정에만 보이는 메뉴', style: TextStyle(fontSize: 11.5, color: context.pal.sub)),
              trailing: Icon(Icons.chevron_right, size: 18, color: context.pal.sub),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const OperatorMessageScreen()),
              ),
            ),
            const Divider(height: 1, indent: 16, endIndent: 16),
          ],
          ListTile(
            leading: const Icon(Icons.sync_rounded, color: Color(0xFF2563EB)),
            title: const Text('다른 소셜 계정으로 변경', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
            trailing: Icon(Icons.chevron_right, size: 18, color: context.pal.sub),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const LoginScreen()),
              ).then((_) {
                if (mounted) setState(() {});
              });
            },
          ),
          const Divider(height: 1, indent: 16, endIndent: 16),
          ListTile(
            leading: const Icon(Icons.description_outlined, color: Color(0xFF2563EB)),
            title: const Text('서비스 이용약관 (EULA)', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
            subtitle: Text('무관용 원칙 및 커뮤니티 안전 정책', style: TextStyle(fontSize: 11.5, color: context.pal.sub)),
            trailing: Icon(Icons.chevron_right, size: 18, color: context.pal.sub),
            onTap: () => showAppTermsDialog(context),
          ),
          const Divider(height: 1, indent: 16, endIndent: 16),
          ListTile(
            leading: const Icon(Icons.privacy_tip_outlined, color: Color(0xFF2563EB)),
            title: const Text('개인정보 처리방침', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
            trailing: Icon(Icons.chevron_right, size: 18, color: context.pal.sub),
            onTap: () => showAppPrivacyDialog(context),
          ),
          const Divider(height: 1, indent: 16, endIndent: 16),
          ListTile(
            leading: const Icon(Icons.support_agent_rounded, color: Color(0xFF0284C7)),
            title: const Text('고객지원 및 불량 유저 제보', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
            subtitle: Text('제목·내용 작성 후 즉시 개발자 메일 전송 (24시간 조치)', style: TextStyle(fontSize: 11.5, color: context.pal.sub)),
            trailing: Icon(Icons.chevron_right, size: 18, color: context.pal.sub),
            onTap: _showInquiryModal,
          ),
          const Divider(height: 1, indent: 16, endIndent: 16),
          ListTile(
            leading: Icon(Icons.logout_rounded, color: context.pal.sub),
            title: Text('로그아웃', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: context.pal.text)),
            onTap: _logout,
          ),
          const Divider(height: 1, indent: 16, endIndent: 16),
          ListTile(
            leading: Icon(Icons.person_remove_rounded, color: context.pal.danger),
            title: Text('회원탈퇴 (계정 영구 삭제)', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: context.pal.danger)),
            subtitle: Text('모든 개인 데이터 및 활동 기록 즉시 파기', style: TextStyle(fontSize: 11.5, color: context.pal.sub)),
            onTap: _deleteAccount,
          ),
        ],
      ),
    );
  }
}

// -------------------------------------------------------------
// 이용약관(EULA) & 개인정보 처리방침 공용 모달 다이얼로그
// -------------------------------------------------------------
void showAppTermsDialog(BuildContext context) {
  showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(
        children: [
          Icon(Icons.description_outlined, color: context.pal.acct),
          SizedBox(width: 8),
          Text('서비스 이용약관 (EULA)', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold)),
        ],
      ),
      content: SizedBox(
        width: double.maxFinite,
        height: 380,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: context.pal.dangerSoft,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: context.pal.dangerLine),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.warning_amber_rounded, color: context.pal.danger, size: 18),
                    SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '부적절한 콘텐츠 및 악성 이용자에 대한 무관용 원칙 (Zero-Tolerance Policy)\n욕설, 음란, 비방, 불법 행위 적발 시 사전 경고 없이 즉각 삭제 및 계정이 영구 정지됩니다.',
                        style: TextStyle(fontSize: 11.5, color: context.pal.danger, fontWeight: FontWeight.w600, height: 1.35),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text(
                '1. 커뮤니티 안전 정책 및 UGC 규정 (Apple 가이드라인 1.2 준수)\n'
                '• 본 서비스는 건전하고 안전한 라이딩 커뮤니티 조성을 위해 부적절한 콘텐츠에 대한 무관용 원칙을 적용합니다.\n'
                '• 음란물, 불법 도박, 타인에 대한 욕설/비하/성희롱, 외부 연락처 유도 등은 일체 금지됩니다.\n\n'
                '2. 실시간 방어 및 제재 시스템\n'
                '• 금칙어 실시간 필터링: 모집글 및 채팅 작성 시 도박/음란 키워드는 즉각 차단됩니다.\n'
                '• 원터치 차단 및 신고: 부적절한 글이나 유저는 원클릭으로 즉시 차단/신고할 수 있으며, 차단 즉시 화면에서 숨김 처리됩니다.\n'
                '• 24시간 내 신속 조치: 접수된 모든 신고는 24시간 이내에 검토하여 콘텐츠 삭제 및 영구 계정 제재 조치가 취해집니다.\n\n'
                '3. 고객지원 및 불량 유저 신고처\n'
                '• 고객지원 이메일: ridetogetherrr@gmail.com\n'
                '• 공식 저장소: https://github.com/tlskals/eatSleepRide',
                style: TextStyle(fontSize: 12, height: 1.5, color: context.pal.text),
              ),
            ],
          ),
        ),
      ),
      actions: [
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: context.pal.acc,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          onPressed: () => Navigator.pop(ctx),
          child: const Text('확인 및 동의', style: TextStyle(fontWeight: FontWeight.bold)),
        ),
      ],
    ),
  );
}

void showAppPrivacyDialog(BuildContext context) {
  showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(
        children: [
          Icon(Icons.privacy_tip_outlined, color: context.pal.acct),
          SizedBox(width: 8),
          Text('개인정보 처리방침', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold)),
        ],
      ),
      content: SizedBox(
        width: double.maxFinite,
        height: 380,
        child: SingleChildScrollView(
          child: Text(
            '같이타요(Eat Sleep Ride)는 이용자의 소중한 개인정보를 보호하며, 관련 법령 및 Apple 개인정보 보호 가이드라인을 철저히 준수합니다.\n\n'
            '1. 수집 항목 및 방법\n'
            '• 소셜 인증(카카오, Apple, Google)을 통한 고유 식별자(UID), 이메일, 닉네임을 수집하며 주민번호, 실명, 전화번호는 수집하지 않습니다.\n'
            '• 이용자가 직접 등록한 프로필 사진(선택), 홈 스키장, 주 종목, 라이딩 레벨, 연령대. 대화방 상대에게 보이며, 설정에서 라이딩 정보를 비공개로 바꿀 수 있습니다.\n\n'
            '2. 이용 목적\n'
            '• 회원 식별, 스키장 동행 매칭 및 실시간 단체 채팅 서비스 제공, 푸시 알림 발송.\n\n'
            '3. 인앱 회원탈퇴 및 즉시 영구 파기 (가이드라인 5.1.1(v))\n'
            '• 이용자는 앱 내 [계정 설정] > [회원탈퇴]를 통해 언제든지 계정과 활동 데이터를 영구 삭제할 수 있습니다.\n'
            '• 방장으로 다른 사람과 함께 있던 대화방은 이름과 사진·영상을 즉시 지우고, 남은 대화 글은 24시간 동안 상대방에게만 보인 뒤 최대 2일 안에 삭제합니다. 신고 기록은 분쟁 대응을 위해 닉네임 없이 보관합니다.\n'
            '• 제재나 신고를 받은 회원이 탈퇴하면, 탈퇴로 제재를 피하는 것을 막기 위해 알아볼 수 없게 바꾼 로그인 식별값과 제재 기록을 1년간 보관한 뒤 삭제합니다.\n\n'
            '4. 개인정보 보호 책임자 및 문의\n'
            '• 이메일: ridetogetherrr@gmail.com',
            style: TextStyle(fontSize: 12, height: 1.5, color: context.pal.text),
          ),
        ),
      ),
      actions: [
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: context.pal.acc,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          onPressed: () => Navigator.pop(ctx),
          child: const Text('확인', style: TextStyle(fontWeight: FontWeight.bold)),
        ),
      ],
    ),
  );
}
