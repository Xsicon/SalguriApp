import 'dart:ui';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import '../../core/constants/app_colors.dart';
import '../../core/l10n/app_localizations.dart';
import 'package:salguri_core/salguri_core.dart';

import '../../core/utils/error_text.dart';
import 'forgot_password_screen.dart';
import 'sign_in_flow.dart';
import 'sign_up_screen.dart';
import '../../core/widgets/shell_texts.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _obscurePassword = true;
  bool _isLoading = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _onLogin() async {
    if (!_formKey.currentState!.validate()) return;

    final email = _emailController.text.trim();
    final password = _passwordController.text;

    await _signIn(
      () => Salguri.instance.auth.signIn(email: email, password: password),
      password: password,
    );
  }

  Future<void> _signIn(
    Future<SignInOutcome> Function() attempt, {
    String? password,
  }) async {
    setState(() => _isLoading = true);
    try {
      final outcome = await attempt();
      if (!mounted) return;
      await continueSignIn(context, outcome, password: password);
    } on GoogleSignInCancelled {
      // Closed Google's account picker: nothing to say.
    } catch (e) {
      if (!mounted) return;
      SalguriToast.error(context, errorText(e));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    // The header scrolls with the form, so large system text makes the page
    // longer instead of spilling out of a fixed-height header.
    return ConfirmExit(
      texts: shellTexts(context),
      child: Scaffold(
        body: SingleChildScrollView(
          child: Column(
            children: [
              Container(
                width: double.infinity,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xFF2563EB),
                      Color(0xFF1D4ED8),
                      Color(0xFF1E40AF),
                    ],
                  ),
                ),
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(24.w, 8.h, 24.w, 64.h),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Align(
                          alignment: Alignment.centerRight,
                          child: IgnorePointer(
                            ignoring: _isLoading,
                            child: AnimatedOpacity(
                              opacity: _isLoading ? 0.5 : 1,
                              duration: const Duration(milliseconds: 150),
                              child: const LanguageButton(color: Colors.white),
                            ),
                          ),
                        ),
                        // Logo
                        Center(
                          child: Container(
                            width: 68.r,
                            height: 68.r,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(20.r),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.2),
                              ),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(20.r),
                              child: Image.asset(
                                'assets/images/icon.png',
                                width: 44.r,
                                height: 44.r,
                                fit: BoxFit.contain,
                              ),
                            ),
                          ),
                        ),
                        SizedBox(height: 14.h),
                        Center(
                          child: Text(
                            l.tr('salguri'),
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 16.sp,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 4,
                            ),
                          ),
                        ),
                        SizedBox(height: 32.h),
                        Text(
                          l.tr('welcomeBack_title'),
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 28.sp,
                            fontWeight: FontWeight.w800,
                            height: 1.15,
                            letterSpacing: -0.5,
                          ),
                        ),
                        SizedBox(height: 8.h),
                        Text(
                          l.tr('signInSubtitle'),
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.75),
                            fontSize: 13.sp,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Transform.translate(
                offset: Offset(0, -40.h),
                child: Container(
                  margin: EdgeInsets.symmetric(horizontal: 20.w),
                  padding: EdgeInsets.fromLTRB(24.w, 28.h, 24.w, 24.h),
                  decoration: BoxDecoration(
                    color: AppColors.cardBg,
                    borderRadius: BorderRadius.circular(24.r),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.black.withValues(alpha: 0.08),
                        blurRadius: 30,
                        offset: const Offset(0, 12),
                      ),
                    ],
                  ),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Why this device was signed out (signed out on all
                        // devices, suspended, deleted), until they sign in again.
                        ValueListenableBuilder<String?>(
                          valueListenable: Salguri.instance.auth.signOutNotice,
                          builder: (context, notice, _) => notice == null
                              ? const SizedBox.shrink()
                              : Padding(
                                  padding: EdgeInsets.only(bottom: 16.h),
                                  child: _SignedOutNotice(text: notice),
                                ),
                        ),
                        _FieldLabel(text: l.tr('emailAddress')),
                        SizedBox(height: 6.h),
                        _buildEmailField(),
                        SizedBox(height: 14.h),
                        _FieldLabel(text: l.tr('password')),
                        SizedBox(height: 6.h),
                        _buildPasswordField(),
                        SizedBox(height: 10.h),
                        _buildForgotPassword(),
                        SizedBox(height: 22.h),
                        _buildLoginButton(),
                        SizedBox(height: 20.h),
                        _buildOrDivider(),
                        SizedBox(height: 20.h),
                        _buildSocialButtons(),
                      ],
                    ),
                  ),
                ),
              ),
              _buildSignUpRedirect(),
              SizedBox(height: 32.h),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmailField() {
    final l = AppLocalizations.of(context);
    return TextFormField(
      controller: _emailController,
      keyboardType: TextInputType.emailAddress,
      validator: (v) {
        if (v == null || v.trim().isEmpty) return l.tr('emailRequired');
        if (!FieldChecks.isEmail(v)) return l.tr('emailInvalid');
        return null;
      },
      style: TextStyle(fontSize: 14.sp, color: AppColors.textPrimary),
      decoration: _inputDecoration(l.tr('emailHint')),
    );
  }

  Widget _buildPasswordField() {
    final l = AppLocalizations.of(context);
    return TextFormField(
      controller: _passwordController,
      obscureText: _obscurePassword,
      validator: (v) {
        if (v == null || v.isEmpty) return l.tr('passwordRequired');
        return null;
      },
      style: TextStyle(fontSize: 14.sp, color: AppColors.textPrimary),
      decoration: _inputDecoration('').copyWith(
        hintText: '\u2022' * 8,
        suffixIcon: GestureDetector(
          onTap: () => setState(() => _obscurePassword = !_obscurePassword),
          child: Padding(
            padding: EdgeInsets.only(right: 14.w),
            child: Icon(
              _obscurePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined,
              color: AppColors.textMuted,
              size: 20.r,
            ),
          ),
        ),
        suffixIconConstraints: BoxConstraints(minWidth: 36.w, minHeight: 32.h),
      ),
    );
  }

  Widget _buildForgotPassword() {
    return Align(
      alignment: Alignment.centerRight,
      child: GestureDetector(
        onTap: _isLoading
            ? null
            : () {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const ForgotPasswordScreen()),
                );
              },
        child: Text(
          AppLocalizations.of(context).tr('forgotPassword'),
          style: TextStyle(
            color: _isLoading ? AppColors.textMuted : AppColors.primary,
            fontSize: 14.sp,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _buildLoginButton() {
    return SizedBox(
      width: double.infinity,
      height: 56.h,
      child: ElevatedButton(
        onPressed: _isLoading ? null : _onLogin,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: AppColors.white,
          disabledBackgroundColor: AppColors.primary.withValues(alpha: 0.6),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16.r),
          ),
          elevation: 0,
          shadowColor: AppColors.primary.withValues(alpha: 0.3),
          textStyle: GoogleFonts.poppins(
            fontSize: 16.sp,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.5,
          ),
        ),
        child: _isLoading
            ? SizedBox(
                width: 24.w,
                height: 24.h,
                child: const CircularProgressIndicator(
                  color: AppColors.white,
                  strokeWidth: 2.5,
                ),
              )
            : Text(AppLocalizations.of(context).tr('signIn')),
      ),
    );
  }

  Widget _buildOrDivider() {
    return Row(
      children: [
        Expanded(child: Divider(color: AppColors.border)),
        Flexible(
          flex: 3,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 16.w),
            child: Text(
              AppLocalizations.of(context).tr('orContinueWith'),
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textMuted, fontSize: 13.sp),
            ),
          ),
        ),
        Expanded(child: Divider(color: AppColors.border)),
      ],
    );
  }

  Widget _buildSocialButtons() {
    final l = AppLocalizations.of(context);
    return Row(
      children: [
        Expanded(
          child: SocialSignInButton.google(
            key: const Key('google-sign-in'),
            label: l.tr('google'),
            height: 52.h,
            onPressed: _isLoading ? null : () => _signIn(Salguri.instance.auth.signInWithGoogle),
          ),
        ),
        SizedBox(width: 12.w),
        Expanded(
          child: SocialSignInButton.apple(
            key: const Key('apple-sign-in'),
            label: l.tr('apple'),
            height: 52.h,
            // Apple sign-in waits for the Apple developer account: say so instead of failing.
            onPressed: _isLoading
                ? null
                : () => AuthService.appleAvailable
                    ? _signIn(Salguri.instance.auth.signInWithApple)
                    : SalguriToast.info(context, l.tr('appleNotAvailable')),
          ),
        ),
      ],
    );
  }

  Widget _buildSignUpRedirect() {
    return Center(
      child: Text.rich(
        TextSpan(
          style: TextStyle(color: AppColors.textSecondary, fontSize: 14.sp),
          children: [
            TextSpan(text: AppLocalizations.of(context).tr('dontHaveAccount')),
            TextSpan(
              text: AppLocalizations.of(context).tr('signUp'),
              style: TextStyle(
                color: _isLoading ? AppColors.textMuted : AppColors.primary,
                fontWeight: FontWeight.w700,
              ),
              recognizer: TapGestureRecognizer()
                ..onTap = () {
                  // Not while signing in.
                  if (_isLoading) return;
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const SignUpScreen()),
                  );
                },
            ),
          ],
        ),
      ),
    );
  }

  InputDecoration _inputDecoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 14.sp),
      filled: true,
      fillColor: AppColors.surface,
      isDense: true,
      contentPadding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 11.h),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14.r),
        borderSide: BorderSide(color: AppColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14.r),
        borderSide: BorderSide(color: AppColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14.r),
        borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14.r),
        borderSide: const BorderSide(color: AppColors.error),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14.r),
        borderSide: const BorderSide(color: AppColors.error, width: 1.5),
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  final String text;
  const _FieldLabel({required this.text});

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        color: AppColors.textPrimary,
        fontSize: 12.5.sp,
        fontWeight: FontWeight.w600,
      ),
    );
  }
}

/// The reason this device was signed out, above the sign-in form.
class _SignedOutNotice extends StatelessWidget {
  const _SignedOutNotice({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    const amber = Color(0xFFD97706);
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(12.r),
      decoration: BoxDecoration(
        color: amber.withValues(alpha: 0.10),
        border: Border.all(color: amber.withValues(alpha: 0.5)),
        borderRadius: BorderRadius.circular(12.r),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline_rounded, color: amber, size: 20.r),
          SizedBox(width: 10.w),
          Expanded(child: Text(text, style: TextStyle(fontSize: 13.sp, height: 1.35))),
        ],
      ),
    );
  }
}
