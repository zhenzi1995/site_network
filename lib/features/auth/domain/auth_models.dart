/// 验证码接口返回解析结果，供登录传 cpt_id 与展示图片。
class CaptchaInfo {
  const CaptchaInfo({
    required this.id,
    required this.imageBase64,
  });

  /// 后端字段多为 cpt_id / id
  final String id;
  /// 纯 base64 或带 data:image/...;base64, 前缀
  final String imageBase64;

  bool get hasImage => imageBase64.isNotEmpty;
}

class LoginPayload {
  const LoginPayload({
    required this.userName,
    required this.password,
    required this.captchaId,
    required this.captchaCode,
  });

  final String userName;
  final String password;
  final String captchaId;
  final String captchaCode;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'user_name': userName,
      'pass_word': password,
      'cpt_id': captchaId,
      'cpt_code': captchaCode,
    };
  }
}

class LoginResult {
  const LoginResult({
    required this.token,
    required this.username,
  });

  final String token;
  final String username;
}
