import '../theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/supabase_service.dart';
import 'main_screen.dart';
import 'login_screen.dart';
import 'onboarding_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with TickerProviderStateMixin {
  late AnimationController _logoEntranceController;
  late AnimationController _textEntranceController;
  late AnimationController _breathingController;
  
  late Animation<double> _logoFadeAnimation;
  late Animation<double> _logoScaleAnimation;
  
  late Animation<double> _titleSlideAnimation;
  late Animation<double> _titleFadeAnimation;
  late Animation<double> _taglineFadeAnimation;

  late Animation<double> _orbBreathingAnimation;

  @override
  void initState() {
    super.initState();

    // 1. Logo Entrance Animation (550ms)
    _logoEntranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 550),
    );

    _logoFadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _logoEntranceController, curve: Curves.easeOut),
    );

    _logoScaleAnimation = Tween<double>(begin: 0.92, end: 1.0).animate(
      CurvedAnimation(parent: _logoEntranceController, curve: Curves.easeOutCubic),
    );

    // 2. Text Entrance Animation (500ms)
    _textEntranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );

    _titleFadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _textEntranceController, curve: Curves.easeOut),
    );

    _titleSlideAnimation = Tween<double>(begin: 20.0, end: 0.0).animate(
      CurvedAnimation(parent: _textEntranceController, curve: Curves.easeOutCubic),
    );

    // Taglines fade in with delay
    _taglineFadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _textEntranceController,
        curve: const Interval(0.2, 1.0, curve: Curves.easeOut), // 200ms delay approximation
      ),
    );

    // 3. Glass Orb Breathing Animation (4 seconds)
    _breathingController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    );

    _orbBreathingAnimation = Tween<double>(begin: 1.0, end: 1.03).animate(
      CurvedAnimation(parent: _breathingController, curve: Curves.easeInOutSine),
    );

    // Start entrance animations
    _logoEntranceController.forward().then((_) {
      if (mounted) _breathingController.repeat(reverse: true);
    });
    
    // Start text entrance shortly after logo
    Future.delayed(const Duration(milliseconds: 100), () {
      if (mounted) _textEntranceController.forward();
    });

    // Load prefs in parallel and navigate within a 2-second maximum wait
    _navigateAfterSplash();
  }

  Future<void> _navigateAfterSplash() async {
    bool hasSeenOnboarding = false;
    final prefsFuture = SharedPreferences.getInstance()
        .then((prefs) => prefs.getBool('has_seen_onboarding') ?? false)
        .timeout(const Duration(seconds: 2), onTimeout: () => false);

    final results = await Future.wait<Object>([
      prefsFuture,
      Future.delayed(const Duration(milliseconds: 1500), () => true),
    ]).timeout(
      const Duration(seconds: 2),
      onTimeout: () => [false, true],
    );
    hasSeenOnboarding = results[0] == true;
    if (!mounted) return;

    final session = SupabaseService.client.auth.currentSession;
    final Widget nextScreen = !hasSeenOnboarding
        ? const OnboardingScreen()
        : (session != null ? const MainScreen() : const LoginScreen());

    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        pageBuilder: (_, _, _) => nextScreen,
        transitionDuration: const Duration(milliseconds: 350),
        transitionsBuilder: (_, anim, _, child) =>
            FadeTransition(opacity: anim, child: child),
      ),
    );
  }

  @override
  void dispose() {
    _logoEntranceController.dispose();
    _textEntranceController.dispose();
    _breathingController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Scaffold(
      backgroundColor: colors.bgBase,
      body: Stack(
        children: [
          // Soft radial gold glow behind the logo
          Align(
            alignment: Alignment.center,
            child: Transform.translate(
              offset: const Offset(0, -80),
              child: Container(
                width: 300,
                height: 300,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      AppTheme.gold.withValues(alpha: 0.2),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),

          SafeArea(
            child: SizedBox(
              width: double.infinity,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // Logo Medallion
                  AnimatedBuilder(
                    animation: _logoEntranceController,
                    builder: (context, child) {
                      return FadeTransition(
                        opacity: _logoFadeAnimation,
                        child: Transform.scale(
                          scale: _logoScaleAnimation.value,
                          child: child,
                        ),
                      );
                    },
                    child: AnimatedBuilder(
                      animation: _breathingController,
                      builder: (context, child) {
                        return Transform.scale(
                          scale: _orbBreathingAnimation.value,
                          child: child,
                        );
                      },
                      child: Container(
                        width: 132,
                        height: 132,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: colors.surface,
                          border: Border.all(
                            color: colors.primaryContainer.withValues(alpha: 0.2),
                            width: 1.5,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: colors.primaryContainer.withValues(alpha: 0.12),
                              blurRadius: 28,
                              offset: const Offset(0, 12),
                            ),
                          ],
                        ),
                        child: Center(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(41),
                            child: Image.asset(
                              'assets/images/app_icon.jpeg',
                              width: 82,
                              height: 82,
                              fit: BoxFit.contain,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 28),

                  // Title & Tagline
                  AnimatedBuilder(
                    animation: _textEntranceController,
                    builder: (context, child) {
                      return Transform.translate(
                        offset: Offset(0, _titleSlideAnimation.value),
                        child: child,
                      );
                    },
                    child: Column(
                      children: [
                        FadeTransition(
                          opacity: _titleFadeAnimation,
                          child: Text(
                            'SattamAI',
                            style: AppTheme.font(
                              color: colors.primary,
                              fontSize: 34,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.5,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        FadeTransition(
                          opacity: _taglineFadeAnimation,
                          child: Column(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                                decoration: BoxDecoration(
                                  color: colors.secondary.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  'சட்டம்AI • நீதியின் குரல்',
                                  style: AppTheme.font(
                                    color: colors.secondary,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                'EMPOWERING JUSTICE',
                                style: AppTheme.font(
                                  color: colors.textMuted,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 3,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
