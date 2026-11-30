import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';
import 'package:salguri_core/salguri_core.dart';

import '../../core/constants/app_colors.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/models/property.dart';
import '../../core/models/rental.dart';
import '../../core/models/service_category.dart';
import '../../core/models/service_request.dart';
import '../../services/notification_center.dart';
import '../../core/widgets/warning_badge.dart';
import '../profile/my_warnings_screen.dart';

/// A provider for the "Top-rated providers" row: from the providers' posts.
class TopProvider {
  const TopProvider({required this.id, required this.name, required this.rating, required this.reviews, this.warning});

  final String id;

  /// The provider's active warning from the Salguri team, for its badge.
  final AccountWarning? warning;
  final String name;
  final double rating;
  final int reviews;

  String get initials {
    final words = name.trim().split(' ').where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return '?';
    return (words.length == 1
            ? words.first.substring(0, words.first.length.clamp(0, 2))
            : '${words[0][0]}${words[1][0]}')
        .toUpperCase();
  }
}

/// What the home page can open; the dashboard supplies each.
class HomeActions {
  const HomeActions({
    required this.search,
    required this.searchFor,
    required this.saved,
    required this.inbox,
    required this.support,
    required this.applications,
    required this.leases,
    required this.requests,
    required this.payRent,
    required this.notifications,
    required this.allProperties,
    required this.property,
    required this.allServices,
    required this.service,
    required this.providers,
    required this.rentalDetails,
    required this.trackRequest,
  });

  final VoidCallback search,
      saved,
      inbox,
      support,
      applications,
      leases,
      requests,
      notifications,
      allProperties,
      allServices,
      providers;

  /// Searching for what was typed in the slim bar's search field.
  final ValueChanged<String> searchFor;

  /// Recording a rent payment; null when there is no rental to pay for.
  final VoidCallback? payRent;
  final void Function(Property) property;
  final void Function(ServiceCategory) service;
  final void Function(Rental) rentalDetails;
  final void Function(ServiceRequest) trackRequest;
}

/// The customer's home: a greeting and search on the blue header (drawn
/// under the see-through status bar), eight shortcuts, the rental and any
/// service on its way when there are some, then recommended properties, the
/// eight most used services and top-rated providers.
///
/// When it first opens, the shortcuts card drops down from under the header
/// and the sections below rise in one after another. Once the header has
/// scrolled away, a slim bar stays at the top with the name, a search icon
/// (which opens into a search field) and the bell.
class HomeTab extends StatefulWidget {
  const HomeTab({
    super.key,
    required this.firstName,
    required this.avatarUrl,
    required this.properties,
    required this.rental,
    required this.requests,
    required this.categories,
    required this.providers,
    required this.actions,
    required this.onRefresh,
  });

  final String firstName;
  final String? avatarUrl;
  final List<Property> properties;
  final Rental? rental;
  final List<ServiceRequest> requests;
  final List<ServiceCategory> categories;
  final List<TopProvider> providers;
  final HomeActions actions;
  final Future<void> Function() onRefresh;

  static String greetingKey(DateTime now) =>
      now.hour < 12 ? 'goodMorning' : (now.hour < 17 ? 'goodAfternoon' : 'goodEvening');

  /// The eight services shown: those the team marked popular first, then the
  /// ones most providers offer.
  static List<ServiceCategory> topServices(List<ServiceCategory> all) {
    final sorted = [...all]..sort((a, b) {
        if (a.isPopular != b.isPopular) return a.isPopular ? -1 : 1;
        return b.providerCount.compareTo(a.providerCount);
      });
    return sorted.take(8).toList();
  }

  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> with SingleTickerProviderStateMixin {
  final _scroll = ScrollController();
  final _query = TextEditingController();
  final _queryFocus = FocusNode();

  /// The opening animation; it plays once, when Home first appears.
  late final _intro = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));

  bool _collapsed = false;
  bool _searching = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Signing in restored a deactivated or deletion-pending account.
      if (Salguri.isStarted && Salguri.instance.auth.takeWelcomeBack()) {
        SalguriToast.success(context, context.tr('welcomeBackActive'));
      }
      if (MediaQuery.of(context).disableAnimations) {
        _intro.value = 1;
      } else {
        _intro.forward();
      }
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    _query.dispose();
    _queryFocus.dispose();
    _intro.dispose();
    super.dispose();
  }

  void _onScroll() {
    // The slim bar takes over once the search field has scrolled under it.
    final collapsed = _scroll.offset > 120.h;
    if (collapsed != _collapsed) setState(() => _collapsed = collapsed);
  }

  void _openSearch() {
    setState(() => _searching = true);
    _queryFocus.requestFocus();
  }

  void _closeSearch() {
    _query.clear();
    _queryFocus.unfocus();
    setState(() => _searching = false);
  }

  void _submit(String text) {
    final q = text.trim();
    _closeSearch();
    if (q.isEmpty) {
      widget.actions.search();
    } else {
      widget.actions.searchFor(q);
    }
  }

  /// Section [i] fades and rises in after the shortcuts card has dropped.
  Widget _rise(int i, Widget child) {
    final start = (0.35 + i * 0.09).clamp(0.0, 0.7);
    final curve = CurvedAnimation(
        parent: _intro, curve: Interval(start, (start + 0.3).clamp(0.0, 1.0), curve: Curves.easeOutCubic));
    return FadeTransition(
      opacity: curve,
      child:
          SlideTransition(position: Tween(begin: const Offset(0, 0.08), end: Offset.zero).animate(curve), child: child),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final w = widget;
    final services = HomeTab.topServices(w.categories);
    var section = 0;
    return Stack(
      children: [
        RefreshIndicator(
          color: AppColors.primary,
          edgeOffset: MediaQuery.paddingOf(context).top,
          onRefresh: w.onRefresh,
          child: CustomScrollView(
            controller: _scroll,
            slivers: [
              SliverToBoxAdapter(
                  child: _HeaderAndShortcuts(
                      firstName: w.firstName, avatarUrl: w.avatarUrl, actions: w.actions, intro: _intro)),
              if (Salguri.isStarted)
                SliverToBoxAdapter(
                  child: ValueListenableBuilder<Account?>(
                    valueListenable: Salguri.instance.auth.account,
                    builder: (context, me, _) {
                      final warning = me?.warning;
                      if (warning == null || !warning.isActive) return const SizedBox.shrink();
                      return Padding(
                        padding: EdgeInsets.fromLTRB(16.w, 12.h, 16.w, 0),
                        child: WarningBanner(
                          warning: warning,
                          title: l.tr('warningBannerTitle'),
                          body: l.tr('warningBannerBody', {
                            'level': warning.level,
                            'date': DateFormat.yMMMd().format(warning.endsAt),
                          }),
                          onTap: () => Navigator.of(context)
                              .push(MaterialPageRoute(builder: (_) => const MyWarningsScreen())),
                        ),
                      );
                    },
                  ),
                ),
              if (w.rental != null)
                SliverToBoxAdapter(child: _rise(section++, _RentalCard(rental: w.rental!, actions: w.actions))),
              for (final r in w.requests.take(2))
                SliverToBoxAdapter(
                    child: _rise(section++, _RequestCard(request: r, onTap: () => w.actions.trackRequest(r)))),
              SliverToBoxAdapter(
                child: _rise(
                  section++,
                  Column(children: [
                    _SectionTitle(l.tr('homeRecommended'), action: l.tr('seeAll'), onAction: w.actions.allProperties),
                    _Properties(properties: w.properties, onTap: w.actions.property, onAll: w.actions.allProperties),
                  ]),
                ),
              ),
              if (services.isNotEmpty)
                SliverToBoxAdapter(
                  child: _rise(
                    section++,
                    Column(children: [
                      _SectionTitle(l.tr('homeServices'), action: l.tr('seeAll'), onAction: w.actions.allServices),
                      _Services(categories: services, onTap: w.actions.service),
                    ]),
                  ),
                ),
              if (w.providers.isNotEmpty)
                SliverToBoxAdapter(
                  child: _rise(
                    section++,
                    Column(children: [
                      _SectionTitle(l.tr('homeTopProviders'), action: l.tr('viewMore'), onAction: w.actions.providers),
                      _Providers(providers: w.providers, onTap: w.actions.providers),
                    ]),
                  ),
                ),
              SliverToBoxAdapter(child: SizedBox(height: 28.h)),
            ],
          ),
        ),
        _SlimBar(
          visible: _collapsed || _searching,
          searching: _searching,
          firstName: w.firstName,
          avatarUrl: w.avatarUrl,
          query: _query,
          focus: _queryFocus,
          onOpenSearch: _openSearch,
          onCloseSearch: _closeSearch,
          onSubmit: _submit,
          onNotifications: w.actions.notifications,
        ),
      ],
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.firstName, required this.avatarUrl, required this.radius});

  final String firstName;
  final String? avatarUrl;
  final double radius;

  @override
  Widget build(BuildContext context) => CircleAvatar(
        radius: radius,
        backgroundColor: const Color(0xFFDBEAFE),
        foregroundImage: avatarUrl == null ? null : CachedNetworkImageProvider(avatarUrl!),
        child: Text(firstName.isEmpty ? 'U' : firstName[0].toUpperCase(),
            style: TextStyle(color: const Color(0xFF1D4ED8), fontWeight: FontWeight.w700, fontSize: radius * 0.72)),
      );
}

class _Bell extends StatelessWidget {
  const _Bell({required this.onTap, required this.size, this.keyName = 'home-bell'});

  final VoidCallback onTap;
  final double size;
  final String keyName;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: NotificationCenter.instance,
        builder: (context, _) {
          final center = NotificationCenter.instance;
          return IconButton(
            key: Key(keyName),
            tooltip: context.tr('notifications'),
            onPressed: onTap,
            style: IconButton.styleFrom(
                backgroundColor: Colors.white.withValues(alpha: 0.16), fixedSize: Size.square(size)),
            icon: Badge(
              isLabelVisible: center.hasUnread,
              label: Text(center.badgeLabel),
              backgroundColor: const Color(0xFFEF4444),
              child: const Icon(Icons.notifications_outlined, color: Colors.white),
            ),
          );
        },
      );
}

/// The blue header with the shortcuts card under it. When Home first opens,
/// the card drops down from under the header (the header is drawn on top of it).
class _HeaderAndShortcuts extends StatelessWidget {
  const _HeaderAndShortcuts(
      {required this.firstName, required this.avatarUrl, required this.actions, required this.intro});

  final String firstName;
  final String? avatarUrl;
  final HomeActions actions;
  final Animation<double> intro;

  @override
  Widget build(BuildContext context) {
    final drop = CurvedAnimation(parent: intro, curve: const Interval(0.05, 0.55, curve: Curves.easeOutCubic));
    final header = _Header(firstName: firstName, avatarUrl: avatarUrl, actions: actions);
    return Stack(
      children: [
        Column(
          children: [
            // Takes the header's place in the layout; the real one is drawn on top.
            IgnorePointer(
                child: ExcludeSemantics(
                    child: Opacity(
                        opacity: 0,
                        child:
                            _Header(firstName: firstName, avatarUrl: avatarUrl, actions: actions, placeholder: true)))),
            AnimatedBuilder(
              animation: drop,
              builder: (context, child) => Transform.translate(
                offset: Offset(0, -(1 - drop.value) * 150.h),
                child: Opacity(opacity: (drop.value * 3).clamp(0.0, 1.0), child: child),
              ),
              // Rests fully below the header, with a small gap.
              child: Padding(padding: EdgeInsets.only(top: 16.h), child: _Shortcuts(actions: actions)),
            ),
          ],
        ),
        Positioned(top: 0, left: 0, right: 0, child: header),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.firstName, required this.avatarUrl, required this.actions, this.placeholder = false});

  final String firstName;
  final String? avatarUrl;
  final HomeActions actions;

  /// The invisible copy that only takes up the header's space: no keys, so
  /// finders and taps only ever meet the real one.
  final bool placeholder;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final top = MediaQuery.paddingOf(context).top;
    return Container(
      decoration: BoxDecoration(
        color: AppColors.primary,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28.r)),
      ),
      padding: EdgeInsets.fromLTRB(20.w, top + 12.h, 20.w, 22.h),
      child: Column(
        children: [
          Row(
            children: [
              _Avatar(firstName: firstName, avatarUrl: avatarUrl, radius: 22.r),
              SizedBox(width: 12.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Worked out at every build, so it follows the time of day.
                    Text(l.tr(HomeTab.greetingKey(DateTime.now())),
                        style: TextStyle(color: const Color(0xFFDBEAFE), fontSize: 13.sp, fontWeight: FontWeight.w500)),
                    Text(firstName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: Colors.white, fontSize: 18.sp, fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
              _Bell(onTap: actions.notifications, size: 44.r, keyName: placeholder ? 'home-bell-space' : 'home-bell'),
            ],
          ),
          SizedBox(height: 18.h),
          Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14.r),
            child: InkWell(
              key: placeholder ? null : const Key('home-search'),
              borderRadius: BorderRadius.circular(14.r),
              onTap: actions.search,
              child: Container(
                height: 50.h,
                padding: EdgeInsets.symmetric(horizontal: 16.w),
                child: Row(
                  children: [
                    Icon(Icons.search_rounded, color: const Color(0xFF64748B), size: 22.r),
                    SizedBox(width: 10.w),
                    Expanded(
                      child: Text(l.tr('homeSearchHint'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: const Color(0xFF64748B), fontSize: 14.sp)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The bar that stays at the top once the header has scrolled away: the
/// name, a search icon that opens into a search field, and the bell.
class _SlimBar extends StatelessWidget {
  const _SlimBar({
    required this.visible,
    required this.searching,
    required this.firstName,
    required this.avatarUrl,
    required this.query,
    required this.focus,
    required this.onOpenSearch,
    required this.onCloseSearch,
    required this.onSubmit,
    required this.onNotifications,
  });

  final bool visible;
  final bool searching;
  final String firstName;
  final String? avatarUrl;
  final TextEditingController query;
  final FocusNode focus;
  final VoidCallback onOpenSearch;
  final VoidCallback onCloseSearch;
  final ValueChanged<String> onSubmit;
  final VoidCallback onNotifications;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final top = MediaQuery.paddingOf(context).top;
    const duration = Duration(milliseconds: 280);
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: IgnorePointer(
        ignoring: !visible,
        child: AnimatedSlide(
          offset: visible ? Offset.zero : const Offset(0, -1),
          duration: duration,
          curve: Curves.easeOutCubic,
          child: Container(
            key: const Key('home-slim-bar'),
            padding: EdgeInsets.fromLTRB(16.w, top + 8.h, 12.w, 8.h),
            decoration: BoxDecoration(
              color: AppColors.primary,
              boxShadow: [
                BoxShadow(color: Colors.black.withValues(alpha: 0.18), blurRadius: 16, offset: const Offset(0, 4))
              ],
            ),
            child: SizedBox(
              height: 40.r,
              child: Row(
                children: [
                  _Avatar(firstName: firstName, avatarUrl: avatarUrl, radius: 17.r),
                  SizedBox(width: 10.w),
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: duration,
                      transitionBuilder: (child, animation) => FadeTransition(
                        opacity: animation,
                        child: SizeTransition(
                            sizeFactor: animation, axis: Axis.horizontal, axisAlignment: 1, child: child),
                      ),
                      child: searching
                          ? Container(
                              key: const ValueKey('field'),
                              height: 40.r,
                              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20.r)),
                              padding: EdgeInsets.symmetric(horizontal: 12.w),
                              child: Row(
                                children: [
                                  Icon(Icons.search_rounded, color: const Color(0xFF64748B), size: 20.r),
                                  SizedBox(width: 8.w),
                                  Expanded(
                                    child: TextField(
                                      key: const Key('home-slim-search-field'),
                                      controller: query,
                                      focusNode: focus,
                                      textInputAction: TextInputAction.search,
                                      onSubmitted: onSubmit,
                                      style: TextStyle(fontSize: 14.sp, color: const Color(0xFF0F172A)),
                                      decoration: InputDecoration(
                                        isDense: true,
                                        filled: false,
                                        border: InputBorder.none,
                                        enabledBorder: InputBorder.none,
                                        focusedBorder: InputBorder.none,
                                        contentPadding: EdgeInsets.zero,
                                        hintText: l.tr('homeSearchHint'),
                                        hintStyle: TextStyle(fontSize: 14.sp, color: const Color(0xFF64748B)),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            )
                          : Align(
                              key: const ValueKey('name'),
                              alignment: Alignment.centerLeft,
                              child: Text(l.tr('homeHi', {'name': firstName}),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(color: Colors.white, fontSize: 16.sp, fontWeight: FontWeight.w700)),
                            ),
                    ),
                  ),
                  SizedBox(width: 6.w),
                  if (searching)
                    IconButton(
                      key: const Key('home-slim-search-close'),
                      tooltip: l.tr('close'),
                      onPressed: onCloseSearch,
                      style: IconButton.styleFrom(
                          backgroundColor: Colors.white.withValues(alpha: 0.16), fixedSize: Size.square(40.r)),
                      icon: const Icon(Icons.close_rounded, color: Colors.white),
                    )
                  else ...[
                    IconButton(
                      key: const Key('home-slim-search'),
                      tooltip: l.tr('search'),
                      onPressed: onOpenSearch,
                      style: IconButton.styleFrom(
                          backgroundColor: Colors.white.withValues(alpha: 0.16), fixedSize: Size.square(40.r)),
                      icon: const Icon(Icons.search_rounded, color: Colors.white),
                    ),
                    SizedBox(width: 6.w),
                    _Bell(onTap: onNotifications, size: 40.r, keyName: 'home-slim-bell'),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Rows of four, each as tall as its content (no empty space below a row).
class _RowsOfFour extends StatelessWidget {
  const _RowsOfFour({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
        children: [
          for (var i = 0; i < children.length; i += 4) ...[
            if (i > 0) SizedBox(height: 12.h),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var j = i; j < i + 4; j++) Expanded(child: j < children.length ? children[j] : const SizedBox()),
              ],
            ),
          ],
        ],
      );
}

/// An icon on a soft tile with its name under it, for shortcuts and services.
class _IconTile extends StatelessWidget {
  const _IconTile(
      {super.key, required this.icon, required this.label, required this.fg, required this.bg, required this.onTap});

  final IconData icon;
  final String label;
  final Color fg;
  final Color bg;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final style = TextStyle(fontSize: 11.5.sp, fontWeight: FontWeight.w500, color: cs.onSurfaceVariant, height: 1.2);
    // A single long word ("Landscaping") shrinks to fit instead of breaking mid-word.
    final text = label.trim().contains(' ')
        ? Text(label, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: style)
        : FittedBox(fit: BoxFit.scaleDown, child: Text(label, maxLines: 1, style: style));
    return InkWell(
      borderRadius: BorderRadius.circular(12.r),
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 2.w, vertical: 4.h),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 48.r,
              height: 48.r,
              decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14.r)),
              child: Icon(icon, color: fg, size: 22.r),
            ),
            SizedBox(height: 6.h),
            text,
          ],
        ),
      ),
    );
  }
}

class _Shortcuts extends StatelessWidget {
  const _Shortcuts({required this.actions});

  final HomeActions actions;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final cs = Theme.of(context).colorScheme;
    final items = [
      (Icons.search_rounded, 'search', const Color(0xFF1D4ED8), const Color(0xFFDBEAFE), actions.search),
      (Icons.favorite_border_rounded, 'saved', const Color(0xFFB91C1C), const Color(0xFFFEE2E2), actions.saved),
      (Icons.chat_bubble_outline_rounded, 'inbox', const Color(0xFF4338CA), const Color(0xFFE0E7FF), actions.inbox),
      (Icons.support_agent_rounded, 'support', const Color(0xFFB45309), const Color(0xFFFEF3C7), actions.support),
      (
        Icons.assignment_outlined,
        'homeApplications',
        const Color(0xFF15803D),
        const Color(0xFFDCFCE7),
        actions.applications
      ),
      (Icons.description_outlined, 'homeLeases', const Color(0xFF0F766E), const Color(0xFFCCFBF1), actions.leases),
      (Icons.handyman_outlined, 'homeRequests', const Color(0xFF7E22CE), const Color(0xFFF3E8FF), actions.requests),
      (
        Icons.payments_outlined,
        'homePayRent',
        const Color(0xFFC2410C),
        const Color(0xFFFFEDD5),
        actions.payRent ?? actions.leases
      ),
    ];
    return Container(
      margin: EdgeInsets.symmetric(horizontal: 16.w),
      padding: EdgeInsets.fromLTRB(6.w, 14.h, 6.w, 12.h),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(20.r),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 24, offset: const Offset(0, 8))],
      ),
      child: _RowsOfFour(
        children: [
          for (final (icon, key, fg, bg, onTap) in items)
            _IconTile(key: Key('shortcut-$key'), icon: icon, label: l.tr(key), fg: fg, bg: bg, onTap: onTap),
        ],
      ),
    );
  }
}

/// The eight most used services in two rows, in the shortcuts' style: no
/// boxes, the name under each icon. See all opens the full list.
class _Services extends StatelessWidget {
  const _Services({required this.categories, required this.onTap});

  final List<ServiceCategory> categories;
  final void Function(ServiceCategory) onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.symmetric(horizontal: 22.w),
        child: _RowsOfFour(
          children: [
            for (final c in categories)
              _IconTile(
                  key: Key('service-${c.id}'),
                  icon: c.icon,
                  label: c.name,
                  fg: c.iconColor,
                  bg: c.bgColor,
                  onTap: () => onTap(c)),
          ],
        ),
      );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title, {required this.action, required this.onAction});

  final String title;
  final String action;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(20.w, 18.h, 8.w, 6.h),
        child: Row(
          children: [
            Expanded(
                child: Text(title,
                    style: TextStyle(
                        fontSize: 16.sp, fontWeight: FontWeight.w700, color: Theme.of(context).colorScheme.onSurface))),
            TextButton(
                onPressed: onAction,
                child: Text(action, style: TextStyle(fontSize: 13.sp, fontWeight: FontWeight.w600))),
          ],
        ),
      );
}

class _RentalCard extends StatelessWidget {
  const _RentalCard({required this.rental, required this.actions});

  final Rental rental;
  final HomeActions actions;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final cs = Theme.of(context).colorScheme;
    final status = rental.rentStatus;
    final (fg, bg) = switch (status) {
      'overdue' => (const Color(0xFFB91C1C), const Color(0xFFFEE2E2)),
      'paid' => (const Color(0xFF15803D), const Color(0xFFDCFCE7)),
      'waiting' => (const Color(0xFF1D4ED8), const Color(0xFFDBEAFE)),
      _ => (const Color(0xFF9A3412), const Color(0xFFFFF7ED)),
    };
    final days = rental.nextDueDate.difference(DateTime.now()).inDays;
    final statusText = switch (status) {
      'overdue' => l.tr('homeRentOverdue'),
      'paid' => l.tr('homeRentPaid'),
      'waiting' => l.tr('rentStatus_waiting'),
      _ => days <= 0 ? l.tr('homeRentDueToday') : l.tr('homeRentDueIn', {'days': days}),
    };
    return Padding(
      padding: EdgeInsets.fromLTRB(16.w, 0, 16.w, 12.h),
      child: Container(
        padding: EdgeInsets.all(16.r),
        decoration: BoxDecoration(
            color: cs.surface, borderRadius: BorderRadius.circular(18.r), border: Border.all(color: cs.outlineVariant)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.tr('homeYourRental'),
                style: TextStyle(fontSize: 12.sp, fontWeight: FontWeight.w700, color: cs.outline, letterSpacing: 0.3)),
            SizedBox(height: 8.h),
            Row(
              children: [
                Container(
                  width: 48.r,
                  height: 48.r,
                  decoration: BoxDecoration(color: const Color(0xFFE0F2FE), borderRadius: BorderRadius.circular(14.r)),
                  child: Icon(Icons.apartment_rounded, color: const Color(0xFF0369A1), size: 24.r),
                ),
                SizedBox(width: 12.w),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(rental.address,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 15.sp, fontWeight: FontWeight.w700, color: cs.onSurface)),
                      Text(l.tr('homeRentPerMonth', {'amount': rental.monthlyRent.toStringAsFixed(0)}),
                          style: TextStyle(fontSize: 12.sp, color: cs.onSurfaceVariant)),
                    ],
                  ),
                ),
              ],
            ),
            SizedBox(height: 12.h),
            Container(
              padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
              decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12.r)),
              child: Row(
                children: [
                  Icon(status == 'paid' ? Icons.check_circle_outline : Icons.schedule_rounded, color: fg, size: 18.r),
                  SizedBox(width: 8.w),
                  Expanded(
                      child:
                          Text(statusText, style: TextStyle(fontSize: 13.sp, fontWeight: FontWeight.w600, color: fg))),
                ],
              ),
            ),
            SizedBox(height: 12.h),
            Row(
              children: [
                Expanded(
                  child: FilledButton(
                    onPressed: actions.payRent,
                    style: FilledButton.styleFrom(
                        minimumSize: Size.fromHeight(44.h),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.r))),
                    child: Text(l.tr('recordPayment')),
                  ),
                ),
                SizedBox(width: 10.w),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => actions.rentalDetails(rental),
                    style: OutlinedButton.styleFrom(
                        minimumSize: Size.fromHeight(44.h),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.r))),
                    child: Text(l.tr('homeLeaseDetails')),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _RequestCard extends StatelessWidget {
  const _RequestCard({required this.request, required this.onTap});

  final ServiceRequest request;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final cs = Theme.of(context).colorScheme;
    final r = request;
    final title = switch (r.jobStatus) {
      'en_route' => l.tr('homeReqOnTheWay'),
      'arrived' || 'in_progress' => l.tr('homeReqWorking'),
      'parts_needed' || 'on_hold' => l.tr('homeReqPaused'),
      _ => r.isUnmatched
          ? l.tr('svcNoProviderTitle')
          : (r.hasAssignedAgent ? l.tr('homeReqAccepted') : l.tr('homeReqSearching')),
    };
    final eta = r.etaMinutes;
    return Padding(
      padding: EdgeInsets.fromLTRB(16.w, 0, 16.w, 12.h),
      child: Material(
        color: cs.surface,
        borderRadius: BorderRadius.circular(18.r),
        child: InkWell(
          borderRadius: BorderRadius.circular(18.r),
          onTap: onTap,
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 14.h),
            decoration:
                BoxDecoration(borderRadius: BorderRadius.circular(18.r), border: Border.all(color: cs.outlineVariant)),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 22.r,
                  backgroundColor: const Color(0xFFF3E8FF),
                  child: Icon(r.jobStatus == 'en_route' ? Icons.local_shipping_outlined : Icons.handyman_outlined,
                      color: const Color(0xFF7E22CE), size: 22.r),
                ),
                SizedBox(width: 12.w),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: TextStyle(fontSize: 14.sp, fontWeight: FontWeight.w700, color: cs.onSurface)),
                      Text(
                        [
                          r.displayTitle,
                          if (eta != null && r.jobStatus == 'en_route') l.tr('homeReqEta', {'minutes': eta})
                        ].join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12.sp, color: cs.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                Text(l.tr('homeTrack'),
                    style: TextStyle(fontSize: 13.sp, fontWeight: FontWeight.w700, color: AppColors.primary)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Properties extends StatelessWidget {
  const _Properties({required this.properties, required this.onTap, required this.onAll});

  final List<Property> properties;
  final void Function(Property) onTap;
  final VoidCallback onAll;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final cs = Theme.of(context).colorScheme;
    if (properties.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: 16.w),
        child: OutlinedButton.icon(
            onPressed: onAll, icon: const Icon(Icons.travel_explore_rounded), label: Text(l.tr('viewAllProperties'))),
      );
    }
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.3);
    return SizedBox(
      height: (150.h + 96.h * scale),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(horizontal: 16.w),
        itemCount: properties.length,
        separatorBuilder: (_, _) => SizedBox(width: 12.w),
        itemBuilder: (context, i) {
          final p = properties[i];
          final image = p.thumbnailUrl ?? (p.images.isEmpty ? null : p.images.first);
          return SizedBox(
            width: 236.w,
            child: Material(
              color: cs.surface,
              borderRadius: BorderRadius.circular(18.r),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => onTap(p),
                child: Container(
                  decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18.r), border: Border.all(color: cs.outlineVariant)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        height: 136.h,
                        width: double.infinity,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            image == null
                                ? Container(
                                    color: cs.surfaceContainerHighest,
                                    child: Icon(Icons.home_work_outlined, color: cs.outline, size: 36.r))
                                : Image(
                                    image: CachedNetworkImageProvider(image),
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) => Container(color: cs.surfaceContainerHighest),
                                  ),
                            Positioned(
                              top: 10.h,
                              left: 10.w,
                              child: Container(
                                padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 3.h),
                                decoration:
                                    BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8.r)),
                                child: Text(l.tr(p.type == 'For Sale' ? 'homeForSale' : 'homeForRent'),
                                    style: TextStyle(
                                        fontSize: 11.sp, fontWeight: FontWeight.w700, color: const Color(0xFF0F172A))),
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
                            Text(p.price,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style:
                                    TextStyle(fontSize: 15.sp, fontWeight: FontWeight.w800, color: AppColors.primary)),
                            Text(p.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 14.sp, fontWeight: FontWeight.w600, color: cs.onSurface)),
                            Text(
                              [
                                p.location,
                                if (p.beds > 0) l.tr('homeBeds', {'n': p.beds}),
                                if (p.baths > 0) l.tr('homeBaths', {'n': p.baths})
                              ].join(' · '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 12.sp, color: cs.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _Providers extends StatelessWidget {
  const _Providers({required this.providers, required this.onTap});

  final List<TopProvider> providers;
  final VoidCallback onTap;

  static const _tints = [
    (Color(0xFFDBEAFE), Color(0xFF1D4ED8)),
    (Color(0xFFDCFCE7), Color(0xFF15803D)),
    (Color(0xFFFEF3C7), Color(0xFFB45309)),
    (Color(0xFFF3E8FF), Color(0xFF7E22CE)),
    (Color(0xFFFFE4E6), Color(0xFFBE123C)),
  ];

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.3);
    return SizedBox(
      height: 64.r + 56.h * scale,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(horizontal: 16.w),
        itemCount: providers.length,
        separatorBuilder: (_, _) => SizedBox(width: 12.w),
        itemBuilder: (context, i) {
          final p = providers[i];
          final (bg, fg) = _tints[i % _tints.length];
          return InkWell(
            borderRadius: BorderRadius.circular(12.r),
            onTap: onTap,
            child: SizedBox(
              width: 78.w,
              child: Column(
                children: [
                  Container(
                    width: 64.r,
                    height: 64.r,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: bg,
                      shape: BoxShape.circle,
                      border: Border.all(color: cs.surface, width: 3),
                      boxShadow: [
                        BoxShadow(
                            color: Colors.black.withValues(alpha: 0.10), blurRadius: 8, offset: const Offset(0, 2))
                      ],
                    ),
                    child: Text(p.initials, style: TextStyle(color: fg, fontWeight: FontWeight.w700, fontSize: 19.sp)),
                  ),
                  if (p.warning?.isActive ?? false) ...[
                    SizedBox(height: 4.h),
                    AppWarningBadge(warning: p.warning, compact: true),
                  ],
                  SizedBox(height: 6.h),
                  Text(p.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12.sp, fontWeight: FontWeight.w600, color: cs.onSurface)),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.star_rounded, size: 14.r, color: const Color(0xFFD97706)),
                      Text(p.reviews == 0 ? '–' : p.rating.toStringAsFixed(1),
                          style: TextStyle(fontSize: 11.sp, color: cs.onSurfaceVariant)),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
