import 'admin_menu_group.dart';
import 'admin_menu_item.dart';

class AdminMenus {
  const AdminMenus._();

  static const List<AdminMenuGroup> groups = <AdminMenuGroup>[
    AdminMenuGroup(
      label: '链接管理',
      items: <AdminMenuItem>[
        AdminMenuItem(
            label: '链接路由', path: '/link-management/link-router', icon: 'link'),
        AdminMenuItem(
            label: '页面信息', path: '/link-management/page-info', icon: 'page'),
      ],
    ),
    AdminMenuGroup(
      label: '站群内容',
      items: <AdminMenuItem>[
        AdminMenuItem(
            label: '文本库', path: '/site-content/text-library', icon: 'text'),
        AdminMenuItem(
            label: '模板库',
            path: '/site-content/template-library',
            icon: 'template'),
        AdminMenuItem(
            label: '页面模块', path: '/site-content/page-module', icon: 'page'),
        AdminMenuItem(
            label: '文件库', path: '/site-content/file-library', icon: 'file'),
      ],
    ),
    AdminMenuGroup(
      label: '站群配置',
      items: <AdminMenuItem>[
        AdminMenuItem(
            label: '站群令牌', path: '/site-config/tokens', icon: 'token'),
        AdminMenuItem(
            label: 'AI 提示词', path: '/site-config/ai-config', icon: 'ai'),
        AdminMenuItem(
            label: '元数据API', path: '/site-config/meta-data-api', icon: 'json'),
        AdminMenuItem(
            label: 'Cloudflare',
            path: '/site-config/cloudflare',
            icon: 'cloud'),
      ],
    ),
    AdminMenuGroup(
      label: '站群插件',
      items: <AdminMenuItem>[
        AdminMenuItem(label: '域名管理', path: '/plugins/domains', icon: 'domain'),
        AdminMenuItem(label: '任务管理', path: '/plugins/tasks', icon: 'task'),
      ],
    ),
  ];

  static List<AdminMenuItem> get flatItems => groups
      .expand((group) => group.items)
      .where((item) => !item.hidden)
      .toList(growable: false);
}
