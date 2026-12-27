import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../theme/app_theme.dart';
import 'login_screen.dart';
import 'main_screen.dart';
import '../services/supabase_service.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> with SingleTickerProviderStateMixin {
  final PageController _pageController = PageController();
  int _currentPage = 0;
  late AnimationController _floatController;

  @override
  void initState() {
    super.initState();
    _floatController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pageController.dispose();
    _floatController.dispose();
    super.dispose();
  }

  Future<void> _completeOnboarding() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('has_seen_onboarding', true);

    if (!mounted) return;
    final session = SupabaseService.client.auth.currentSession;
    final nextScreen = session != null ? const MainScreen() : const LoginScreen();

    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        pageBuilder: (_, _, _) => nextScreen,
        transitionDuration: const Duration(milliseconds: 500),
        transitionsBuilder: (_, anim, _, child) =>
            FadeTransition(opacity: anim, child: child),
      ),
    );
  }

  void _onNext() {
    if (_currentPage == 2) {
      _completeOnboarding();
    } else {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 450),
        curve: Curves.fastOutSlowIn,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Scaffold(
      backgroundColor: colors.bgBase,
      body: SafeArea(
        child: Column(
          children: [
            // Top Navigation Area
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: colors.primaryContainer,
                          borderRadius: BorderRadius.circular(10),
                          boxShadow: [
                            BoxShadow(
                              color: colors.primaryContainer.withValues(alpha: 0.25),
                              blurRadius: 10,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: const Icon(Icons.gavel, color: AppTheme.ivory, size: 18),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        'SattamAI',
                        style: AppTheme.font(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.4,
                          color: colors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                  Visibility(
                    visible: _currentPage != 2,
                    maintainSize: true,
                    maintainAnimation: true,
                    maintainState: true,
                    child: TextButton(
                      onPressed: _completeOnboarding,
                      style: TextButton.styleFrom(
                        foregroundColor: colors.textMuted,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      ),
                      child: Text(
                        'Skip',
                        style: AppTheme.font(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Main Carousel Canvas
            Expanded(
              child: PageView(
                controller: _pageController,
                physics: const BouncingScrollPhysics(),
                onPageChanged: (int page) {
                  setState(() {
                    _currentPage = page;
                  });
                },
                children: [
                  _buildSlide(
                    icon: Icons.forum_rounded,
                    accentColor: colors.primary,
                    titleEng: 'Legal Help in Your Language',
                    titleTam: 'உங்கள் மொழியில் சட்ட உதவி',
                    description: 'Access AI-driven legal assistance in both Tamil and English, bridging the gap between complexity and clarity.',
                  ),
                  _buildSlide(
                    icon: Icons.admin_panel_settings_rounded,
                    accentColor: colors.secondary,
                    titleEng: 'Digital Evidence Locker',
                    titleTam: 'டிஜிட்டல் ஆவண பெட்டகம்',
                    description: 'Securely store, organize, and timestamp your documents and media in a high-security vault.',
                  ),
                  _buildSlide(
                    icon: Icons.verified_user_rounded,
                    accentColor: colors.tertiary,
                    titleEng: 'Connect with Experts',
                    titleTam: 'வழக்கறிஞர்களுடன் இணைப்பு',
                    description: 'Direct access to vetted legal professionals specialized in Tamil Nadu state laws.',
                  ),
                ],
              ),
            ),

            // Bottom Action Area
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              child: Column(
                children: [
                  // Smooth Page Indicators
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(
                      3,
                      (index) {
                        final isSelected = _currentPage == index;
                        return AnimatedContainer(
                          duration: const Duration(milliseconds: 350),
                          curve: Curves.easeOutCubic,
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          height: 6,
                          width: isSelected ? 26 : 8,
                          decoration: BoxDecoration(
                            color: isSelected
                                ? colors.primary
                                : colors.borderStrong,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 18),

                  // Next Step button (slides 1-2) / Slide to Get Started (slide 3)
                  SizedBox(
                    width: double.infinity,
                    height: 54,
                    child: _currentPage == 2
                        ? _SlideToStart(onComplete: _completeOnboarding)
                        : ElevatedButton(
                            onPressed: _onNext,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: colors.primaryContainer,
                              foregroundColor: AppTheme.ivory,
                              elevation: 2,
                              shadowColor: colors.primaryContainer.withValues(alpha: 0.25),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(27),
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  'Next Step',
                                  style: AppTheme.font(
                                    color: AppTheme.ivory,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: -0.2,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                const Icon(
                                  Icons.arrow_forward_rounded,
                                  color: AppTheme.ivory,
                                  size: 18,
                                ),
                              ],
                            ),
                          ),
                  ),
                  const SizedBox(height: 12),

                  // Terms and Conditions
                  Text.rich(
                    TextSpan(
                      text: 'By continuing, you agree to our ',
                      children: [
                        TextSpan(
                          text: 'Legal Terms',
                          style: TextStyle(
                            decoration: TextDecoration.underline,
                            decorationColor: colors.primary,
                            color: colors.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    textAlign: TextAlign.center,
                    style: AppTheme.font(
                      color: colors.textMuted,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSlide({
    required IconData icon,
    required Color accentColor,
    required String titleEng,
    required String titleTam,
    required String description,
  }) {
    final colors = context.colors;
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          physics: const ClampingScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 4),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight - 8),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Floating Icon Medallion
                SizedBox(
                  height: 156,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Container(
                        width: 150,
                        height: 150,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: [
                              accentColor.withValues(alpha: 0.16),
                              Colors.transparent,
                            ],
                            radius: 0.7,
                          ),
                        ),
                      ),
                      AnimatedBuilder(
                        animation: _floatController,
                        builder: (context, child) {
                          return Transform.translate(
                            offset: Offset(0, -8 * (1 - _floatController.value)),
                            child: child,
                          );
                        },
                        child: Container(
                          width: 112,
                          height: 112,
                          decoration: BoxDecoration(
                            color: colors.surface,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: accentColor.withValues(alpha: 0.25),
                              width: 1.5,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: accentColor.withValues(alpha: 0.12),
                                blurRadius: 22,
                                offset: const Offset(0, 10),
                              ),
                            ],
                          ),
                          child: Center(
                            child: Icon(
                              icon,
                              color: accentColor,
                              size: 48,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // Tamil subtitle pill
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    titleTam,
                    style: AppTheme.font(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: accentColor,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
                const SizedBox(height: 12),

                Text(
                  titleEng,
                  style: AppTheme.font(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: colors.textPrimary,
                    height: 1.18,
                    letterSpacing: -0.4,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),

                Text(
                  description,
                  style: AppTheme.font(
                    fontSize: 14,
                    color: colors.textMuted,
                    height: 1.45,
                    fontWeight: FontWeight.w500,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _SlideToStart extends StatefulWidget {
  final VoidCallback onComplete;

  const _SlideToStart({required this.onComplete});

  @override
  State<_SlideToStart> createState() => _SlideToStartState();
}

class _SlideToStartState extends State<_SlideToStart> with SingleTickerProviderStateMixin {
  static const double _trackHeight = 54;
  static const double _trackPadding = 4;
  static const double _borderWidth = 1;
  // Flutter Container adds border width inside padding, so total inset on every side is padding + border
  static const double _inset = _trackPadding + _borderWidth;
  static const double _thumbSize = _trackHeight - _inset * 2;

  late final AnimationController _resetController;
  double _dragOffset = 0;
  double _resetStart = 0;
  bool _completed = false;

  @override
  void initState() {
    super.initState();
    _resetController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    )..addListener(() {
        setState(() {
          _dragOffset = _resetStart * (1 - Curves.easeOutCubic.transform(_resetController.value));
        });
      });
  }

  @override
  void dispose() {
    _resetController.dispose();
    super.dispose();
  }

  void _finish() {
    if (_completed) return;
    _completed = true;
    HapticFeedback.mediumImpact();
    widget.onComplete();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      button: true,
      label: 'Slide to Get Started',
      onTap: _finish,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final maxDrag = (constraints.maxWidth - _inset * 2 - _thumbSize).clamp(0.0, double.infinity);
          final progress = maxDrag > 0 ? (_dragOffset / maxDrag).clamp(0.0, 1.0) : 0.0;

          return Container(
            height: _trackHeight,
            padding: const EdgeInsets.all(_trackPadding),
            decoration: BoxDecoration(
              color: colors.surfaceContainer,
              borderRadius: BorderRadius.circular(_trackHeight / 2),
              border: Border.all(color: colors.borderStrong, width: _borderWidth),
            ),
            child: Stack(
              fit: StackFit.expand,
              alignment: Alignment.center,
              children: [
                Center(
                  child: Opacity(
                    opacity: (1 - progress * 1.6).clamp(0.0, 1.0),
                    child: Padding(
                      padding: const EdgeInsets.only(left: _thumbSize * 0.5),
                      child: Text(
                        'Slide to Get Started',
                        style: AppTheme.font(
                          color: colors.primary,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.2,
                        ),
                      ),
                    ),
                  ),
                ),
                // Burgundy fill covers the label cleanly as you slide right
                if (_dragOffset > 0)
                  Positioned(
                    left: 0,
                    top: 0,
                    bottom: 0,
                    width: _dragOffset + _thumbSize,
                    child: Container(
                      decoration: BoxDecoration(
                        color: colors.primaryContainer,
                        borderRadius: BorderRadius.circular(_thumbSize / 2),
                      ),
                    ),
                  ),
                Positioned(
                  left: _dragOffset,
                  child: GestureDetector(
                    onHorizontalDragStart: (_) {
                      if (_completed) return;
                      _resetController.stop();
                    },
                    onHorizontalDragUpdate: (details) {
                      if (_completed) return;
                      setState(() {
                        _dragOffset = (_dragOffset + details.delta.dx).clamp(0.0, maxDrag);
                      });
                    },
                    onHorizontalDragEnd: (_) {
                      if (_completed) return;
                      if (_dragOffset >= maxDrag * 0.85) {
                        setState(() => _dragOffset = maxDrag);
                        _finish();
                      } else {
                        _resetStart = _dragOffset;
                        _resetController.forward(from: 0);
                      }
                    },
                    child: Container(
                      width: _thumbSize,
                      height: _thumbSize,
                      decoration: BoxDecoration(
                        color: colors.primaryContainer,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: colors.primaryContainer.withValues(alpha: 0.25),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Icon(
                        _completed ? Icons.check_rounded : Icons.arrow_forward_rounded,
                        color: AppTheme.ivory,
                        size: 20,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
