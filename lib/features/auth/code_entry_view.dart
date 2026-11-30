import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:salguri_core/salguri_core.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../core/constants/app_colors.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/utils/error_text.dart';

/// A screen asking for a 6-digit code: the email confirmation code, the
/// password-reset code, or the authenticator app's code. [onSubmit] does
/// the checking; whatever it throws is shown. Without [onResend] there is
/// no "resend" link (the authenticator app makes its own codes).
class CodeEntryView extends StatefulWidget {
  const CodeEntryView({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.buttonLabel,
    required this.onSubmit,
    this.onResend,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final String buttonLabel;
  final Future<void> Function(String code) onSubmit;
  final Future<void> Function()? onResend;

  @override
  State<CodeEntryView> createState() => _CodeEntryViewState();
}

class _CodeEntryViewState extends State<CodeEntryView> {
  final _code = TextEditingController();

  bool _isLoading = false;
  bool _resending = false;
  int _resendSeconds = 30;
  Timer? _resendTimer;

  @override
  void initState() {
    super.initState();
    if (widget.onResend != null) _startResendTimer();
  }

  @override
  void dispose() {
    _code.dispose();
    _resendTimer?.cancel();
    super.dispose();
  }

  void _startResendTimer() {
    _resendSeconds = 30;
    _resendTimer?.cancel();
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_resendSeconds <= 0) {
        timer.cancel();
      } else {
        setState(() => _resendSeconds--);
      }
    });
  }

  String get _otpCode => _code.text;

  Future<void> _onVerify() async {
    final code = _otpCode;
    if (code.length < 6) {
      SalguriToast.warning(context, AppLocalizations.of(context).tr('enterFullCode'));
      return;
    }

    setState(() => _isLoading = true);
    try {
      await widget.onSubmit(code);
    } catch (e) {
      if (!mounted) return;
      SalguriToast.error(context, errorText(e));
      _code.clear();
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _onResend() async {
    if (_resendSeconds > 0 || _resending) return;
    setState(() => _resending = true);
    try {
      await widget.onResend!();
      if (!mounted) return;
      _startResendTimer();
      SalguriToast.success(context, AppLocalizations.of(context).tr('codeResent'));
    } catch (e) {
      if (!mounted) return;
      SalguriToast.error(context, errorText(e));
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: cs.surface,
      body: SafeArea(
        child: Column(
          children: [
            _buildAppBar(),
            Expanded(
              child: SingleChildScrollView(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 24.w),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(height: 40.h),
                      _buildIcon(),
                      SizedBox(height: 28.h),
                      _buildTitle(),
                      SizedBox(height: 8.h),
                      _buildSubtitle(),
                      SizedBox(height: 32.h),
                      _buildOtpFields(),
                      if (widget.onResend != null) ...[
                        SizedBox(height: 20.h),
                        _buildResendRow(),
                      ],
                      SizedBox(height: 32.h),
                      _buildVerifyButton(),
                      SizedBox(height: 24.h),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------- App Bar ----------

  /// Only Back and the language: the page's large heading is its title.
  Widget _buildAppBar() {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(4.w, 4.h, 16.w, 4.h),
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.of(context).maybePop(),
            icon: Icon(Icons.arrow_back, color: cs.onSurface),
            iconSize: 24.r,
          ),
          const Spacer(),
          const LanguageButton(color: AppColors.primary),
        ],
      ),
    );
  }

  // ---------- Icon ----------

  Widget _buildIcon() {
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: Container(
        width: 72.r,
        height: 72.r,
        decoration: BoxDecoration(
          color: cs.primaryContainer,
          borderRadius: BorderRadius.circular(20.r),
        ),
        child: Center(
          child: Icon(widget.icon, color: AppColors.primary, size: 40.r),
        ),
      ),
    );
  }

  // ---------- Title ----------

  Widget _buildTitle() {
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: Text(
        widget.title,
        textAlign: TextAlign.center,
        style: TextStyle(
          color: cs.onSurface,
          fontSize: 22.sp,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  // ---------- Subtitle ----------

  Widget _buildSubtitle() {
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: Text(
        widget.subtitle,
        textAlign: TextAlign.center,
        style: TextStyle(
          color: cs.onSurfaceVariant,
          fontSize: 14.sp,
          fontWeight: FontWeight.w400,
        ),
      ),
    );
  }

  // ---------- OTP Fields ----------

  Widget _buildOtpFields() => LayoutBuilder(
        builder: (context, box) => CodeInput(
          controller: _code,
          // Six boxes that always fit the width, at most 52 wide.
          boxSize: ((box.maxWidth - 5 * 9) / 6).clamp(36.0, 52.0),
          enabled: !_isLoading,
          onCompleted: (_) => _onVerify(),
        ),
      );

  // ---------- Resend Row ----------

  Widget _buildResendRow() {
    final cs = Theme.of(context).colorScheme;
    final l = AppLocalizations.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          l.tr('didntGetCode'),
          style: TextStyle(color: cs.onSurfaceVariant, fontSize: 14.sp),
        ),
        if (_resending)
          Row(mainAxisSize: MainAxisSize.min, children: [
            SizedBox(width: 14.r, height: 14.r, child: const CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary)),
            SizedBox(width: 6.w),
            Text(l.tr('resending'), style: TextStyle(color: AppColors.primary, fontSize: 14.sp, fontWeight: FontWeight.w700)),
          ])
        else
          GestureDetector(
            key: const Key('resend-code'),
            onTap: _resendSeconds <= 0 ? _onResend : null,
            child: Text(
              _resendSeconds > 0 ? l.tr('resendIn', {'seconds': _resendSeconds}) : l.tr('resend'),
              style: TextStyle(
                color: _resendSeconds > 0 ? cs.outline : AppColors.primary,
                fontSize: 14.sp,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
      ],
    );
  }

  // ---------- Verify Button ----------

  Widget _buildVerifyButton() {
    return SizedBox(
      width: double.infinity,
      height: 52.h,
      child: ElevatedButton(
        onPressed: _isLoading ? null : _onVerify,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: AppColors.white,
          disabledBackgroundColor: AppColors.primary.withValues(alpha: 0.6),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.r)),
          elevation: 4,
          shadowColor: AppColors.primary.withValues(alpha: 0.3),
          textStyle: GoogleFonts.poppins(fontSize: 16.sp, fontWeight: FontWeight.w700),
        ),
        child: _isLoading
            ? SizedBox(
                width: 24.w,
                height: 24.h,
                child: const CircularProgressIndicator(color: AppColors.white, strokeWidth: 2.5),
              )
            : Text(widget.buttonLabel),
      ),
    );
  }
}
