import 'admin_menu_item.dart';

class AdminMenuGroup {
  const AdminMenuGroup({
    required this.label,
    required this.items,
  });

  final String label;
  final List<AdminMenuItem> items;
}
