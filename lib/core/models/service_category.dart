import 'package:flutter/material.dart';

class ServiceCategory {
  final String id;
  final String name;
  final String iconName;
  final Color bgColor;
  final Color iconColor;
  final int providerCount;
  final bool isPopular;
  final int sortOrder;

  const ServiceCategory({
    required this.id,
    required this.name,
    required this.iconName,
    required this.bgColor,
    required this.iconColor,
    this.providerCount = 0,
    this.isPopular = false,
    this.sortOrder = 0,
  });

  factory ServiceCategory.fromJson(Map<String, dynamic> json) {
    return ServiceCategory(
      id: json['id'] as String,
      name: json['name'] as String,
      iconName: json['icon_name'] as String? ?? 'build_outlined',
      bgColor: Color(json['bg_color'] as int? ?? 0xFFFFFFFF),
      iconColor: Color(json['icon_color'] as int? ?? 0xFF000000),
      providerCount: json['provider_count'] as int? ?? 0,
      isPopular: json['is_popular'] as bool? ?? false,
      sortOrder: json['sort_order'] as int? ?? 0,
    );
  }

  IconData get icon {
    // Keys must match "Salguri".service_categories.icon_name exactly (plain
    // Material icon names, no "_outlined" suffix) — the previous map was
    // keyed on the suffixed variant, which none of the seeded rows actually
    // use, so 5 of the 8 categories silently fell back to the same generic
    // wrench icon below instead of their own.
    const map = <String, IconData>{
      'plumbing': Icons.plumbing,
      'electrical_services': Icons.electrical_services,
      'cleaning_services': Icons.cleaning_services_outlined,
      'format_paint': Icons.format_paint_outlined,
      'ac_unit': Icons.ac_unit,
      'carpenter': Icons.carpenter_outlined,
      'bug_report': Icons.bug_report_outlined,
      'yard': Icons.yard_outlined,
      // Extra names kept in case future categories use them.
      'build_outlined': Icons.build_outlined,
      'lock_outlined': Icons.lock_outlined,
      'window_outlined': Icons.window_outlined,
      'search_outlined': Icons.search_outlined,
      'kitchen_outlined': Icons.kitchen_outlined,
      'local_shipping_outlined': Icons.local_shipping_outlined,
    };
    return map[iconName] ?? Icons.build_outlined;
  }
}
