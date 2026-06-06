import 'package:flutter/foundation.dart';

import '../../../core/network/api_exception.dart';
import '../domain/real_module_models.dart';
import '../domain/real_module_repository.dart';

class RealModuleController extends ChangeNotifier {
  RealModuleController({
    required this.module,
    required RealModuleRepository repository,
  }) : _repository = repository;

  final RealModuleConfig module;
  final RealModuleRepository _repository;

  bool _loading = false;
  String _keyword = '';
  String? _error;
  List<Map<String, dynamic>> _rows = <Map<String, dynamic>>[];

  bool get loading => _loading;
  String get keyword => _keyword;
  String? get error => _error;
  List<Map<String, dynamic>> get rows => _rows;

  Future<void> init() async {
    if (_rows.isNotEmpty) {
      return;
    }
    await fetch();
  }

  Future<void> fetch({String? keyword}) async {
    _loading = true;
    _error = null;
    if (keyword != null) {
      _keyword = keyword;
    }
    notifyListeners();
    try {
      _rows = await _repository.list(module.id, keyword: _keyword);
    } on ApiException catch (error) {
      _error = error.message;
    } catch (error) {
      _error = ApiException.messageOf(error);
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<bool> create(Map<String, dynamic> input) async {
    try {
      await _repository.create(module.id, input);
      await fetch();
      return true;
    } on ApiException catch (e) {
      _error = e.message;
      notifyListeners();
      return false;
    } catch (e) {
      _error = ApiException.messageOf(e);
      notifyListeners();
      return false;
    }
  }

  Future<bool> update(int id, Map<String, dynamic> input) async {
    try {
      await _repository.update(module.id, id, input);
      await fetch();
      return true;
    } on ApiException catch (e) {
      _error = e.message;
      notifyListeners();
      return false;
    } catch (e) {
      _error = ApiException.messageOf(e);
      notifyListeners();
      return false;
    }
  }

  Future<bool> delete(int id) async {
    try {
      await _repository.delete(module.id, id);
      await fetch();
      return true;
    } on ApiException catch (e) {
      _error = e.message;
      notifyListeners();
      return false;
    } catch (e) {
      _error = ApiException.messageOf(e);
      notifyListeners();
      return false;
    }
  }

  Future<Map<String, dynamic>?> getById(int id) {
    return _repository.getById(module.id, id);
  }
}
