import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_strings.dart';
import '../../../../core/i18n/locale_provider.dart';
import '../../../../data/models/download_task_model.dart';
import '../../../../theme/app_colors.dart';
import '../../../../theme/app_spacing.dart';
import '../../../../theme/app_text_styles.dart';
import '../../../../utils/utils.dart';
import '../../controllers/workspace_controller.dart';

/// 桌面工作台右侧任务检视器面板 (Downie + Motrix 风格)
/// 提供 16:9 媒体预览、元数据深度解析、实时速度曲线、以及【发送至转换/压缩】无缝工作流协同
class WorkspaceInspector extends ConsumerWidget {
  const WorkspaceInspector({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(localeProvider);
    final state = ref.watch(workspaceProvider);
    final notifier = ref.read(workspaceProvider.notifier);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final task = state.activeTask;

    return Container(
      width: 330,
      decoration: BoxDecoration(
        color: context.appColors.panelBg,
        border: Border(
          left: BorderSide(
            color: context.appColors.panelBorder,
            width: 1,
            ),
          ),
        ),
        child: Column(
          children: [
            // 检视器头部栏
            _buildInspectorHeader(context, notifier, task, isDark),

            // 检视器主体内容
            Expanded(
              child: task == null
                  ? _buildEmptyInspector(context, isDark)
                  : _buildTaskDetailBody(context, state, notifier, task, isDark),
            ),
          ],
        ),
      );
  }

  // ==================== 顶部标题与状态 ====================

  Widget _buildInspectorHeader(BuildContext context, WorkspaceNotifier notifier,
      DownloadTaskModel? task, bool isDark) {
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      decoration: BoxDecoration(
        color: context.appColors.panelCanvas,
        border: Border(
          bottom: BorderSide(
            color: context.appColors.panelBorder,
            width: 1,
          ),
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.tune_rounded,
            size: 16,
            color: context.appColors.textMuted,
          ),
          const SizedBox(width: 8),
          Text(
            AppStrings.tr('ws_inspector_title'),
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
          const Spacer(),
          if (task != null) _buildStatusPill(task, isDark),
          const SizedBox(width: 4),
          IconButton(
            tooltip: AppStrings.tr('ws_collapse_inspector'),
            icon: const Icon(Icons.close_rounded, size: 16),
            onPressed: notifier.toggleInspector,
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }

  Widget _buildStatusPill(DownloadTaskModel task, bool isDark) {
    Color bg = AppColors.primary.withValues(alpha: 0.15);
    Color fg = AppColors.primary;
    String label = AppStrings.tr('status_downloading');

    if (task.status == DownloadStatus.completed) {
      bg = AppColors.success.withValues(alpha: 0.15);
      fg = AppColors.success;
      label = AppStrings.tr('status_completed');
    } else if (task.status == DownloadStatus.paused) {
      bg = AppColors.warning.withValues(alpha: 0.15);
      fg = AppColors.warning;
      label = AppStrings.tr('status_paused');
    } else if (task.status == DownloadStatus.failed) {
      bg = AppColors.error.withValues(alpha: 0.15);
      fg = AppColors.error;
      label = AppStrings.tr('status_failed');
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppSpacing.radiusRound),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.bold,
          color: fg,
        ),
      ),
    );
  }

  // ==================== 检视详情主体 ====================

  Widget _buildTaskDetailBody(
    BuildContext context,
    WorkspaceState state,
    WorkspaceNotifier notifier,
    DownloadTaskModel task,
    bool isDark,
  ) {
    final isCompleted = task.status == DownloadStatus.completed;
    final isDownloading = task.status == DownloadStatus.downloading;

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.md),
      children: [
        // 1. 16:9 媒体预览 / 封面与播放启动
        _buildMediaPreview(context, notifier, task, isDark),
        const SizedBox(height: AppSpacing.md),

        // 2. 视频标题与原链接
        SelectableText(
          task.title,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            height: 1.3,
          ),
        ),
        const SizedBox(height: 6),
        if (task.url.isNotEmpty)
          Row(
            children: [
              Expanded(
                child: Text(
                  task.url,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: context.appColors.textSubtle,
                  ),
                ),
              ),
              InkWell(
                onTap: () {
                  Clipboard.setData(ClipboardData(text: task.url));
                  Utils.showSnackbar(
                    AppStrings.tr('copied'),
                    AppStrings.tr('ws_source_url_copied'),
                  );
                },
                borderRadius: BorderRadius.circular(4),
                child: const Padding(
                  padding: EdgeInsets.all(2),
                  child: Icon(Icons.copy_rounded, size: 13, color: AppColors.primary),
                ),
              ),
            ],
          ),

        const SizedBox(height: AppSpacing.lg),

        // 3. 实时进度与速率指示 (如果处于下载中)
        if (isDownloading) ...[
          _buildLiveMetricsCard(context, state, task, isDark),
          const SizedBox(height: AppSpacing.lg),
        ],

        // 4. 深度媒体元数据参数卡片
        _buildMetadataSection(context, task, isDark),
        const SizedBox(height: AppSpacing.lg),

        // 5. 跨工具链即时协同动作 (Workflow Handoff)
        _buildWorkflowHandoff(context, notifier, task, isDark, isCompleted),
      ],
    );
  }

  Widget _buildMediaPreview(BuildContext context, WorkspaceNotifier notifier,
      DownloadTaskModel task, bool isDark) {
    final isCompleted = task.status == DownloadStatus.completed;

    return AspectRatio(
      aspectRatio: 16 / 9,
      child: Container(
        decoration: BoxDecoration(
          color: context.appColors.panelBorder,
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          border: Border.all(
            color: context.appColors.panelBorderStrong,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (task.thumbnail != null && task.thumbnail!.isNotEmpty)
              CachedNetworkImage(
                imageUrl: task.thumbnail!,
                fit: BoxFit.cover,
                errorWidget: (_, __, ___) => _buildPlaceholderThumb(isDark),
              )
            else
              _buildPlaceholderThumb(isDark),

            // 渐变蒙层
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.6),
                  ],
                ),
              ),
            ),

            // 播放或定位居中动作
            if (isCompleted)
              Center(
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => notifier.openTaskFile(task),
                    borderRadius: BorderRadius.circular(32),
                    child: Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.9),
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.3),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.play_arrow_rounded,
                        color: Colors.white,
                        size: 32,
                      ),
                    ),
                  ),
                ),
              ),

            // 底部媒体规格浮动徽章
            Positioned(
              bottom: 8,
              left: 8,
              right: 8,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.75),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      '${task.platform?.toUpperCase() ?? "WEB"} · ${task.quality ?? "HD"}',
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.75),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      Utils.formatFileSize(task.totalBytes),
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLiveMetricsCard(BuildContext context, WorkspaceState state,
      DownloadTaskModel task, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: context.appColors.panelElevated,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(
          color: context.appColors.panelBorder,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                AppStrings.tr('ws_realtime_speed'),
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: context.appColors.textMuted,
                ),
              ),
              Text(
                '${state.globalSpeedMBs.toStringAsFixed(1)} MB/s',
                style: AppTextStyles.dataLarge.copyWith(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(AppSpacing.radiusRound),
            child: LinearProgressIndicator(
              value: task.progress.clamp(0.0, 1.0),
              minHeight: 6,
              backgroundColor: context.appColors.panelBorderStrong,
              valueColor: const AlwaysStoppedAnimation<Color>(AppColors.primary),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                AppStrings.tr('ws_downloaded_label', params: {'size': task.formattedDownloadedBytes}),
                style: AppTextStyles.dataSmall.copyWith(
                  fontSize: 10.5,
                  color: context.appColors.textMuted,
                ),
              ),
              Text(
                AppStrings.tr('ws_total_progress_label', params: {'size': task.formattedTotalBytes, 'progress': task.progressText}),
                style: AppTextStyles.dataSmall.copyWith(
                  fontSize: 10.5,
                  color: context.appColors.textMuted,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMetadataSection(BuildContext context,
      DownloadTaskModel task, bool isDark) {
    return Container(
      decoration: BoxDecoration(
        color: context.appColors.panelCanvas,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(
          color: context.appColors.panelBorder,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(AppSpacing.sm),
            child: Row(
              children: [
                Icon(
                  Icons.data_object_rounded,
                  size: 14,
                  color: context.appColors.textMuted,
                ),
                const SizedBox(width: 6),
                Text(
                  AppStrings.tr('ws_media_metadata'),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          Divider(
            height: 1,
            thickness: 1,
            color: context.appColors.panelBorder,
          ),
          _buildMetaRow(AppStrings.tr('ws_meta_format'), (task.format ?? 'MP4').toUpperCase(), isDark),
          _buildMetaRow(AppStrings.tr('ws_meta_quality'), task.quality ?? '1080P Full HD', isDark),
          _buildMetaRow(AppStrings.tr('ws_meta_size'), Utils.formatFileSize(task.totalBytes), isDark),
          _buildMetaRow(AppStrings.tr('ws_meta_platform'), task.platform ?? 'Universal', isDark),
          if (task.savePath != null && task.savePath!.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        AppStrings.tr('ws_local_path'),
                        style: TextStyle(
                          fontSize: 11,
                          color: context.appColors.textMuted,
                        ),
                      ),
                      InkWell(
                        onTap: () {
                          Clipboard.setData(ClipboardData(text: task.savePath!));
                          Utils.showSnackbar(
                            AppStrings.tr('copied'),
                            AppStrings.tr('ws_local_path_copied'),
                          );
                        },
                        child: Text(
                          AppStrings.tr('ws_copy_path'),
                          style: TextStyle(fontSize: 10, color: AppColors.primary, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    task.savePath!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
                      color: context.appColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMetaRow(String label, String value, bool isDark) {
    final colors = isDark ? AppColorTokens.dark : AppColorTokens.light;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: AppTextStyles.labelSmall.copyWith(
              color: colors.textMuted,
            ),
          ),
          Text(
            value,
            style: AppTextStyles.labelSmall.copyWith(
              fontWeight: FontWeight.w600,
              color: colors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }

  // ==================== 即时协同流 (Handoff) ====================

  Widget _buildWorkflowHandoff(BuildContext context, WorkspaceNotifier notifier,
      DownloadTaskModel task, bool isDark, bool isCompleted) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          AppStrings.tr('ws_workflow_handoff'),
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: context.appColors.textMuted,
            letterSpacing: 0.5,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),

        // 1. 打开文件 (仅已完成可用)
        if (isCompleted) ...[
          ElevatedButton.icon(
            onPressed: () => notifier.openTaskFile(task),
            icon: const Icon(Icons.play_arrow_rounded, size: 18),
            label: Text(AppStrings.tr('ws_play_open_btn'), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          OutlinedButton.icon(
            onPressed: () => notifier.openTaskFolder(task),
            icon: const Icon(Icons.folder_open_rounded, size: 16),
            label: Text(AppStrings.tr('ws_locate_btn'), style: const TextStyle(fontSize: 12)),
            style: OutlinedButton.styleFrom(
              foregroundColor: context.appColors.textPrimary,
              side: BorderSide(
                color: context.appColors.panelBorderStrong,
              ),
              padding: const EdgeInsets.symmetric(vertical: 9),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
        ],

        // 2. 协同至转换 / 压缩
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => notifier.sendToConvert(task),
                icon: const Icon(Icons.transform_rounded, size: 14, color: AppColors.info),
                label: Text(AppStrings.tr('ws_go_convert'), style: const TextStyle(fontSize: 11.5)),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                  ),
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => notifier.sendToCompress(task),
                icon: const Icon(Icons.compress_rounded, size: 14, color: AppColors.success),
                label: Text(AppStrings.tr('ws_go_compress'), style: const TextStyle(fontSize: 11.5)),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildEmptyInspector(BuildContext context, bool isDark) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.touch_app_outlined,
              size: 36,
              color: context.appColors.panelBorderStrong,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              AppStrings.tr('ws_select_task_title'),
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: context.appColors.textMuted,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              AppStrings.tr('ws_select_task_desc'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11,
                color: context.appColors.textSubtle,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPlaceholderThumb(bool isDark) {
    final colors = isDark ? AppColorTokens.dark : AppColorTokens.light;
    return Container(
      color: colors.panelBorder,
      child: Center(
        child: Icon(
          Icons.movie_outlined,
          size: 28,
          color: colors.textSubtle,
        ),
      ),
    );
  }
}
