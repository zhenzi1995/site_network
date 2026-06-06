enum RealFieldType {
  text,
  multiline,
  number,
}

class RealModuleField {
  const RealModuleField({
    required this.key,
    required this.label,
    this.type = RealFieldType.text,
    this.required = false,
    this.readonly = false,
  });

  final String key;
  final String label;
  final RealFieldType type;
  final bool required;
  final bool readonly;
}

class RealModuleConfig {
  const RealModuleConfig({
    required this.id,
    required this.title,
    required this.fields,
    required this.seedRows,
    this.enableCreate = true,
    this.enableDelete = true,
  });

  final String id;
  final String title;
  final List<RealModuleField> fields;
  final List<Map<String, dynamic>> seedRows;
  final bool enableCreate;
  final bool enableDelete;
}
