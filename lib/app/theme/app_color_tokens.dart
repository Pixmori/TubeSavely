import 'package:flutter/material.dart';

/// 应用语义化主题色彩扩展（Flutter 官方 ThemeExtension 标准）。
///
/// 通过 `Theme.of(context).extension<AppColorTokens>()` 或 `context.appColors` 读取，
/// 便于后续扩展多套主题皮肤、自定义品牌色及平滑主题切换插值（lerp）。
@immutable
class AppColorTokens extends ThemeExtension<AppColorTokens> {
  final Color primary;
  final Color onPrimary;
  final Color primaryContainer;
  final Color onPrimaryContainer;
  final Color success;
  final Color warning;
  final Color error;
  final Color info;

  final Color background;
  final Color surface;
  final Color surfaceContainerLow;
  final Color surfaceContainer;
  final Color surfaceContainerHigh;
  final Color surfaceVariant;

  final Color onBackground;
  final Color onSurface;
  final Color onSurfaceVariant;

  final Color textPrimary;
  final Color textSecondary;
  final Color textTertiary;
  final Color textMuted;
  final Color textSubtle;

  final Color border;
  final Color borderSubtle;
  final Color divider;
  final Color inputFill;

  final Color panelBg;
  final Color panelCanvas;
  final Color panelCard;
  final Color panelElevated;
  final Color panelSelected;
  final Color panelBorder;
  final Color panelBorderStrong;

  final Color shimmerBase;
  final Color shimmerHighlight;

  const AppColorTokens({
    required this.primary,
    required this.onPrimary,
    required this.primaryContainer,
    required this.onPrimaryContainer,
    required this.success,
    required this.warning,
    required this.error,
    required this.info,
    required this.background,
    required this.surface,
    required this.surfaceContainerLow,
    required this.surfaceContainer,
    required this.surfaceContainerHigh,
    required this.surfaceVariant,
    required this.onBackground,
    required this.onSurface,
    required this.onSurfaceVariant,
    required this.textPrimary,
    required this.textSecondary,
    required this.textTertiary,
    required this.textMuted,
    required this.textSubtle,
    required this.border,
    required this.borderSubtle,
    required this.divider,
    required this.inputFill,
    required this.panelBg,
    required this.panelCanvas,
    required this.panelCard,
    required this.panelElevated,
    required this.panelSelected,
    required this.panelBorder,
    required this.panelBorderStrong,
    required this.shimmerBase,
    required this.shimmerHighlight,
  });

  static const AppColorTokens light = AppColorTokens(
    primary: Color(0xFFF32B2B),
    onPrimary: Color(0xFFFFFFFF),
    primaryContainer: Color(0xFFFFE5E5),
    onPrimaryContainer: Color(0xFF8A0E0E),
    success: Color(0xFF10B981),
    warning: Color(0xFFF59E0B),
    error: Color(0xFFEF4444),
    info: Color(0xFF0EA5E9),
    background: Color(0xFFFAFAFA),
    surface: Color(0xFFFFFFFF),
    surfaceContainerLow: Color(0xFFF4F4F5),
    surfaceContainer: Color(0xFFE4E4E7),
    surfaceContainerHigh: Color(0xFFD4D4D8),
    surfaceVariant: Color(0xFFF4F4F5),
    onBackground: Color(0xFF09090B),
    onSurface: Color(0xFF18181B),
    onSurfaceVariant: Color(0xFF71717A),
    textPrimary: Color(0xFF09090B),
    textSecondary: Color(0xFF71717A),
    textTertiary: Color(0xFFA1A1AA),
    textMuted: Color(0xFF64748B),
    textSubtle: Color(0xFF94A3B8),
    border: Color(0xFFE4E4E7),
    borderSubtle: Color(0xFFF4F4F5),
    divider: Color(0xFFE4E4E7),
    inputFill: Color(0xFFF4F4F5),
    panelBg: Color(0xFFF8FAFC),
    panelCanvas: Color(0xFFF8FAFC),
    panelCard: Color(0xFFFFFFFF),
    panelElevated: Color(0xFFF1F5F9),
    panelSelected: Color(0xFFE2E8F0),
    panelBorder: Color(0xFFE2E8F0),
    panelBorderStrong: Color(0xFFCBD5E1),
    shimmerBase: Color(0xFFE2E8F0),
    shimmerHighlight: Color(0xFFF8FAFC),
  );

  static const AppColorTokens dark = AppColorTokens(
    primary: Color(0xFFF32B2B),
    onPrimary: Color(0xFFFFFFFF),
    primaryContainer: Color(0xFF4A0D0D),
    onPrimaryContainer: Color(0xFFFFC7C7),
    success: Color(0xFF10B981),
    warning: Color(0xFFF59E0B),
    error: Color(0xFFEF4444),
    info: Color(0xFF0EA5E9),
    background: Color(0xFF09090B),
    surface: Color(0xFF121216),
    surfaceContainerLow: Color(0xFF101014),
    surfaceContainer: Color(0xFF1A1A22),
    surfaceContainerHigh: Color(0xFF27272A),
    surfaceVariant: Color(0xFF1A1A22),
    onBackground: Color(0xFFFAFAFA),
    onSurface: Color(0xFFF4F4F5),
    onSurfaceVariant: Color(0xFFA1A1AA),
    textPrimary: Color(0xFFFAFAFA),
    textSecondary: Color(0xFFA1A1AA),
    textTertiary: Color(0xFF71717A),
    textMuted: Color(0xFF94A3B8),
    textSubtle: Color(0xFF64748B),
    border: Color(0xFF27272A),
    borderSubtle: Color(0xFF1E1E24),
    divider: Color(0xFF27272A),
    inputFill: Color(0xFF1A1A22),
    panelBg: Color(0xFF0B0F19),
    panelCanvas: Color(0xFF0F172A),
    panelCard: Color(0xFF0F172A),
    panelElevated: Color(0xFF1E293B),
    panelSelected: Color(0xFF1E293B),
    panelBorder: Color(0xFF1E293B),
    panelBorderStrong: Color(0xFF334155),
    shimmerBase: Color(0xFF1E293B),
    shimmerHighlight: Color(0xFF334155),
  );

  @override
  AppColorTokens copyWith({
    Color? primary,
    Color? onPrimary,
    Color? primaryContainer,
    Color? onPrimaryContainer,
    Color? success,
    Color? warning,
    Color? error,
    Color? info,
    Color? background,
    Color? surface,
    Color? surfaceContainerLow,
    Color? surfaceContainer,
    Color? surfaceContainerHigh,
    Color? surfaceVariant,
    Color? onBackground,
    Color? onSurface,
    Color? onSurfaceVariant,
    Color? textPrimary,
    Color? textSecondary,
    Color? textTertiary,
    Color? textMuted,
    Color? textSubtle,
    Color? border,
    Color? borderSubtle,
    Color? divider,
    Color? inputFill,
    Color? panelBg,
    Color? panelCanvas,
    Color? panelCard,
    Color? panelElevated,
    Color? panelSelected,
    Color? panelBorder,
    Color? panelBorderStrong,
    Color? shimmerBase,
    Color? shimmerHighlight,
  }) {
    return AppColorTokens(
      primary: primary ?? this.primary,
      onPrimary: onPrimary ?? this.onPrimary,
      primaryContainer: primaryContainer ?? this.primaryContainer,
      onPrimaryContainer: onPrimaryContainer ?? this.onPrimaryContainer,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      error: error ?? this.error,
      info: info ?? this.info,
      background: background ?? this.background,
      surface: surface ?? this.surface,
      surfaceContainerLow: surfaceContainerLow ?? this.surfaceContainerLow,
      surfaceContainer: surfaceContainer ?? this.surfaceContainer,
      surfaceContainerHigh: surfaceContainerHigh ?? this.surfaceContainerHigh,
      surfaceVariant: surfaceVariant ?? this.surfaceVariant,
      onBackground: onBackground ?? this.onBackground,
      onSurface: onSurface ?? this.onSurface,
      onSurfaceVariant: onSurfaceVariant ?? this.onSurfaceVariant,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textTertiary: textTertiary ?? this.textTertiary,
      textMuted: textMuted ?? this.textMuted,
      textSubtle: textSubtle ?? this.textSubtle,
      border: border ?? this.border,
      borderSubtle: borderSubtle ?? this.borderSubtle,
      divider: divider ?? this.divider,
      inputFill: inputFill ?? this.inputFill,
      panelBg: panelBg ?? this.panelBg,
      panelCanvas: panelCanvas ?? this.panelCanvas,
      panelCard: panelCard ?? this.panelCard,
      panelElevated: panelElevated ?? this.panelElevated,
      panelSelected: panelSelected ?? this.panelSelected,
      panelBorder: panelBorder ?? this.panelBorder,
      panelBorderStrong: panelBorderStrong ?? this.panelBorderStrong,
      shimmerBase: shimmerBase ?? this.shimmerBase,
      shimmerHighlight: shimmerHighlight ?? this.shimmerHighlight,
    );
  }

  @override
  AppColorTokens lerp(ThemeExtension<AppColorTokens>? other, double t) {
    if (other is! AppColorTokens) return this;
    return AppColorTokens(
      primary: Color.lerp(primary, other.primary, t)!,
      onPrimary: Color.lerp(onPrimary, other.onPrimary, t)!,
      primaryContainer: Color.lerp(primaryContainer, other.primaryContainer, t)!,
      onPrimaryContainer:
          Color.lerp(onPrimaryContainer, other.onPrimaryContainer, t)!,
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      error: Color.lerp(error, other.error, t)!,
      info: Color.lerp(info, other.info, t)!,
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceContainerLow:
          Color.lerp(surfaceContainerLow, other.surfaceContainerLow, t)!,
      surfaceContainer:
          Color.lerp(surfaceContainer, other.surfaceContainer, t)!,
      surfaceContainerHigh:
          Color.lerp(surfaceContainerHigh, other.surfaceContainerHigh, t)!,
      surfaceVariant: Color.lerp(surfaceVariant, other.surfaceVariant, t)!,
      onBackground: Color.lerp(onBackground, other.onBackground, t)!,
      onSurface: Color.lerp(onSurface, other.onSurface, t)!,
      onSurfaceVariant:
          Color.lerp(onSurfaceVariant, other.onSurfaceVariant, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textTertiary: Color.lerp(textTertiary, other.textTertiary, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      textSubtle: Color.lerp(textSubtle, other.textSubtle, t)!,
      border: Color.lerp(border, other.border, t)!,
      borderSubtle: Color.lerp(borderSubtle, other.borderSubtle, t)!,
      divider: Color.lerp(divider, other.divider, t)!,
      inputFill: Color.lerp(inputFill, other.inputFill, t)!,
      panelBg: Color.lerp(panelBg, other.panelBg, t)!,
      panelCanvas: Color.lerp(panelCanvas, other.panelCanvas, t)!,
      panelCard: Color.lerp(panelCard, other.panelCard, t)!,
      panelElevated: Color.lerp(panelElevated, other.panelElevated, t)!,
      panelSelected: Color.lerp(panelSelected, other.panelSelected, t)!,
      panelBorder: Color.lerp(panelBorder, other.panelBorder, t)!,
      panelBorderStrong:
          Color.lerp(panelBorderStrong, other.panelBorderStrong, t)!,
      shimmerBase: Color.lerp(shimmerBase, other.shimmerBase, t)!,
      shimmerHighlight:
          Color.lerp(shimmerHighlight, other.shimmerHighlight, t)!,
    );
  }
}
