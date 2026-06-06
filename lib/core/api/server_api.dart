import 'package:dio/dio.dart';

import '../network/api_client.dart';

class ServerApi {
  ServerApi(this.client)
      : auth = AuthApi(client),
        content = ContentApi(client),
        links = LinksApi(client),
        settings = SettingsApi(client),
        dns = DnsApi(client),
        plugin = PluginApi(client),
        task = TaskApi(client);

  final ApiClient client;
  final AuthApi auth;
  final ContentApi content;
  final LinksApi links;
  final SettingsApi settings;
  final DnsApi dns;
  final PluginApi plugin;
  final TaskApi task;
}

class AuthApi {
  const AuthApi(this._client);

  final ApiClient _client;

  Future<dynamic> captcha() => _client.post<dynamic>('/auth/captcha');
  Future<dynamic> login(Map<String, dynamic> payload) =>
      _client.post<dynamic>('/auth/login', data: payload);
  Future<dynamic> currentUser() =>
      _client.post<dynamic>('/cms/auth/current-user');
  Future<dynamic> logout() => _client.post<dynamic>('/cms/auth/logout');
  Future<dynamic> refreshToken() =>
      _client.post<dynamic>('/cms/auth/refresh-token');
  Future<dynamic> updateInfo(Map<String, dynamic> payload) =>
      _client.post<dynamic>('/cms/auth/update', data: payload);
  Future<dynamic> updatePassword(Map<String, dynamic> payload) =>
      _client.post<dynamic>('/cms/auth/update-password', data: payload);
}

class ContentApi {
  const ContentApi(this._client);

  final ApiClient _client;

  Future<dynamic> batchDeleteSiteFile(List<int> ids) =>
      _client.post<dynamic>('/cms/content/batch-delete-site-file',
          data: <String, dynamic>{'ids': ids});
  Future<dynamic> batchDeleteSitePath(List<int> ids) =>
      _client.post<dynamic>('/cms/content/batch-delete-site-path',
          data: <String, dynamic>{'ids': ids});
  Future<dynamic> batchDeleteSiteText(List<int> ids) =>
      _client.post<dynamic>('/cms/content/batch-delete-site-text',
          data: <String, dynamic>{'ids': ids});
  Future<dynamic> batchDeleteSiteTmpl(List<int> ids) =>
      _client.post<dynamic>('/cms/content/batch-delete-site-tmpl',
          data: <String, dynamic>{'ids': ids});

  Future<dynamic> createSiteFile({
    required MultipartFile upload,
    required String path,
  }) {
    return _client.postFormData<dynamic>(
      '/cms/content/create-site-file',
      data: FormData.fromMap(<String, dynamic>{
        'upload': upload,
        'path': path,
      }),
    );
  }

  Future<dynamic> createSitePath(Map<String, dynamic> payload) =>
      _client.post<dynamic>('/cms/content/create-site-path', data: payload);
  Future<dynamic> createSiteText(Map<String, dynamic> payload) =>
      _client.post<dynamic>('/cms/content/create-site-text', data: payload);
  Future<dynamic> createSiteTmpl(Map<String, dynamic> payload) =>
      _client.post<dynamic>('/cms/content/create-site-tmpl', data: payload);
  Future<dynamic> createSiteTmplClass(Map<String, dynamic> payload) => _client
      .post<dynamic>('/cms/content/create-site-tmpl-class', data: payload);

  Future<dynamic> deleteAllSiteFile() =>
      _client.post<dynamic>('/cms/content/delete-all-site-file',
          data: <String, dynamic>{'clear_all': true});
  Future<dynamic> deleteAllSitePath() =>
      _client.post<dynamic>('/cms/content/delete-all-site-path',
          data: <String, dynamic>{'clear_all': true});
  Future<dynamic> deleteAllSiteText() =>
      _client.post<dynamic>('/cms/content/delete-all-site-text',
          data: <String, dynamic>{'clear_all': true});
  Future<dynamic> deleteAllSiteTmpl() =>
      _client.post<dynamic>('/cms/content/delete-all-site-tmpl',
          data: <String, dynamic>{'clear_all': true});

  Future<dynamic> deleteSiteTmplClass(int id) =>
      _client.post<dynamic>('/cms/content/delete-site-tmpl-class',
          data: <String, dynamic>{'id': id});
  Future<dynamic> getAllSiteTmplClass() =>
      _client.post<dynamic>('/cms/content/get-all-site-tmpl-class');

  Future<dynamic> getSiteFileList(Map<String, dynamic> payload) =>
      _client.post<dynamic>('/cms/content/get-site-file-list', data: payload);
  Future<dynamic> getSiteFileListFields() =>
      _client.post<dynamic>('/cms/content/get-site-file-list-fields');
  Future<dynamic> getSitePathList() =>
      _client.post<dynamic>('/cms/content/get-site-path-list');
  Future<dynamic> getSiteTextById(int id) =>
      _client.post<dynamic>('/cms/content/get-site-text-by-id',
          data: <String, dynamic>{'id': id});
  Future<dynamic> getSiteTextList(Map<String, dynamic> payload) =>
      _client.post<dynamic>('/cms/content/get-site-text-list', data: payload);
  Future<dynamic> getSiteTextListFields() =>
      _client.post<dynamic>('/cms/content/get-site-text-list-fields');
  Future<dynamic> getSiteTmplById(int id) =>
      _client.post<dynamic>('/cms/content/get-site-tmpl-by-id',
          data: <String, dynamic>{'id': id});
  Future<dynamic> getSiteTmplList(Map<String, dynamic> payload) =>
      _client.post<dynamic>('/cms/content/get-site-tmpl-list', data: payload);
  Future<dynamic> getSiteTmplListFields() =>
      _client.post<dynamic>('/cms/content/get-site-tmpl-list-fields');

  /// 站点页面（内容管理-站点页面）
  Future<dynamic> batchDeleteSitePage(List<int> ids) =>
      _client.post<dynamic>(
        '/cms/content/batch-delete-site-page',
        data: <String, dynamic>{'ids': ids},
      );

  Future<dynamic> createSitePage(Map<String, dynamic> payload) =>
      _client.post<dynamic>('/cms/content/create-site-page', data: payload);

  Future<dynamic> deleteAllSitePage() =>
      _client.post<dynamic>(
        '/cms/content/delete-all-site-page',
        data: <String, dynamic>{'clear_all': true},
      );

  Future<dynamic> getSitePageById(int id) =>
      _client.post<dynamic>(
        '/cms/content/get-site-page-by-id',
        data: <String, dynamic>{'id': id},
      );

  Future<dynamic> getSitePageList(Map<String, dynamic> payload) =>
      _client.post<dynamic>(
        '/cms/content/get-site-page-list',
        data: payload,
      );

  Future<dynamic> getSitePageListFields() =>
      _client.post<dynamic>('/cms/content/get-site-page-list-fields');

  Future<dynamic> updateSitePage(Map<String, dynamic> payload) =>
      _client.post<dynamic>('/cms/content/update-site-page', data: payload);

  Future<dynamic> updateSiteFile(Map<String, dynamic> payload) =>
      _client.post<dynamic>('/cms/content/update-site-file', data: payload);
  Future<dynamic> updateSitePath(Map<String, dynamic> payload) =>
      _client.post<dynamic>('/cms/content/update-site-path', data: payload);
  Future<dynamic> updateSiteText(Map<String, dynamic> payload) =>
      _client.post<dynamic>('/cms/content/update-site-text', data: payload);
  Future<dynamic> updateSiteTmpl(Map<String, dynamic> payload) =>
      _client.post<dynamic>('/cms/content/update-site-tmpl', data: payload);
  Future<dynamic> updateSiteTmplClass(Map<String, dynamic> payload) => _client
      .post<dynamic>('/cms/content/update-site-tmpl-class', data: payload);
}

class LinksApi {
  const LinksApi(this._client);

  final ApiClient _client;

  Future<dynamic> batchDeleteLinkRouter(List<int> ids) =>
      _client.post<dynamic>('/cms/links/batch-delete-link-router',
          data: <String, dynamic>{'ids': ids});
  Future<dynamic> batchDeleteMetaData(List<int> ids) =>
      _client.post<dynamic>('/cms/links/batch-delete-meta-data',
          data: <String, dynamic>{'ids': ids});
  Future<dynamic> batchDeletePageInfo(List<String> links) =>
      _client.post<dynamic>('/cms/links/batch-delete-page-info',
          data: <String, dynamic>{'links': links});
  Future<dynamic> clearMetaData() =>
      _client.post<dynamic>('/cms/links/clear-meta-data');
  Future<dynamic> clearPageInfo() =>
      _client.post<dynamic>('/cms/links/clear-page-info');

  Future<dynamic> createLinkRouter(String links) =>
      _client.post<dynamic>('/cms/links/create-link-router',
          data: <String, dynamic>{'links': links});
  Future<dynamic> deleteAllLinkRouter() =>
      _client.post<dynamic>('/cms/links/delete-all-link-router',
          data: <String, dynamic>{'clear_all': true});

  Future<dynamic> exportLinkClass() =>
      _client.post<dynamic>('/cms/links/export-link-class');
  Future<dynamic> exportLinkDomain() =>
      _client.post<dynamic>('/cms/links/export-link-domain');
  Future<dynamic> exportLinkItem() =>
      _client.post<dynamic>('/cms/links/export-link-item');
  Future<dynamic> exportLinkRoot() =>
      _client.post<dynamic>('/cms/links/export-link-root');

  Future<dynamic> getLinkRouterList(Map<String, dynamic> payload) =>
      _client.post<dynamic>('/cms/links/get-link-router-list', data: payload);
  Future<dynamic> getLinkRouterListFields() =>
      _client.post<dynamic>('/cms/links/get-link-router-list-fields');

  Future<dynamic> getMetaDataById(int id) =>
      _client.post<dynamic>('/cms/links/get-meta-data-by-id',
          data: <String, dynamic>{'id': id});
  Future<dynamic> getMetaDataList(Map<String, dynamic> payload) =>
      _client.post<dynamic>('/cms/links/get-meta-data-list', data: payload);
  Future<dynamic> getMetaDataListFields() =>
      _client.post<dynamic>('/cms/links/get-meta-data-list-fields');

  Future<dynamic> getPageCommentList(String link) =>
      _client.post<dynamic>('/cms/links/get-page-comment-list',
          data: <String, dynamic>{'link': link});
  Future<dynamic> getPageInfoList(Map<String, dynamic> payload) =>
      _client.post<dynamic>('/cms/links/get-page-info-list', data: payload);
  Future<dynamic> getPageInfoById(int id) =>
      _client.post<dynamic>('/cms/links/get-page-info-by-id',
          data: <String, dynamic>{'id': id});
  Future<dynamic> getPageInfoListFields() =>
      _client.post<dynamic>('/cms/links/get-page-info-list-fields');
  Future<dynamic> getPageParagraphList(String link) =>
      _client.post<dynamic>('/cms/links/get-page-paragraph-list',
          data: <String, dynamic>{'link': link});
  Future<dynamic> deletePageComment(int id) =>
      _client.post<dynamic>('/cms/links/delete-page-comment',
          data: <String, dynamic>{'id': id});
  Future<dynamic> deletePageParagraph(int id) =>
      _client.post<dynamic>('/cms/links/delete-page-paragraph',
          data: <String, dynamic>{'id': id});

  Future<dynamic> updateAllLinkRouterStatus(int status) =>
      _client.post<dynamic>(
        '/cms/links/update-all-link-router-status',
        data: <String, dynamic>{'status': status},
      );
  Future<dynamic> updateLinkRouter(Map<String, dynamic> payload) =>
      _client.post<dynamic>('/cms/links/update-link-router', data: payload);
  Future<dynamic> updateMetaData(Map<String, dynamic> payload) =>
      _client.post<dynamic>('/cms/links/update-meta-data', data: payload);
  Future<dynamic> updatePageInfo(Map<String, dynamic> payload) =>
      _client.post<dynamic>('/cms/links/update-page-info', data: payload);
}

class SettingsApi {
  const SettingsApi(this._client);

  final ApiClient _client;

  Future<dynamic> batchDeleteTokens(List<int> ids) =>
      _client.post<dynamic>('/cms/settings/batch-delete-tokens',
          data: <String, dynamic>{'ids': ids});
  Future<dynamic> createToken(Map<String, dynamic> payload) =>
      _client.post<dynamic>('/cms/settings/create-token', data: payload);
  Future<dynamic> getAiConfig() =>
      _client.post<dynamic>('/cms/settings/get-ai-config');
  Future<dynamic> getCloudflareConfig() =>
      _client.post<dynamic>('/cms/settings/get-cloudflare-config');
  Future<dynamic> getMetaDataApiConfig() =>
      _client.post<dynamic>('/cms/settings/get-meta-data-api-config');
  Future<dynamic> getTokens() =>
      _client.post<dynamic>('/cms/settings/get-tokens');
  Future<dynamic> updateAiConfig(Map<String, dynamic> payload) =>
      _client.post<dynamic>('/cms/settings/update-ai-config', data: payload);
  Future<dynamic> updateCloudflareConfig(Map<String, dynamic> payload) =>
      _client.post<dynamic>('/cms/settings/update-cloudflare-config',
          data: payload);
  Future<dynamic> updateMetaDataApiConfig(Map<String, dynamic> payload) =>
      _client.post<dynamic>('/cms/settings/update-meta-data-api-config',
          data: payload);
  Future<dynamic> updateToken(Map<String, dynamic> payload) =>
      _client.post<dynamic>('/cms/settings/update-token', data: payload);
}

class DnsApi {
  const DnsApi(this._client);

  final ApiClient _client;

  Future<dynamic> batchDeleteDomain(List<String> ids) =>
      _client.post<dynamic>('/cms/dns/batch-delete-domain',
          data: <String, dynamic>{'ids': ids});
  Future<dynamic> createDomain(String name) =>
      _client.post<dynamic>('/cms/dns/create-domain',
          data: <String, dynamic>{'name': name});
  Future<dynamic> listDomain({required int page, required int size}) =>
      _client.post<dynamic>('/cms/dns/list-domain',
          data: <String, dynamic>{'page': page, 'size': size});
  Future<dynamic> resolveDomain({
    required String id,
    required bool proxied,
    required String serverIp,
  }) {
    return _client.post<dynamic>(
      '/cms/dns/resolve-domain',
      data: <String, dynamic>{
        'id': id,
        'proxied': proxied,
        'server_ip': serverIp,
      },
    );
  }
}

class PluginApi {
  const PluginApi(this._client);

  final ApiClient _client;

  Future<dynamic> genLink(Map<String, dynamic> payload) =>
      _client.post<dynamic>('/cms/plugin/genlink', data: payload);
  Future<dynamic> genPage() => _client.post<dynamic>('/cms/plugin/genpage');
}

class TaskApi {
  const TaskApi(this._client);

  final ApiClient _client;

  Future<dynamic> batchDeleteTask(List<int> ids) =>
      _client.post<dynamic>('/cms/task/batch-delete-task',
          data: <String, dynamic>{'ids': ids});
  Future<dynamic> cancelTask(int id) =>
      _client.post<dynamic>('/cms/task/cancel-task',
          data: <String, dynamic>{'id': id});
  Future<dynamic> getTaskDetail(int id) =>
      _client.post<dynamic>('/cms/task/get-task-detail',
          data: <String, dynamic>{'id': id});
  Future<dynamic> getTaskList(Map<String, dynamic> payload) =>
      _client.post<dynamic>('/cms/task/get-task-list', data: payload);
  Future<dynamic> getTaskListFields() =>
      _client.post<dynamic>('/cms/task/get-task-list-fields');
}
