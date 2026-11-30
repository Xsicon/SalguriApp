import 'package:flutter/material.dart';
import 'package:salguri_core/salguri_core.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import '../../core/constants/app_colors.dart';
import '../../core/l10n/app_localizations.dart';
import '../auth/login_screen.dart';

const _titles = ['onboardTitle1', 'onboardTitle2', 'onboardTitle3'];

const _descriptions = ['onboardBody1', 'onboardBody2', 'onboardBody3'];

class OnboardingScreen extends StatefulWidget {
  /// Kept on the device once the guide was finished or skipped: it shows only the first time.
  static const seenKey = 'salguri.onboarding_seen';

  /// Whether the guide was already shown on this device.
  static Future<bool> wasSeen() async => (await SharedPreferences.getInstance()).getBool(seenKey) ?? false;

  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _pageController = PageController();
  int _currentPage = 0;

  bool get _isLastPage => _currentPage == _titles.length - 1;

  void _onNext() {
    if (!_isLastPage) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeInOut,
      );
    } else {
      _finish();
    }
  }

  void _onBack() {
    if (_currentPage > 0) {
      _pageController.previousPage(
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeInOut,
      );
    }
  }

  /// Skip and "Get started" both lead to Login, which becomes the first
  /// screen, so only Back on Login asks before closing the app.
  Future<void> _finish() async {
    await (await SharedPreferences.getInstance()).setBool(
      OnboardingScreen.seenKey,
      true,
    );
    if (!mounted) return;
    final navigator = Navigator.of(context);
    navigator.pushReplacement(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
    );
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: cs.surface,
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(),
            Expanded(
              child: PageView.builder(
                controller: _pageController,
                itemCount: _titles.length,
                onPageChanged: (index) => setState(() => _currentPage = index),
                itemBuilder: (_, index) => _PageContent(
                  index: index,
                  title: AppLocalizations.of(context).tr(_titles[index]),
                  description: AppLocalizations.of(
                    context,
                  ).tr(_descriptions[index]),
                ),
              ),
            ),
            _buildFooter(),
          ],
        ),
      ),
    );
  }

  // ---------- Header ----------

  /// The language can be chosen right away, before any account exists.
  Widget _buildHeader() {
    return Padding(
      padding: EdgeInsets.fromLTRB(12.w, 8.h, 24.w, 0),
      // Language on the left, Skip at the right edge; both shrink on a narrow
      // screen. On the last page Get started replaces Skip.
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(child: LanguageButton(color: AppColors.primary)),
          if (!_isLastPage)
            Flexible(
              child: TextButton(
                onPressed: _finish,
                child: Text(
                  context.tr('SKIP'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.primary.withValues(alpha: 0.7),
                    fontSize: 14.sp,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ---------- Footer ----------

  Widget _buildFooter() {
    return Padding(
      padding: EdgeInsets.fromLTRB(24.w, 0, 24.w, 48.h),
      child: Column(
        children: [
          _buildPageDots(),
          SizedBox(height: 32.h),
          _isLastPage ? _buildGetStartedButton() : _buildBackNextButtons(),
        ],
      ),
    );
  }

  Widget _buildBackNextButtons() {
    final cs = Theme.of(context).colorScheme;
    return Row(
      children: [
        // Back
        Expanded(
          child: GestureDetector(
            onTap: _currentPage > 0 ? _onBack : null,
            child: Container(
              height: 56.h,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12.r),
              ),
              child: Text(
                context.tr('Back'),
                style: TextStyle(
                  color: _currentPage > 0 ? cs.onSurfaceVariant : cs.outlineVariant,
                  fontSize: 16.sp,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
        SizedBox(width: 16.w),
        // Next
        Expanded(
          child: GestureDetector(
            onTap: _onNext,
            child: Container(
              height: 56.h,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppColors.primary,
                borderRadius: BorderRadius.circular(12.r),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: 0.25),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    context.tr('Next'),
                    style: TextStyle(
                      color: AppColors.white,
                      fontSize: 16.sp,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  SizedBox(width: 8.w),
                  Icon(Icons.arrow_forward, color: AppColors.white, size: 18.r),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildGetStartedButton() {
    return GestureDetector(
      onTap: _finish,
      child: Container(
        height: 56.h,
        width: double.infinity,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppColors.primary,
          borderRadius: BorderRadius.circular(12.r),
          boxShadow: [
            BoxShadow(
              color: AppColors.primary.withValues(alpha: 0.25),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Text(
          context.tr('GET STARTED'),
          style: TextStyle(
            color: AppColors.white,
            fontSize: 16.sp,
            fontWeight: FontWeight.w700,
            letterSpacing: 1,
          ),
        ),
      ),
    );
  }

  Widget _buildPageDots() {
    final cs = Theme.of(context).colorScheme;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(_titles.length, (index) {
        final isActive = index == _currentPage;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeInOut,
          margin: EdgeInsets.symmetric(horizontal: 4.w),
          height: 8.h,
          width: isActive ? 24.w : 8.w,
          decoration: BoxDecoration(
            color: isActive ? AppColors.primary : cs.outlineVariant,
            borderRadius: BorderRadius.circular(4.r),
          ),
        );
      }),
    );
  }
}

// ---------------------------------------------------------------
// Individual page content (illustration + text)
// ---------------------------------------------------------------

class _PageContent extends StatelessWidget {
  final int index;
  final String title;
  final String description;

  const _PageContent({
    required this.index,
    required this.title,
    required this.description,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final illuSize = (constraints.maxHeight * 0.48).clamp(180.0, 320.0);
        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 24.w),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _buildIllustration(illuSize),
                  SizedBox(height: 32.h),
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: cs.onSurface,
                      fontSize: 28.sp,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.3,
                      height: 1.2,
                    ),
                  ),
                  SizedBox(height: 12.h),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 8.w),
                    child: Text(
                      description,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: cs.onSurfaceVariant,
                        fontSize: 16.sp,
                        fontWeight: FontWeight.w400,
                        height: 1.6,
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
  }

  Widget _buildIllustration(double size) {
    return switch (index) {
      0 => _DreamHomeIllustration(size: size),
      1 => _RequestServicesIllustration(size: size),
      _ => _PayRentIllustration(size: size),
    };
  }
}

// ---------------------------------------------------------------
// Shared pieces for the pictures
// ---------------------------------------------------------------

/// The soft circles behind each picture.
class _Backdrop extends StatelessWidget {
  final double size;
  const _Backdrop({required this.size});

  @override
  Widget build(BuildContext context) => Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(shape: BoxShape.circle, color: AppColors.primary.withValues(alpha: 0.05)),
          ),
          Container(
            width: size * 0.82,
            height: size * 0.82,
            decoration: BoxDecoration(shape: BoxShape.circle, color: AppColors.primary.withValues(alpha: 0.08)),
          ),
        ],
      );
}

/// A white card with the slides' border and shadow.
BoxDecoration _cardDecoration(BuildContext context, {double radius = 20}) {
  final cs = Theme.of(context).colorScheme;
  return BoxDecoration(
    color: cs.surface,
    borderRadius: BorderRadius.circular(radius.r),
    border: Border.all(color: AppColors.primary.withValues(alpha: 0.1)),
    boxShadow: [BoxShadow(color: cs.shadow.withValues(alpha: 0.08), blurRadius: 24, offset: const Offset(0, 8))],
  );
}

/// A grey line standing in for text.
Widget _line(BuildContext context, double width, {double height = 7}) => Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(4),
      ),
    );

/// A small floating label with an icon.
class _Chip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  const _Chip({required this.icon, required this.label, required this.color});

  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.fromLTRB(6.w, 6.h, 12.w, 6.h),
        decoration: _cardDecoration(context, radius: 24),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 24.r,
              height: 24.r,
              decoration: BoxDecoration(color: color.withValues(alpha: 0.15), shape: BoxShape.circle),
              child: Icon(icon, color: color, size: 14.r),
            ),
            SizedBox(width: 6.w),
            Text(label,
                style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface, fontSize: 12.sp, fontWeight: FontWeight.w600)),
          ],
        ),
      );
}

// ---------------------------------------------------------------
// PAGE 1 — Find Your Dream Home: a property card with search and place chips
// ---------------------------------------------------------------

class _DreamHomeIllustration extends StatelessWidget {
  final double size;
  const _DreamHomeIllustration({required this.size});

  @override
  Widget build(BuildContext context) {
    final cardWidth = size * 0.62;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          _Backdrop(size: size),
          Container(
            width: cardWidth,
            decoration: _cardDecoration(context),
            clipBehavior: Clip.antiAlias,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // The "photo": sky, a house and two trees.
                Container(
                  height: cardWidth * 0.56,
                  width: double.infinity,
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xFFBFDBFE), Color(0xFFDBEAFE)],
                    ),
                  ),
                  child: Stack(
                    children: [
                      Positioned(
                        left: cardWidth * 0.08,
                        bottom: 0,
                        child: Icon(Icons.park_rounded, color: const Color(0xFF22C55E), size: cardWidth * 0.2),
                      ),
                      Align(
                        alignment: Alignment.bottomCenter,
                        child: Icon(Icons.house_rounded, color: AppColors.primary, size: cardWidth * 0.42),
                      ),
                      Positioned(
                        right: cardWidth * 0.06,
                        bottom: 0,
                        child: Icon(Icons.park_rounded, color: const Color(0xFF16A34A), size: cardWidth * 0.16),
                      ),
                      Positioned(
                        top: 8.r,
                        right: 8.r,
                        child: Container(
                          width: 26.r,
                          height: 26.r,
                          decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                          child: Icon(Icons.favorite_rounded, color: const Color(0xFFEF4444), size: 15.r),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: EdgeInsets.all(12.r),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _line(context, cardWidth * 0.4, height: 10),
                      SizedBox(height: 8.h),
                      _line(context, cardWidth * 0.7),
                      SizedBox(height: 10.h),
                      Row(
                        children: [
                          Icon(Icons.bed_outlined, size: 14.r, color: AppColors.primary),
                          SizedBox(width: 4.w),
                          _line(context, cardWidth * 0.1),
                          SizedBox(width: 12.w),
                          Icon(Icons.bathtub_outlined, size: 14.r, color: AppColors.primary),
                          SizedBox(width: 4.w),
                          _line(context, cardWidth * 0.1),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            top: size * 0.08,
            left: size * 0.02,
            child: _Chip(icon: Icons.search_rounded, label: context.tr('search'), color: AppColors.primary),
          ),
          Positioned(
            bottom: size * 0.1,
            right: 0,
            child: _Chip(
                icon: Icons.location_on_rounded, label: context.tr('homeForRent'), color: const Color(0xFF16A34A)),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------
// PAGE 2 — Request Services
// ---------------------------------------------------------------

class _RequestServicesIllustration extends StatelessWidget {
  final double size;
  const _RequestServicesIllustration({required this.size});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final cardSize = size * 0.55;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.primary.withValues(alpha: 0.05),
            ),
          ),
          Container(
            width: size * 0.82,
            height: size * 0.82,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.primary.withValues(alpha: 0.08),
            ),
          ),
          Container(
            width: cardSize,
            height: cardSize,
            decoration: BoxDecoration(
              color: cs.surface,
              borderRadius: BorderRadius.circular(20.r),
              border: Border.all(
                color: AppColors.primary.withValues(alpha: 0.1),
              ),
              boxShadow: [
                BoxShadow(
                  color: cs.shadow.withValues(alpha: 0.08),
                  blurRadius: 24,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Icon(
              Icons.home_repair_service_rounded,
              size: cardSize * 0.45,
              color: AppColors.primary,
            ),
          ),
          Positioned(
            top: size * 0.06,
            right: size * 0.06,
            child: Container(
              width: 48.w,
              height: 48.h,
              decoration: BoxDecoration(
                color: AppColors.primary,
                borderRadius: BorderRadius.circular(14.r),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: 0.3),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Icon(
                Icons.build_rounded,
                color: AppColors.white,
                size: 22.r,
              ),
            ),
          ),
          Positioned(
            bottom: size * 0.12,
            left: size * 0.02,
            child: Container(
              width: 40.w,
              height: 40.h,
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(12.r),
              ),
              child: Icon(
                Icons.verified_rounded,
                color: AppColors.primary,
                size: 20.r,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------
// PAGE 3 — Track Your Rent: a payment record the landlord confirmed,
// with a reminder and the lease. Customers record what they paid and
// the landlord confirms it; the app does not take payments.
// ---------------------------------------------------------------

class _PayRentIllustration extends StatelessWidget {
  final double size;
  const _PayRentIllustration({required this.size});

  @override
  Widget build(BuildContext context) {
    final cardWidth = size * 0.6;
    const green = Color(0xFF16A34A);
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          _Backdrop(size: size),
          Container(
            width: cardWidth,
            padding: EdgeInsets.all(16.r),
            decoration: _cardDecoration(context, radius: 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 36.r,
                      height: 36.r,
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10.r),
                      ),
                      child: Icon(Icons.receipt_long_rounded, color: AppColors.primary, size: 20.r),
                    ),
                    SizedBox(width: 10.w),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _line(context, cardWidth * 0.35, height: 9),
                          SizedBox(height: 6.h),
                          _line(context, cardWidth * 0.22),
                        ],
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 14.h),
                for (final w in [0.5, 0.36]) ...[
                  Row(
                    children: [
                      Icon(Icons.check_circle_rounded, color: green, size: 14.r),
                      SizedBox(width: 6.w),
                      _line(context, cardWidth * w),
                    ],
                  ),
                  SizedBox(height: 8.h),
                ],
                SizedBox(height: 6.h),
                Container(
                  width: double.infinity,
                  padding: EdgeInsets.symmetric(vertical: 8.h, horizontal: 6.w),
                  decoration:
                      BoxDecoration(color: green.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10.r)),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.verified_rounded, color: green, size: 16.r),
                      SizedBox(width: 6.w),
                      Flexible(
                        child: Text(
                          context.tr('confirmed'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: green, fontSize: 13.sp, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            top: size * 0.07,
            right: 0,
            child: _Chip(
              icon: Icons.notifications_active_rounded,
              label: context.tr('onboardReminder'),
              color: const Color(0xFFD97706),
            ),
          ),
          Positioned(
            bottom: size * 0.1,
            left: size * 0.02,
            child: _Chip(icon: Icons.description_rounded, label: context.tr('onboardLease'), color: AppColors.primary),
          ),
        ],
      ),
    );
  }
}
