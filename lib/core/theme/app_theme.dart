import 'package:flutter/material.dart';

import '../constants/app_constants.dart';
import '../../features/shared/presentation/link_router_table_style.dart';

class AppTheme {
  const AppTheme._();

  /// 在任意父级 [Theme] 下再包一层时使用，避免 `fromSeed` 等仍带浅灰的 surface/容器色透出。
  static ColorScheme opaqueChromeColorScheme(ColorScheme base) {
    return base.copyWith(
      surface: Colors.white,
      surfaceTint: Colors.transparent,
      surfaceDim: Colors.white,
      surfaceBright: Colors.white,
      surfaceContainerLowest: Colors.white,
      surfaceContainerLow: Colors.white,
      surfaceContainer: Colors.white,
      surfaceContainerHigh: Colors.white,
      surfaceContainerHighest: Colors.white,
      primaryContainer: Colors.white,
      secondaryContainer: Colors.white,
      tertiaryContainer: Colors.white,
    );
  }

  static const BorderRadius _controlBorderRadius =
      BorderRadius.all(Radius.circular(4));
  static const RoundedRectangleBorder _controlShape =
      RoundedRectangleBorder(borderRadius: _controlBorderRadius);

  static final ThemeData light = ThemeData(
      useMaterial3: true,
      colorScheme: const ColorScheme.light(
        primary: Color(0xFF2563EB),
        secondary: Color(0xFF16A34A),
        error: Color(0xFFDC2626),
        surface: Colors.white,
      ).copyWith(
        surfaceTint: Colors.transparent,
        surfaceDim: Colors.white,
        surfaceBright: Colors.white,
        surfaceContainerLowest: Colors.white,
        surfaceContainerLow: Colors.white,
        surfaceContainer: Colors.white,
        surfaceContainerHigh: Colors.white,
        surfaceContainerHighest: Colors.white,
        primaryContainer: Colors.white,
        onPrimaryContainer: Color(0xFF0F172A),
        secondaryContainer: Colors.white,
        onSecondaryContainer: Color(0xFF0F172A),
        tertiaryContainer: Colors.white,
        onTertiaryContainer: Color(0xFF0F172A),
      ),
      scaffoldBackgroundColor: Colors.white,
      canvasColor: Colors.white,
      splashFactory: NoSplash.splashFactory,
      splashColor: Colors.transparent,
      highlightColor: Colors.transparent,
      hoverColor: Colors.transparent,
      focusColor: Colors.transparent,
      dividerColor: LinkRouterTableStyle.cellDividerColor,
      /// M3 下 [Divider.createBorderSide] 优先用此处颜色，否则会用 [ColorScheme.outlineVariant]（偏深）。
      dividerTheme: const DividerThemeData(
        color: LinkRouterTableStyle.cellDividerColor,
        thickness: LinkRouterTableStyle.rowDividerThickness,
        space: 1,
      ),
      dataTableTheme: DataTableThemeData(
        dividerThickness: LinkRouterTableStyle.rowDividerThickness,
        headingRowHeight: LinkRouterTableStyle.headerHeight,
        dataRowMinHeight: LinkRouterTableStyle.dataRowHeight,
        dataRowMaxHeight: LinkRouterTableStyle.dataRowHeight,
        horizontalMargin: LinkRouterTableStyle.horizontalMargin,
        checkboxHorizontalMargin:
            LinkRouterTableStyle.checkboxHorizontalMargin,
        columnSpacing: LinkRouterTableStyle.columnSpacing,
        headingTextStyle: LinkRouterTableStyle.headingTextStyle,
        headingRowColor: WidgetStatePropertyAll<Color>(
          LinkRouterTableStyle.headingRowColor,
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.white,
        foregroundColor: Color(0xFF0F172A),
        elevation: 0,
        toolbarHeight: 72,
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(4),
          side: const BorderSide(color: Color(0xFFE6EDF7)),
        ),
      ),
      // 与配置页 [_HintedTextField]、工作台搜索框一致：14/12 内边距，字号 14。
      inputDecorationTheme: InputDecorationTheme(
        isDense: true,
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        hintStyle: const TextStyle(
          fontSize: 14,
          height: 1.35,
          color: Color(0xFF64748B),
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(4),
          borderSide: const BorderSide(color: Color(0xFFC7D2FE)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(4),
          borderSide: const BorderSide(color: Color(0xFFC7D2FE)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(4),
          borderSide: const BorderSide(color: Color(0xFF93A8FC)),
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(4),
          borderSide: BorderSide(
            color: const Color(0xFFC7D2FE).withValues(alpha: 0.45),
          ),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(4),
          borderSide: const BorderSide(color: Color(0xFFDC2626)),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(4),
          borderSide: const BorderSide(color: Color(0xFFDC2626)),
        ),
      ),
      dialogTheme: const DialogThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 2,
        shape: _controlShape,
        titleTextStyle: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: Color(0xFF0F172A),
        ),
        contentTextStyle: TextStyle(
          fontSize: 14,
          height: 1.35,
          color: Color(0xFF334155),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: _controlShape,
          minimumSize: const Size(0, AppConstants.workbenchFilledButtonHeight),
          maximumSize: Size(
            double.infinity,
            AppConstants.workbenchFilledButtonHeight,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.compact,
        ).merge(
          const ButtonStyle(
            splashFactory: NoSplash.splashFactory,
            overlayColor: WidgetStatePropertyAll<Color>(Colors.transparent),
          ),
        ),
      ),
      // 弹框内「取消」「关闭」等：无悬停底色；圆角 8px（与全站弹窗次要操作一致）。
      textButtonTheme: const TextButtonThemeData(
        style: ButtonStyle(
          splashFactory: NoSplash.splashFactory,
          overlayColor: WidgetStatePropertyAll<Color>(Colors.transparent),
          shape: WidgetStatePropertyAll<OutlinedBorder>(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(4)),
            ),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: _controlShape,
          minimumSize: const Size(0, AppConstants.workbenchFilledButtonHeight),
          maximumSize: Size(
            double.infinity,
            AppConstants.workbenchFilledButtonHeight,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.compact,
        ).merge(
          const ButtonStyle(
            splashFactory: NoSplash.splashFactory,
            overlayColor: WidgetStatePropertyAll<Color>(Colors.transparent),
          ),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(shape: _controlShape).merge(
          const ButtonStyle(
            splashFactory: NoSplash.splashFactory,
            overlayColor: WidgetStatePropertyAll<Color>(Colors.transparent),
          ),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          splashFactory: NoSplash.splashFactory,
          hoverColor: Colors.transparent,
          highlightColor: Colors.transparent,
          focusColor: Colors.transparent,
        ).merge(
          const ButtonStyle(
            overlayColor: WidgetStatePropertyAll<Color>(Colors.transparent),
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        elevation: 8,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thickness: WidgetStateProperty.all(6),
        thumbColor: WidgetStateProperty.all(const Color(0xFFCBD5E1)),
        trackColor: WidgetStateProperty.all(Colors.transparent),
        trackBorderColor: WidgetStateProperty.all(Colors.transparent),
      ),
    );
}
