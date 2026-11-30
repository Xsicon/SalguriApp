import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_strings.dart';
import 'package:salguri_core/salguri_core.dart';

import '../auth/login_screen.dart';
import '../dashboard/dashboard_screen.dart';
import '../onboarding/onboarding_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  late AnimationController _shimmerController;
  late AnimationController _progressController;
  late Animation<double> _progressAnimation;

  @override
  void initState() {
    super.initState();
    _shimmerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat();

    _progressController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2800),
    );
    _progressAnimation = CurvedAnimation(
      parent: _progressController,
      curve: Curves.easeInOut,
    );
    _progressController.forward();

    _navigateNext();
  }

  Future<void> _navigateNext() async {
    final results = await Future.wait([_destination(), Future.delayed(const Duration(milliseconds: 1200))]);
    if (!mounted) return;
    final destination = results.first as Widget;

    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        pageBuilder: (_, _, _) => destination,
        transitionsBuilder: (_, animation, _, child) {
          return FadeTransition(opacity: animation, child: child);
        },
        transitionDuration: const Duration(milliseconds: 500),
      ),
    );
  }

  /// Whoever Firebase remembers is checked with the backend. Offline,
  /// they go straight in and the screens show what this phone saved.
  Future<Widget> _destination() async {
    final auth = Salguri.instance.auth;
    if (auth.firebaseUser == null) return await OnboardingScreen.wasSeen() ? const LoginScreen() : const OnboardingScreen();
    try {
      return switch (await auth.restore()) {
        SignedIn() => const DashboardScreen(),
        _ => const LoginScreen(),
      };
    } on ApiError catch (e) {
      return e.isOffline ? const DashboardScreen() : const LoginScreen();
    }
  }

  @override
  void dispose() {
    _shimmerController.dispose();
    _progressController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.primary,
      body: Stack(
        children: [
          // Decorative blurred circles for premium feel
          _buildBackgroundDecoration(),

          // Main content
          SafeArea(
            child: SizedBox.expand(
              child: Column(
                children: [
                  const Spacer(flex: 3),

                  // Logo + Title + Loading
                  _buildIdentitySection(),

                  const Spacer(flex: 3),

                  // Footer
                  _buildFooterSection(),

                  SizedBox(height: 48.h),
                ],
              ),
            ),
          ),

          // Bottom accent line
          Positioned(
            bottom: 8.h,
            left: 0.w,
            right: 0.w,
            child: Center(
              child: Container(
                width: 128.w,
                height: 4.h,
                decoration: BoxDecoration(
                  color: AppColors.white20,
                  borderRadius: BorderRadius.circular(2.r),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBackgroundDecoration() {
    return Positioned.fill(
      child: Opacity(
        opacity: 0.1,
        child: Stack(
          children: [
            Positioned(
              top: -80.r,
              left: -80.r,
              child: Container(
                width: 384.r,
                height: 384.r,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.white,
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.white,
                      blurRadius: 120,
                      spreadRadius: 40,
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              bottom: -80.r,
              right: -80.r,
              child: Container(
                width: 384.r,
                height: 384.r,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.white,
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.white,
                      blurRadius: 120,
                      spreadRadius: 40,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildIdentitySection() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Logo container
        _buildLogoContainer(),

        SizedBox(height: 24.h),

        // App name
        Text(
          'SALGURI',
          style: TextStyle(
            color: AppColors.white,
            fontSize: 36.sp,
            fontWeight: FontWeight.w700,
            letterSpacing: 5.4,
            height: 1.2,
          ),
        ),

        SizedBox(height: 48.h),

        // Loading indicator
        _buildLoadingIndicator(),
      ],
    );
  }

  Widget _buildLogoContainer() {
    return ClipRRect(
      borderRadius: BorderRadius.circular(24.r),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
        child: Container(
          width: 96.r,
          height: 96.r,
          decoration: BoxDecoration(
            color: AppColors.white10,
            borderRadius: BorderRadius.circular(24.r),
            border: Border.all(color: AppColors.white20),
            boxShadow: [
              BoxShadow(
                color: AppColors.black.withValues(alpha: 0.25),
                blurRadius: 25,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Center(
            child: _buildLogoIcon(),
          ),
        ),
      ),
    );
  }

  Widget _buildLogoIcon() {
    return Image.asset(
      'assets/images/icon.png',
      width: 64.r,
      height: 64.r,
      fit: BoxFit.contain,
    );
  }

  Widget _buildLoadingIndicator() {
    return SizedBox(
      width: 192.w,
      child: Column(
        children: [
          // Progress bar with shimmer
          ClipRRect(
            borderRadius: BorderRadius.circular(4.r),
            child: SizedBox(
              height: 6.h,
              child: Stack(
                children: [
                  // Background track
                  Container(
                    decoration: BoxDecoration(
                      color: AppColors.white20,
                      borderRadius: BorderRadius.circular(4.r),
                    ),
                  ),
                  // Animated fill
                  AnimatedBuilder(
                    animation: _progressAnimation,
                    builder: (context, child) {
                      return FractionallySizedBox(
                        alignment: Alignment.centerLeft,
                        widthFactor: _progressAnimation.value,
                        child: Container(
                          decoration: BoxDecoration(
                            color: AppColors.white,
                            borderRadius: BorderRadius.circular(4.r),
                          ),
                        ),
                      );
                    },
                  ),
                  // Shimmer overlay
                  AnimatedBuilder(
                    animation: _shimmerController,
                    builder: (context, child) {
                      return ShaderMask(
                        shaderCallback: (bounds) {
                          return LinearGradient(
                            begin: Alignment.centerLeft,
                            end: Alignment.centerRight,
                            colors: const [
                              Colors.transparent,
                              Color(0x66FFFFFF),
                              Colors.transparent,
                            ],
                            stops: [
                              _shimmerController.value - 0.3,
                              _shimmerController.value,
                              _shimmerController.value + 0.3,
                            ].map((s) => s.clamp(0.0, 1.0)).toList(),
                          ).createShader(bounds);
                        },
                        blendMode: BlendMode.srcATop,
                        child: Container(
                          color: AppColors.white,
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),

          SizedBox(height: 12.h),

          // Status text
          Text(
            AppStrings.initializing.toUpperCase(),
            style: TextStyle(
              color: AppColors.white60,
              fontSize: 10.sp,
              fontWeight: FontWeight.w500,
              letterSpacing: 3,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFooterSection() {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 32.w),
      child: Column(
        children: [
          // Tagline
          Text(
            AppStrings.tagline,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.white.withValues(alpha: 0.9),
              fontSize: 18.sp,
              fontWeight: FontWeight.w500,
              letterSpacing: 0.5,
              height: 1.3,
            ),
          ),

          SizedBox(height: 32.h),

          // Version info
          Column(
            children: [
              Text(
                AppStrings.versionLabel.toUpperCase(),
                style: TextStyle(
                  color: AppColors.white40,
                  fontSize: 10.sp,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 3,
                ),
              ),
              SizedBox(height: 4.h),
              Text(
                AppStrings.version,
                style: TextStyle(
                  color: AppColors.white50,
                  fontSize: 12.sp,
                  fontWeight: FontWeight.w400,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
