import 'package:flutter/services.dart';

import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../core/nav/bottom_nav_bar.dart';
import '../../core/models/property.dart';
import '../../core/models/rental.dart';
import '../../data/payments_repository.dart';
import '../../core/models/service_category.dart';
import '../../core/models/service_request.dart';
import '../../core/models/vendor_marketplace.dart';
import 'package:salguri_core/salguri_core.dart';

import '../../data/listings_repository.dart';
import '../../data/services_repository.dart';
import '../../main.dart';
import '../profile/profile_tab.dart';
import '../property/properties_screen.dart';
import '../property/property_details_screen.dart';
import '../property/property_filter_screen.dart';
import '../rental/my_applications_screen.dart';
import '../rental/my_leases_screen.dart';
import '../rental/my_rental_screen.dart';
import '../inbox/inbox_screen.dart';
import '../services/service_request_screen.dart';
import '../services/service_tracking_screen.dart';
import '../services/job_marketplace_screen.dart';
import '../services/my_service_requests_screen.dart';
import '../explore/explore_hub_screen.dart';
import '../explore/saved_items_screen.dart';
import '../notifications/notifications_screen.dart';
import '../rental/pay_rent_screen.dart';
import '../../core/widgets/shell_texts.dart';
import '../support/support_entry.dart';
import 'home_tab.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> with RouteAware {
  int _currentNavIndex = 0;

  // Data from Salguri schema
  List<Property> _properties = [];
  Rental? _activeRental;
  List<ServiceRequest> _serviceRequests = [];
  List<ServiceCategory> _categories = [];
  List<TopProvider> _providers = [];

  /// Set after the first load: later refreshes keep the page on screen
  /// (so its opening animation plays only once).
  bool _loadedOnce = false;

  /// What was typed into the home page's search, for the Search tab.
  final _searchQuery = ValueNotifier('');

  String get _userName {
    final name = Salguri.instance.account?.fullName;
    return (name == null || name.isEmpty) ? 'User' : name;
  }

  String get _firstName {
    final parts = _userName.split(' ');
    return parts.first;
  }

  String? get _avatarUrl => Salguri.instance.account?.avatarUrl;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    routeObserver.subscribe(this, ModalRoute.of(context)!);
  }

  @override
  void dispose() {
    routeObserver.unsubscribe(this);
    _searchQuery.dispose();
    super.dispose();
  }

  @override
  void didPopNext() {
    // A route was popped back to this screen — reload data
    _loadData();
  }

  Future<void> _loadData() async {
    if (!mounted) return;
    try {
      final properties = (await ListingsRepository.instance.search(
        const ListingFilter(),
        3,
      ))
          .value;
      final categories = await ServicesRepository.instance.categories().catchError((_) => <ServiceCategory>[]);
      final rentalResult = await PaymentsRepository.instance.activeRental().catchError((_) => null);
      final serviceRequests = await ServicesRepository.instance.activeRequests().catchError((_) => <ServiceRequest>[]);
      final posts = await ServicesRepository.instance.servicePosts().catchError((_) => <VendorMarketplacePost>[]);
      final categoryMap = {for (final c in categories) c.id: c.name};
      final requests = serviceRequests.map((req) {
        final name = categoryMap[req.category];
        return name != null ? req.copyWith(categoryName: name) : req;
      }).toList();

      final rental = rentalResult;

      if (!mounted) return;
      setState(() {
        _properties = properties;
        _activeRental = rental;
        _serviceRequests = requests;
        _categories = categories;
        _providers = topProviders(posts);
        _loadedOnce = true;
      });
    } catch (e) {
      debugPrint('Error loading dashboard data: $e');
      _loadedOnce = true;
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    // Home is the first screen once signed in: Back asks before closing the app.
    return ConfirmExit(
      texts: shellTexts(context),
      onBack: () {
        if (_currentNavIndex == 0) return false;
        setState(() => _currentNavIndex = 0);
        return true;
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: _currentNavIndex == 0
            ? SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent)
            : (Theme.of(context).brightness == Brightness.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
                .copyWith(statusBarColor: Colors.transparent),
        child: Scaffold(
          backgroundColor: cs.surface,
          body: SafeArea(
            // The home page draws its blue header under the see-through status bar.
            top: _currentNavIndex != 0,
            child: IndexedStack(
              index: _currentNavIndex,
              children: [
                _buildHomeTab(),
                PropertyFilterScreen(query: _searchQuery),
                const ExploreHubScreen(),
                InboxScreen(onBack: () => setState(() => _currentNavIndex = 0)),
                const ProfileTab(),
              ],
            ),
          ),
          bottomNavigationBar: _buildBottomNav(),
        ),
      ),
    );
  }

  // ---------- Home Tab ----------

  Future<T?> _open<T>(Widget screen) => Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => screen));

  Future<void> _payRent(Rental rental) async {
    final recorded = await _open<bool>(PayRentScreen(rental: rental));
    if (recorded == true && mounted) await _loadData();
  }

  Widget _buildHomeTab() {
    if (!_loadedOnce) {
      return const Center(child: CircularProgressIndicator(color: AppColors.primary));
    }
    final rental = _activeRental;
    return HomeTab(
      firstName: _firstName,
      avatarUrl: _avatarUrl,
      properties: _properties,
      rental: rental,
      requests: _serviceRequests,
      categories: _categories,
      providers: _providers,
      onRefresh: _loadData,
      actions: HomeActions(
        search: () => setState(() => _currentNavIndex = 1),
        searchFor: (q) {
          _searchQuery.value = q;
          setState(() => _currentNavIndex = 1);
        },
        saved: () => _open(const SavedItemsScreen()),
        inbox: () => setState(() => _currentNavIndex = 3),
        support: () => openSupportCenter(context),
        applications: () => _open(const MyApplicationsScreen()),
        leases: () => _open(const MyLeasesScreen()),
        requests: () => _open(const MyServiceRequestsScreen()),
        payRent: rental == null ? null : () => _payRent(rental),
        notifications: () => _open(const NotificationsScreen()),
        allProperties: () => _open(const PropertiesScreen()),
        property: (p) => _open(PropertyDetailsScreen(property: p)),
        allServices: () => _open(ServiceRequestScreen(rental: _activeRental)),
        service: (c) => _open(ServiceRequestScreen(rental: _activeRental, initialCategoryId: c.id)),
        providers: () => _open(const JobMarketplaceScreen()),
        rentalDetails: (r) => _open(MyRentalScreen(rental: r)),
        trackRequest: (req) async {
          final cancelled = await _open<bool>(ServiceTrackingScreen(request: req));
          if (cancelled == true && mounted) _loadData();
        },
      ),
    );
  }

  Widget _buildBottomNav() {
    return BottomNavBar(
      currentIndex: _currentNavIndex,
      onTap: (i) {
        setState(() => _currentNavIndex = i);
        if (i == 0) _loadData();
      },
    );
  }
}

/// The best-rated providers from their service posts: one entry per business,
/// rated ones first (highest rating, then most reviews), at most ten.
List<TopProvider> topProviders(List<VendorMarketplacePost> posts) {
  final best = <String, VendorMarketplacePost>{};
  for (final p in posts) {
    final seen = best[p.businessUserId];
    if (seen == null || p.reviewCount > seen.reviewCount) best[p.businessUserId] = p;
  }
  final list = best.values
      .where((p) => p.companyName.trim().isNotEmpty)
      .map((p) =>
          TopProvider(
              id: p.businessUserId,
              name: p.companyName,
              rating: p.rating.toDouble(),
              reviews: p.reviewCount,
              warning: p.businessWarning))
      .toList()
    ..sort((a, b) {
      final byRated = (b.reviews > 0 ? 1 : 0).compareTo(a.reviews > 0 ? 1 : 0);
      if (byRated != 0) return byRated;
      final byRating = b.rating.compareTo(a.rating);
      return byRating != 0 ? byRating : b.reviews.compareTo(a.reviews);
    });
  return list.take(10).toList();
}
