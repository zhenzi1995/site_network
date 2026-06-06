/// 后端 `get-*-list-fields` 返回结构的宽松解析，供动态表格使用。
class DynamicColumnDef {
  const DynamicColumnDef({
    required this.key,
    required this.label,
    this.autoWidth = false,
  });

  /// 与列表行 Map 对应的字段名（或 dataIndex）
  final String key;

  /// 表头展示名
  final String label;

  /// 为 true 时列宽按表头与单元格文本测量（不换行），可由接口 `auto_width` / `width: auto` 标记。
  final bool autoWidth;
}

class DynamicListFieldsParser {
  /// 解析接口返回；无法识别时返回空列表，由调用方使用 [linkRouterFallback] 等默认值。
  static List<DynamicColumnDef> parse(dynamic raw) {
    final list = _extractFieldList(raw);
    if (list == null || list.isEmpty) {
      return <DynamicColumnDef>[];
    }
    final out = <DynamicColumnDef>[];
    for (final item in list) {
      final def = _parseOne(item);
      if (def != null) {
        out.add(def);
      }
    }
    return out;
  }

  /// 链接路由列表缺省列（与 [RealModuleRepository] 归一化字段一致）
  static List<DynamicColumnDef> linkRouterFallback() {
    return const <DynamicColumnDef>[
      DynamicColumnDef(key: 'id', label: 'ID'),
      DynamicColumnDef(key: 'meta', label: '元信息'),
      DynamicColumnDef(key: 'status', label: '状态'),
      DynamicColumnDef(key: 'updated_at', label: '更新时间'),
    ];
  }

  /// 任务列表缺省列
  static List<DynamicColumnDef> taskFallback() {
    return const <DynamicColumnDef>[
      DynamicColumnDef(key: 'id', label: 'ID'),
      DynamicColumnDef(key: 'title', label: '任务'),
      DynamicColumnDef(key: 'status', label: '状态'),
      DynamicColumnDef(key: 'progress', label: '进度'),
      DynamicColumnDef(key: 'updated_at', label: '更新时间'),
    ];
  }

  /// 元数据列表缺省列
  static List<DynamicColumnDef> metadataFallback() {
    return const <DynamicColumnDef>[
      DynamicColumnDef(key: 'id', label: 'ID'),
      DynamicColumnDef(key: 'prefix', label: '前缀'),
      DynamicColumnDef(key: 'theme', label: '主题'),
      DynamicColumnDef(key: 'content', label: '内容'),
      DynamicColumnDef(key: 'updated_at', label: '更新时间'),
    ];
  }

  /// 页面信息列表缺省列（与产品文档「列表仅核心字段」一致时可作参考）
  static List<DynamicColumnDef> pageInfoFallback() {
    return const <DynamicColumnDef>[
      DynamicColumnDef(key: 'id', label: 'ID'),
      DynamicColumnDef(key: 'link', label: '链接'),
      DynamicColumnDef(key: 'thumbnail_path', label: '主图'),
      DynamicColumnDef(key: 'title', label: '标题'),
      DynamicColumnDef(key: 'meta', label: '元信息'),
      DynamicColumnDef(key: 'updated_at', label: '更新时间'),
    ];
  }

  /// 文本库列表缺省列
  static List<DynamicColumnDef> textLibraryFallback() {
    return const <DynamicColumnDef>[
      DynamicColumnDef(key: 'id', label: 'ID'),
      DynamicColumnDef(key: 'title', label: '标题'),
      DynamicColumnDef(key: 'label', label: '标签'),
      DynamicColumnDef(key: 'content', label: '内容'),
      DynamicColumnDef(key: 'updated_at', label: '更新时间'),
    ];
  }

  /// 模板库列表缺省列
  static List<DynamicColumnDef> templateLibraryFallback() {
    return const <DynamicColumnDef>[
      DynamicColumnDef(key: 'id', label: 'ID'),
      DynamicColumnDef(key: 'title', label: '标题'),
      DynamicColumnDef(key: 'label', label: '标识'),
      DynamicColumnDef(key: 'type', label: '类型'),
      DynamicColumnDef(key: 'class_id', label: '分类'),
      DynamicColumnDef(key: 'thumbnail_path', label: '缩略图路径'),
      DynamicColumnDef(key: 'updated_at', label: '更新时间'),
    ];
  }

  /// 文件库列表缺省列（[catalog] 为根据站点目录规则解析的展示列，行 Map 中可无此 key）
  static List<DynamicColumnDef> fileLibraryFallback() {
    return const <DynamicColumnDef>[
      DynamicColumnDef(key: 'id', label: 'ID'),
      DynamicColumnDef(key: 'name', label: '名称'),
      DynamicColumnDef(key: 'catalog', label: '目录'),
      DynamicColumnDef(key: 'extension', label: '扩展名'),
      DynamicColumnDef(key: 'size', label: '大小'),
      DynamicColumnDef(key: 'updated_at', label: '更新时间'),
      DynamicColumnDef(key: 'created_at', label: '创建时间'),
    ];
  }

  /// 站点页面列表缺省列（与 [get-site-page-list-fields] 失败时回退一致）
  static List<DynamicColumnDef> pageModuleFallback() {
    return const <DynamicColumnDef>[
      DynamicColumnDef(key: 'id', label: 'ID'),
      DynamicColumnDef(key: 'title', label: '标题'),
      DynamicColumnDef(key: 'label', label: '标识'),
      DynamicColumnDef(key: 'type', label: '类型'),
      DynamicColumnDef(key: 'thumbnail_path', label: '缩略图'),
      DynamicColumnDef(key: 'updated_at', label: '更新时间'),
    ];
  }

  static List<dynamic>? _extractFieldList(dynamic raw) {
    if (raw == null) {
      return null;
    }
    if (raw is List) {
      return raw;
    }
    if (raw is Map) {
      final map = Map<String, dynamic>.from(raw);
      for (final key in <String>[
        'fields',
        'columns',
        'list',
        'data',
        'items',
        'headers'
      ]) {
        final v = map[key];
        if (v is List) {
          return v;
        }
      }
    }
    return null;
  }

  static DynamicColumnDef? _parseOne(dynamic item) {
    if (item is String) {
      final k = item.trim();
      if (k.isEmpty) {
        return null;
      }
      return DynamicColumnDef(key: k, label: k, autoWidth: false);
    }
    if (item is Map) {
      final map = Map<String, dynamic>.from(item);
      final visible = map['visible'];
      if (visible == false) {
        return null;
      }
      // 行数据字段名：优先 `json_name`（与列表行 Map 的 key 一致），其次 `column_name` 等
      final key = _pickString(
        map,
        <String>[
          'json_name',
          'key',
          'column_name',
          'field',
          'name',
          'prop',
          'column',
          'dataIndex',
          'data_key',
          'field_key',
        ],
      );
      if (key == null || key.isEmpty) {
        return null;
      }
      // 表头展示名：优先 `field_name` / `label` 等
      final label = _pickString(
            map,
            <String>[
              'field_name',
              'label',
              'title',
              'text',
              'header',
              'comment',
              'column_name',
            ],
          ) ??
          key;
      return DynamicColumnDef(
        key: key,
        label: label,
        autoWidth: _parseAutoWidth(map),
      );
    }
    return null;
  }

  static bool _parseAutoWidth(Map<String, dynamic> map) {
    final dynamic aw = map['auto_width'] ?? map['autoWidth'] ?? map['auto'];
    if (aw is bool) {
      return aw;
    }
    if (aw is num) {
      return aw != 0;
    }
    if (aw is String) {
      final String s = aw.trim().toLowerCase();
      if (s == '1' || s == 'true' || s == 'yes') {
        return true;
      }
    }
    final String? w = map['width']?.toString().trim().toLowerCase();
    return w == 'auto';
  }

  static String? _pickString(Map<String, dynamic> map, List<String> keys) {
    for (final k in keys) {
      final v = map[k];
      if (v != null && v.toString().trim().isNotEmpty) {
        return v.toString().trim();
      }
    }
    return null;
  }
}
