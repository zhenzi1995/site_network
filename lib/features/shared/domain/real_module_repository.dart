import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import 'module_api_config.dart';
import 'real_module_registry.dart';

/// 链接路由分页列表结果（与列表接口 `total / list` 约定一致）。
class LinkRouterPageResult {
  const LinkRouterPageResult({
    required this.rows,
    required this.total,
  });

  final List<Map<String, dynamic>> rows;
  final int total;
}

class RealModuleRepository {
  RealModuleRepository(this._apiClient) {
    for (final entry in RealModuleRegistry.all.entries) {
      _fallbackStore[entry.key] = entry.value.seedRows
          .map((row) => Map<String, dynamic>.from(row))
          .toList();
    }
  }

  final ApiClient _apiClient;
  final Map<String, List<Map<String, dynamic>>> _fallbackStore =
      <String, List<Map<String, dynamic>>>{};

  /// 分页获取链接路由（带 `total` 供前端分页条使用）。
  /// 筛选与 `/cms/links/get-link-router-list` 一致：`class`、`host`、`item`、`meta`、`root`、`status`、`tmpl`、
  /// `link` 等有值时传入（与文档示例字段对齐）。
  Future<LinkRouterPageResult> fetchLinkRouterPage({
    int page = 1,
    int size = 20,
    String sort = 'created_at DESC',
    String root = '',
    String classFilter = '',
    String host = '',
    String item = '',
    String meta = '',
    String tmpl = '',
    String link = '',
    int status = 0,
  }) async {
    try {
      final raw = await _apiClient.post<dynamic>(
        '/cms/links/get-link-router-list',
        data: <String, dynamic>{
          'page': page,
          'size': size,
          'sort': sort,
          'status': status,
          if (root.trim().isNotEmpty) 'root': root.trim(),
          if (classFilter.trim().isNotEmpty) 'class': classFilter.trim(),
          if (host.trim().isNotEmpty) 'host': host.trim(),
          if (item.trim().isNotEmpty) 'item': item.trim(),
          if (meta.trim().isNotEmpty) 'meta': meta.trim(),
          if (tmpl.trim().isNotEmpty) 'tmpl': tmpl.trim(),
          if (link.trim().isNotEmpty) 'link': link.trim(),
        },
      );
      final total = _parseListTotal(raw);
      final rows = _normalizeRows(raw, singleObjectAsList: false);
      final normalized = _withAutoId(
        rows.map((row) => _normalizeRowByModule('link-router', row)).toList(),
      );
      _fallbackStore['link-router'] =
          normalized.map((row) => Map<String, dynamic>.from(row)).toList();
      final effectiveTotal = total > 0 ? total : normalized.length;
      return LinkRouterPageResult(rows: normalized, total: effectiveTotal);
    } on ApiException {
      rethrow;
    } catch (_) {
      final local = _filterLinkRouterLocal(
        _localList('link-router'),
        root: root,
        classFilter: classFilter,
        host: host,
        item: item,
        meta: meta,
        tmpl: tmpl,
        link: link,
        status: status,
      );
      return LinkRouterPageResult(rows: local, total: local.length);
    }
  }

  List<Map<String, dynamic>> _filterLinkRouterLocal(
    List<Map<String, dynamic>> rows, {
    required String root,
    required String classFilter,
    required String host,
    required String item,
    required String meta,
    required String tmpl,
    required String link,
    required int status,
  }) {
    String n(String s) => s.trim().toLowerCase();
    final String rootText = n(root);
    final String classText = n(classFilter);
    final String hostText = n(host);
    final String itemText = n(item);
    final String metaText = n(meta);
    final String tmplText = n(tmpl);
    final String linkText = n(link);
    return rows.where((Map<String, dynamic> row) {
      final int rowStatus = (row['status'] is num)
          ? (row['status'] as num).toInt()
          : int.tryParse('${row['status'] ?? ''}') ?? 0;
      if (status != 0 && rowStatus != status) {
        return false;
      }
      bool haystackContains(String haystack, String needle) {
        if (needle.isEmpty) {
          return true;
        }
        return haystack.toLowerCase().contains(needle);
      }
      if (!haystackContains('${row['root'] ?? ''}', rootText)) {
        return false;
      }
      if (!haystackContains(
        '${row['class'] ?? row['class_link'] ?? ''}',
        classText,
      )) {
        return false;
      }
      if (!haystackContains('${row['host'] ?? ''}', hostText)) {
        return false;
      }
      if (!haystackContains(
        '${row['item'] ?? row['link'] ?? ''}',
        itemText,
      )) {
        return false;
      }
      if (!haystackContains(
        '${row['meta'] ?? row['theme'] ?? ''}',
        metaText,
      )) {
        return false;
      }
      if (!haystackContains('${row['tmpl'] ?? ''}', tmplText)) {
        return false;
      }
      if (!haystackContains('${row['link'] ?? ''}', linkText)) {
        return false;
      }
      return true;
    }).toList();
  }

  int _parseListTotal(dynamic raw) {
    if (raw is Map) {
      final map = Map<String, dynamic>.from(raw);
      final direct = map['total'] ?? map['count'];
      if (direct is int) {
        return direct;
      }
      if (direct is num) {
        return direct.toInt();
      }
      final data = map['data'];
      if (data is Map) {
        final inner = data['total'] ?? data['count'];
        if (inner is int) {
          return inner;
        }
        if (inner is num) {
          return inner.toInt();
        }
      }
    }
    return 0;
  }

  Future<List<Map<String, dynamic>>> list(
    String moduleId, {
    String keyword = '',
    String? searchField,
    Map<String, dynamic>? mergeListPayload,
  }) async {
    final config = moduleApiMap[moduleId];
    if (config == null) {
      return _localList(moduleId, keyword: keyword);
    }

    try {
      Map<String, dynamic> payload =
          config.listPayloadBuilder?.call(
                keyword,
                searchField: searchField,
              ) ??
              <String, dynamic>{};
      if (mergeListPayload != null && mergeListPayload.isNotEmpty) {
        payload = <String, dynamic>{...payload, ...mergeListPayload};
      }
      final raw = await _apiClient.post<dynamic>(
        config.listPath,
        data: payload,
      );
      final rows =
          _normalizeRows(raw, singleObjectAsList: config.singleObjectAsList);
      final normalized = _withAutoId(
        rows.map((row) => _normalizeRowByModule(moduleId, row)).toList(),
      );
      _fallbackStore[moduleId] =
          normalized.map((row) => Map<String, dynamic>.from(row)).toList();
      final bool skipClientKeywordFilter = moduleId == 'page-module' ||
          (moduleId == 'text-library' && keyword.trim().isNotEmpty);
      if (!skipClientKeywordFilter && keyword.trim().isNotEmpty) {
        return _filterByKeyword(normalized, keyword);
      }
      return normalized;
    } on ApiException {
      rethrow;
    } catch (_) {
      return _localList(moduleId, keyword: keyword);
    }
  }

  /// 站点文件分页列表，请求体字段与 `/cms/content/get-site-file-list` 文档一致。
  Future<List<Map<String, dynamic>>> fetchSiteFileList(
    Map<String, dynamic> body,
  ) async {
    try {
      final raw = await _apiClient.post<dynamic>(
        '/cms/content/get-site-file-list',
        data: body,
      );
      final rows =
          _normalizeRows(raw, singleObjectAsList: false);
      final normalized = _withAutoId(
        rows.map((row) => _normalizeRowByModule('file-library', row)).toList(),
      );
      _fallbackStore['file-library'] =
          normalized.map((row) => Map<String, dynamic>.from(row)).toList();
      return normalized;
    } on ApiException {
      rethrow;
    } catch (_) {
      return _localList('file-library');
    }
  }

  Future<Map<String, dynamic>?> getById(String moduleId, int id) async {
    final config = moduleApiMap[moduleId];
    if (config?.detailPath != null) {
      try {
        final raw = await _apiClient.post<dynamic>(
          config!.detailPath!,
          data: config.detailPayloadBuilder?.call(id) ??
              <String, dynamic>{'id': id},
        );
        final rows = _normalizeRows(raw, singleObjectAsList: true);
        if (rows.isNotEmpty) {
          final first = _withAutoId(
            rows.map((row) => _normalizeRowByModule(moduleId, row)).toList(),
          ).first;
          return first;
        }
      } on ApiException {
        rethrow;
      } catch (_) {
        // ignore and fallback
      }
    }

    final listRows = await list(moduleId);
    for (final row in listRows) {
      if ((row['id'] as int?) == id) {
        return Map<String, dynamic>.from(row);
      }
    }
    return null;
  }

  Future<void> create(String moduleId, Map<String, dynamic> input) async {
    final config = moduleApiMap[moduleId];
    if (config?.createPath != null) {
      try {
        await _apiClient.post<void>(
          config!.createPath!,
          data: _normalizeWritePayload(moduleId, input),
        );
        return;
      } on ApiException {
        rethrow;
      } catch (_) {
        // fallback local
      }
    }
    _localCreate(moduleId, input);
  }

  Future<void> update(
      String moduleId, int id, Map<String, dynamic> input) async {
    final config = moduleApiMap[moduleId];
    if (config?.updatePath != null) {
      try {
        final payload = _normalizeWritePayload(
          moduleId,
          input,
          id: id,
          remoteId: _resolveRemoteId(moduleId, id),
        );
        await _apiClient.post<void>(
          config!.updatePath!,
          data: payload,
        );
        return;
      } on ApiException {
        rethrow;
      } catch (_) {
        // fallback local
      }
    }
    _localUpdate(moduleId, id, input);
  }

  Future<void> delete(String moduleId, int id) async {
    final config = moduleApiMap[moduleId];
    if (config?.deletePath != null) {
      try {
        final remoteId = _resolveRemoteId(moduleId, id);
        await _apiClient.post<void>(
          config!.deletePath!,
          data: moduleId == 'domains'
              ? <String, dynamic>{
                  'ids': <String>[remoteId]
                }
              : config.deletePayloadBuilder?.call(id) ??
                  <String, dynamic>{'id': id},
        );
        return;
      } on ApiException {
        rethrow;
      } catch (_) {
        // fallback local
      }
    }
    _localDelete(moduleId, id);
  }

  List<Map<String, dynamic>> _localList(String moduleId,
      {String keyword = ''}) {
    final rows = _fallbackStore[moduleId] ?? <Map<String, dynamic>>[];
    if (keyword.trim().isEmpty) {
      return rows.map((row) => Map<String, dynamic>.from(row)).toList();
    }
    return _filterByKeyword(rows, keyword);
  }

  List<Map<String, dynamic>> _filterByKeyword(
    List<Map<String, dynamic>> rows,
    String keyword,
  ) {
    final q = keyword.trim().toLowerCase();
    return rows
        .where(
          (row) => row.values.any(
            (value) => value.toString().toLowerCase().contains(q),
          ),
        )
        .map((row) => Map<String, dynamic>.from(row))
        .toList();
  }

  void _localCreate(String moduleId, Map<String, dynamic> input) {
    final rows = _fallbackStore[moduleId] ?? <Map<String, dynamic>>[];
    final maxId = rows.isEmpty
        ? 0
        : rows
            .map((row) => (row['id'] as int?) ?? 0)
            .reduce((a, b) => a > b ? a : b);
    rows.add(<String, dynamic>{'id': maxId + 1, ...input});
    _fallbackStore[moduleId] = rows;
  }

  void _localUpdate(String moduleId, int id, Map<String, dynamic> input) {
    final rows = _fallbackStore[moduleId] ?? <Map<String, dynamic>>[];
    final index = rows.indexWhere((row) => row['id'] == id);
    if (index < 0) {
      return;
    }
    rows[index] = <String, dynamic>{...rows[index], ...input, 'id': id};
    _fallbackStore[moduleId] = rows;
  }

  void _localDelete(String moduleId, int id) {
    final rows = _fallbackStore[moduleId] ?? <Map<String, dynamic>>[];
    rows.removeWhere((row) => row['id'] == id);
    _fallbackStore[moduleId] = rows;
  }

  List<Map<String, dynamic>> _normalizeRows(
    dynamic raw, {
    required bool singleObjectAsList,
  }) {
    if (raw is List) {
      return raw
          .whereType<Map<String, dynamic>>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    }

    if (raw is Map<String, dynamic>) {
      final listDirect = raw['list'];
      if (listDirect is List) {
        return listDirect
            .whereType<Map<String, dynamic>>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList();
      }

      final items = raw['items'];
      if (items is List) {
        return items
            .whereType<Map<String, dynamic>>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList();
      }

      final data = raw['data'];
      if (data is List) {
        return data
            .whereType<Map<String, dynamic>>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList();
      }
      if (data is Map<String, dynamic>) {
        final nestedList = data['list'];
        if (nestedList is List) {
          return nestedList
              .whereType<Map<String, dynamic>>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList();
        }
      }

      if (singleObjectAsList) {
        return <Map<String, dynamic>>[Map<String, dynamic>.from(raw)];
      }
    }

    return <Map<String, dynamic>>[];
  }

  List<Map<String, dynamic>> _withAutoId(List<Map<String, dynamic>> rows) {
    return rows.asMap().entries.map((entry) {
      final row = Map<String, dynamic>.from(entry.value);
      if (row['id'] == null) {
        row['id'] = entry.key + 1;
      }
      final idValue = row['id'];
      if (idValue is String) {
        row['id'] = int.tryParse(idValue) ?? (entry.key + 1);
      }
      return row;
    }).toList();
  }

  Map<String, dynamic> _normalizeRowByModule(
    String moduleId,
    Map<String, dynamic> row,
  ) {
    switch (moduleId) {
      case 'link-router':
        return <String, dynamic>{
          ...row,
          'id': _intOrDefault(_pickFirst(row, <String>['id']), 1),
          'link': _stringOrEmpty(
              _pickFirst(row, <String>['link', 'url', 'route', 'path'])),
          'root':
              _stringOrEmpty(_pickFirst(row, <String>['root', 'root_path', 'link_root'])),
          'domain': _stringOrEmpty(_pickFirst(row, <String>['domain', 'host'])),
          'meta': _stringOrEmpty(_pickFirst(row, <String>['meta', 'theme'])),
          'status': _intOrDefault(_pickFirst(row, <String>['status']), 0),
          'updated_at': _stringOrEmpty(
              _pickFirst(row, <String>['updated_at', 'updatedAt', 'created_at', 'createdAt'])),
        };
      case 'page-info':
        final dynamic metaDataRaw =
            _pickFirst(row, <String>['metaData', 'meta_data', 'metadata']);
        return <String, dynamic>{
          ...row,
          'id': _intOrDefault(_pickFirst(row, <String>['id']), 1),
          'link':
              _stringOrEmpty(_pickFirst(row, <String>['link', 'url', 'path'])),
          'title': _stringOrEmpty(_pickFirst(row, <String>['title', 'name'])),
          'meta': _stringOrEmpty(
              _pickFirst(row, <String>['meta', 'theme', 'meta_title'])),
          'description': _stringOrEmpty(
            _pickFirst(row, <String>['description', 'desc']),
          ),
          'summary': _stringOrEmpty(_pickFirst(row, <String>['summary'])),
          'content':
              _stringOrEmpty(_pickFirst(row, <String>['content', 'body'])),
          'thumbnail_path': _stringOrEmpty(
            _pickFirst(row, <String>[
              'thumbnail_path',
              'thumbnailPath',
              'main_image',
              'image',
              'thumb'
            ]),
          ),
          'metaData': metaDataRaw,
          'updated_at': _stringOrEmpty(
              _pickFirst(row, <String>['updated_at', 'updatedAt'])),
        };
      case 'metadata':
        return <String, dynamic>{
          ...row,
          'id': _intOrDefault(_pickFirst(row, <String>['id']), 1),
          'prefix': _stringOrEmpty(_pickFirst(row, <String>['prefix'])),
          'theme': _stringOrEmpty(_pickFirst(row, <String>['theme', 'title'])),
          'content':
              _stringOrEmpty(_pickFirst(row, <String>['content', 'value'])),
          'updated_at': _stringOrEmpty(
              _pickFirst(row, <String>['updated_at', 'updatedAt'])),
        };
      case 'text-library':
        return <String, dynamic>{
          ...row,
          'id': _intOrDefault(_pickFirst(row, <String>['id']), 1),
          'title': _stringOrEmpty(_pickFirst(row, <String>['title', 'label'])),
          'label': _stringOrEmpty(_pickFirst(row, <String>['label'])),
          'type': _stringOrEmpty(_pickFirst(row, <String>['type'])),
          'content': _stringOrEmpty(_pickFirst(row, <String>[
            'content',
            'text',
            'body',
            'desc',
            'description',
            'html',
            'summary',
            'preview',
            'value',
            'remark',
            'memo',
            'text_content',
            'message',
          ])),
          'updated_at': _stringOrEmpty(
              _pickFirst(row, <String>['updated_at', 'updatedAt'])),
        };
      case 'template-library':
        return <String, dynamic>{
          ...row,
          'id': _intOrDefault(_pickFirst(row, <String>['id']), 1),
          'title': _stringOrEmpty(_pickFirst(row, <String>['title'])),
          'label': _stringOrEmpty(_pickFirst(row, <String>['label'])),
          'type': _stringOrEmpty(_pickFirst(row, <String>['type'])),
          'content': _stringOrEmpty(_pickFirst(row, <String>['content'])),
          'thumbnail_path': _stringOrEmpty(
              _pickFirst(row, <String>['thumbnail_path', 'thumbnailPath']),
          ),
          'class_id': _intOrDefault(_pickFirst(row, <String>['class_id']), 0),
          'updated_at': _stringOrEmpty(
              _pickFirst(row, <String>['updated_at', 'updatedAt'])),
        };
      case 'page-module':
        return <String, dynamic>{
          ...row,
          'id': _intOrDefault(_pickFirst(row, <String>['id']), 1),
          'title': _stringOrEmpty(_pickFirst(row, <String>['title'])),
          'label': _stringOrEmpty(_pickFirst(row, <String>['label'])),
          'type': _stringOrEmpty(_pickFirst(row, <String>['type'])),
          'content': _stringOrEmpty(_pickFirst(row, <String>['content'])),
          'thumbnail_path': _stringOrEmpty(
              _pickFirst(row, <String>['thumbnail_path', 'thumbnailPath'])),
          'updated_at': _stringOrEmpty(
              _pickFirst(row, <String>['updated_at', 'updatedAt'])),
        };
      case 'file-library':
        final fileName = _stringOrEmpty(_pickFirst(row, <String>['name']));
        final fileLink = _stringOrEmpty(_pickFirst(row, <String>['link', 'url']));
        String ext = _stringOrEmpty(_pickFirst(row, <String>['extension']));
        if (ext.startsWith('.')) {
          ext = ext.substring(1);
        }
        if (ext.isEmpty) {
          String pickExt(String text) {
            final value = text.trim().toLowerCase();
            final idx = value.lastIndexOf('.');
            if (idx < 0 || idx >= value.length - 1) {
              return '';
            }
            return value.substring(idx + 1);
          }

          ext = pickExt(fileName);
          if (ext.isEmpty) {
            ext = pickExt(fileLink);
          }
        }
        return <String, dynamic>{
          ...row,
          'id': _intOrDefault(_pickFirst(row, <String>['id']), 1),
          'name': fileName,
          'path': _stringOrEmpty(_pickFirst(row, <String>['path'])),
          'link': fileLink,
          'extension': ext,
          'size': _pickFirst(row, <String>['size'])?.toString() ?? '',
          'updated_at': _stringOrEmpty(
              _pickFirst(row, <String>['updated_at', 'updatedAt'])),
          'created_at': _stringOrEmpty(
              _pickFirst(row, <String>['created_at', 'createdAt'])),
        };
      case 'tokens':
        return <String, dynamic>{
          ...row,
          'id': _intOrDefault(_pickFirst(row, <String>['id', 'idx']), 1),
          'title': _stringOrEmpty(
              _pickFirst(row, <String>['title', 'name', 'label'])),
          'token': _stringOrEmpty(
              _pickFirst(row, <String>['token', 'value', 'key'])),
        };
      case 'ai-config':
        return <String, dynamic>{
          ...row,
          'id': _intOrDefault(_pickFirst(row, <String>['id']), 1),
          'scene': _stringOrEmpty(
              _pickFirst(row, <String>['scene', 'name', 'type', 'title'])),
          'prompt': _stringOrEmpty(
              _pickFirst(row, <String>['prompt', 'content', 'text', 'value'])),
        };
      case 'cloudflare':
        return <String, dynamic>{
          ...row,
          'id': _intOrDefault(_pickFirst(row, <String>['id']), 1),
          'email': _stringOrEmpty(
              _pickFirst(row, <String>['email', 'account', 'account_email'])),
          'api_key': _stringOrEmpty(
              _pickFirst(row, <String>['api_key', 'apiKey', 'token'])),
        };
      case 'domains':
        return <String, dynamic>{
          ...row,
          'id': _intOrNull(_pickFirst(row, <String>['id'])),
          'zone_id': _stringOrEmpty(_pickFirst(row, <String>['id'])),
          'name': _stringOrEmpty(_pickFirst(row, <String>['name'])),
          'status': _stringOrEmpty(_pickFirst(row, <String>['status'])),
          'server_ip': _stringOrEmpty(_pickFirst(row, <String>['server_ip'])),
          'name_servers':
              _stringOrEmpty(_pickFirst(row, <String>['name_servers'])),
        };
      case 'tasks':
        return <String, dynamic>{
          ...row,
          'id': _intOrDefault(_pickFirst(row, <String>['id']), 1),
          'title': _stringOrEmpty(_pickFirst(row, <String>['title', 'name'])),
          'status': _pickFirst(row, <String>['status'])?.toString() ?? '',
          'progress': _pickFirst(row, <String>['progress'])?.toString() ?? '',
          'updated_at': _stringOrEmpty(
              _pickFirst(row, <String>['updated_at', 'updatedAt'])),
        };
      default:
        return row;
    }
  }

  Map<String, dynamic> _normalizeWritePayload(
    String moduleId,
    Map<String, dynamic> input, {
    int? id,
    String? remoteId,
  }) {
    final payload = <String, dynamic>{...input};
    if (id != null) {
      payload['id'] = id;
    }

    switch (moduleId) {
      case 'link-router':
        final link = payload['link']?.toString().trim();
        if (id == null && link != null && link.isNotEmpty) {
          return <String, dynamic>{
            'links': link,
          };
        }
        return <String, dynamic>{
          ...payload,
          if (payload['link'] != null) 'url': payload['link'],
          if (payload['meta'] != null) 'meta': payload['meta'],
          if (payload['theme'] != null) 'meta': payload['theme'],
        };
      case 'page-info':
        return <String, dynamic>{
          ...payload,
          if (payload['id'] != null) 'id': payload['id'],
          if (payload['link'] != null) 'link': payload['link'],
          if (payload['title'] != null) 'title': payload['title'],
          if (payload['description'] != null)
            'description': payload['description'],
          if (payload['summary'] != null) 'summary': payload['summary'],
          if (payload['content'] != null) 'content': payload['content'],
          if (payload['thumbnail_path'] != null)
            'thumbnail_path': payload['thumbnail_path'],
        };
      case 'metadata':
        return <String, dynamic>{
          ...payload,
          if (payload['prefix'] != null) 'prefix': payload['prefix'],
          if (payload['theme'] != null) 'theme': payload['theme'],
          if (payload['content'] != null) 'content': payload['content'],
        };
      case 'text-library':
        return <String, dynamic>{
          ...payload,
          if (payload['title'] != null) 'title': payload['title'],
          if (payload['label'] != null) 'label': payload['label'],
          if (payload['content'] != null) 'content': payload['content'],
        };
      case 'template-library':
        return <String, dynamic>{
          ...payload,
          if (payload['title'] != null) 'title': payload['title'],
          if (payload['label'] != null) 'label': payload['label'],
          if (payload['content'] != null) 'content': payload['content'],
          if (payload['type'] != null) 'type': payload['type'],
          if (payload['class_id'] != null) 'class_id': payload['class_id'],
          if (payload['thumbnail_path'] != null)
            'thumbnail_path': payload['thumbnail_path'],
        };
      case 'page-module':
        return <String, dynamic>{
          ...payload,
          if (payload['id'] != null) 'id': payload['id'],
          if (payload['title'] != null) 'title': payload['title'],
          if (payload['label'] != null) 'label': payload['label'],
          if (payload['type'] != null) 'type': payload['type'],
          if (payload['content'] != null) 'content': payload['content'],
        };
      case 'file-library':
        return <String, dynamic>{
          ...payload,
          if (payload['name'] != null) 'name': payload['name'],
          if (payload['extension'] != null) 'extension': payload['extension'],
        };
      case 'tokens':
        return <String, dynamic>{
          ...payload,
          if (payload['title'] != null) 'name': payload['title'],
          if (payload['token'] != null) 'value': payload['token'],
        };
      case 'ai-config':
        return <String, dynamic>{
          ...payload,
          if (payload['scene'] != null) 'name': payload['scene'],
          if (payload['prompt'] != null) 'content': payload['prompt'],
        };
      case 'cloudflare':
        return <String, dynamic>{
          ...payload,
          if (payload['api_key'] != null) 'apiKey': payload['api_key'],
          if (payload['email'] != null) 'account_email': payload['email'],
        };
      case 'domains':
        return <String, dynamic>{
          ...payload,
          if (payload['name'] != null) 'name': payload['name'],
          if (remoteId != null && remoteId.isNotEmpty) 'id': remoteId,
          if (payload['server_ip'] != null) 'server_ip': payload['server_ip'],
          if (payload['proxied'] != null) 'proxied': payload['proxied'],
        };
      default:
        return payload;
    }
  }

  dynamic _pickFirst(Map<String, dynamic> row, List<String> keys) {
    for (final key in keys) {
      final value = row[key];
      if (value == null) {
        continue;
      }
      if (value is String && value.trim().isEmpty) {
        continue;
      }
      return value;
    }
    return null;
  }

  String _stringOrEmpty(dynamic value) {
    if (value == null) {
      return '';
    }
    return value.toString();
  }

  int _intOrDefault(dynamic value, int fallback) {
    if (value == null) {
      return fallback;
    }
    if (value is int) {
      return value;
    }
    return int.tryParse(value.toString()) ?? fallback;
  }

  int? _intOrNull(dynamic value) {
    if (value == null) {
      return null;
    }
    if (value is int) {
      return value;
    }
    return int.tryParse(value.toString());
  }

  String _resolveRemoteId(String moduleId, int id) {
    if (moduleId != 'domains') {
      return id.toString();
    }
    final rows = _fallbackStore[moduleId] ?? <Map<String, dynamic>>[];
    for (final row in rows) {
      if ((row['id'] as int?) == id) {
        final zoneId = row['zone_id']?.toString().trim();
        if (zoneId != null && zoneId.isNotEmpty) {
          return zoneId;
        }
      }
    }
    return id.toString();
  }
}
