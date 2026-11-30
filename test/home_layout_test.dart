// Renders the home page with a rental, a service on its way, properties,
// services and providers at phone and tablet sizes, with normal and the
// largest allowed text, in light and dark, in English and Somali, and fails
// on any layout overflow. Also checks the shortcuts and the provider order.
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salguri_core/salguri_core.dart';
import 'package:salguri/core/l10n/app_localizations.dart';
import 'package:salguri/core/l10n/material_localizations_fallback.dart';
import 'package:salguri/core/models/property.dart';
import 'package:salguri/core/models/rental.dart';
import 'package:salguri/core/models/service_category.dart';
import 'package:salguri/core/models/service_request.dart';
import 'package:salguri/core/models/vendor_marketplace.dart';
import 'package:salguri/core/theme/app_theme.dart';
import 'package:salguri/features/dashboard/dashboard_screen.dart';
import 'package:salguri/features/dashboard/home_tab.dart';

import 'layout_test.dart' show devices;

final _properties = [
  for (var i = 0; i < 3; i++)
    Property.fromJson({
      'id': 'p$i',
      'title': 'Three bedroom family villa near the market $i',
      'location': 'Hodan, Mogadishu',
      'price': '\$1,200/mo',
      'beds': 3,
      'baths': 2,
      'type': 'For Rent',
    }),
];

final _rental = Rental(
  id: 'r1',
  userId: 'u1',
  address: 'Maka Al Mukarama Road, Apartment 12B',
  location: 'Hodan',
  monthlyRent: 650,
  nextDueDate: DateTime.now().add(const Duration(days: 4)),
  isPaid: false,
);

final _request = ServiceRequest(
  id: 's1',
  userId: 'u1',
  requestNumber: 'SR-1001',
  category: 'plumbing',
  categoryName: 'Plumbing and water heaters',
  status: 'assigned',
  etaMinutes: 12,
  jobStatus: 'en_route',
  assignedAgentId: 'a1',
  createdAt: DateTime.now(),
);

final _categories = [
  for (final (id, name) in [
    ('plumbing', 'Plumbing'),
    ('electrical', 'Electrical repairs'),
    ('cleaning', 'Cleaning'),
    ('painting', 'Painting'),
    ('moving', 'Moving and transport'),
    ('ac', 'Air conditioning'),
    ('carpentry', 'Carpentry'),
    ('security', 'Security'),
    ('garden', 'Garden'),
  ])
    ServiceCategory(id: id, name: name, iconName: 'build', bgColor: const Color(0xFFDBEAFE), iconColor: const Color(0xFF1D4ED8)),
];

const _providers = [
  TopProvider(id: 'b1', name: 'Hodan Plumbing Services', rating: 4.9, reviews: 120),
  TopProvider(id: 'b2', name: 'Bright Electric', rating: 4.8, reviews: 80),
  TopProvider(id: 'b3', name: 'CleanPro', rating: 4.7, reviews: 50),
  TopProvider(id: 'b4', name: 'Mogadishu Movers', rating: 4.6, reviews: 30),
  TopProvider(id: 'b5', name: 'Xamar AC', rating: 0, reviews: 0),
];

HomeActions _actions(List<String> opened) {
  void Function() tap(String name) => () => opened.add(name);
  return HomeActions(
    search: tap('search'),
    searchFor: (q) => opened.add('searchFor:$q'),
    saved: tap('saved'),
    inbox: tap('inbox'),
    support: tap('support'),
    applications: tap('applications'),
    leases: tap('leases'),
    requests: tap('requests'),
    payRent: tap('payRent'),
    notifications: tap('notifications'),
    allProperties: tap('allProperties'),
    property: (_) => opened.add('property'),
    allServices: tap('allServices'),
    service: (c) => opened.add('service:${c.id}'),
    providers: tap('providers'),
    rentalDetails: (_) => opened.add('rentalDetails'),
    trackRequest: (_) => opened.add('track'),
  );
}

Widget _app(Size size, {bool dark = false, String lang = 'en', List<String>? opened}) => ScreenUtilInit(
      designSize: AppShell.boundedDesignSize(size),
      minTextAdapt: true,
      builder: (context, _) => MaterialApp(
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: dark ? ThemeMode.dark : ThemeMode.light,
        locale: Locale(lang),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          MaterialLocalizationsFallback(),
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          CupertinoLocalizationsFallback(),
          GlobalCupertinoLocalizations.delegate,
        ],
        builder: (context, child) => AppShell.clampTextScale(context, child!),
        home: Scaffold(
          body: HomeTab(
            firstName: 'Abdirahman',
            avatarUrl: null,
            properties: _properties,
            rental: _rental,
            requests: [_request],
            categories: _categories,
            providers: _providers,
            actions: _actions(opened ?? []),
            onRefresh: () async {},
          ),
        ),
      ),
    );

void main() {
  for (final device in devices.entries) {
    for (final textScale in [1.0, 2.0]) {
      for (final dark in [false, true]) {
        for (final lang in ['en', 'so']) {
          testWidgets('home | ${device.key} | text x$textScale | ${dark ? 'dark' : 'light'} | $lang', (tester) async {
            tester.view.physicalSize = device.value * 3;
            tester.view.devicePixelRatio = 3;
            tester.platformDispatcher.textScaleFactorTestValue = textScale;
            addTearDown(() {
              tester.view.reset();
              tester.platformDispatcher.clearTextScaleFactorTestValue();
            });
            final overflows = <String>[];
            final previous = FlutterError.onError;
            FlutterError.onError = (details) {
              final text = details.exceptionAsString();
              if (text.contains('overflowed')) {
                final where = RegExp(r'(\w+\.dart):(\d+)')
                    .allMatches(details.toString())
                    .map((m) => '${m.group(1)}:${m.group(2)}')
                    .where((w) => !w.contains('_test'))
                    .toSet()
                    .join(', ');
                overflows.add('${text.split(String.fromCharCode(10)).first} at $where');
              }
            };
            await tester.pumpWidget(_app(device.value, dark: dark, lang: lang));
            await tester.pump(const Duration(milliseconds: 300));
            // Scroll to the bottom so every section is laid out.
            await tester.drag(find.byType(CustomScrollView), const Offset(0, -3000));
            await tester.pump(const Duration(milliseconds: 300));
            FlutterError.onError = previous;
            expect(overflows, isEmpty);
          });
        }
      }
    }
  }

  testWidgets('all eight shortcuts and the section links open their pages', (tester) async {
    tester.view.physicalSize = const Size(390, 844) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final opened = <String>[];
    await tester.pumpWidget(_app(const Size(390, 844), opened: opened));
    // The shortcuts drop in from under the header (1.1 s intro): tap once they rest.
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 400));
    }
    for (final key in ['search', 'saved', 'inbox', 'support', 'homeApplications', 'homeLeases', 'homeRequests', 'homePayRent']) {
      await tester.tap(find.byKey(Key('shortcut-$key')));
    }
    await tester.tap(find.byKey(const Key('home-bell')));
    await tester.tap(find.byKey(const Key('home-search')));
    expect(opened, ['search', 'saved', 'inbox', 'support', 'applications', 'leases', 'requests', 'payRent', 'notifications', 'search']);

    opened.clear();
    await tester.scrollUntilVisible(find.byKey(const Key('service-plumbing')), 200,
        scrollable: find.descendant(of: find.byType(CustomScrollView), matching: find.byType(Scrollable)).first);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byKey(const Key('service-plumbing')));
    expect(opened, ['service:plumbing']);
    // Only the first eight services are shown; See all opens the rest.
    expect(find.byKey(const Key('service-garden')), findsNothing);
  });

  test('top providers: one per business, rated first, best first', () {
    VendorMarketplacePost post(String id, String business, String name, num rating, int reviews) => VendorMarketplacePost.fromApi({
          'id': id,
          'business_id': business,
          'business_name': name,
          'title': 'Post $id',
          'rate': 10,
          'rate_unit': 'job',
          'rating': rating,
          'review_count': reviews,
        });
    final list = topProviders([
      post('1', 'b1', 'New Shop', 0, 0),
      post('2', 'b2', 'Good Co', 4.5, 10),
      post('3', 'b2', 'Good Co', 4.5, 30),
      post('4', 'b3', 'Best Co', 4.9, 5),
      post('5', 'b4', '', 5, 99),
    ]);
    expect(list.map((p) => p.name), ['Best Co', 'Good Co', 'New Shop']);
    expect(list[1].reviews, 30);
    expect(list.first.initials, 'BC');
  });
}
