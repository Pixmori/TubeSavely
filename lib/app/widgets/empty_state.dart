import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import 'adaptive/adaptive_widgets.dart';

/// 统一空状态组件 (Studio Obsidian & Alabaster)
class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final double iconSize;
  final Color? iconColor;
  final Widget? customContent;

  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
    this.iconSize = 36,
    this.iconColor,
    this.customContent,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final color = iconColor ?? context.appTextSecondary;

    return Center(
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF1A1A22)
                      : const Color(0xFFF4F4F5),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: context.appBorder,
                    width: 1,
                  ),
                ),
                child: Icon(
                  icon,
                  size: iconSize > 44 ? 36 : iconSize,
                  color: color,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              if (customContent != null)
                customContent!
              else
                Column(
                  children: [
                    Text(
                      title,
                      style: AppTextStyles.titleMedium.copyWith(
                        color: context.appTextPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: AppSpacing.sm),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 280),
                        child: Text(
                          subtitle!,
                          style: AppTextStyles.bodyMedium.copyWith(
                            color: context.appTextSecondary,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ],
                  ],
                ),
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: AppSpacing.xl),
                AdaptiveButton(
                  label: actionLabel!,
                  onPressed: onAction!,
                  size: ButtonSize.large,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
