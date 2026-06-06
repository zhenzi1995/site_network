class AdminMenuItem {
  const AdminMenuItem({
    required this.label,
    required this.path,
    required this.icon,
    this.hidden = false,
  });

  final String label;
  final String path;
  final String icon;
  final bool hidden;
}
