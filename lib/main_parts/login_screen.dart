part of '../main.dart';

// -------------------------------------------------------------
// OAuth 소셜 로그인 화면 (카카오 • Apple • Google 전용)
// -------------------------------------------------------------
/// 이 폰에서 마지막으로 로그인했던 방법 (로그아웃할 때 저장, 탈퇴하면 삭제)
const String kLastLoginProviderKey = 'last_login_provider';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  bool _eulaAgreed = true;
  SocialAuthProvider? _lastProvider;

  @override
  void initState() {
    super.initState();
    _loadLastProvider();
  }

  Future<void> _loadLastProvider() async {
    final name = (await SharedPreferences.getInstance()).getString(kLastLoginProviderKey);
    if (!mounted || name == null) return;
    setState(() => _lastProvider = SocialAuthProvider.values.asNameMap()[name]);
  }

  static String _providerLabel(SocialAuthProvider p) => switch (p) {
        SocialAuthProvider.kakao => '카카오',
        SocialAuthProvider.apple => 'Apple',
        SocialAuthProvider.google => 'Google',
      };

  /// 전과 다른 방법을 고르면 새 계정이 생길 수 있음을 한 번 확인. 반환: 로그인할 방법 (닫으면 null)
  Future<SocialAuthProvider?> _confirmProvider(SocialAuthProvider picked) async {
    final last = _lastProvider;
    if (last == null || last == picked) return picked;
    return showDialog<SocialAuthProvider>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          '최근에 ${_providerLabel(last)}로 로그인했어요',
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
        ),
        content: Text(
          '${_providerLabel(picked)}로 처음 로그인하면\n새 계정이 만들어져요.\n이전 대화와 글은 보이지 않아요.',
          style: TextStyle(fontSize: 14, height: 1.5, color: ctx.pal.sub),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, picked),
            child: Text('${_providerLabel(picked)}로 계속', style: TextStyle(color: ctx.pal.sub)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, last),
            child: Text('${_providerLabel(last)}로 로그인'),
          ),
        ],
      ),
    );
  }

  void _handleSocialLogin(BuildContext context, SocialAuthProvider provider) async {
    if (!_eulaAgreed) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: Color(0xFFDC2626),
          content: Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: Colors.white, size: 20),
              SizedBox(width: 8),
              Expanded(child: Text('서비스 이용약관(EULA) 및 무관용 정책에 동의해주세요.')),
            ],
          ),
        ),
      );
      return;
    }
    final chosen = await _confirmProvider(provider);
    if (chosen == null || !context.mounted) return;
    provider = chosen;
    UserProfile? profile;
    if (provider == SocialAuthProvider.kakao) {
      profile = await AppFirebaseService.instance.signInWithKakao();
    } else if (provider == SocialAuthProvider.apple) {
      profile = await AppFirebaseService.instance.signInWithApple();
    } else if (provider == SocialAuthProvider.google) {
      profile = await AppFirebaseService.instance.signInWithGoogle();
    }

    if (context.mounted) {
      if (profile != null) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: context.pal.text,
            content: Row(
              children: [
                const Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
                const SizedBox(width: 8),
                Text('${profile.providerDisplayName} 로그인 완료! 환영합니다'),
              ],
            ),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: Color(0xFF334155),
            content: Text('로그인이 취소되었거나 인증에 실패했습니다.'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: pal.bg,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: Icon(Icons.close_rounded, color: pal.text),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: Column(
            children: [
              const Spacer(),

              // 로고 & 타이틀 (앱 아이콘과 같은 검은 칸 + 네온 라임 별)
              Container(
                width: 84,
                height: 84,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppLogoMark.tileBg,
                  borderRadius: BorderRadius.circular(84 * 0.225),
                  border: isDark ? Border.all(color: pal.line) : null,
                ),
                child: Image.asset(
                  'assets/brand/logo_mark.png',
                  color: AppLogoMark.neon,
                  filterQuality: FilterQuality.medium,
                ),
              ),
              const SizedBox(height: 20),
              Text(
                '같이타요',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                  color: pal.text,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '국내 스키장 같이 탈 사람 매칭\n& 슬로프 메이트 커뮤니티',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: pal.sub, height: 1.45),
              ),

              const Spacer(),

              // 🛡️ Apple Guideline 1.2: 필수 EULA 및 무관용 정책 명시적 동의 체크박스
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: pal.card,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _eulaAgreed ? pal.line : pal.danger),
                ),
                child: Row(
                  children: [
                    Checkbox(
                      value: _eulaAgreed,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                      onChanged: (val) {
                        setState(() {
                          _eulaAgreed = val ?? false;
                        });
                      },
                    ),
                    Expanded(
                      child: GestureDetector(
                        onTap: () {
                          setState(() {
                            _eulaAgreed = !_eulaAgreed;
                          });
                        },
                        child: Text(
                          '[필수] 이용약관(EULA) 및 무관용(Zero-Tolerance) 원칙 동의',
                          style: TextStyle(fontSize: 11.5, color: pal.text, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () => showAppTermsDialog(context),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: Text(
                        '보기',
                        style: TextStyle(fontSize: 11.5, color: pal.sub, decoration: TextDecoration.underline, decorationColor: pal.sub),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // 1. 카카오 로그인 버튼 (#FEE500)
              _buildSocialButton(
                context: context,
                provider: SocialAuthProvider.kakao,
                title: '카카오로 3초 만에 시작하기',
                bgColor: const Color(0xFFFEE500),
                textColor: const Color(0xFF191919),
                iconWidget: Container(
                  width: 22,
                  height: 22,
                  decoration: const BoxDecoration(
                    color: Color(0xFF191919),
                    shape: BoxShape.circle,
                  ),
                  child: const Center(
                    child: Icon(Icons.chat_bubble_rounded, color: Color(0xFFFEE500), size: 13),
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // 2. Apple 로그인 버튼 (Apple 가이드: 밝은 화면은 검정, 어두운 화면은 흰색)
              _buildSocialButton(
                context: context,
                provider: SocialAuthProvider.apple,
                title: 'Apple로 계속하기',
                bgColor: isDark ? Colors.white : Colors.black,
                textColor: isDark ? Colors.black : Colors.white,
                iconWidget: Icon(Icons.apple_rounded, color: isDark ? Colors.black : Colors.white, size: 24),
              ),
              const SizedBox(height: 12),

              // 3. Google 로그인 버튼 (흰 바탕 + 테두리)
              _buildSocialButton(
                context: context,
                provider: SocialAuthProvider.google,
                title: 'Google로 시작하기',
                bgColor: Colors.white,
                textColor: const Color(0xFF1F1F1F),
                borderColor: isDark ? null : pal.line,
                iconWidget: _buildGoogleLogo(size: 20),
              ),

              const SizedBox(height: 18),

              // EULA & 커뮤니티 안전 정책 및 무관용 원칙 고지
              Column(
                children: [
                  Text(
                    '로그인 시 이용약관(EULA) 및 개인정보 처리방침에 동의하게 됩니다.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 11, color: pal.sub, height: 1.35),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '부적절한 콘텐츠 및 악성 이용자는 무관용 원칙(Zero-Tolerance)에 따라 즉시 삭제 및 영구 이용 정지됩니다.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 10.5, color: pal.sub, height: 1.35),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      InkWell(
                        onTap: () => showAppTermsDialog(context),
                        child: Text(
                          '이용약관(EULA) 보기',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: pal.text,
                            decoration: TextDecoration.underline,
                            decorationColor: pal.sub,
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Text('·', style: TextStyle(color: pal.sub, fontSize: 11)),
                      ),
                      InkWell(
                        onTap: () => showAppPrivacyDialog(context),
                        child: Text(
                          '개인정보 처리방침 보기',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: pal.text,
                            decoration: TextDecoration.underline,
                            decorationColor: pal.sub,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 10),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSocialButton({
    required BuildContext context,
    required SocialAuthProvider provider,
    required String title,
    required Color bgColor,
    required Color textColor,
    required Widget iconWidget,
    Color? borderColor,
  }) {
    final button = SizedBox(
      width: double.infinity,
      height: 52,
      child: ElevatedButton(
        onPressed: () => _handleSocialLogin(context, provider),
        style: ElevatedButton.styleFrom(
          backgroundColor: bgColor,
          foregroundColor: textColor,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: borderColor != null ? BorderSide(color: borderColor) : BorderSide.none,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            iconWidget,
            const SizedBox(width: 10),
            Text(
              title,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: textColor,
                letterSpacing: -0.3,
              ),
            ),
          ],
        ),
      ),
    );
    if (provider != _lastProvider) return button;
    final pal = context.pal;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        button,
        Positioned(
          top: -9,
          right: 14,
          child: IgnorePointer(
            child: Container(
              key: const ValueKey('last_login_badge'),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: pal.acc,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: pal.bg, width: 2),
              ),
              child: Text(
                '최근 로그인',
                style: TextStyle(fontSize: 10.5, height: 1.2, fontWeight: FontWeight.w700, color: pal.on),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildGoogleLogo({double size = 20}) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _GoogleLogoPainter(),
      ),
    );
  }
}

class _GoogleLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;
    final strokeWidth = size.width * 0.22;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.butt;
    final rect = Rect.fromCircle(center: center, radius: radius - strokeWidth / 2);

    // Red (Top arc)
    paint.color = const Color(0xFFEA4335);
    canvas.drawArc(rect, -3.14159 * 0.75, 3.14159 * 0.5, false, paint);

    // Yellow (Left arc)
    paint.color = const Color(0xFFFBBC05);
    canvas.drawArc(rect, 3.14159 * 0.75, 3.14159 * 0.5, false, paint);

    // Green (Bottom arc)
    paint.color = const Color(0xFF34A853);
    canvas.drawArc(rect, 3.14159 * 0.25, 3.14159 * 0.5, false, paint);

    // Blue (Right arc)
    paint.color = const Color(0xFF4285F4);
    canvas.drawArc(rect, -3.14159 * 0.25, 3.14159 * 0.5, false, paint);

    // Blue horizontal bar
    final barPaint = Paint()
      ..color = const Color(0xFF4285F4)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.square;
    canvas.drawLine(
      Offset(center.dx, center.dy),
      Offset(size.width - strokeWidth / 2, center.dy),
      barPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}


// -------------------------------------------------------------
// 게시글 상세 화면
// -------------------------------------------------------------
