import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// 工作台列表页设置本地持久化：卡片/列表切换、列显隐、列顺序等。
class WorkbenchSettingsStorage {
  WorkbenchSettingsStorage._(this._prefs);

  final SharedPreferences _prefs;

  static Future<WorkbenchSettingsStorage> create() async {
    final prefs = await SharedPreferences.getInstance();
    return WorkbenchSettingsStorage._(prefs);
  }

  // ---------------------------------------------------------------------------
  // 通用读写
  // ---------------------------------------------------------------------------

  Future<void> setBool(String key, bool value) =>
      _prefs.setBool(_prefix(key), value);

  bool getBool(String key, {bool fallback = false}) =>
      _prefs.getBool(_prefix(key)) ?? fallback;

  Future<void> setString(String key, String value) =>
      _prefs.setString(_prefix(key), value);

  String? getString(String key) => _prefs.getString(_prefix(key));

  Future<void> setStringList(String key, List<String> value) =>
      _prefs.setStringList(_prefix(key), value);

  List<String> getStringList(String key,
          {List<String> fallback = const <String>[]}) =>
      _prefs.getStringList(_prefix(key)) ?? fallback;

  Future<void> setStringMap(String key, Map<String, bool> map) async {
    // SharedPreferences 不支持 Map，用 JSON 编码
    final encoded = json.encode(map);
    await _prefs.setString(_prefix(key), encoded);
  }

  Map<String, bool> getStringMap(String key,
      {Map<String, bool> fallback = const <String, bool>{}}) {
    final raw = _prefs.getString(_prefix(key));
    if (raw == null || raw.isEmpty) {
      return Map<String, bool>.from(fallback);
    }
    try {
      final decoded = json.decode(raw) as Map<String, dynamic>;
      return decoded.map((k, v) => MapEntry(k, v == true));
    } catch (_) {
      return Map<String, bool>.from(fallback);
    }
  }

  String _prefix(String key) => 'wb_$key';

  // ---------------------------------------------------------------------------
  // 文本库
  // ---------------------------------------------------------------------------
  static const _textGridMode = 'text_grid_mode';
  static const _textColumnsVis = 'text_columns_vis';
  static const _textColumnsOrder = 'text_columns_order';

  bool get textGridMode => getBool(_textGridMode, fallback: true);
  Future<void> setTextGridMode(bool v) => setBool(_textGridMode, v);

  Map<String, bool> getTextColumnsVis() => getStringMap(_textColumnsVis);
  Future<void> setTextColumnsVis(Map<String, bool> v) =>
      setStringMap(_textColumnsVis, v);

  List<String> getTextColumnsOrder(
          {List<String> fallback = const <String>[]}) =>
      getStringList(_textColumnsOrder, fallback: fallback);
  Future<void> setTextColumnsOrder(List<String> v) =>
      setStringList(_textColumnsOrder, v);

  // ---------------------------------------------------------------------------
  // 模板库
  // ---------------------------------------------------------------------------
  static const _tmplGridMode = 'tmpl_grid_mode';
  static const _tmplColumnsVis = 'tmpl_columns_vis';
  static const _tmplColumnsOrder = 'tmpl_columns_order';

  bool get tmplGridMode => getBool(_tmplGridMode, fallback: true);
  Future<void> setTmplGridMode(bool v) => setBool(_tmplGridMode, v);

  Map<String, bool> getTmplColumnsVis() => getStringMap(_tmplColumnsVis);
  Future<void> setTmplColumnsVis(Map<String, bool> v) =>
      setStringMap(_tmplColumnsVis, v);

  List<String> getTmplColumnsOrder(
          {List<String> fallback = const <String>[]}) =>
      getStringList(_tmplColumnsOrder, fallback: fallback);
  Future<void> setTmplColumnsOrder(List<String> v) =>
      setStringList(_tmplColumnsOrder, v);

  // ---------------------------------------------------------------------------
  // 文件库
  // ---------------------------------------------------------------------------
  static const _fileGridMode = 'file_grid_mode';
  static const _fileColumnsVis = 'file_columns_vis';
  static const _fileColumnsOrder = 'file_columns_order';

  bool get fileGridMode => getBool(_fileGridMode, fallback: false);
  Future<void> setFileGridMode(bool v) => setBool(_fileGridMode, v);

  Map<String, bool> getFileColumnsVis() => getStringMap(_fileColumnsVis);
  Future<void> setFileColumnsVis(Map<String, bool> v) =>
      setStringMap(_fileColumnsVis, v);

  List<String> getFileColumnsOrder(
          {List<String> fallback = const <String>[]}) =>
      getStringList(_fileColumnsOrder, fallback: fallback);
  Future<void> setFileColumnsOrder(List<String> v) =>
      setStringList(_fileColumnsOrder, v);
}
