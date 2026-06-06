// ignore_for_file: prefer_const_constructors

import 'real_module_models.dart';

class RealModuleRegistry {
  const RealModuleRegistry._();

  static final Map<String, RealModuleConfig> all = <String, RealModuleConfig>{
    'link-router': RealModuleConfig(
      id: 'link-router',
      title: '链接路由',
      fields: const <RealModuleField>[
        RealModuleField(key: 'id', label: 'ID', type: RealFieldType.number, readonly: true),
        RealModuleField(key: 'link', label: '链接', required: true),
        RealModuleField(key: 'root', label: '根域名'),
        RealModuleField(key: 'domain', label: '域名'),
        RealModuleField(key: 'status', label: '状态'),
        RealModuleField(key: 'updated_at', label: '更新时间'),
      ],
      seedRows: <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 1,
          'link': '/p/led-light-01',
          'root': '/p',
          'domain': 'demo-a.com',
          'status': 1,
          'updated_at': '2026-04-18 14:00:00',
        },
        <String, dynamic>{
          'id': 2,
          'link': '/p/solar-panel-22',
          'root': '/p',
          'domain': 'demo-b.com',
          'status': 0,
          'updated_at': '2026-04-18 13:30:00',
        },
      ],
    ),
    'page-info': RealModuleConfig(
      id: 'page-info',
      title: '页面信息',
      fields: const <RealModuleField>[
        RealModuleField(key: 'id', label: 'ID', type: RealFieldType.number, readonly: true),
        RealModuleField(key: 'link', label: '页面链接', required: true),
        RealModuleField(key: 'title', label: '标题', required: true),
        RealModuleField(key: 'description', label: '描述', type: RealFieldType.multiline),
        RealModuleField(key: 'updated_at', label: '更新时间'),
      ],
      seedRows: <Map<String, dynamic>>[
        <String, dynamic>{'id': 1, 'link': '/p/led-light-01', 'title': 'LED Light', 'description': '工业照明产品页', 'updated_at': '2026-04-18 12:00:00'},
        <String, dynamic>{'id': 2, 'link': '/p/solar-panel-22', 'title': 'Solar Panel', 'description': '光伏组件产品页', 'updated_at': '2026-04-18 11:40:00'},
      ],
    ),
    'text-library': RealModuleConfig(
      id: 'text-library',
      title: '文本库',
      fields: const <RealModuleField>[
        RealModuleField(key: 'id', label: 'ID', type: RealFieldType.number, readonly: true),
        RealModuleField(key: 'title', label: '标题', required: true),
        RealModuleField(key: 'content', label: '内容', type: RealFieldType.multiline, required: true),
        RealModuleField(key: 'updated_at', label: '更新时间'),
      ],
      seedRows: <Map<String, dynamic>>[
        <String, dynamic>{'id': 1, 'title': '关于我们模板', 'content': '我们专注于外贸站群解决方案...', 'updated_at': '2026-04-18 09:30:00'},
      ],
    ),
    'template-library': RealModuleConfig(
      id: 'template-library',
      title: '模板库',
      fields: const <RealModuleField>[
        RealModuleField(key: 'id', label: 'ID', type: RealFieldType.number, readonly: true),
        RealModuleField(key: 'title', label: '标题', required: true),
        RealModuleField(key: 'label', label: '标识', required: true),
        RealModuleField(key: 'type', label: '类型'),
        RealModuleField(key: 'updated_at', label: '更新时间'),
      ],
      seedRows: <Map<String, dynamic>>[
        <String, dynamic>{'id': 1, 'title': '产品详情模板A', 'label': 'product_detail_a', 'type': 'detail', 'updated_at': '2026-04-18 08:00:00'},
      ],
    ),
    'file-library': RealModuleConfig(
      id: 'file-library',
      title: '文件库',
      fields: const <RealModuleField>[
        RealModuleField(key: 'id', label: 'ID', type: RealFieldType.number, readonly: true),
        RealModuleField(key: 'name', label: '文件名', required: true),
        RealModuleField(key: 'path', label: '路径', required: true),
        RealModuleField(key: 'size', label: '大小'),
      ],
      seedRows: <Map<String, dynamic>>[
        <String, dynamic>{'id': 1, 'name': 'hero-banner.jpg', 'path': '/assets/banner/hero-banner.jpg', 'size': '128KB'},
      ],
    ),
    'page-module': RealModuleConfig(
      id: 'page-module',
      title: '页面模块',
      fields: const <RealModuleField>[
        RealModuleField(key: 'id', label: 'ID', type: RealFieldType.number, readonly: true),
        RealModuleField(key: 'title', label: '标题', required: true),
        RealModuleField(key: 'label', label: '标识', required: true),
        RealModuleField(key: 'type', label: '类型'),
        RealModuleField(key: 'content', label: '页面内容', type: RealFieldType.multiline),
        RealModuleField(key: 'updated_at', label: '更新时间'),
      ],
      seedRows: <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 1,
          'title': '政策说明',
          'label': 'policy_page',
          'type': 'policy',
          'content': '<html></html>',
          'updated_at': '2026-04-18 10:00:00',
        },
      ],
    ),
    'tokens': RealModuleConfig(
      id: 'tokens',
      title: '站群令牌',
      fields: const <RealModuleField>[
        RealModuleField(key: 'id', label: 'ID', type: RealFieldType.number, readonly: true),
        RealModuleField(key: 'title', label: '名称', required: true),
        RealModuleField(key: 'token', label: '令牌', required: true),
      ],
      seedRows: <Map<String, dynamic>>[
        <String, dynamic>{'id': 1, 'title': '默认令牌', 'token': 'demo-token-123456'},
      ],
    ),
    'ai-config': RealModuleConfig(
      id: 'ai-config',
      title: 'AI 提示词',
      fields: const <RealModuleField>[
        RealModuleField(key: 'id', label: 'ID', type: RealFieldType.number, readonly: true),
        RealModuleField(key: 'scene', label: '场景', required: true),
        RealModuleField(key: 'prompt', label: '提示词', type: RealFieldType.multiline, required: true),
      ],
      seedRows: <Map<String, dynamic>>[
        <String, dynamic>{'id': 1, 'scene': '页面标题生成', 'prompt': '请为以下产品生成简洁有转化率的标题...'},
      ],
    ),
    'cloudflare': RealModuleConfig(
      id: 'cloudflare',
      title: 'Cloudflare',
      fields: const <RealModuleField>[
        RealModuleField(key: 'id', label: 'ID', type: RealFieldType.number, readonly: true),
        RealModuleField(key: 'email', label: '账号邮箱', required: true),
        RealModuleField(key: 'api_key', label: 'API Key', required: true),
      ],
      seedRows: <Map<String, dynamic>>[
        <String, dynamic>{'id': 1, 'email': 'ops@example.com', 'api_key': 'cf-demo-key'},
      ],
      enableCreate: false,
      enableDelete: false,
    ),
    'domains': RealModuleConfig(
      id: 'domains',
      title: '域名管理',
      fields: const <RealModuleField>[
        RealModuleField(key: 'id', label: 'ID', type: RealFieldType.number, readonly: true),
        RealModuleField(key: 'name', label: '域名', required: true),
        RealModuleField(key: 'status', label: '状态'),
        RealModuleField(key: 'server_ip', label: '解析IP'),
      ],
      seedRows: <Map<String, dynamic>>[
        <String, dynamic>{'id': 1, 'name': 'demo-a.com', 'status': '已解析', 'server_ip': '1.1.1.1'},
      ],
    ),
    'tasks': RealModuleConfig(
      id: 'tasks',
      title: '任务管理',
      fields: const <RealModuleField>[
        RealModuleField(key: 'id', label: 'ID', type: RealFieldType.number, readonly: true),
        RealModuleField(key: 'title', label: '任务标题', required: true),
        RealModuleField(key: 'status', label: '状态'),
        RealModuleField(key: 'progress', label: '进度'),
        RealModuleField(key: 'updated_at', label: '更新时间'),
      ],
      seedRows: <Map<String, dynamic>>[
        <String, dynamic>{'id': 101, 'title': '批量生成页面', 'status': '运行中', 'progress': '65%', 'updated_at': '2026-04-18 14:20:00'},
        <String, dynamic>{'id': 102, 'title': '批量生成链接', 'status': '已完成', 'progress': '100%', 'updated_at': '2026-04-18 13:50:00'},
      ],
    ),
    'contracts': RealModuleConfig(
      id: 'contracts',
      title: '接口建议',
      fields: const <RealModuleField>[
        RealModuleField(key: 'id', label: 'ID', type: RealFieldType.number, readonly: true),
        RealModuleField(key: 'module', label: '模块', required: true),
        RealModuleField(key: 'endpoint', label: '接口路径', required: true),
        RealModuleField(key: 'suggestion', label: '建议', type: RealFieldType.multiline),
      ],
      seedRows: <Map<String, dynamic>>[
        <String, dynamic>{'id': 1, 'module': 'links', 'endpoint': '/cms/links/get-link-router-list', 'suggestion': '建议支持 root/domain 多条件分页筛选'},
      ],
      enableCreate: false,
    ),
  };

  static RealModuleConfig get(String id) {
    final config = all[id];
    if (config == null) {
      throw ArgumentError('模块不存在: $id');
    }
    return config;
  }
}
