import 'dart:convert';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_constants.dart';
import 'login_controller.dart';

/// 基于主题主色略提亮，用于标题渐变、按钮高光端。
Color _loginPrimaryHighlight(Color primary) {
  final hsl = HSLColor.fromColor(primary);
  return hsl
      .withLightness((hsl.lightness + 0.1).clamp(0.0, 0.94))
      .withSaturation((hsl.saturation * 0.95).clamp(0.0, 1.0))
      .toColor();
}

/// 基于主题主色略压暗，用于主按钮渐变下端。
Color _loginPrimaryShadow(Color primary) {
  final hsl = HSLColor.fromColor(primary);
  return hsl.withLightness((hsl.lightness - 0.12).clamp(0.0, 0.88)).toColor();
}

OutlineInputBorder _loginFieldOutline(
  BuildContext context, {
  required bool focused,
}) {
  final input = Theme.of(context).inputDecorationTheme;
  final InputBorder? base =
      focused ? input.focusedBorder : input.enabledBorder;
  if (base is OutlineInputBorder) {
    return base.copyWith(
      borderRadius: const BorderRadius.all(Radius.circular(4)),
      borderSide: BorderSide(
        color: base.borderSide.color,
        width: focused ? 1.6 : base.borderSide.width,
      ),
    );
  }
  final ColorScheme scheme = Theme.of(context).colorScheme;
  return OutlineInputBorder(
    borderRadius: const BorderRadius.all(Radius.circular(4)),
    borderSide: BorderSide(
      color: focused ? scheme.primary : const Color(0xFFC7D2FE),
      width: focused ? 1.6 : 1,
    ),
  );
}

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _userController = TextEditingController(text: 'admin');
  final _passwordController = TextEditingController(text: '123456');
  final _captchaController = TextEditingController();

  InputDecoration _fieldDecoration(BuildContext context, String hint) {
    final input = Theme.of(context).inputDecorationTheme;
    return InputDecoration(
      hintText: hint,
      isDense: true,
      filled: true,
      fillColor: input.fillColor ?? Colors.white.withValues(alpha: 0.92),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      constraints: const BoxConstraints.tightFor(
        height: AppConstants.monoLineFieldHeight,
      ),
      border: _loginFieldOutline(context, focused: false),
      enabledBorder: _loginFieldOutline(context, focused: false),
      focusedBorder: _loginFieldOutline(context, focused: true),
      errorBorder: _loginFieldOutline(context, focused: false),
      focusedErrorBorder: _loginFieldOutline(context, focused: true),
    );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<LoginController>().loadCaptcha();
    });
  }

  @override
  void dispose() {
    _userController.dispose();
    _passwordController.dispose();
    _captchaController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          _LoginBackdrop(colorScheme: scheme),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding:
                    const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(24),
                          color: Colors.white.withValues(alpha: 0.78),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.65),
                          ),
                          boxShadow: <BoxShadow>[
                            BoxShadow(
                              color: scheme.primary.withValues(alpha: 0.28),
                              blurRadius: 40,
                              offset: const Offset(0, 18),
                            ),
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.06),
                              blurRadius: 24,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(28, 32, 28, 28),
                          child: Consumer<LoginController>(
                            builder: (context, controller, _) {
                              return Form(
                                key: _formKey,
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    ShaderMask(
                                      blendMode: BlendMode.srcIn,
                                      shaderCallback: (Rect bounds) {
                                        return LinearGradient(
                                          colors: <Color>[
                                            scheme.primary,
                                            _loginPrimaryHighlight(
                                                scheme.primary),
                                          ],
                                        ).createShader(bounds);
                                      },
                                      child: const Text(
                                        '欢迎登录',
                                        style: TextStyle(
                                          fontSize: 26,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: -0.5,
                                          height: 1.2,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      AppConstants.appName,
                                      style: TextStyle(
                                        fontSize: 13,
                                        height: 1.3,
                                        color: scheme.onSurface
                                            .withValues(alpha: 0.45),
                                        letterSpacing: 0.2,
                                      ),
                                    ),
                                    const SizedBox(height: 22),
                                    TextFormField(
                                      controller: _userController,
                                      decoration: _fieldDecoration(
                                          context, '管理员账号'),
                                      validator: (value) =>
                                          (value == null || value.isEmpty)
                                              ? '请输入管理员账号'
                                              : null,
                                    ),
                                    const SizedBox(height: 14),
                                    TextFormField(
                                      controller: _passwordController,
                                      decoration:
                                          _fieldDecoration(context, '密码'),
                                      obscureText: true,
                                      validator: (value) =>
                                          (value == null || value.isEmpty)
                                              ? '请输入密码'
                                              : null,
                                    ),
                                    const SizedBox(height: 14),
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.center,
                                      children: <Widget>[
                                        Expanded(
                                          child: TextFormField(
                                            controller: _captchaController,
                                            decoration: _fieldDecoration(
                                              context,
                                              '请输入图中字符',
                                            ),
                                            validator: (value) =>
                                                (value == null ||
                                                        value.isEmpty)
                                                    ? '请输入验证码'
                                                    : null,
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        _CaptchaImageTile(
                                          loading: controller.captchaLoading,
                                          imageBase64:
                                              controller.captcha.imageBase64,
                                          onRefresh: () =>
                                              controller.loadCaptcha(),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      '看不清可点击图片刷新验证码',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                            color: scheme.onSurface
                                                .withValues(alpha: 0.38),
                                          ),
                                    ),
                                    const SizedBox(height: 22),
                                    _LoginGradientButton(
                                      colorScheme: scheme,
                                      enabled: !controller.submitting,
                                      label: controller.submitting
                                          ? '登录中...'
                                          : '登录后台',
                                      onPressed: () async {
                                        if (!_formKey.currentState!
                                            .validate()) {
                                          return;
                                        }
                                        final ok = await controller.submit(
                                          userName: _userController.text,
                                          password: _passwordController.text,
                                          captchaCode: _captchaController.text,
                                        );
                                        if (!context.mounted) {
                                          return;
                                        }
                                        if (ok) {
                                          context.go(AppConstants.defaultRoute);
                                        }
                                      },
                                    ),
                                    if (controller.errorMessage != null) ...<
                                        Widget>[
                                      const SizedBox(height: 14),
                                      Container(
                                        width: double.infinity,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 10,
                                        ),
                                        decoration: BoxDecoration(
                                          color: scheme.error
                                              .withValues(alpha: 0.1),
                                          borderRadius:
                                              BorderRadius.circular(4),
                                          border: Border.all(
                                            color: scheme.error
                                                .withValues(alpha: 0.28),
                                          ),
                                        ),
                                        child: Text(
                                          controller.errorMessage!,
                                          style: TextStyle(
                                            color: scheme.error,
                                            fontSize: 13,
                                            height: 1.35,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LoginBackdrop extends StatelessWidget {
  const _LoginBackdrop({required this.colorScheme});

  final ColorScheme colorScheme;

  @override
  Widget build(BuildContext context) {
    final Color base = Theme.of(context).scaffoldBackgroundColor;
    final Color primary = colorScheme.primary;
    final Color tintA =
        Color.lerp(base, primary, 0.14) ?? base;
    final Color tintB =
        Color.lerp(base, primary, 0.08) ?? base;
    final Color tintC =
        Color.lerp(base, primary, 0.05) ?? base;

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: <Color>[tintA, tintB, base, tintC],
              stops: const <double>[0.0, 0.38, 0.7, 1.0],
            ),
          ),
        ),
        Positioned(
          top: -120,
          right: -80,
          child: _glowOrb(260, primary.withValues(alpha: 0.2)),
        ),
        Positioned(
          bottom: -100,
          left: -60,
          child: _glowOrb(280, primary.withValues(alpha: 0.14)),
        ),
        Positioned(
          top: MediaQuery.sizeOf(context).height * 0.35,
          left: -40,
          child: _glowOrb(
            200,
            colorScheme.secondary.withValues(alpha: 0.08),
          ),
        ),
      ],
    );
  }

  static Widget _glowOrb(double size, Color color) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: <Color>[
              color,
              color.withValues(alpha: 0),
            ],
          ),
        ),
      ),
    );
  }
}

class _LoginGradientButton extends StatelessWidget {
  const _LoginGradientButton({
    required this.colorScheme,
    required this.enabled,
    required this.label,
    required this.onPressed,
  });

  final ColorScheme colorScheme;
  final bool enabled;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final Color p = colorScheme.primary;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: enabled ? onPressed : null,
        borderRadius: BorderRadius.circular(4),
        child: Ink(
          height: 46,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(4),
            gradient: enabled
                ? LinearGradient(
                    colors: <Color>[
                      _loginPrimaryShadow(p),
                      p,
                      _loginPrimaryHighlight(p),
                    ],
                    stops: const <double>[0.0, 0.55, 1.0],
                  )
                : null,
            color: enabled
                ? null
                : colorScheme.onSurface.withValues(alpha: 0.12),
            boxShadow: enabled
                ? <BoxShadow>[
                    BoxShadow(
                      color: p.withValues(alpha: 0.42),
                      blurRadius: 20,
                      offset: const Offset(0, 10),
                    ),
                  ]
                : null,
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                color: enabled
                    ? colorScheme.onPrimary
                    : colorScheme.onSurface.withValues(alpha: 0.45),
                fontSize: 15,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.5,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 右侧验证码图：加载中 / Base64 图片 / 失败占位，点击刷新。
class _CaptchaImageTile extends StatelessWidget {
  const _CaptchaImageTile({
    required this.loading,
    required this.imageBase64,
    required this.onRefresh,
  });

  final bool loading;
  final String imageBase64;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final InputBorder? en =
        Theme.of(context).inputDecorationTheme.enabledBorder;
    final Color borderColor = en is OutlineInputBorder
        ? en.borderSide.color
        : const Color(0xFFC7D2FE);
    return Material(
      color: Theme.of(context).inputDecorationTheme.fillColor ??
          Colors.white.withValues(alpha: 0.92),
      borderRadius: BorderRadius.circular(4),
      elevation: 0,
      child: InkWell(
        onTap: loading ? null : onRefresh,
        borderRadius: BorderRadius.circular(4),
        child: Container(
          width: 120,
          height: AppConstants.monoLineFieldHeight,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: borderColor),
          ),
          child: Center(
            child: loading
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : imageBase64.isEmpty
                    ? Text(
                        '点击获取',
                        style: Theme.of(context).textTheme.bodySmall,
                      )
                    : _decodeImage(imageBase64),
          ),
        ),
      ),
    );
  }

  Widget _decodeImage(String base64Str) {
    try {
      final bytes = base64Decode(base64Str);
      return Image.memory(
        bytes,
        height: 36,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => const Text('加载失败'),
      );
    } catch (_) {
      return const Text('解析失败');
    }
  }
}
