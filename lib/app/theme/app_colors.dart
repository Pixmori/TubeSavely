import 'package:flutter/material.dart';

import '../core/providers/app_provider_container.dart';
import '../core/theme/theme_provider.dart';

/// 应用语义化设计色彩系统 (Design Tokens)
/// 遵循 UI/UX Pro Max 规范：Modern Precision Slate 风格
/// 兼具 Material 3 色彩层级与暗黑模式高对比度要求
class AppColors {
  AppColors._();

  // ==================== 核心品牌色 (Brand Colors) ====================
  /// 应用图标主品牌红 (#F32B2B) - 与 AppIcon 保持一致
  static const Color primary = Color(0xFFF32B2B);
  static const Color primaryLight = Color(0xFFFA5C5C);
  static const Color primaryDark = Color(0xFFC91C1C);
  static const Color primaryLegacy = Color(0xFFFF0014);

  // 强调色 (Accent)
  static const Color accent = Color(0xFFFF4545);
  static const Color accentLight = Color(0xFFFF8F8F);
  static const Color accentDark = Color(0xFFA61414);

  // 容器色 (Containers)
  static const Color lightPrimaryContainer = Color(0xFFFFE5E5);
  static const Color lightOnPrimaryContainer = Color(0xFF8A0E0E);
  static const Color darkPrimaryContainer = Color(0xFF4A0D0D);
  static const Color darkOnPrimaryContainer = Color(0xFFFFC7C7);

  // ==================== 状态色 (Semantic Status) ====================
  static const Color success = Color(0xFF10B981); // Emerald
  static const Color successLight = Color(0xFFD1FAE5);
  static const Color successDark = Color(0xFF047857);

  static const Color warning = Color(0xFFF59E0B); // Amber
  static const Color warningLight = Color(0xFFFEF3C7);
  static const Color warningDark = Color(0xFFB45309);

  static const Color error = Color(0xFFEF4444);   // Rose / Red
  static const Color errorLight = Color(0xFFFEE2E2);
  static const Color errorDark = Color(0xFFB91C1C);

  static const Color info = Color(0xFF0EA5E9);    // Sky Blue
  static const Color infoLight = Color(0xFFE0F2FE);
  static const Color infoDark = Color(0xFF0369A1);

  // 阴影与微光
  static const Color shadow = Color(0x1A000000);
  static const Color darkShadow = Color(0x40000000);
  static const Color primaryGlow = Color(0x33F32B2B);

  // 品牌色透明度变体
  static const Color primaryLight5 = Color(0x0DF32B2B);   // 5%
  static const Color primaryLight10 = Color(0x1AF32B2B);  // 10%
  static const Color primaryLight20 = Color(0x33F32B2B);  // 20%
  static const Color primaryLight25 = Color(0x40F32B2B);  // 25%

  // ==================== 浅色表面层级 (Alabaster Studio) ====================
  static const Color _lightBackground = Color(0xFFFAFAFA);         // Alabaster 基底
  static const Color _lightSurface = Color(0xFFFFFFFF);            // 纯白主卡片
  static const Color _lightSurfaceContainerLow = Color(0xFFF4F4F5); // Zinc-100 次级区域
  static const Color _lightSurfaceVariant = Color(0xFFF4F4F5);     // 兼容原属性
  static const Color _lightSurfaceContainer = Color(0xFFE4E4E7);    // Zinc-200 边框/输入框衬底
  static const Color _lightSurfaceContainerHigh = Color(0xFFD4D4D8);

  static const Color _lightOnPrimary = Color(0xFFFFFFFF);
  static const Color _lightOnBackground = Color(0xFF09090B);
  static const Color _lightOnSurface = Color(0xFF18181B);
  static const Color _lightOnSurfaceVariant = Color(0xFF71717A);
  static const Color _lightTextPrimary = Color(0xFF09090B);        // Zinc-950
  static const Color _lightTextSecondary = Color(0xFF71717A);      // Zinc-500
  static const Color _lightTextTertiary = Color(0xFFA1A1AA);       // Zinc-400
  static const Color _lightBorder = Color(0xFFE4E4E7);             // Zinc-200
  static const Color _lightBorderSubtle = Color(0xFFF4F4F5);
  static const Color _lightDivider = Color(0xFFE4E4E7);

  // ==================== 深色表面层级 (Obsidian Studio) ====================
  static const Color _darkBackground = Color(0xFF09090B);          // Obsidian 纯粹暗黑基底
  static const Color _darkSurface = Color(0xFF121216);             // 主卡片表面
  static const Color _darkSurfaceContainerLow = Color(0xFF101014); // 凹陷次级区域
  static const Color _darkSurfaceVariant = Color(0xFF1A1A22);      // 兼容原属性
  static const Color _darkSurfaceContainer = Color(0xFF1A1A22);    // 浮动卡片/控件
  static const Color _darkSurfaceContainerHigh = Color(0xFF27272A);

  static const Color _darkOnPrimary = Color(0xFFFFFFFF);
  static const Color _darkOnBackground = Color(0xFFFAFAFA);
  static const Color _darkOnSurface = Color(0xFFF4F4F5);
  static const Color _darkOnSurfaceVariant = Color(0xFFA1A1AA);
  static const Color _darkTextPrimary = Color(0xFFFAFAFA);         // Zinc-50
  static const Color _darkTextSecondary = Color(0xFFA1A1AA);       // Zinc-400
  static const Color _darkTextTertiary = Color(0xFF71717A);        // Zinc-500
  static const Color _darkBorder = Color(0xFF27272A);              // Zinc-800
  static const Color _darkBorderSubtle = Color(0xFF1E1E24);
  static const Color _darkDivider = Color(0xFF27272A);

  // ==================== 渐变 (Gradients) ====================
  static const LinearGradient primaryGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFF32B2B), Color(0xFFFF4545)],
  );

  static const LinearGradient heroGlowGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0x22F32B2B), Colors.transparent],
  );

  static bool get _isDark => appProviderContainer.read(isDarkModeProvider);

  // ==================== 动态主题色彩获取 (Getters) ====================
  static Color get background => _isDark ? _darkBackground : _lightBackground;
  static Color get surface => _isDark ? _darkSurface : _lightSurface;
  static Color get surfaceContainerLow =>
      _isDark ? _darkSurfaceContainerLow : _lightSurfaceContainerLow;
  static Color get surfaceContainer =>
      _isDark ? _darkSurfaceContainer : _lightSurfaceContainer;
  static Color get surfaceContainerHigh =>
      _isDark ? _darkSurfaceContainerHigh : _lightSurfaceContainerHigh;
  static Color get surfaceVariant =>
      _isDark ? _darkSurfaceVariant : _lightSurfaceVariant;

  static Color get primaryContainer =>
      _isDark ? darkPrimaryContainer : lightPrimaryContainer;
  static Color get onPrimaryContainer =>
      _isDark ? darkOnPrimaryContainer : lightOnPrimaryContainer;

  static Color get onPrimary => _isDark ? _darkOnPrimary : _lightOnPrimary;
  static Color get onBackground =>
      _isDark ? _darkOnBackground : _lightOnBackground;
  static Color get onSurface => _isDark ? _darkOnSurface : _lightOnSurface;
  static Color get onSurfaceVariant =>
      _isDark ? _darkOnSurfaceVariant : _lightOnSurfaceVariant;

  static Color get textPrimary =>
      _isDark ? _darkTextPrimary : _lightTextPrimary;
  static Color get textSecondary =>
      _isDark ? _darkTextSecondary : _lightTextSecondary;
  static Color get textTertiary =>
      _isDark ? _darkTextTertiary : _lightTextTertiary;

  static Color get border => _isDark ? _darkBorder : _lightBorder;
  static Color get borderSubtle =>
      _isDark ? _darkBorderSubtle : _lightBorderSubtle;
  static Color get divider => _isDark ? _darkDivider : _lightDivider;
}

/// BuildContext 快捷扩展，优先从本地 Theme 读取（性能与自适应度优于全局状态）
extension BuildContextAppColorsExtension on BuildContext {
  bool get isDarkMode => Theme.of(this).brightness == Brightness.dark;
  ColorScheme get colorScheme => Theme.of(this).colorScheme;

  Color get appPrimary => colorScheme.primary;
  Color get appBackground =>
      isDarkMode ? AppColors._darkBackground : AppColors._lightBackground;
  Color get appSurface =>
      isDarkMode ? AppColors._darkSurface : AppColors._lightSurface;
  Color get appSurfaceContainerLow => isDarkMode
      ? AppColors._darkSurfaceContainerLow
      : AppColors._lightSurfaceContainerLow;
  Color get appSurfaceContainer => isDarkMode
      ? AppColors._darkSurfaceContainer
      : AppColors._lightSurfaceContainer;
  Color get appSurfaceContainerHigh => isDarkMode
      ? AppColors._darkSurfaceContainerHigh
      : AppColors._lightSurfaceContainerHigh;
  Color get appSurfaceVariant => isDarkMode
      ? AppColors._darkSurfaceVariant
      : AppColors._lightSurfaceVariant;
  Color get appPrimaryContainer =>
      isDarkMode ? AppColors.darkPrimaryContainer : AppColors.lightPrimaryContainer;
  Color get appOnPrimaryContainer => isDarkMode
      ? AppColors.darkOnPrimaryContainer
      : AppColors.lightOnPrimaryContainer;
  Color get appOnPrimary =>
      isDarkMode ? AppColors._darkOnPrimary : AppColors._lightOnPrimary;
  Color get appOnBackground =>
      isDarkMode ? AppColors._darkOnBackground : AppColors._lightOnBackground;
  Color get appOnSurface =>
      isDarkMode ? AppColors._darkOnSurface : AppColors._lightOnSurface;
  Color get appOnSurfaceVariant => isDarkMode
      ? AppColors._darkOnSurfaceVariant
      : AppColors._lightOnSurfaceVariant;
  Color get appTextPrimary =>
      isDarkMode ? AppColors._darkTextPrimary : AppColors._lightTextPrimary;
  Color get appTextSecondary =>
      isDarkMode ? AppColors._darkTextSecondary : AppColors._lightTextSecondary;
  Color get appTextTertiary =>
      isDarkMode ? AppColors._darkTextTertiary : AppColors._lightTextTertiary;
  Color get appBorder =>
      isDarkMode ? AppColors._darkBorder : AppColors._lightBorder;
  Color get appBorderSubtle =>
      isDarkMode ? AppColors._darkBorderSubtle : AppColors._lightBorderSubtle;
  Color get appDivider =>
      isDarkMode ? AppColors._darkDivider : AppColors._lightDivider;
}
