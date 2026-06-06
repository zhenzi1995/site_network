typedef ListPayloadBuilder = Map<String, dynamic> Function(
  String keyword, {
  String? searchField,
});
typedef IdPayloadBuilder = Map<String, dynamic> Function(int id);

class ModuleApiConfig {
  const ModuleApiConfig({
    required this.listPath,
    this.detailPath,
    this.createPath,
    this.updatePath,
    this.deletePath,
    this.listPayloadBuilder,
    this.detailPayloadBuilder,
    this.deletePayloadBuilder,
    this.singleObjectAsList = false,
  });

  final String listPath;
  final String? detailPath;
  final String? createPath;
  final String? updatePath;
  final String? deletePath;
  final ListPayloadBuilder? listPayloadBuilder;
  final IdPayloadBuilder? detailPayloadBuilder;
  final IdPayloadBuilder? deletePayloadBuilder;
  final bool singleObjectAsList;
}

Map<String, dynamic> defaultListPayload(
  String keyword, {
  String? searchField,
}) {
  return <String, dynamic>{
    'page': 1,
    'size': 10,
    'sort': 'created_at DESC',
    if (keyword.trim().isNotEmpty) 'keyword': keyword.trim(),
  };
}

Map<String, dynamic> defaultIdPayload(int id) {
  return <String, dynamic>{'id': id};
}

Map<String, dynamic> defaultIdsPayload(int id) {
  return <String, dynamic>{'ids': <int>[id]};
}

Map<String, dynamic> defaultDomainDeletePayload(int id) {
  return <String, dynamic>{'ids': <String>[id.toString()]};
}

Map<String, dynamic> linkRouterListPayload(
  String keyword, {
  String? searchField,
}) {
  return <String, dynamic>{
    'page': 1,
    'size': 10,
    'sort': 'created_at DESC',
    if (keyword.trim().isNotEmpty) 'domain': keyword.trim(),
  };
}

Map<String, dynamic> pageInfoListPayload(
  String keyword, {
  String? searchField,
}) {
  return <String, dynamic>{
    'page': 1,
    'size': 10,
    'sort': 'created_at DESC',
    if (keyword.trim().isNotEmpty) 'link': keyword.trim(),
  };
}

Map<String, dynamic> siteTextListPayload(
  String keyword, {
  String? searchField,
}) {
  final String t = keyword.trim();
  final String raw = (searchField == null || searchField.trim().isEmpty)
      ? 'title'
      : searchField.trim();
  const Set<String> kAllowed = <String>{'title', 'label'};
  final String key = kAllowed.contains(raw) ? raw : 'title';
  return <String, dynamic>{
    'page': 1,
    'size': 10,
    'sort': 'created_at DESC',
    if (t.isNotEmpty) key: t,
  };
}

Map<String, dynamic> siteTmplListPayload(
  String keyword, {
  String? searchField,
}) {
  return <String, dynamic>{
    'page': 1,
    'size': 10,
    'sort': 'created_at DESC',
    if (keyword.trim().isNotEmpty) 'label': keyword.trim(),
  };
}

Map<String, dynamic> siteFileListPayload(
  String keyword, {
  String? searchField,
}) {
  return <String, dynamic>{
    'page': 1,
    'size': 10,
    'sort': 'created_at DESC',
    if (keyword.trim().isNotEmpty) 'name': keyword.trim(),
    if (keyword.trim().isNotEmpty) 'link': keyword.trim(),
  };
}

Map<String, dynamic> dnsListPayload(
  String keyword, {
  String? searchField,
}) {
  return const <String, dynamic>{
    'page': 1,
    'size': 10,
  };
}

Map<String, dynamic> taskListPayload(
  String keyword, {
  String? searchField,
}) {
  return <String, dynamic>{
    'page': 1,
    'size': 10,
    'sort': 'created_at DESC',
    if (keyword.trim().isNotEmpty) 'title': keyword.trim(),
  };
}

/// 与 `/cms/content/get-site-page-list` 文档一致：`title` / `label` / `type` 等为可选筛选字段。
Map<String, dynamic> sitePageListPayload(
  String keyword, {
  String? searchField,
}) {
  final String t = keyword.trim();
  final String raw = (searchField == null || searchField.trim().isEmpty)
      ? 'title'
      : searchField.trim();
  const Set<String> kAllowed = <String>{'title', 'label', 'type'};
  final String field = kAllowed.contains(raw) ? raw : 'title';
  return <String, dynamic>{
    'page': 1,
    'size': 500,
    'sort': 'created_at DESC',
    if (t.isNotEmpty) field: t,
  };
}

final Map<String, ModuleApiConfig> moduleApiMap = <String, ModuleApiConfig>{
  'link-router': const ModuleApiConfig(
    listPath: '/cms/links/get-link-router-list',
    createPath: '/cms/links/create-link-router',
    updatePath: '/cms/links/update-link-router',
    deletePath: '/cms/links/batch-delete-link-router',
    listPayloadBuilder: linkRouterListPayload,
    deletePayloadBuilder: defaultIdsPayload,
  ),
  'page-info': const ModuleApiConfig(
    listPath: '/cms/links/get-page-info-list',
    updatePath: '/cms/links/update-page-info',
    listPayloadBuilder: pageInfoListPayload,
  ),
  'text-library': const ModuleApiConfig(
    listPath: '/cms/content/get-site-text-list',
    detailPath: '/cms/content/get-site-text-by-id',
    createPath: '/cms/content/create-site-text',
    updatePath: '/cms/content/update-site-text',
    deletePath: '/cms/content/batch-delete-site-text',
    listPayloadBuilder: siteTextListPayload,
    detailPayloadBuilder: defaultIdPayload,
    deletePayloadBuilder: defaultIdsPayload,
  ),
  'template-library': const ModuleApiConfig(
    listPath: '/cms/content/get-site-tmpl-list',
    detailPath: '/cms/content/get-site-tmpl-by-id',
    createPath: '/cms/content/create-site-tmpl',
    updatePath: '/cms/content/update-site-tmpl',
    deletePath: '/cms/content/batch-delete-site-tmpl',
    listPayloadBuilder: siteTmplListPayload,
    detailPayloadBuilder: defaultIdPayload,
    deletePayloadBuilder: defaultIdsPayload,
  ),
  'file-library': const ModuleApiConfig(
    listPath: '/cms/content/get-site-file-list',
    updatePath: '/cms/content/update-site-file',
    deletePath: '/cms/content/batch-delete-site-file',
    listPayloadBuilder: siteFileListPayload,
    deletePayloadBuilder: defaultIdsPayload,
  ),
  'page-module': const ModuleApiConfig(
    listPath: '/cms/content/get-site-page-list',
    detailPath: '/cms/content/get-site-page-by-id',
    createPath: '/cms/content/create-site-page',
    updatePath: '/cms/content/update-site-page',
    deletePath: '/cms/content/batch-delete-site-page',
    listPayloadBuilder: sitePageListPayload,
    detailPayloadBuilder: defaultIdPayload,
    deletePayloadBuilder: defaultIdsPayload,
  ),
  'tokens': const ModuleApiConfig(
    listPath: '/cms/settings/get-tokens',
    createPath: '/cms/settings/create-token',
    updatePath: '/cms/settings/update-token',
    deletePath: '/cms/settings/batch-delete-tokens',
    deletePayloadBuilder: defaultIdsPayload,
  ),
  'ai-config': const ModuleApiConfig(
    listPath: '/cms/settings/get-ai-config',
    updatePath: '/cms/settings/update-ai-config',
    singleObjectAsList: true,
  ),
  'cloudflare': const ModuleApiConfig(
    listPath: '/cms/settings/get-cloudflare-config',
    updatePath: '/cms/settings/update-cloudflare-config',
    singleObjectAsList: true,
  ),
  'domains': const ModuleApiConfig(
    listPath: '/cms/dns/list-domain',
    createPath: '/cms/dns/create-domain',
    updatePath: '/cms/dns/resolve-domain',
    deletePath: '/cms/dns/batch-delete-domain',
    listPayloadBuilder: dnsListPayload,
    deletePayloadBuilder: defaultDomainDeletePayload,
  ),
  'tasks': const ModuleApiConfig(
    listPath: '/cms/task/get-task-list',
    updatePath: '/cms/task/cancel-task',
    deletePath: '/cms/task/batch-delete-task',
    listPayloadBuilder: taskListPayload,
    deletePayloadBuilder: defaultIdsPayload,
  ),
};
