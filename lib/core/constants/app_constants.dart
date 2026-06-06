class AppConstants {
  const AppConstants._();

  /// [_AdminPageFrame] 主内容区左右内边距（与顶栏标题区一致）。
  static const double adminPageContentHorizontalInset = 20;

  /// 后台单行搜索框、表单输入、工具栏主按钮等统一高度（逻辑像素）。
  static const double monoLineFieldHeight = 36;

  /// 工作台主色填充按钮高度（与链接路由「+ 新增」一致）。
  static const double workbenchFilledButtonHeight = 36;

  /// 顶栏标题区底部到正文（卡片 / 表格区域顶边）的垂直间距，各列表页统一。
  static const double titleToToolbarSpacing = 10;

  /// Shell 主内容区（白底）距视口顶部的内边距，各模块统一。
  static const double shellContentTopPadding = 10;

  /// 工作台工具条与分隔线之下，到列表 / 宫格 / 表格主体外沿的垂直留白（与分隔线对称一侧可同值）。
  static const double workbenchDividerToBodySpacing = 10;

  static const String appName = '站群商业后台';
  static const String defaultRoute = '/link-management/link-router';
  static const String loginRoute = '/login';
}
