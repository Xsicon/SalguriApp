import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';
import 'package:salguri_core/salguri_core.dart';

import '../../core/constants/app_colors.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/utils/error_text.dart';

/// The phones, tablets and computers signed in to the account: which one
/// this is, when each was last used, and signing any other one out (it
/// stops getting notifications and must sign in again).
class DevicesScreen extends StatefulWidget {
  const DevicesScreen({super.key});

  @override
  State<DevicesScreen> createState() => _DevicesScreenState();
}

class _DevicesScreenState extends State<DevicesScreen> {
  List<Map<String, dynamic>>? _devices;
  String? _error;
  final Set<String> _busy = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final result = await Salguri.instance.api.get('/me/devices');
      final list = result is List ? result : (result as Map<String, dynamic>)['items'] as List;
      if (!mounted) return;
      setState(() {
        _devices = [
          for (final d in list)
            if ((d as Map<String, dynamic>)['current'] == true || d['status'] == 'active') d,
        ]..sort((a, b) => (b['current'] == true ? 1 : 0).compareTo(a['current'] == true ? 1 : 0));
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    }
  }

  Future<void> _signOut(Map<String, dynamic> device) async {
    final l = AppLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.tr('deviceSignOutTitle')),
        content: Text(l.tr('deviceSignOutBody', {'device': _name(device, l)})),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l.tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(l.tr('deviceSignOut'))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final id = device['device_id'] as String;
    setState(() => _busy.add(id));
    try {
      await Salguri.instance.api.delete('/me/devices/$id');
      if (mounted) SalguriToast.success(context, l.tr('deviceSignedOut'));
      await _load();
    } catch (e) {
      if (mounted) SalguriToast.error(context, errorText(e));
    } finally {
      if (mounted) setState(() => _busy.remove(id));
    }
  }

  static String _name(Map<String, dynamic> d, AppLocalizations l) {
    final model = (d['model'] as String?)?.trim();
    final platform = switch (d['platform']) {
      'android' => 'Android',
      'ios' => 'iPhone',
      'web' => 'Web',
      'windows' => 'Windows',
      'macos' => 'Mac',
      final String other => other,
      _ => '',
    };
    // One account can be signed in to both apps on the same phone: say which.
    final app = switch (d['app']) {
      'customer' => l.tr('deviceAppCustomer'),
      'business' => l.tr('deviceAppBusiness'),
      _ => '',
    };
    return [if (model != null && model.isNotEmpty) model, if (platform.isNotEmpty) platform, if (app.isNotEmpty) app].join(' · ');
  }

  static IconData _icon(String? platform) => switch (platform) {
        'android' || 'ios' => Icons.smartphone_rounded,
        'web' => Icons.public_rounded,
        _ => Icons.computer_rounded,
      };

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final cs = Theme.of(context).colorScheme;
    final devices = _devices;
    return Scaffold(
      appBar: AppBar(title: Text(l.tr('devicesTitle'))),
      body: SafeArea(
        child: _error != null && devices == null
            ? Center(child: Padding(padding: EdgeInsets.all(24.r), child: Text(_error!, textAlign: TextAlign.center)))
            : devices == null
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ListView(
                      padding: EdgeInsets.all(16.r),
                      children: [
                        Text(l.tr('devicesIntro'), style: TextStyle(fontSize: 13.sp, color: cs.onSurfaceVariant, height: 1.4)),
                        SizedBox(height: 14.h),
                        for (final d in devices) ...[
                          Container(
                            padding: EdgeInsets.all(14.r),
                            decoration: BoxDecoration(
                              color: cs.surface,
                              borderRadius: BorderRadius.circular(14.r),
                              border: Border.all(color: d['current'] == true ? AppColors.primary : cs.outlineVariant),
                            ),
                            child: Row(
                              children: [
                                Icon(_icon(d['platform'] as String?), color: AppColors.primary, size: 28.r),
                                SizedBox(width: 12.w),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(_name(d, l), style: TextStyle(fontSize: 14.sp, fontWeight: FontWeight.w700, color: cs.onSurface)),
                                      SizedBox(height: 2.h),
                                      Text(
                                        d['current'] == true
                                            ? l.tr('deviceThis')
                                            : l.tr('deviceLastUsed', {
                                                'date': DateFormat.yMMMd().add_jm().format(
                                                    DateTime.tryParse(d['last_seen_at'] as String? ?? '')?.toLocal() ?? DateTime.now()),
                                              }),
                                        style: TextStyle(fontSize: 12.sp, color: d['current'] == true ? AppColors.primary : cs.outline),
                                      ),
                                    ],
                                  ),
                                ),
                                if (d['current'] != true)
                                  _busy.contains(d['device_id'])
                                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                                      : TextButton(
                                          onPressed: () => _signOut(d),
                                          style: TextButton.styleFrom(foregroundColor: AppColors.error),
                                          child: Text(l.tr('deviceSignOut')),
                                        ),
                              ],
                            ),
                          ),
                          SizedBox(height: 10.h),
                        ],
                      ],
                    ),
                  ),
      ),
    );
  }
}
