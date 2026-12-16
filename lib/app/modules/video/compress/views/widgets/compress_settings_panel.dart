import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/i18n/app_strings.dart';
import '../../../../../core/i18n/locale_provider.dart';
import '../../../../../data/models/video_compress_model.dart';
import '../../../../../theme/app_colors.dart';
import '../../../../../theme/app_spacing.dart';
import '../../../../../theme/app_text_styles.dart';
import '../../providers/compress_provider.dart';

/// 视频压缩参数设置面板（移除 ScreenUtil 强依赖）
class CompressSettingsPanel extends ConsumerStatefulWidget {
  final bool isCompact;

  const CompressSettingsPanel({super.key, this.isCompact = false});

  @override
  ConsumerState<CompressSettingsPanel> createState() =>
      _CompressSettingsPanelState();
}

class _CompressSettingsPanelState
    extends ConsumerState<CompressSettingsPanel> {
  final TextEditingController _targetSizeController =
      TextEditingController(text: '25');

  @override
  void dispose() {
    _targetSizeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(localeProvider);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final compressState = ref.watch(compressProvider);
    final cfg = compressState.config;

    return Container(
      padding: EdgeInsets.all(widget.isCompact ? AppSpacing.md : AppSpacing.lg),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        border: Border.all(
          color: context.appPanelBorder,
          width: 1,
        ),
        boxShadow: AppSpacing.shadowSm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
            Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                  ),
                  child: const Icon(
                    Icons.tune_rounded,
                    color: AppColors.primary,
                    size: 16,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Text(
                  AppStrings.tr('compress_settings_title'),
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),

            // 1. 压缩模式
            if (widget.isCompact)
              DropdownButtonFormField<CompressPreset>(
                initialValue: cfg.preset == CompressPreset.custom
                    ? CompressPreset.balanced
                    : cfg.preset,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: AppStrings.tr('compress_strategy'),
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                  ),
                ),
                items: [
                  (CompressPreset.balanced, AppStrings.tr('preset_quick')),
                  (CompressPreset.quality, AppStrings.tr('preset_normal')),
                  (CompressPreset.small, AppStrings.tr('preset_extreme')),
                  (CompressPreset.targetSize, AppStrings.tr('preset_custom')),
                ]
                    .map((e) => DropdownMenuItem(
                          value: e.$1,
                          child: Text(
                            e.$2,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ))
                    .toList(),
                onChanged: (val) {
                  if (val != null) {
                    ref.read(compressProvider.notifier).setPreset(val);
                  }
                },
              )
            else ...[
              Text(
                AppStrings.tr('compress_strategy'),
                style: theme.textTheme.labelMedium?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                children: [
                  _buildPresetChip(CompressPreset.balanced, AppStrings.tr('compress_preset_balanced')),
                  _buildPresetChip(CompressPreset.small, AppStrings.tr('compress_preset_small')),
                  _buildPresetChip(CompressPreset.quality, AppStrings.tr('compress_preset_quality')),
                  _buildPresetChip(CompressPreset.targetSize, AppStrings.tr('compress_preset_target')),
                  _buildPresetChip(CompressPreset.custom, AppStrings.tr('compress_preset_custom')),
                ],
              ),
            ],
            const SizedBox(height: AppSpacing.md),

            // 目标大小输入框 (仅在 targetSize 模式下展示)
            if (cfg.preset == CompressPreset.targetSize) ...[
              Text(
                AppStrings.tr('compress_target_size_label'),
                style: theme.textTheme.labelMedium?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 104,
                    height: 36,
                    child: TextField(
                      controller: _targetSizeController,
                      keyboardType: TextInputType.number,
                      textAlignVertical: TextAlignVertical.center,
                      decoration: InputDecoration(
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                        ),
                        suffixText: 'MB',
                      ),
                      style: const TextStyle(fontSize: 13),
                      onChanged: (val) {
                        final mb = double.tryParse(val);
                        if (mb != null) {
                          ref
                              .read(compressProvider.notifier)
                              .setTargetSizeMB(mb);
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [10, 25, 50, 100].map((mb) {
                        final isSelected = cfg.targetSizeMB == mb.toDouble();
                        return _buildSelectionChip(
                          label: '${mb}MB',
                          isSelected: isSelected,
                          compact: true,
                          onTap: () {
                            _targetSizeController.text = mb.toString();
                            ref
                                .read(compressProvider.notifier)
                                .setTargetSizeMB(mb.toDouble());
                          },
                        );
                      }).toList(),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
            ],

            if (widget.isCompact)
              Theme(
                data: theme.copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  childrenPadding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  title: Text(
                    AppStrings.tr('compress_advanced_options'),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    '${cfg.resolution == CompressResolution.original ? AppStrings.tr('compress_keep_original') : cfg.resolution.name.replaceFirst('r', '').toUpperCase()} · ${cfg.codec == VideoCodecType.h265 ? 'H.265' : 'H.264'}',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: _buildAdvancedControls(
                        theme,
                        compressState,
                        cfg,
                        showDivider: false,
                      ),
                    ),
                  ],
                ),
              )
            else ...[
              _buildAdvancedControls(
                theme,
                compressState,
                cfg,
                showDivider: true,
              ),
              const SizedBox(height: AppSpacing.md),
            ],

            // 操作主行动按钮
            SizedBox(
              width: double.infinity,
              height: 42,
              child: ElevatedButton.icon(
                onPressed: compressState.isProcessing
                    ? null
                    : () => ref
                        .read(compressProvider.notifier)
                        .startBatchCompress(),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                  ),
                ),
                icon: compressState.isProcessing
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.play_arrow_rounded, size: 18),
                label: Text(
                  compressState.isProcessing ? AppStrings.tr('compress_processing_btn') : AppStrings.tr('compress_start_btn'),
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        ),
    );
  }

  Widget _buildAdvancedControls(
    ThemeData theme,
    CompressState compressState,
    CompressConfig cfg, {
    required bool showDivider,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          AppStrings.tr('compress_output_res'),
          style: theme.textTheme.labelMedium?.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          children: [
            _buildResolutionChip(
                CompressResolution.original, AppStrings.tr('compress_keep_original')),
            _buildResolutionChip(CompressResolution.r1080p, '1080P'),
            _buildResolutionChip(CompressResolution.r720p, '720P'),
            _buildResolutionChip(CompressResolution.r480p, '480P'),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        Text(
          AppStrings.tr('compress_codec_label'),
          style: theme.textTheme.labelMedium?.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.sm,
          children: [
            _buildCodecChip(VideoCodecType.h264, AppStrings.tr('compress_codec_h264')),
            _buildCodecChip(VideoCodecType.h265, AppStrings.tr('compress_codec_h265')),
          ],
        ),
        SizedBox(height: showDivider ? AppSpacing.md : AppSpacing.sm),
        SwitchListTile.adaptive(
          contentPadding: EdgeInsets.zero,
          title: Text(AppStrings.tr('compress_hw_accel_title'),
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          subtitle: Text(AppStrings.tr('compress_hw_accel_sub'),
              style: const TextStyle(fontSize: 11)),
          value: cfg.enableHardwareAcceleration,
          onChanged: (val) => ref
              .read(compressProvider.notifier)
              .setHardwareAcceleration(val),
        ),
        if (showDivider) const Divider(),
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    AppStrings.tr('compress_save_path'),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    compressState.outputDir,
                    style: const TextStyle(
                        fontSize: 11, fontWeight: FontWeight.w500),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            TextButton.icon(
              onPressed: () =>
                  ref.read(compressProvider.notifier).chooseOutputDir(),
              icon: const Icon(Icons.folder_open_rounded, size: 16),
              label: Text(AppStrings.tr('compress_change_dir'),
                  style: const TextStyle(fontSize: 12)),
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildPresetChip(CompressPreset preset, String label) {
    final current = ref.watch(compressProvider).config.preset;
    return _buildSelectionChip(
      label: label,
      isSelected: current == preset,
      onTap: () => ref.read(compressProvider.notifier).setPreset(preset),
    );
  }

  Widget _buildResolutionChip(CompressResolution res, String label) {
    final current = ref.watch(compressProvider).config.resolution;
    return _buildSelectionChip(
      label: label,
      isSelected: current == res,
      onTap: () => ref.read(compressProvider.notifier).setResolution(res),
    );
  }

  Widget _buildCodecChip(VideoCodecType codec, String label) {
    final current = ref.watch(compressProvider).config.codec;
    return _buildSelectionChip(
      label: label,
      isSelected: current == codec,
      onTap: () => ref.read(compressProvider.notifier).setCodec(codec),
    );
  }

  Widget _buildSelectionChip({
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
    bool compact = false,
  }) {
    return Builder(
      builder: (context) {
        return InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(compact ? AppSpacing.radiusSm : 10),
          child: AnimatedContainer(
            duration: AppSpacing.durationFast,
            height: compact ? 36 : null,
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 10 : 14,
              vertical: compact ? 0 : 9,
            ),
            decoration: BoxDecoration(
              color: isSelected
                  ? AppColors.primary.withValues(alpha: 0.14)
                  : context.appInputFill,
              borderRadius: BorderRadius.circular(compact ? AppSpacing.radiusSm : 10),
              border: Border.all(
                color: isSelected ? AppColors.primary : context.appBorder,
                width: isSelected ? 1.4 : 1,
              ),
            ),
            child: Center(
              widthFactor: 1,
              child: Text(
                label,
                style: AppTextStyles.dataSmall.copyWith(
                  color:
                      isSelected ? AppColors.primary : context.appTextPrimary,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
