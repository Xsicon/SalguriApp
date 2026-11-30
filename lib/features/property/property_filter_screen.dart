import 'package:cached_network_image/cached_network_image.dart';
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import '../../core/constants/app_colors.dart';
import '../../core/models/property.dart';
import '../../data/listings_repository.dart';
import 'property_details_screen.dart';
import 'package:salguri/core/l10n/app_localizations.dart';

class PropertyFilterScreen extends StatefulWidget {
  const PropertyFilterScreen({super.key, this.query});

  /// Text typed into the home page's search: it fills this screen's search box.
  final ValueListenable<String>? query;

  @override
  State<PropertyFilterScreen> createState() => _PropertyFilterScreenState();
}

class _PropertyFilterScreenState extends State<PropertyFilterScreen> {
  final _searchController = TextEditingController();
  Timer? _debounce;

  // Location
  List<String> _districts = const [];
  final Set<String> _selectedDistricts = {};

  // Property type
  String _selectedType = 'Any';

  // Price range
  RangeValues _priceRange = const RangeValues(0, 10000);

  // Bedrooms & Bathrooms
  String _selectedBedrooms = 'Any';
  String _selectedBathrooms = 'Any';

  // Size
  RangeValues _sizeRange = const RangeValues(0, 1000);

  // Amenities
  final Map<String, bool> _amenities = {
    '24/7 Security': false,
    'Backup Generator': false,
    'WiFi Included': false,
    'Parking Space': false,
    'Air Conditioning': false,
    'Water Tank': false,
  };

  // Results
  List<Property> _filteredProperties = [];
  int _resultCount = 0;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _searchController.addListener(_onSearchChanged);
    widget.query?.addListener(_takeQuery);
    _fetchFilteredCount();
    _loadDistricts();
  }

  /// The areas that have listings right now, so every choice finds something.
  Future<void> _loadDistricts() async {
    try {
      final found = await ListingsRepository.instance.search(const ListingFilter(), 100);
      final names = {
        for (final p in found.value)
          if (p.location.contains(',')) p.location.split(',').first.trim(),
      }..remove('');
      if (mounted) setState(() => _districts = names.toList()..sort());
    } catch (e) {
      debugPrint('Could not load areas: $e');
    }
  }

  void _takeQuery() => _searchController.text = widget.query!.value;

  @override
  void dispose() {
    _searchController.removeListener(_onSearchChanged);
    widget.query?.removeListener(_takeQuery);
    _searchController.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  void _onSearchChanged() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), _fetchFilteredCount);
  }

  void _onFilterChanged() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), _fetchFilteredCount);
  }

  int? _parseBedsBaths(String value) {
    if (value == 'Any') return null;
    if (value.endsWith('+')) return int.tryParse(value.replaceAll('+', ''));
    return int.tryParse(value);
  }

  Future<void> _fetchFilteredCount() async {
    setState(() => _isLoading = true);
    try {
      final selectedAmenities = _amenities.entries
          .where((e) => e.value)
          .map((e) => e.key)
          .toList();

      // The search runs on the server: price, rooms, size, type and amenities.
      // It takes one district at a time, so several are searched side by side.
      ListingFilter filterFor(String? district) => ListingFilter(
            query: _searchController.text,
            district: district,
            propertyType: _selectedType != 'Any' ? _selectedType.toLowerCase() : null,
            minPrice: _priceRange.start > 0 ? _priceRange.start : null,
            maxPrice: _priceRange.end < 10000 ? _priceRange.end : null,
            minBeds: _parseBedsBaths(_selectedBedrooms),
            minBaths: _parseBedsBaths(_selectedBathrooms),
            minSqft: _sizeRange.start.round() > 0 ? _sizeRange.start.round() : null,
            maxSqft: _sizeRange.end.round() < 1000 ? _sizeRange.end.round() : null,
            amenities: [for (final a in selectedAmenities) a.toLowerCase()],
          );
      final listings = ListingsRepository.instance;
      final pages = await Future.wait([
        if (_selectedDistricts.isEmpty) listings.search(filterFor(null), 100),
        for (final d in _selectedDistricts) listings.search(filterFor(d), 100),
      ]);
      final seen = <String>{};
      final results = [
        for (final page in pages)
          for (final p in page.value)
            if (seen.add(p.id)) p,
      ];

      if (!mounted) return;
      setState(() {
        _filteredProperties = results;
        _resultCount = results.length;
        _isLoading = false;
      });
    } catch (e) {
      debugPrint('Error filtering properties: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _resetAll() {
    setState(() {
      _searchController.clear();
      _selectedDistricts.clear();
      _selectedType = 'Any';
      _priceRange = const RangeValues(0, 10000);
      _selectedBedrooms = 'Any';
      _selectedBathrooms = 'Any';
      _sizeRange = const RangeValues(0, 1000);
      _amenities.updateAll((key, value) => false);
    });
    _fetchFilteredCount();
  }

  void _showResults() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _FilteredResultsScreen(
          properties: _filteredProperties,
          resultCount: _resultCount,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: cs.surface,
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(cs),
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildLocationSection(cs),
                    _divider(cs),
                    _buildPropertyTypeSection(cs),
                    _divider(cs),
                    _buildPriceRangeSection(cs),
                    _divider(cs),
                    _buildBedroomsBathroomsSection(cs),
                    _divider(cs),
                    _buildSizeSection(cs),
                    _divider(cs),
                    _buildAmenitiesSection(cs),
                    SizedBox(height: 100.h),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      bottomSheet: _buildBottomActions(cs),
    );
  }

  Widget _divider(ColorScheme cs) {
    return Divider(height: 1.h, color: cs.outlineVariant.withValues(alpha: 0.3));
  }

  // ---------- Header ----------

  Widget _buildHeader(ColorScheme cs) {
    return Column(
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 4.w, vertical: 4.h),
          child: Row(
            children: [
              SizedBox(width: 12.w),
              Expanded(
                child: Text(
                  context.tr('filters'),
                  style: TextStyle(
                    color: cs.onSurface,
                    fontSize: 20.sp,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              TextButton(
                onPressed: _resetAll,
                child: Text(
                  context.tr('resetAll'),
                  style: TextStyle(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w600,
                    fontSize: 14.sp,
                  ),
                ),
              ),
            ],
          ),
        ),
        // Search bar
        Padding(
          padding: EdgeInsets.fromLTRB(16.w, 0.h, 16.w, 12.h),
          child: TextField(
            controller: _searchController,
            style: TextStyle(fontSize: 14.sp, color: cs.onSurface),
            decoration: InputDecoration(
              hintText: context.tr('searchNeighborhoodHint'),
              hintStyle: TextStyle(color: cs.outline, fontSize: 14.sp),
              prefixIcon: Icon(Icons.search, color: cs.outline, size: 22.r),
              filled: true,
              fillColor: cs.surfaceContainerHighest,
              contentPadding: EdgeInsets.symmetric(vertical: 14.h),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12.r),
                borderSide: BorderSide.none,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12.r),
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12.r),
                borderSide:
                    const BorderSide(color: AppColors.primary, width: 1.5),
              ),
            ),
          ),
        ),
        Divider(height: 1.h, color: cs.outlineVariant.withValues(alpha: 0.3)),
      ],
    );
  }

  // ---------- Location ----------

  Widget _buildLocationSection(ColorScheme cs) {
    if (_districts.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: EdgeInsets.all(16.r),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(context.tr('locationDistricts'), cs),
          SizedBox(height: 12.h),
          Wrap(
            spacing: 8.w,
            runSpacing: 8.h,
            children: _districts.map((district) {
              final selected = _selectedDistricts.contains(district);
              return GestureDetector(
                onTap: () {
                  setState(() {
                    if (selected) {
                      _selectedDistricts.remove(district);
                    } else {
                      _selectedDistricts.add(district);
                    }
                  });
                  _onFilterChanged();
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding:
                      EdgeInsets.symmetric(horizontal: 16.w, vertical: 10.h),
                  decoration: BoxDecoration(
                    color: selected
                        ? AppColors.primary
                        : cs.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(24.r),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        district,
                        style: TextStyle(
                          color: selected ? Colors.white : cs.onSurfaceVariant,
                          fontSize: 14.sp,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      if (selected) ...[
                        SizedBox(width: 4.w),
                        Icon(Icons.close, size: 16.r, color: Colors.white),
                      ],
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  // ---------- Property Type ----------

  Widget _buildPropertyTypeSection(ColorScheme cs) {
    final types = [
      ('House', Icons.home),
      ('Apartment', Icons.apartment),
      ('Land', Icons.landscape),
    ];
    return Padding(
      padding: EdgeInsets.all(16.r),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(context.tr('propertyType'), cs),
          SizedBox(height: 12.h),
          Row(
            children: types.map((t) {
              final selected = _selectedType == t.$1;
              return Expanded(
                child: Padding(
                  padding: EdgeInsets.only(
                    right: t.$1 != 'Land' ? 10.w : 0.w,
                  ),
                  child: GestureDetector(
                    onTap: () {
                      setState(() {
                        _selectedType = selected ? 'Any' : t.$1;
                      });
                      _onFilterChanged();
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: EdgeInsets.symmetric(vertical: 14.h),
                      decoration: BoxDecoration(
                        color: selected
                            ? AppColors.primary.withValues(alpha: 0.05)
                            : cs.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(12.r),
                        border: Border.all(
                          color:
                              selected ? AppColors.primary : Colors.transparent,
                          width: 2,
                        ),
                      ),
                      child: Column(
                        children: [
                          Icon(
                            t.$2,
                            color: selected
                                ? AppColors.primary
                                : cs.onSurfaceVariant,
                            size: 28.r,
                          ),
                          SizedBox(height: 6.h),
                          Text(
                            t.$1,
                            style: TextStyle(
                              color: selected
                                  ? AppColors.primary
                                  : cs.onSurfaceVariant,
                              fontSize: 12.sp,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  // ---------- Price Range ----------

  Widget _buildPriceRangeSection(ColorScheme cs) {
    return Padding(
      padding: EdgeInsets.all(16.r),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _sectionTitle(context.tr('priceRangeUsd'), cs),
              Text(
                '\$${_formatNumber(_priceRange.start.round())} - \$${_formatNumber(_priceRange.end.round())}${_priceRange.end >= 10000 ? '+' : ''}',
                style: TextStyle(
                  color: AppColors.primary,
                  fontSize: 14.sp,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          SizedBox(height: 20.h),
          SliderTheme(
            data: SliderThemeData(
              activeTrackColor: AppColors.primary,
              inactiveTrackColor: cs.outlineVariant.withValues(alpha: 0.3),
              thumbColor: AppColors.primary,
              overlayColor: AppColors.primary.withValues(alpha: 0.1),
              trackHeight: 5.h,
              thumbShape:
                  RoundSliderThumbShape(enabledThumbRadius: 10.r),
            ),
            child: RangeSlider(
              values: _priceRange,
              min: 0,
              max: 10000,
              divisions: 100,
              onChanged: (values) => setState(() => _priceRange = values),
              onChangeEnd: (_) => _onFilterChanged(),
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 8.w),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('\$0',
                    style:
                        TextStyle(color: cs.onSurfaceVariant, fontSize: 12.sp)),
                Text('\$10,000+',
                    style:
                        TextStyle(color: cs.onSurfaceVariant, fontSize: 12.sp)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------- Bedrooms & Bathrooms ----------

  Widget _buildBedroomsBathroomsSection(ColorScheme cs) {
    return Padding(
      padding: EdgeInsets.all(16.r),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(context.tr('bedrooms'), cs),
          SizedBox(height: 12.h),
          _buildChipRow(
            ['Any', '1', '2', '3', '4+'],
            _selectedBedrooms,
            (val) {
              setState(() => _selectedBedrooms = val);
              _onFilterChanged();
            },
            cs,
          ),
          SizedBox(height: 20.h),
          _sectionTitle(context.tr('bathrooms'), cs),
          SizedBox(height: 12.h),
          _buildChipRow(
            ['Any', '1', '2', '3+'],
            _selectedBathrooms,
            (val) {
              setState(() => _selectedBathrooms = val);
              _onFilterChanged();
            },
            cs,
          ),
        ],
      ),
    );
  }

  Widget _buildChipRow(
    List<String> options,
    String selected,
    ValueChanged<String> onSelect,
    ColorScheme cs,
  ) {
    return Row(
      children: options.map((opt) {
        final isSelected = selected == opt;
        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(right: opt != options.last ? 8.w : 0.w),
            child: GestureDetector(
              onTap: () => onSelect(opt),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: EdgeInsets.symmetric(vertical: 10.h),
                decoration: BoxDecoration(
                  color: isSelected
                      ? AppColors.primary
                      : cs.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(10.r),
                ),
                alignment: Alignment.center,
                child: Text(
                  opt,
                  style: TextStyle(
                    color: isSelected ? Colors.white : cs.onSurfaceVariant,
                    fontSize: 14.sp,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  // ---------- Size ----------

  Widget _buildSizeSection(ColorScheme cs) {
    return Padding(
      padding: EdgeInsets.all(16.r),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _sectionTitle(context.tr('sizeSqft'), cs),
              Text(
                '${_sizeRange.start.round()} - ${_sizeRange.end.round()}${_sizeRange.end >= 1000 ? '+' : ''} sqm',
                style: TextStyle(
                  color: AppColors.primary,
                  fontSize: 14.sp,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          SizedBox(height: 20.h),
          SliderTheme(
            data: SliderThemeData(
              activeTrackColor: AppColors.primary,
              inactiveTrackColor: cs.outlineVariant.withValues(alpha: 0.3),
              thumbColor: AppColors.primary,
              overlayColor: AppColors.primary.withValues(alpha: 0.1),
              trackHeight: 5.h,
              thumbShape:
                  RoundSliderThumbShape(enabledThumbRadius: 10.r),
            ),
            child: RangeSlider(
              values: _sizeRange,
              min: 0,
              max: 1000,
              divisions: 100,
              onChanged: (values) => setState(() => _sizeRange = values),
              onChangeEnd: (_) => _onFilterChanged(),
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 8.w),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('0 sqm',
                    style:
                        TextStyle(color: cs.onSurfaceVariant, fontSize: 12.sp)),
                Text('1,000+ sqm',
                    style:
                        TextStyle(color: cs.onSurfaceVariant, fontSize: 12.sp)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------- Amenities ----------

  Widget _buildAmenitiesSection(ColorScheme cs) {
    final keys = _amenities.keys.toList();
    return Padding(
      padding: EdgeInsets.all(16.r),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(context.tr('amenitiesCaps'), cs),
          SizedBox(height: 16.h),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 16.h,
              crossAxisSpacing: 12.w,
              mainAxisExtent: 32.h,
            ),
            itemCount: keys.length,
            itemBuilder: (context, index) {
              final key = keys[index];
              final checked = _amenities[key]!;
              return GestureDetector(
                onTap: () {
                  setState(() => _amenities[key] = !_amenities[key]!);
                  _onFilterChanged();
                },
                child: Row(
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      width: 24.w,
                      height: 24.h,
                      decoration: BoxDecoration(
                        color: checked ? AppColors.primary : Colors.transparent,
                        borderRadius: BorderRadius.circular(4.r),
                        border: Border.all(
                          color: checked
                              ? AppColors.primary
                              : cs.outlineVariant,
                          width: 2,
                        ),
                      ),
                      child: checked
                          ? Icon(Icons.check,
                              size: 16.r, color: Colors.white)
                          : null,
                    ),
                    SizedBox(width: 10.w),
                    Flexible(
                      child: Text(
                        key,
                        style: TextStyle(
                          color: cs.onSurface,
                          fontSize: 13.sp,
                          fontWeight: FontWeight.w500,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  // ---------- Bottom Actions ----------

  Widget _buildBottomActions(ColorScheme cs) {
    return Container(
      padding: EdgeInsets.fromLTRB(16.w, 12.h, 16.w, 12.h),
      decoration: BoxDecoration(
        color: cs.surface,
        border: Border(
          top: BorderSide(
              color: cs.outlineVariant.withValues(alpha: 0.3)),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _resetAll,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  side: BorderSide.none,
                  backgroundColor: AppColors.primary.withValues(alpha: 0.1),
                  padding: EdgeInsets.symmetric(vertical: 16.h),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12.r),
                  ),
                ),
                child: Text(
                  context.tr('clearFilters'),
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.sp),
                ),
              ),
            ),
            SizedBox(width: 12.w),
            Expanded(
              flex: 2,
              child: ElevatedButton(
                onPressed: _isLoading ? null : _showResults,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  elevation: 4,
                  shadowColor: AppColors.primary.withValues(alpha: 0.3),
                  padding: EdgeInsets.symmetric(vertical: 16.h),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12.r),
                  ),
                ),
                child: _isLoading
                    ? SizedBox(
                        width: 20.w,
                        height: 20.h,
                        child: const CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        'Show $_resultCount Results',
                        style: TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 14.sp),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------- Helpers ----------

  Widget _sectionTitle(String text, ColorScheme cs) {
    return Text(
      text,
      style: TextStyle(
        color: cs.onSurfaceVariant,
        fontSize: 12.sp,
        fontWeight: FontWeight.w700,
        letterSpacing: 1,
      ),
    );
  }

  String _formatNumber(int n) {
    return n.toString().replaceAllMapped(
        RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (m) => '${m[1]},');
  }
}

// ---------- Filtered Results Screen ----------

class _FilteredResultsScreen extends StatelessWidget {
  final List<Property> properties;
  final int resultCount;

  const _FilteredResultsScreen({
    required this.properties,
    required this.resultCount,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: cs.surface,
      body: SafeArea(
        child: Column(
          children: [
            // App bar
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 4.w, vertical: 4.h),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(Icons.arrow_back, color: cs.onSurface),
                  ),
                  Expanded(
                    child: Text(
                      context.tr('searchResults'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: cs.onSurface,
                        fontSize: 18.sp,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                  SizedBox(width: 48.w),
                ],
              ),
            ),
            Divider(height: 1.h, color: cs.surfaceContainerHighest),
            // Result count
            Padding(
              padding: EdgeInsets.fromLTRB(20.w, 14.h, 20.w, 14.h),
              child: Row(
                children: [
                  Text(
                    '$resultCount Properties Found',
                    style: TextStyle(
                      color: cs.onSurfaceVariant,
                      fontSize: 14.sp,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            // Results list
            Expanded(
              child: properties.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.search_off,
                              size: 64.r, color: cs.outlineVariant),
                          SizedBox(height: 16.h),
                          Text(
                            context.tr('noMatchFilters'),
                            style: TextStyle(
                              color: cs.onSurfaceVariant,
                              fontSize: 16.sp,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          SizedBox(height: 8.h),
                          Text(
                            context.tr('tryAdjusting'),
                            style: TextStyle(
                              color: cs.outline,
                              fontSize: 14.sp,
                            ),
                          ),
                        ],
                      ),
                    )
                  : ListView.builder(
                      padding: EdgeInsets.fromLTRB(20.w, 0.h, 20.w, 24.h),
                      itemCount: properties.length,
                      itemBuilder: (context, index) {
                        return _buildPropertyCard(
                            context, properties[index], cs);
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPropertyCard(
      BuildContext context, Property property, ColorScheme cs) {
    return GestureDetector(
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => PropertyDetailsScreen(property: property),
          ),
        );
      },
      child: Container(
        margin: EdgeInsets.only(bottom: 16.h),
        decoration: BoxDecoration(
          color: cs.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(14.r),
          border: Border.all(color: cs.outlineVariant),
          boxShadow: [
            BoxShadow(
              color: cs.shadow.withValues(alpha: 0.05),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Image
            Stack(
              children: [
                SizedBox(
                  height: 180.h,
                  width: double.infinity,
                  child: property.images.isNotEmpty
                      ? Image(image: CachedNetworkImageProvider(property.listImage ?? property.images.first),
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => Container(
                            color: cs.surfaceContainerHighest,
                            child: Center(
                              child: Icon(Icons.home_outlined,
                                  color: cs.outline, size: 40.r),
                            ),
                          ),
                          loadingBuilder: (context, child, loadingProgress) {
                            if (loadingProgress == null) return child;
                            return Container(
                              color: cs.surfaceContainerHighest,
                              child: const Center(
                                child: CircularProgressIndicator(
                                    color: AppColors.primary),
                              ),
                            );
                          },
                        )
                      : Container(
                          color: cs.surfaceContainerHighest,
                          child: Center(
                            child: Icon(Icons.home_outlined,
                                color: cs.outline, size: 40.r),
                          ),
                        ),
                ),
                // Price badge
                Positioned(
                  top: 12.h,
                  right: 12.w,
                  child: Container(
                    padding:
                        EdgeInsets.symmetric(horizontal: 10.w, vertical: 5.h),
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      borderRadius: BorderRadius.circular(8.r),
                    ),
                    child: Text(
                      property.price,
                      style: TextStyle(
                        color: AppColors.white,
                        fontSize: 14.sp,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                // Type badge
                Positioned(
                  top: 12.h,
                  left: 12.w,
                  child: Container(
                    padding:
                        EdgeInsets.symmetric(horizontal: 10.w, vertical: 5.h),
                    decoration: BoxDecoration(
                      color: AppColors.successSoft,
                      borderRadius: BorderRadius.circular(8.r),
                    ),
                    child: Text(
                      property.type,
                      style: TextStyle(
                        color: const Color(0xFF16A34A),
                        fontSize: 12.sp,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            // Info
            Padding(
              padding: EdgeInsets.all(16.r),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          property.title,
                          style: TextStyle(
                            color: cs.onSurface,
                            fontSize: 17.sp,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Icon(Icons.star,
                          color: const Color(0xFFF59E0B), size: 16.r),
                      SizedBox(width: 3.w),
                      Text(
                        property.rating.toString(),
                        style: TextStyle(
                          color: cs.onSurface,
                          fontSize: 14.sp,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 6.h),
                  Row(
                    children: [
                      Icon(Icons.location_on_outlined,
                          color: cs.onSurfaceVariant, size: 16.r),
                      SizedBox(width: 4.w),
                      Text(
                        property.location,
                        style: TextStyle(
                          color: cs.onSurfaceVariant,
                          fontSize: 13.sp,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 12.h),
                  Row(
                    children: [
                      _buildSpec(Icons.bed_outlined, '${property.beds} Beds',
                          cs),
                      SizedBox(width: 16.w),
                      _buildSpec(Icons.bathtub_outlined,
                          '${property.baths} Baths', cs),
                      SizedBox(width: 16.w),
                      _buildSpec(Icons.square_foot_outlined,
                          '${property.sqft} sqft', cs),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSpec(IconData icon, String text, ColorScheme cs) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: cs.outline, size: 16.r),
        SizedBox(width: 4.w),
        Text(
          text,
          style: TextStyle(
            color: cs.onSurfaceVariant,
            fontSize: 12.sp,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}
