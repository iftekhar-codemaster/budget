import 'package:material_ui/material_ui.dart';

/// Built-in expense category tailored to hostel student life in Bangladesh.
class ExpenseCategory {
  const ExpenseCategory({
    required this.id,
    required this.label,
    required this.icon,
    required this.colorValue,
  });

  final String id;
  final String label;
  final IconData icon;
  final int colorValue;

  Color get color => Color(colorValue);
}

class DefaultCategories {
  const DefaultCategories._();

  static const String feesCategoryId = 'fees_charges';

  static const List<ExpenseCategory> all = [
    ExpenseCategory(
      id: 'meal_dining',
      label: 'Meal & Dining',
      icon: Icons.restaurant_rounded,
      colorValue: 0xFF10B981,
    ),
    ExpenseCategory(
      id: 'tong_snacks',
      label: 'Tea & Snacks (Tong)',
      icon: Icons.local_cafe_rounded,
      colorValue: 0xFFF59E0B,
    ),
    ExpenseCategory(
      id: 'transport',
      label: 'Rickshaw & Transport',
      icon: Icons.directions_bus_rounded,
      colorValue: 0xFF3B82F6,
    ),
    ExpenseCategory(
      id: 'mobile_data',
      label: 'Mobile & Internet',
      icon: Icons.wifi_tethering_rounded,
      colorValue: 0xFF8B5CF6,
    ),
    ExpenseCategory(
      id: 'study_print',
      label: 'Study & Photocopy',
      icon: Icons.menu_book_rounded,
      colorValue: 0xFF06B6D4,
    ),
    ExpenseCategory(
      id: 'hostel_utility',
      label: 'Hostel & Toiletries',
      icon: Icons.apartment_rounded,
      colorValue: 0xFFEC4899,
    ),
    ExpenseCategory(
      id: feesCategoryId,
      label: 'bKash/Nagad Fees',
      icon: Icons.percent_rounded,
      colorValue: 0xFFE2136E,
    ),
    ExpenseCategory(
      id: 'other',
      label: 'Personal & Other',
      icon: Icons.category_rounded,
      colorValue: 0xFF64748B,
    ),
  ];

  static ExpenseCategory byId(String? id) {
    if (id == null) return all.last;
    for (final cat in all) {
      if (cat.id == id) return cat;
    }
    return all.last;
  }
}
