import 'package:flutter/material.dart';

/// 挂在 [MaterialApp] 的 [scaffoldMessengerKey] 上，供 [ApiClient] 等非 Widget 层弹出提示。
final GlobalKey<ScaffoldMessengerState> kRootScaffoldMessengerKey =
    GlobalKey<ScaffoldMessengerState>();
