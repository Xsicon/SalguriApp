import '../offers/my_offers_screen.dart';
import '../rental/my_viewings_screen.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../data/account_repository.dart';
import '../invoices/my_invoices_screen.dart';
import '../property/my_properties_screen.dart';
import '../../core/utils/error_text.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_strings.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/l10n/locale_notifier.dart';
import '../../core/theme/theme_notifier.dart';
import 'package:salguri_core/salguri_core.dart';

import '../auth/login_screen.dart';
// import '../property/my_properties_screen.dart'; // Disabled – landlord feature
import '../explore/saved_items_screen.dart';
import 'edit_profile_screen.dart';
import 'delete_account_section.dart';
import 'my_warnings_screen.dart';
import 'my_payments_screen.dart';
import 'devices_screen.dart';
import '../support/support_entry.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'order_history_screen.dart';
import '../../core/widgets/shell_texts.dart';

class ProfileTab extends StatefulWidget {
  const ProfileTab({super.key});

  @override
  State<ProfileTab> createState() => _ProfileTabState();
}

class _ProfileTabState extends State<ProfileTab> {
  bool _pushNotifications = false;
  String? _avatarUrl;
  bool _uploadingAvatar = false;
  String _selectedLanguage = 'English (US)';

  static const _languages = [
    'English (US)',
    'Somali',
  ];

  @override
  void initState() {
    super.initState();
    _loadNotificationPref();
    _loadLanguagePref();
    _avatarUrl = AccountRepository.instance.me?.avatarUrl;
  }

  Future<void> _loadLanguagePref() async {
    if (mounted) setState(() => _selectedLanguage = appLanguageName);
  }

  void _showLanguagePicker() {
    final cs = Theme.of(context).colorScheme;
    final l = AppLocalizations.of(context);
    showModalBottomSheet(
      context: context,
      backgroundColor: cs.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(height: 12.h),
            Container(
              width: 40.w,
              height: 4.h,
              decoration: BoxDecoration(
                color: cs.outlineVariant,
                borderRadius: BorderRadius.circular(2.r),
              ),
            ),
            SizedBox(height: 16.h),
            Text(
              l.tr('selectLanguage'),
              style: TextStyle(
                color: cs.onSurface,
                fontSize: 17.sp,
                fontWeight: FontWeight.w700,
              ),
            ),
            SizedBox(height: 8.h),
            ..._languages.map((lang) {
              final isSelected = lang == _selectedLanguage;
              return ListTile(
                title: Text(
                  lang,
                  style: TextStyle(
                    color: cs.onSurface,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w400,
                  ),
                ),
                trailing: isSelected
                    ? const Icon(Icons.check_circle, color: AppColors.primary)
                    : null,
                onTap: () async {
                  await setAppLanguage(lang == 'Somali' ? 'so' : 'en');
                  if (!mounted || !ctx.mounted) return;
                  setState(() => _selectedLanguage = lang);
                  Navigator.of(ctx).pop();
                },
              );
            }),
            SizedBox(height: 12.h),
          ],
        ),
      ),
    );
  }

  /// Asks first: a new photo from the camera, or one from the phone.
  Future<void> _pickAndUploadAvatar() async {
    final l = AppLocalizations.of(context);
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: Text(l.tr('takePhoto')),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(l.tr('chooseFromGallery')),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: source,
      maxWidth: 512,
      maxHeight: 512,
      imageQuality: 80,
    );
    if (picked == null) return;

    setState(() => _uploadingAvatar = true);
    try {
      final bytes = await picked.readAsBytes();
      final ext = picked.name.contains('.') ? picked.name.split('.').last.toLowerCase() : 'jpg';
      // Uploaded and saved now, or kept on this phone until back online.
      await AccountRepository.instance.update(photo: bytes, photoExtension: ext);
      if (!mounted) return;
      setState(() {
        _avatarUrl = AccountRepository.instance.me?.avatarUrl;
        _uploadingAvatar = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _uploadingAvatar = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(errorText(e)), backgroundColor: const Color(0xFFEF4444)),
      );
    }
  }

  Future<void> _loadNotificationPref() async {
    final prefs = await SharedPreferences.getInstance();
    final status = await Permission.notification.status;
    setState(() {
      _pushNotifications =
          (prefs.getBool('push_notifications') ?? true) && status.isGranted;
    });
  }

  Future<void> _toggleNotifications(bool enabled) async {
    if (enabled) {
      final status = await Permission.notification.request();
      if (!status.isGranted) {
        if (!mounted) return;
        final l = AppLocalizations.of(context);
        if (status.isPermanentlyDenied) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(l.tr('notificationsBlocked')),
              action: SnackBarAction(
                label: l.tr('settings'),
                onPressed: () => openAppSettings(),
              ),
            ),
          );
        }
        return;
      }
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('push_notifications', enabled);
    if (!mounted) return;
    setState(() => _pushNotifications = enabled);
  }

  String get _userName {
    final n = AccountRepository.instance.me?.fullName?.trim();
    return n == null || n.isEmpty ? context.tr('user') : n;
  }

  String get _userEmail {
    final me = AccountRepository.instance.me;
    final email = me?.email;
    if (email != null && email.isNotEmpty) return email;
    return me?.phone ?? '';
  }

  String get _userInitials {
    final parts = _userName.split(' ');
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return _userName.isNotEmpty ? _userName[0].toUpperCase() : 'U';
  }

  Future<void> _onSignOut() async {
    if (!await confirmSignOut(context, shellTexts(context))) return;
    await Salguri.instance.auth.signOut();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Column(
        children: [
          _buildProfileHeader(),
          SizedBox(height: 24.h),
          _buildAccountSection(),
          SizedBox(height: 24.h),
          _buildPreferencesSection(),
          SizedBox(height: 24.h),
          _buildActivitySection(),
          SizedBox(height: 24.h),
          _buildSupportSection(),
          SizedBox(height: 24.h),
          _buildLogOutButton(),
          _buildVersionText(),
          SizedBox(height: 24.h),
        ],
      ),
    );
  }

  // ---------- Profile Header ----------

  Widget _buildProfileHeader() {
    final cs = Theme.of(context).colorScheme;
    final l = AppLocalizations.of(context);
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(24.w, 40.h, 24.w, 28.h),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(16.r)),
        boxShadow: [
          BoxShadow(
            color: cs.shadow.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          // Avatar
          GestureDetector(
            onTap: _uploadingAvatar ? null : _pickAndUploadAvatar,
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
                    image: _avatarUrl != null
                        ? DecorationImage(
                            image: CachedNetworkImageProvider(_avatarUrl!),
                            fit: BoxFit.cover,
                          )
                        : null,
                  ),
                  child: _avatarUrl != null
                      ? null
                      : Center(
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
                Positioned(
                  bottom: 0.h,
                  right: 0.w,
                  child: Container(
                    width: 34.w,
                    height: 34.h,
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      shape: BoxShape.circle,
                      border: Border.all(color: cs.surface, width: 2),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.primary.withValues(alpha: 0.3),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Center(
                      child: _uploadingAvatar
                          ? SizedBox(
                              width: 16.w,
                              height: 16.h,
                              child: const CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.white,
                              ),
                            )
                          : Icon(Icons.camera_alt, color: AppColors.white, size: 16.r),
                    ),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: 16.h),
          // Name
          Text(
            _userName,
            style: TextStyle(
              color: cs.onSurface,
              fontSize: 22.sp,
              fontWeight: FontWeight.w700,
            ),
          ),
          SizedBox(height: 4.h),
          // Email / Phone
          Text(
            _userEmail,
            style: TextStyle(
              color: cs.onSurfaceVariant,
              fontSize: 14.sp,
              fontWeight: FontWeight.w400,
            ),
          ),
        ],
      ),
    );
  }

  // ---------- Account Management ----------

  Widget _buildAccountSection() {
    final l = AppLocalizations.of(context);
    return _buildSection(
      title: l.tr('accountManagement'),
      children: [
        _buildNavRow(
          icon: Icons.person_outline,
          label: l.tr('personalInfo'),
          onTap: () async {
            final updated = await Navigator.of(context).push<bool>(
              MaterialPageRoute(
                builder: (_) => const EditProfileScreen(),
              ),
            );
            if (updated == true && mounted) setState(() {});
          },
        ),
        _buildDivider(),
        _buildNavRow(
          icon: Icons.credit_card_outlined,
          label: l.tr('paymentsReceipts'),
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute(
                  builder: (_) => const MyPaymentsScreen()),
            );
          },
        ),
        _buildDivider(),
        _buildNavRow(
          icon: Icons.request_quote_outlined,
          label: l.tr('myInvoices'),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MyInvoicesScreen())),
        ),
        _buildDivider(),
        _buildNavRow(
          icon: Icons.event_available_outlined,
          label: l.tr('vwTitle'),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MyViewingsScreen())),
        ),
        _buildDivider(),
        _buildNavRow(
          icon: Icons.local_offer_outlined,
          label: l.tr('myOffers'),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MyOffersScreen())),
        ),
        _buildDivider(),
        _buildNavRow(
          icon: Icons.devices_outlined,
          label: l.tr('devicesTitle'),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const DevicesScreen())),
        ),
        _buildDivider(),
        _buildNavRow(
          icon: Icons.report_gmailerrorred_outlined,
          label: l.tr('myWarnings'),
          trailing: WarningBadge(
            warning: Salguri.instance.account?.warning,
            compact: true,
            label: l.tr('warningLabel'),
          ),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MyWarningsScreen())),
        ),
        _buildDivider(),
        _buildNavRow(
          icon: Icons.pause_circle_outline,
          label: l.tr('deactivateAccount'),
          onTap: () => confirmDeactivateAccount(context),
        ),
        _buildDivider(),
        _buildNavRow(
          icon: Icons.delete_outline,
          label: l.tr('deleteAccountRow'),
          onTap: () => confirmDeleteAccount(context),
        ),
      ],
    );
  }

  // ---------- Preferences ----------

  static String _themeKey(ThemeMode mode) => switch (mode) {
        ThemeMode.light => 'themeLight',
        ThemeMode.dark => 'themeDark',
        ThemeMode.system => 'themeSystem',
      };

  /// Same as the phone, light or dark; kept on this device.
  Future<void> _chooseTheme() async {
    final l = AppLocalizations.of(context);
    final chosen = await showDialog<ThemeMode>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(l.tr('themeTitle')),
        children: [
          for (final mode in [ThemeMode.system, ThemeMode.light, ThemeMode.dark])
            ListTile(
              leading: Icon(mode == themeNotifier.value ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                  color: AppColors.primary),
              title: Text(l.tr(_themeKey(mode))),
              onTap: () => Navigator.pop(ctx, mode),
            ),
        ],
      ),
    );
    if (chosen != null) {
      await themeNotifier.set(chosen);
      if (mounted) setState(() {});
    }
  }

  Widget _buildPreferencesSection() {
    final l = AppLocalizations.of(context);
    return _buildSection(
      title: l.tr('preferences'),
      children: [
        _buildToggleRow(
          icon: Icons.notifications_outlined,
          label: l.tr('pushNotifications'),
          value: _pushNotifications,
          onChanged: _toggleNotifications,
        ),
        _buildDivider(),
        _buildNavRow(
          icon: Icons.dark_mode_outlined,
          label: l.tr('themeTitle'),
          trailing: Text(
            l.tr(_themeKey(themeNotifier.value)),
            style: TextStyle(fontSize: 13.sp, color: AppColors.textSecondary),
          ),
          onTap: _chooseTheme,
        ),
        _buildDivider(),
        _buildNavRow(
          icon: Icons.language,
          label: l.tr('language'),
          trailing: Text(
            _selectedLanguage,
            style: TextStyle(
              color: Theme.of(context).colorScheme.outline,
              fontSize: 13.sp,
              fontWeight: FontWeight.w400,
            ),
          ),
          onTap: _showLanguagePicker,
        ),
      ],
    );
  }

  // ---------- Activity ----------

  Widget _buildActivitySection() {
    final l = AppLocalizations.of(context);
    return _buildSection(
      title: l.tr('activity'),
      children: [
        _buildNavRow(
          icon: Icons.home_work_outlined,
          label: l.tr('myProperties'),
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const MyPropertiesScreen()),
            );
          },
        ),
        _buildDivider(),
        _buildNavRow(
          icon: Icons.history,
          label: l.tr('orderHistory'),
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute(
                  builder: (_) => const OrderHistoryScreen()),
            );
          },
        ),
        _buildDivider(),
        _buildNavRow(
          icon: Icons.bookmark_outline,
          label: l.tr('savedItems'),
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const SavedItemsScreen()),
            );
          },
        ),
      ],
    );
  }

  // ---------- Support ----------

  Widget _buildSupportSection() {
    final l = AppLocalizations.of(context);
    return _buildSection(
      title: l.tr('supportSection'),
      children: [
        _buildNavRow(
          icon: Icons.support_agent_outlined,
          label: l.tr('helpCenter'),
          onTap: () => openSupportCenter(context),
        ),
        _buildDivider(),
        _buildNavRow(
          icon: Icons.description_outlined,
          label: l.tr('termsAndConditions'),
          onTap: WebsitePages.terms,
        ),
        _buildDivider(),
        _buildNavRow(
          icon: Icons.privacy_tip_outlined,
          label: l.tr('privacyPolicy'),
          onTap: WebsitePages.privacy,
        ),
        _buildDivider(),
        _buildNavRow(
          icon: Icons.info_outline,
          label: l.tr('appInfo'),
          onTap: _showAppInfo,
        ),
      ],
    );
  }

  /// The app's name, version and build, with a link to the website.
  Future<void> _showAppInfo() async {
    final l = AppLocalizations.of(context);
    final info = await PackageInfo.fromPlatform();
    if (!mounted) return;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(20.w, 0, 20.w, 16.h),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(16.r),
                child: Image.asset('assets/images/icon.png', width: 64.r, height: 64.r),
              ),
              SizedBox(height: 10.h),
              Text('Salguri', style: TextStyle(fontSize: 18.sp, fontWeight: FontWeight.w800)),
              SizedBox(height: 4.h),
              Text(l.tr('appVersionBuild', {'version': info.version, 'build': info.buildNumber}),
                  style: TextStyle(fontSize: 13.sp, color: Theme.of(ctx).colorScheme.outline)),
              SizedBox(height: 14.h),
              ListTile(leading: const Icon(Icons.public), title: const Text('salguri.com'), onTap: () => WebsitePages.open('/')),
              SizedBox(height: 6.h),
              Text(l.tr('appCopyright', {'year': DateTime.now().year}), style: TextStyle(fontSize: 11.sp, color: Theme.of(ctx).colorScheme.outline)),
            ],
          ),
        ),
      ),
    );
  }

  // ---------- Log Out ----------

  Widget _buildLogOutButton() {
    final cs = Theme.of(context).colorScheme;
    final l = AppLocalizations.of(context);
    return Column(
      children: [
        Padding(
      padding: EdgeInsets.symmetric(horizontal: 16.w),
      child: SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: _onSignOut,
          icon: Icon(Icons.logout, size: 20.r),
          label: Text(l.tr('logOut')),
          style: OutlinedButton.styleFrom(
            foregroundColor: const Color(0xFFEF4444),
            side: const BorderSide(color: Color(0xFFFEE2E2)),
            backgroundColor: cs.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12.r),
            ),
            padding: EdgeInsets.symmetric(vertical: 16.h),
            textStyle: GoogleFonts.poppins(
              fontSize: 15.sp,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
        ),
      ],
    );
  }

  // ---------- Version ----------

  Widget _buildVersionText() {
    final l = AppLocalizations.of(context);
    return Padding(
      padding: EdgeInsets.only(top: 20.h),
      child: Text(
        '${l.tr('versionLabel').toUpperCase()} ${AppStrings.version.toUpperCase()}',
        style: TextStyle(
          color: Theme.of(context).colorScheme.outline,
          fontSize: 10.sp,
          fontWeight: FontWeight.w500,
          letterSpacing: 2,
        ),
      ),
    );
  }

  // ---------- Shared Builders ----------

  Widget _buildSection({
    required String title,
    required List<Widget> children,
  }) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 16.w),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.only(left: 4.w, bottom: 10.h),
            child: Text(
              title,
              style: TextStyle(
                color: cs.outline,
                fontSize: 11.sp,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.5,
              ),
            ),
          ),
          Container(
            decoration: BoxDecoration(
              color: cs.surface,
              borderRadius: BorderRadius.circular(12.r),
              boxShadow: [
                BoxShadow(
                  color: cs.shadow.withValues(alpha: 0.04),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(children: children),
          ),
        ],
      ),
    );
  }

  Widget _buildNavRow({
    required IconData icon,
    required String label,
    Widget? trailing,
    required VoidCallback onTap,
  }) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12.r),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 15.h),
        child: Row(
          children: [
            Icon(icon, color: AppColors.primary, size: 22.r),
            SizedBox(width: 14.w),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  color: cs.onSurface,
                  fontSize: 14.sp,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            if (trailing != null) ...[
              trailing,
              SizedBox(width: 4.w),
            ],
            Icon(
              Icons.chevron_right,
              color: cs.outline,
              size: 22.r,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildToggleRow({
    required IconData icon,
    required String label,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 11.h),
      child: Row(
        children: [
          Icon(icon, color: AppColors.primary, size: 22.r),
          SizedBox(width: 14.w),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: cs.onSurface,
                fontSize: 14.sp,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Switch(
            value: value,
            onChanged: onChanged,
            activeThumbColor: AppColors.white,
            activeTrackColor: AppColors.primary,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ],
      ),
    );
  }

  Widget _buildDivider() {
    return Divider(
      height: 1,
      indent: 52.w,
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
    );
  }
}
