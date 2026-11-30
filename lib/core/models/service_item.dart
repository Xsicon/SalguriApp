import 'package:flutter/material.dart';

class ServiceItem {
  final String id;
  final String categoryId;
  final String name;
  final double price;
  final String iconName;
  final int sortOrder;

  const ServiceItem({
    required this.id,
    required this.categoryId,
    required this.name,
    required this.price,
    required this.iconName,
    this.sortOrder = 0,
  });

  factory ServiceItem.fromJson(Map<String, dynamic> json) {
    return ServiceItem(
      id: json['id'] as String,
      categoryId: json['category_id'] as String,
      name: json['name'] as String,
      price: (json['price'] as num?)?.toDouble() ?? 0.0,
      iconName: json['icon_name'] as String? ?? 'build_outlined',
      sortOrder: json['sort_order'] as int? ?? 0,
    );
  }

  IconData get icon {
    // Keys must match "Salguri".service_items.icon_name exactly (plain
    // Material icon names, no "_outlined" suffix) — the previous map was
    // keyed almost entirely on the suffixed variant (or missing the name
    // entirely, e.g. door_front/carpenter/bug_report/yard), so most items
    // silently fell back to the same generic wrench icon below.
    const map = <String, IconData>{
      'water_drop': Icons.water_drop_outlined,
      'plumbing': Icons.plumbing,
      'lightbulb': Icons.lightbulb_outline,
      'electrical_services': Icons.electrical_services,
      'air': Icons.air_outlined,
      'cleaning_services': Icons.cleaning_services_outlined,
      'format_paint': Icons.format_paint_outlined,
      'ac_unit': Icons.ac_unit,
      'door_front': Icons.door_front_door_outlined,
      'carpenter': Icons.carpenter_outlined,
      'bug_report': Icons.bug_report_outlined,
      'yard': Icons.yard_outlined,
      // Extra names kept in case future items use them.
      'power_outlined': Icons.power_outlined,
      'cable_outlined': Icons.cable_outlined,
      'toys_outlined': Icons.toys_outlined,
      'water_outlined': Icons.water_outlined,
      'wc_outlined': Icons.wc_outlined,
      'local_fire_department_outlined': Icons.local_fire_department_outlined,
      'build_outlined': Icons.build_outlined,
      'thermostat_outlined': Icons.thermostat_outlined,
      'filter_alt_outlined': Icons.filter_alt_outlined,
      'auto_awesome_outlined': Icons.auto_awesome_outlined,
      'home_outlined': Icons.home_outlined,
      'window_outlined': Icons.window_outlined,
      'chair_outlined': Icons.chair_outlined,
      'house_outlined': Icons.house_outlined,
      'brush_outlined': Icons.brush_outlined,
      'villa_outlined': Icons.villa_outlined,
      'kitchen_outlined': Icons.kitchen_outlined,
    };
    return map[iconName] ?? Icons.build_outlined;
  }
}
