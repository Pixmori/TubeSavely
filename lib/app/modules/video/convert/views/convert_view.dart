import 'dart:io';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_strings.dart';
import '../../../../core/i18n/locale_provider.dart';
import '../../../../core/providers/app_services_providers.dart';
import '../../../../services/video_converter_service.dart';
import '../../../../theme/app_colors.dart';
import '../../../../theme/app_spacing.dart';
import '../../../../theme/app_text_styles.dart';
import '../../../../utils/utils.dart';
import '../../../../widgets/adaptive/adaptive_scaffold.dart';
import '../../../../widgets/adaptive/responsive_layout.dart';
import '../providers/convert_provider.dart';

/// 现代化响应式视频格式转换视图（移动端 & 桌面端通用，移除 ScreenUtil 强依赖）
class ConvertView extends ConsumerStatefulWidget {
  final Object? initialArguments;

  const ConvertView({super.key, this.initialArguments});

  @override
  ConsumerState<ConvertView> createState() => _ConvertViewState();
}

class _ConvertViewState extends ConsumerState<ConvertView> {
  bool _argsChecked = false;

  @override
  void initState() {
    super.initState();
    _handleArgs(widget.initialArguments);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_argsChecked && widget.initialArguments == null) {
      _argsChecked = true;
      _handleArgs(ModalRoute.of(context)?.settings.arguments);
    }
  }

  void _handleArgs(Object? args) {
    if (args is Map && args['filePath'] is String) {
      Future.microtask(() {
        if (mounted) {
          ref
              .read(convertProvider.notifier)
              .addDownloadedFile(args['filePath'] as String);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(localeProvider);
    final theme = Theme.of(context);
    final notifier = ref.read(convertProvider.notifier);

    return AdaptiveScaffold(
      appBar: AppBar(
        title: Text(
          AppStrings.tr('convert_title'),
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.folder_open_rounded),
            onPressed: notifier.openOutputFolder,
            tooltip: AppStrings.tr('open_output_dir'),
          ),
        ],
      ),
      cupertinoNavBar: CupertinoNavigationBar(
        middle: Text(AppStrings.tr('convert_title')),
        trailing: CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: notifier.openOutputFolder,
          child: const Icon(CupertinoIcons.folder, size: 22),
        ),
      ),
      body: SafeArea(
        top: false,
        child: ResponsiveBuilder(
          builder: (context, screenType) {
            final isCompact = screenType == AppScreenType.compact;
            return ResponsiveContainer(
              maxWidth: 1100,
              padding: EdgeInsets.symmetric(
                horizontal: isCompact
                    ? AppSpacing.pagePaddingHorizontal
                    : AppSpacing.desktopContentPadding,
                vertical: AppSpacing.md,
              ),
              child: isCompact
                  ? _buildMobileLayout(context)
                  : _buildDesktopLayout(context),
            );
          },
        ),
      ),
      floatingActionButton: _buildFloatingActionButton(context),
    );
  }

  // ==================== 移动端流式布局 ====================
  Widget _buildMobileLayout(BuildContext context) {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildFileSelectorCard(context, isCompact: true),
          const SizedBox(height: AppSpacing.md),
          _buildSettingsCard(context, isCompact: true),
          const SizedBox(height: AppSpacing.lg),
          _buildTaskListSection(context),
          const SizedBox(height: AppSpacing.xxl),
        ],
      ),
    );
  }

  // ==================== 桌面端双列布局 ====================
  Widget _buildDesktopLayout(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 左列：转码预设与待处理文件列表 (40%)
        Expanded(
          flex: 4,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildSettingsCard(context),
                const SizedBox(height: AppSpacing.lg),
                _buildFileSelectorCard(context),
              ],
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.xl),

        // 右列：实时任务队列与进度监视 (60%)
        Expanded(
          flex: 6,
          child: _buildTaskListSection(context),
        ),
      ],
    );
  }

  // ==================== 1. 转换参数设置卡片 ====================
  Widget _buildSettingsCard(BuildContext context, {bool isCompact = false}) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      padding: EdgeInsets.all(isCompact ? AppSpacing.md : AppSpacing.lg),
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
                AppStrings.tr('convert_output_preset'),
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),

          if (isCompact)
            Builder(builder: (context) {
              final state = ref.watch(convertProvider);
              final notifier = ref.read(convertProvider.notifier);
              return Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: state.selectedFormat,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: AppStrings.tr('convert_target_format'),
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        border: OutlineInputBorder(
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusSm),
                        ),
                      ),
                      items: ConvertNotifier.availableFormats
                          .map((format) => DropdownMenuItem(
                                value: format,
                                child: Text(
                                  format.toUpperCase(),
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ))
                          .toList(),
                      onChanged: (val) {
                        if (val != null) notifier.setFormat(val);
                      },
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: state.selectedResolution,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: AppStrings.tr('convert_target_resolution'),
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        border: OutlineInputBorder(
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusSm),
                        ),
                      ),
                      items: ConvertNotifier.availableResolutions
                          .map((resolution) => DropdownMenuItem(
                                value: resolution,
                                child: Text(
                                  resolution == '原画质'
                                      ? AppStrings.tr('convert_original_quality')
                                      : resolution,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ))
                          .toList(),
                      onChanged: (val) {
                        if (val != null) notifier.setResolution(val);
                      },
                    ),
                  ),
                ],
              );
            })
          else ...[
            // 目标格式胶囊
            Text(
              AppStrings.tr('convert_target_format'),
              style: theme.textTheme.labelMedium?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Builder(builder: (context) {
              final selectedFormat = ref.watch(convertProvider).selectedFormat;
              final notifier = ref.read(convertProvider.notifier);
              return Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                children: ConvertNotifier.availableFormats.map((format) {
                  final isSelected = selectedFormat == format;
                  return _buildPresetChip(
                    context: context,
                    label: format.toUpperCase(),
                    isSelected: isSelected,
                    onTap: () => notifier.setFormat(format),
                  );
                }).toList(),
              );
            }),
            const SizedBox(height: AppSpacing.md),

            // 目标分辨率胶囊
            Text(
              AppStrings.tr('convert_target_resolution'),
              style: theme.textTheme.labelMedium?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Builder(builder: (context) {
              final selectedResolution =
                  ref.watch(convertProvider).selectedResolution;
              final notifier = ref.read(convertProvider.notifier);
              return Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                children: ConvertNotifier.availableResolutions.map((resolution) {
                  final isSelected = selectedResolution == resolution;
                  return _buildPresetChip(
                    context: context,
                    label: resolution == '原画质'
                        ? AppStrings.tr('convert_original_quality')
                        : resolution,
                    isSelected: isSelected,
                    onTap: () => notifier.setResolution(resolution),
                  );
                }).toList(),
              );
            }),
          ],
        ],
      ),
    );
  }

  Widget _buildPresetChip({
    required BuildContext context,
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: AnimatedContainer(
        duration: AppSpacing.durationFast,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.primary.withValues(alpha: 0.14)
              : context.appInputFill,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected ? AppColors.primary : context.appBorder,
            width: isSelected ? 1.4 : 1,
          ),
        ),
        child: Text(
          label,
          style: AppTextStyles.dataSmall.copyWith(
            color: isSelected ? AppColors.primary : context.appTextPrimary,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }

  // ==================== 2. 待转换文件选择卡片 ====================
  Widget _buildFileSelectorCard(BuildContext context, {bool isCompact = false}) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      padding: EdgeInsets.all(isCompact ? AppSpacing.md : AppSpacing.lg),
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
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                AppStrings.tr('convert_pending_files'),
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextButton.icon(
                    icon: const Icon(Icons.download_done_rounded, size: 16),
                    label: Text(AppStrings.tr('convert_downloaded_tab'), style: const TextStyle(fontSize: 12)),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: () => _showDownloadedPicker(context),
                  ),
                  TextButton.icon(
                    icon: const Icon(Icons.add_rounded, size: 16),
                    label: Text(AppStrings.tr('convert_add_video'), style: const TextStyle(fontSize: 12)),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: () =>
                        ref.read(convertProvider.notifier).pickVideoFiles(),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),

          Builder(builder: (context) {
            final selectedFiles = ref.watch(convertProvider).selectedFiles;
            final notifier = ref.read(convertProvider.notifier);
            if (selectedFiles.isEmpty) {
              return InkWell(
                onTap: notifier.pickVideoFiles,
                borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                child: Container(
                  width: double.infinity,
                  padding: EdgeInsets.symmetric(vertical: isCompact ? 18 : 28),
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                    border: Border.all(
                      color: colorScheme.outlineVariant,
                      style: BorderStyle.solid,
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.video_library_outlined,
                        size: 36,
                        color: AppColors.textSecondary,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        AppStrings.tr('convert_import_hint'),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        AppStrings.tr('convert_import_formats'),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: AppColors.textSecondary,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }

            return Column(
              children: [
                Container(
                  constraints: const BoxConstraints(maxHeight: 220),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                    border: Border.all(color: colorScheme.outlineVariant),
                  ),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: selectedFiles.length,
                    separatorBuilder: (_, __) => Divider(
                      height: 1,
                      color: colorScheme.outlineVariant,
                    ),
                    itemBuilder: (context, index) {
                      final file = selectedFiles[index];
                      final fileName = file.path.split(Platform.pathSeparator).last;

                      return ListTile(
                        dense: true,
                        leading: const Icon(
                          Icons.movie_outlined,
                          color: AppColors.primary,
                          size: 20,
                        ),
                        title: Text(
                          fileName,
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          file.path,
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.textSecondary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: IconButton(
                          icon: const Icon(Icons.close_rounded, size: 16),
                          tooltip: AppStrings.tr('remove'),
                          onPressed: () => notifier.removeFile(file),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                SizedBox(
                  width: double.infinity,
                  height: 40,
                  child: ElevatedButton.icon(
                    icon: const Icon(Icons.play_arrow_rounded, size: 18),
                    label: Text(AppStrings.tr('convert_all_count', params: {'count': '${selectedFiles.length}'})),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                      ),
                    ),
                    onPressed: notifier.convertAllVideos,
                  ),
                ),
              ],
            );
          }),
        ],
      ),
    );
  }

  // ==================== 3. 任务队列与进度卡片 ====================
  Widget _buildTaskListSection(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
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
                  color: AppColors.info.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                ),
                child: const Icon(
                  Icons.playlist_play_rounded,
                  color: AppColors.info,
                  size: 18,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Text(
                AppStrings.tr('convert_queue_title'),
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),

          ListenableBuilder(
            listenable: ref.read(videoConverterServiceProvider),
            builder: (context, _) {
              final conversionTasks =
                  ref.read(convertProvider.notifier).conversionTasks;
              if (conversionTasks.isEmpty) {
                return Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 40),
                  alignment: Alignment.center,
                  child: Column(
                    children: [
                      Icon(
                        Icons.task_alt_rounded,
                        size: 40,
                        color: AppColors.textTertiary,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        AppStrings.tr('convert_queue_empty'),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                );
              }

              return ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: conversionTasks.length,
                separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.sm),
                itemBuilder: (context, index) {
                  final task = conversionTasks[index];
                  return _buildTaskCard(context, task);
                },
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildTaskCard(BuildContext context, ConversionTask task) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final fileName = task.sourceFilePath.split(Platform.pathSeparator).last;
    final statusColor = _getStatusColor(task.status);
    final statusText = _getStatusText(task.status);

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: context.appPanelCanvas,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(
          color: context.appPanelBorder,
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      fileName,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      AppStrings.tr('convert_target_meta', params: {'format': task.format.toUpperCase(), 'resolution': task.resolution}),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondary,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: statusColor.withValues(alpha: 0.3)),
                ),
                child: Text(
                  statusText,
                  style: TextStyle(
                    color: statusColor,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),

          // 进度条（转码中展示）
          if (task.status == ConversionStatus.converting ||
              task.status == ConversionStatus.pending) ...[
            const SizedBox(height: AppSpacing.sm),
            ClipRRect(
              borderRadius: BorderRadius.circular(AppSpacing.radiusRound),
              child: LinearProgressIndicator(
                value: task.progress,
                minHeight: 4,
                backgroundColor: colorScheme.surfaceContainerLow,
                valueColor: AlwaysStoppedAnimation<Color>(statusColor),
              ),
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  task.statusMessage ?? (task.status == ConversionStatus.pending ? AppStrings.tr('convert_queuing') : AppStrings.tr('convert_transcoding')),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: AppColors.textSecondary,
                    fontSize: 11,
                  ),
                ),
                Text(
                  '${(task.progress * 100).toStringAsFixed(1)}%',
                  style: AppTextStyles.dataSmall.copyWith(
                    fontSize: 11,
                    color: AppColors.primary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ],

          // 操作按钮组
          const SizedBox(height: AppSpacing.xs),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (task.status == ConversionStatus.completed) ...[
                TextButton.icon(
                  icon: const Icon(Icons.play_arrow_rounded, size: 16),
                  label: Text(AppStrings.tr('play'), style: const TextStyle(fontSize: 12)),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.success,
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: () => ref
                      .read(convertProvider.notifier)
                      .openFile(task.targetFilePath),
                ),
                TextButton.icon(
                  icon: const Icon(Icons.save_alt_rounded, size: 16),
                  label: Text(AppStrings.tr('export'), style: const TextStyle(fontSize: 12)),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.info,
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: () => ref
                      .read(convertProvider.notifier)
                      .exportFile(task.targetFilePath),
                ),
                TextButton.icon(
                  icon: const Icon(Icons.folder_open_rounded, size: 16),
                  label: Text(AppStrings.tr('locate'), style: const TextStyle(fontSize: 12)),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.primary,
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: () => ref
                      .read(convertProvider.notifier)
                      .openFileLocation(task.targetFilePath),
                ),
              ],
              if (task.status == ConversionStatus.pending ||
                  task.status == ConversionStatus.converting)
                TextButton.icon(
                  icon: const Icon(Icons.cancel_rounded, size: 16),
                  label: Text(AppStrings.tr('cancel'), style: const TextStyle(fontSize: 12)),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.error,
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: () =>
                      ref.read(convertProvider.notifier).cancelTask(task.id),
                ),
              if (task.status == ConversionStatus.failed)
                TextButton.icon(
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: Text(AppStrings.tr('retry'), style: const TextStyle(fontSize: 12)),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.primary,
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: () =>
                      ref.read(convertProvider.notifier).retryTask(task),
                ),
              IconButton(
                tooltip: AppStrings.tr('delete'),
                icon: const Icon(Icons.delete_outline_rounded, size: 18),
                color: AppColors.textSecondary,
                onPressed: () =>
                    ref.read(convertProvider.notifier).deleteTask(task.id),
              ),
            ],
          ),
        ],
      ),
    );
  }

  FloatingActionButton? _buildFloatingActionButton(BuildContext context) {
    return null;
  }

  Color _getStatusColor(ConversionStatus status) {
    switch (status) {
      case ConversionStatus.pending:
        return AppColors.warning;
      case ConversionStatus.converting:
        return AppColors.primary;
      case ConversionStatus.completed:
        return AppColors.success;
      case ConversionStatus.failed:
        return AppColors.error;
      case ConversionStatus.canceled:
        return AppColors.textTertiary;
    }
  }

  String _getStatusText(ConversionStatus status) {
    switch (status) {
      case ConversionStatus.pending:
        return AppStrings.tr('convert_status_queuing');
      case ConversionStatus.converting:
        return AppStrings.tr('convert_status_converting');
      case ConversionStatus.completed:
        return AppStrings.tr('status_completed');
      case ConversionStatus.failed:
        return AppStrings.tr('status_failed');
      case ConversionStatus.canceled:
        return AppStrings.tr('status_canceled');
    }
  }

  void _showDownloadedPicker(BuildContext context) {
    final completed =
        ref.read(convertProvider.notifier).getCompletedDownloads();
    if (completed.isEmpty) {
      Utils.showSnackbar(AppStrings.tr('tips'), AppStrings.tr('convert_no_downloaded_videos'));
      return;
    }

    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppStrings.tr('convert_import_from_downloaded'),
                  style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 12),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: completed.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, index) {
                      final item = completed[index];
                      return ListTile(
                        leading: const Icon(Icons.video_file_rounded),
                        title: Text(
                          item.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          '${(item.format ?? 'mp4').toUpperCase()} · ${item.quality ?? ''}',
                        ),
                        trailing: const Icon(Icons.add_circle_outline_rounded),
                        onTap: () {
                          ref
                              .read(convertProvider.notifier)
                              .addDownloadedFile(item.savePath!);
                          Navigator.of(ctx).pop();
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
