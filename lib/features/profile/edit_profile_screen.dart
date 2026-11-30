import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../data/account_repository.dart';
import '../../core/utils/error_text.dart';
import 'package:salguri_core/salguri_core.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import '../../core/constants/app_colors.dart';
import '../../core/l10n/app_localizations.dart';

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _fullNameCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _emailCtrl;

  final Set<String> _selectedPropertyTypes = {};

  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final me = AccountRepository.instance.me;
    _fullNameCtrl = TextEditingController(text: me?.fullName ?? '');
    _phoneCtrl = TextEditingController(text: me?.phone ?? '');
    // The sign-in email: shown, not changed here.
    _emailCtrl = TextEditingController(text: me?.email ?? '');
    AccountRepository.instance.propertyTypes().then((types) {
      if (mounted) setState(() => _selectedPropertyTypes.addAll(types));
    });
  }

  @override
  void dispose() {
    _fullNameCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    super.dispose();
  }

  String get _userInitials {
    final name = _fullNameCtrl.text.trim();
    if (name.isEmpty) return 'U';
    final parts = name.split(' ');
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return name[0].toUpperCase();
  }

  /// A new email: a code goes to it, and the email changes once the code
  /// is typed here (the old address is told).
  Future<void> _changeEmail() async {
    final l = AppLocalizations.of(context);
    final emailCtrl = TextEditingController();
    final email = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(l.tr('changeEmail')),
          content: TextField(
            controller: emailCtrl,
            autofocus: true,
            keyboardType: TextInputType.emailAddress,
            onChanged: (_) => setLocal(() {}),
            decoration: InputDecoration(labelText: l.tr('newEmail'), border: const OutlineInputBorder()),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l.tr('cancel'))),
            FilledButton(
              onPressed: FieldChecks.isEmail(emailCtrl.text) ? () => Navigator.pop(ctx, emailCtrl.text.trim()) : null,
              child: Text(l.tr('sendCode')),
            ),
          ],
        ),
      ),
    );
    if (email == null || !mounted) return;
    try {
      await Salguri.instance.api.post('/me/email-change', body: {'email': email});
    } catch (e) {
      if (mounted) SalguriToast.error(context, errorText(e));
      return;
    }
    if (!mounted) return;
    final codeCtrl = TextEditingController();
    var busy = false;
    final changed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          Future<void> confirm() async {
            if (codeCtrl.text.length < 6 || busy) return;
            setLocal(() => busy = true);
            try {
              await Salguri.instance.api.post('/me/email-change/confirm', body: {'code': codeCtrl.text});
              if (ctx.mounted) Navigator.pop(ctx, true);
            } catch (e) {
              codeCtrl.clear();
              if (ctx.mounted) SalguriToast.error(ctx, errorText(e));
              setLocal(() => busy = false);
            }
          }

          return AlertDialog(
            title: Text(l.tr('verifyCode')),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(l.tr('codeSentTo', {'email': email}), textAlign: TextAlign.center),
                SizedBox(height: 16.h),
                CodeInput(controller: codeCtrl, boxSize: 36, onCompleted: (_) => confirm()),
              ],
            ),
            actions: [
              TextButton(onPressed: busy ? null : () => Navigator.pop(ctx, false), child: Text(l.tr('cancel'))),
              FilledButton(onPressed: busy ? null : confirm, child: Text(l.tr('confirm'))),
            ],
          );
        },
      ),
    );
    if (changed != true || !mounted) return;
    await Salguri.instance.auth.refreshAccount();
    if (!mounted) return;
    setState(() => _emailCtrl.text = Salguri.instance.account?.email ?? email);
    SalguriToast.success(context, l.tr('emailChanged'));
  }

  Future<void> _onSave() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSaving = true);
    final l = AppLocalizations.of(context);
    try {
      await AccountRepository.instance.setPropertyTypes(_selectedPropertyTypes);
      // Sent now, or kept on this phone and sent once back online.
      final phone = _phoneCtrl.text.trim();
      await AccountRepository.instance.update(fullName: _fullNameCtrl.text, phone: phone.isEmpty ? null : phone);

      if (!mounted) return;
      SalguriToast.success(context, l.tr('profileUpdated'));
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      SalguriToast.error(context, errorText(e));
      if (e is ApiError && e.isQueued) Navigator.of(context).pop(true);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l = AppLocalizations.of(context);
    return Scaffold(
      backgroundColor: cs.surfaceContainerLowest,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          l.tr('editProfile'),
          style: TextStyle(
            color: cs.onSurface,
            fontSize: 18.sp,
            fontWeight: FontWeight.w700,
          ),
        ),
        centerTitle: true,
        backgroundColor: cs.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        child: Column(
          children: [
            SizedBox(height: 24.h),
            _buildAvatarSection(cs),
            SizedBox(height: 32.h),
            Form(
              key: _formKey,
              child: Column(
                children: [
                  _buildPersonalInfoSection(cs, l),
                  SizedBox(height: 24.h),
                  _buildPreferencesSection(cs, l),
                ],
              ),
            ),
            SizedBox(height: 32.h),
            _buildSaveButton(l),
            SizedBox(height: 32.h),
          ],
        ),
      ),
    );
  }

  // ---------- Avatar ----------

  Widget _buildAvatarSection(ColorScheme cs) {
    return Center(
      child: GestureDetector(
        child: Stack(
          children: [
            Container(
              width: 100.w,
              height: 100.h,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.accentSoft,
                border: Border.all(
                  color: AppColors.primary.withValues(alpha: 0.1),
                  width: 4,
                ),
              ),
              child: Center(
                child: Text(
                  _userInitials,
                  style: TextStyle(
                    color: const Color(0xFFF59E0B),
                    fontSize: 36.sp,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------- Personal Information ----------

  Widget _buildPersonalInfoSection(ColorScheme cs, AppLocalizations l) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 16.w),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionTitle(cs, l.tr('personalInformation')),
          SizedBox(height: 12.h),
          _buildLabel(cs, l.tr('fullName')),
          SizedBox(height: 8.h),
          TextFormField(
            controller: _fullNameCtrl,
            style: TextStyle(fontSize: 16.sp, color: cs.onSurface),
            validator: (v) =>
                (v == null || v.trim().isEmpty) ? context.tr('Name is required') : null,
            decoration: _inputDecoration(l.tr('enterFullName')),
          ),
          SizedBox(height: 16.h),
          _buildLabel(cs, l.tr('phoneNumber')),
          SizedBox(height: 8.h),
          PhoneField(
            controller: _phoneCtrl,
            decoration: _inputDecoration(''),
            validator: (v) => v == 'invalid' ? l.tr('phoneInvalid') : null,
          ),
          SizedBox(height: 16.h),
          _buildLabel(cs, l.tr('emailAddress')),
          SizedBox(height: 8.h),
          TextFormField(
            controller: _emailCtrl,
            readOnly: true,
            keyboardType: TextInputType.emailAddress,
            style: TextStyle(fontSize: 16.sp, color: cs.onSurfaceVariant),
            decoration: _inputDecoration(l.tr('enterEmail')).copyWith(
              suffixIcon: TextButton(
                key: const Key('change-email'),
                onPressed: _changeEmail,
                child: Text(l.tr('changeEmail')),
              ),
            ),
          ),
          SizedBox(height: 6.h),
          Text(l.tr('changeEmailHint'), style: TextStyle(fontSize: 12.sp, color: cs.outline)),
        ],
      ),
    );
  }

  // ---------- Preferences ----------

  Widget _buildPreferencesSection(ColorScheme cs, AppLocalizations l) {
    final propertyTypes = [
      l.tr('villa'),
      l.tr('commercial'),
      l.tr('services'),
    ];
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 16.w),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionTitle(cs, l.tr('preferences')),
          SizedBox(height: 12.h),
          // Property type chips
          _buildLabel(cs, l.tr('propertyTypePreferences')),
          SizedBox(height: 10.h),
          Wrap(
            spacing: 10.w,
            runSpacing: 10.h,
            children: propertyTypes.map((type) {
              final selected = _selectedPropertyTypes.contains(type);
              return ChoiceChip(
                label: Text(type),
                selected: selected,
                onSelected: (v) {
                  setState(() {
                    if (v) {
                      _selectedPropertyTypes.add(type);
                    } else {
                      _selectedPropertyTypes.remove(type);
                    }
                  });
                },
                selectedColor: AppColors.primary.withValues(alpha: 0.15),
                backgroundColor: cs.surface,
                labelStyle: TextStyle(
                  color: selected ? AppColors.primary : cs.onSurface,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  fontSize: 14.sp,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20.r),
                  side: BorderSide(
                    color: selected ? AppColors.primary : cs.outlineVariant,
                  ),
                ),
                showCheckmark: false,
              );
            }).toList(),
          ),
          SizedBox(height: 20.h),
          // Toggles card
        ],
      ),
    );
  }

  // ---------- Save Button ----------

  Widget _buildSaveButton(AppLocalizations l) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 16.w),
      child: SizedBox(
        width: double.infinity,
        height: 56.h,
        child: ElevatedButton(
          onPressed: _isSaving ? null : _onSave,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: AppColors.white,
            disabledBackgroundColor: AppColors.primary.withValues(alpha: 0.6),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12.r),
            ),
            elevation: 4,
            shadowColor: AppColors.primary.withValues(alpha: 0.3),
            textStyle: GoogleFonts.poppins(
              fontSize: 16.sp,
              fontWeight: FontWeight.w700,
              letterSpacing: 1,
            ),
          ),
          child: _isSaving
              ? SizedBox(
                  width: 24.w,
                  height: 24.h,
                  child: const CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: AppColors.white,
                  ),
                )
              : Text(l.tr('saveChanges')),
        ),
      ),
    );
  }

  // ---------- Shared Helpers ----------

  Widget _buildSectionTitle(ColorScheme cs, String title) {
    return Padding(
      padding: EdgeInsets.only(left: 4.w),
      child: Text(
        title,
        style: TextStyle(
          color: cs.outline,
          fontSize: 11.sp,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.5,
        ),
      ),
    );
  }

  Widget _buildLabel(ColorScheme cs, String text) {
    return Text(
      text,
      style: TextStyle(
        color: cs.onSurface,
        fontSize: 13.sp,
        fontWeight: FontWeight.w600,
      ),
    );
  }

  InputDecoration _inputDecoration(String hint) {
    final cs = Theme.of(context).colorScheme;
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(
        color: cs.outline,
        fontSize: 16.sp,
        fontWeight: FontWeight.w400,
      ),
      filled: true,
      fillColor: cs.surface,
      contentPadding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 16.h),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12.r),
        borderSide: BorderSide(color: cs.outlineVariant),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12.r),
        borderSide: BorderSide(color: cs.outlineVariant),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12.r),
        borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12.r),
        borderSide: const BorderSide(color: Color(0xFFEF4444)),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12.r),
        borderSide: const BorderSide(color: Color(0xFFEF4444), width: 1.5),
      ),
    );
  }
}
