import 'package:flutter/foundation.dart';

import '../../../core/network/api_exception.dart';
import '../domain/auth_models.dart';
import '../domain/auth_repository.dart';

class LoginController extends ChangeNotifier {
  LoginController(this._authRepository);

  final AuthRepository _authRepository;

  bool _submitting = false;
  String? _errorMessage;
  CaptchaInfo _captcha = const CaptchaInfo(id: '', imageBase64: '');
  bool _captchaLoading = false;

  bool get submitting => _submitting;
  String? get errorMessage => _errorMessage;
  CaptchaInfo get captcha => _captcha;
  bool get captchaLoading => _captchaLoading;

  /// 进入登录页或点击验证码图片时调用。
  Future<void> loadCaptcha() async {
    _captchaLoading = true;
    notifyListeners();
    try {
      _captcha = await _authRepository.fetchCaptcha();
    } finally {
      _captchaLoading = false;
      notifyListeners();
    }
  }

  Future<bool> submit({
    required String userName,
    required String password,
    required String captchaCode,
  }) async {
    _setSubmitting(true);
    _errorMessage = null;
    notifyListeners();

    try {
      await _authRepository.login(
        LoginPayload(
          userName: userName.trim(),
          password: password.trim(),
          captchaId: _captcha.id.trim().isEmpty ? '' : _captcha.id.trim(),
          captchaCode: captchaCode.trim(),
        ),
      );
      return true;
    } catch (error) {
      _errorMessage = ApiException.messageOf(error);
      await loadCaptcha();
      return false;
    } finally {
      _setSubmitting(false);
    }
  }

  void _setSubmitting(bool value) {
    _submitting = value;
    notifyListeners();
  }
}
