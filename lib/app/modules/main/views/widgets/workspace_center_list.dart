import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_strings.dart';
import '../../../../core/i18n/locale_provider.dart';
import '../../../../data/models/download_task_model.dart';
import '../../../../theme/app_colors.dart';
import '../../../../theme/app_spacing.dart';
import '../../../../theme/app_text_styles.dart';
import '../../../../utils/utils.dart';
import '../../../home/providers/home_provider.dart';
import '../../../profile/views/profile_view.dart';
import '../../../video/compress/views/compress_view.dart';
import '../../../video/convert/views/convert_view.dart';
import '../../controllers/workspace_controller.dart';

/// 桌面工作台中央主队列与工作流视图 (Downie + Motrix 风格)
class WorkspaceCenterList extends ConsumerWidget {
  const WorkspaceCenterList({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(localeProvider);
    final state = ref.watch(workspaceProvider);
    final notifier = ref.read(workspaceProvider.notifier);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final section = state.currentSection;

    // 嵌合子工作流视图
    switch (section) {
      case WorkspaceSection.convert:
        return const ConvertView();
      case WorkspaceSection.compress:
        return const CompressView();
      case WorkspaceSection.profile:
        return const ProfileView();
      case WorkspaceSection.trending:
        return _buildTrendingWorkspace(context, isDark);
      default:
        return _buildTaskQueueWorkbench(context, state, notifier, isDark);
    }
  }

  // ==================== 1. 任务队列主工作台 ====================

  Widget _buildTaskQueueWorkbench(BuildContext context, WorkspaceState state,
      WorkspaceNotifier notifier, bool isDark) {
    return Container(
      color: context.appColors.panelCanvas,
      child: Column(
        children: [
          // 顶部操作栏 (分类标题、搜索、批量动作、视图切换)
          _buildCenterToolbar(context, state, notifier, isDark),

          // 核心任务列表 (卡片视图 vs 紧凑表格视图)
          Expanded(
            child: Builder(builder: (_) {
              final tasks = state.filteredTasks;
              if (tasks.isEmpty) {
                return _buildEmptyState(context, notifier, isDark);
              }

              final isTable = state.isCompactTableView;
              if (isTable) {
                return _buildTableView(context, state, notifier, tasks, isDark);
              } else {
                return _buildCardListView(
                    context, state, notifier, tasks, isDark);
              }
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildCenterToolbar(BuildContext context, WorkspaceState state,
      WorkspaceNotifier notifier, bool isDark) {
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      decoration: BoxDecoration(
        color: context.appColors.panelBg,
        border: Border(
          bottom: BorderSide(
            color: context.appColors.panelBorder,
            width: 1,
          ),
        ),
      ),
      child: Row(
        children: [
          // 区域标题
          Builder(builder: (_) {
            String title = AppStrings.tr('ws_all_transfer_tasks');
            if (state.currentSection == WorkspaceSection.downloading) {
              title = AppStrings.tr('ws_downloading');
            } else if (state.currentSection == WorkspaceSection.completed) {
              title = AppStrings.tr('ws_completed_records');
            }
            final count = state.filteredTasks.length;

            return Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: context.appColors.panelBorder,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusRound),
                  ),
                  child: Text(
                    '$count',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: context.appColors.textMuted,
                    ),
                  ),
                ),
              ],
            );
          }),
          const SizedBox(width: AppSpacing.md),

          // 快速搜索筛选条
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 200),
            child: Container(
              height: 30,
              decoration: BoxDecoration(
                color: context.appColors.panelElevated,
                borderRadius: BorderRadius.circular(AppSpacing.radiusRound),
                border: Border.all(
                  color: context.appColors.panelBorderStrong,
                ),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                children: [
                  Icon(
                    Icons.search_rounded,
                    size: 15,
                    color: context.appColors.textSubtle,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: TextField(
                      onChanged: notifier.setSearchKeyword,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: context.appColors.textPrimary,
                      ),
                      decoration: InputDecoration(
                        hintText: AppStrings.tr('ws_filter_hint'),
                        hintStyle: TextStyle(
                          fontSize: 11,
                          color: context.appColors.textSubtle,
                        ),
                        isDense: true,
                        border: InputBorder.none,
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const Spacer(),

          // 批量控制按钮群 (Motrix 风格)
          if (state.tasks.any(notifier.canPause))
            TextButton.icon(
              onPressed: notifier.pauseAll,
              icon: const Icon(Icons.pause_circle_outline_rounded, size: 15),
              label: Text(
                AppStrings.tr('ws_pause_all'),
                style: const TextStyle(fontSize: 11.5),
              ),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.warning,
                visualDensity: VisualDensity.compact,
              ),
            ),
          TextButton.icon(
            onPressed: state.tasks.any((task) => task.status == DownloadStatus.paused)
                ? notifier.resumeAll : null,
            icon: const Icon(Icons.play_circle_outline_rounded, size: 15),
            label: Text(
              AppStrings.tr('ws_resume_all'),
              style: const TextStyle(fontSize: 11.5),
            ),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.primary,
              visualDensity: VisualDensity.compact,
            ),
          ),
          if (state.completedCount > 0)
            TextButton.icon(
              onPressed: notifier.clearCompleted,
              icon: const Icon(Icons.cleaning_services_outlined, size: 15),
              label: Text(
                AppStrings.tr('ws_clear_completed'),
                style: const TextStyle(fontSize: 11.5),
              ),
              style: TextButton.styleFrom(
                foregroundColor: context.appColors.textMuted,
                visualDensity: VisualDensity.compact,
              ),
            ),
          const SizedBox(width: AppSpacing.xs),

          // 视图切换按钮 (卡片 vs 紧凑表格)
          Builder(builder: (_) {
            final isTable = state.isCompactTableView;
            return IconButton(
              tooltip: isTable
                  ? AppStrings.tr('ws_switch_card_view')
                  : AppStrings.tr('ws_switch_table_view'),
              icon: Icon(
                isTable ? Icons.view_headline_rounded : Icons.view_agenda_outlined,
                size: 17,
                color: context.appColors.textMuted,
              ),
              onPressed: notifier.toggleTableView,
              visualDensity: VisualDensity.compact,
            );
          }),
        ],
      ),
    );
  }

  // ==================== 卡片视图 (Downie 风格) ====================

  Widget _buildCardListView(BuildContext context, WorkspaceState state,
      WorkspaceNotifier notifier, List<DownloadTaskModel> tasks, bool isDark) {
    return ListView.separated(
      padding: const EdgeInsets.all(AppSpacing.md),
      itemCount: tasks.length,
      separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.sm),
      itemBuilder: (context, index) {
        final task = tasks[index];
        return _buildTaskCard(context, state, notifier, task, isDark);
      },
    );
  }

  Widget _buildTaskCard(BuildContext context, WorkspaceState state,
      WorkspaceNotifier notifier, DownloadTaskModel task, bool isDark) {
    final isSelected = state.activeTask?.id == task.id;
    final isCompleted = task.status == DownloadStatus.completed;
    final isDownloading = task.status == DownloadStatus.downloading;
    final isPaused = task.status == DownloadStatus.paused;

    Color statusColor = AppColors.primary;
    if (isCompleted) {
      statusColor = AppColors.success;
    } else if (isPaused) {
      statusColor = AppColors.warning;
    }

    return InkWell(
      onTap: () => notifier.selectTask(task),
      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.all(AppSpacing.sm),
        decoration: BoxDecoration(
          color: isDark
              ? (isSelected ? context.appColors.panelSelected : context.appColors.panelCard)
              : (context.appColors.panelCard),
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          border: Border.all(
            color: isSelected
                ? AppColors.primary
                : (context.appColors.panelBorder),
            width: isSelected ? 1.5 : 1,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: 0.12),
                    blurRadius: 10,
                    offset: const Offset(0, 2),
                  ),
                ]
              : AppSpacing.shadowSm,
        ),
        child: Row(
          children: [
            // 16:9 视频微缩预览
            ClipRRect(
              borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
              child: SizedBox(
                width: 100,
                height: 56,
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

                    // 平台徽章
                    if (task.platform != null)
                      Positioned(
                        top: 3,
                        left: 3,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.7),
                            borderRadius: BorderRadius.circular(3),
                          ),
                          child: Text(
                            task.platform!.toUpperCase(),
                            style: const TextStyle(fontSize: 8, color: Colors.white, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.md),

            // 任务详情与进度条
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          task.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: context.appColors.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      // 规格标签 (如 1080P MP4)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: context.appColors.panelBorderStrong,
                          borderRadius: BorderRadius.circular(3),
                        ),
                        child: Text(
                          '${task.quality ?? "HD"} · ${(task.format ?? "MP4").toUpperCase()}',
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w600,
                            color: context.appColors.textMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),

                  // 进度条
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AppSpacing.radiusRound),
                    child: LinearProgressIndicator(
                      value: isCompleted ? 1.0 : task.progress.clamp(0.0, 1.0),
                      minHeight: 4,
                      backgroundColor: context.appColors.panelBorderStrong,
                      valueColor: AlwaysStoppedAnimation<Color>(statusColor),
                    ),
                  ),
                  const SizedBox(height: 5),

                  // 进度数值、下载速度与状态
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        isCompleted
                            ? AppStrings.tr('ws_completed_size', params: {'size': task.formattedTotalBytes})
                            : isDownloading
                                ? '${task.progressText} · ${task.formattedDownloadedBytes} / ${task.formattedTotalBytes}'
                                : isPaused
                                    ? AppStrings.tr('ws_paused_progress', params: {'progress': task.progressText})
                                    : AppStrings.tr('ws_waiting'),
                        style: AppTextStyles.dataSmall.copyWith(
                          fontSize: 11,
                          color: context.appColors.textMuted,
                        ),
                      ),
                      if (isDownloading)
                        Text(
                          '${state.globalSpeedMBs.toStringAsFixed(1)} MB/s',
                          style: AppTextStyles.dataSmall.copyWith(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppColors.primary,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.md),

            // 行内快捷动作按钮
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (isPaused || notifier.canPause(task))
                  IconButton(
                    icon: Icon(
                      isPaused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                      size: 18,
                      color: context.appColors.textMuted,
                    ),
                    onPressed: () => notifier.togglePauseResume(task),
                    visualDensity: VisualDensity.compact,
                  )
                else if (isCompleted) ...[
                  IconButton(
                    tooltip: AppStrings.tr('ws_play_open_tooltip'),
                    icon: const Icon(Icons.play_circle_fill_rounded, size: 18, color: AppColors.primary),
                    onPressed: () => notifier.openTaskFile(task),
                    visualDensity: VisualDensity.compact,
                  ),
                  IconButton(
                    tooltip: AppStrings.tr('ws_locate_tooltip'),
                    icon: Icon(
                      Icons.folder_open_rounded,
                      size: 18,
                      color: context.appColors.textMuted,
                    ),
                    onPressed: () => notifier.openTaskFolder(task),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
                IconButton(
                  tooltip: AppStrings.tr('ws_delete_tooltip'),
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    size: 18,
                    color: context.appColors.textSubtle,
                  ),
                  onPressed: () => notifier.deleteTask(task.id),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ==================== 紧凑表格视图 (Motrix 风格) ====================

  Widget _buildTableView(BuildContext context, WorkspaceState state,
      WorkspaceNotifier notifier, List<DownloadTaskModel> tasks, bool isDark) {
    return Column(
      children: [
        // 表头
        Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          color: context.appColors.panelBg,
          child: Row(
            children: [
              SizedBox(
                width: 32,
                child: Text(
                  AppStrings.tr('ws_col_status'),
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 4,
                child: Text(
                  AppStrings.tr('ws_col_name'),
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Expanded(
                flex: 2,
                child: Text(
                  AppStrings.tr('ws_col_size'),
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Expanded(
                flex: 3,
                child: Text(
                  AppStrings.tr('ws_col_progress'),
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              SizedBox(width: 90, child: Text(AppStrings.tr('ws_col_actions'), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold))),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: tasks.length,
            itemBuilder: (context, index) {
              final task = tasks[index];
              final isSelected = state.activeTask?.id == task.id;
              final isCompleted = task.status == DownloadStatus.completed;

              return InkWell(
                onTap: () => notifier.selectTask(task),
                child: Container(
                  height: 42,
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? (context.appColors.panelBorder)
                        : (index % 2 == 0
                            ? Colors.transparent
                            : (isDark ? Colors.white.withValues(alpha: 0.02) : Colors.black.withValues(alpha: 0.02))),
                    border: Border(
                      bottom: BorderSide(
                        color: context.appColors.panelBorder,
                        width: 0.5,
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      // 状态图标
                      SizedBox(
                        width: 32,
                        child: Icon(
                          isCompleted
                              ? Icons.check_circle_rounded
                              : task.status == DownloadStatus.failed
                                  ? Icons.error_rounded
                                  : task.status == DownloadStatus.paused
                                      ? Icons.pause_circle_rounded
                                      : Icons.arrow_downward_rounded,
                          size: 16,
                          color: isCompleted
                              ? AppColors.success
                              : task.status == DownloadStatus.failed
                                  ? AppColors.error
                                  : task.status == DownloadStatus.paused
                                      ? AppColors.warning
                                      : AppColors.primary,
                        ),
                      ),
                      const SizedBox(width: 12),

                      // 名称
                      Expanded(
                        flex: 4,
                        child: Text(
                          task.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                          ),
                        ),
                      ),

                      // 大小
                      Expanded(
                        flex: 2,
                        child: Text(
                          Utils.formatFileSize(task.totalBytes),
                          style: AppTextStyles.dataSmall.copyWith(fontSize: 11),
                        ),
                      ),

                      // 进度与速度
                      Expanded(
                        flex: 3,
                        child: Row(
                          children: [
                            Expanded(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(AppSpacing.radiusRound),
                                child: LinearProgressIndicator(
                                  value: isCompleted ? 1.0 : task.progress.clamp(0.0, 1.0),
                                  minHeight: 4,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    isCompleted ? AppColors.success : AppColors.primary,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            SizedBox(
                              width: 60,
                              child: Text(
                                isCompleted
                                    ? '100%'
                                    : '${state.globalSpeedMBs.toStringAsFixed(1)}M/s',
                                style: AppTextStyles.dataSmall.copyWith(fontSize: 10),
                              ),
                            ),
                          ],
                        ),
                      ),

                      // 操作
                      SizedBox(
                        width: 90,
                        child: Row(
                          children: [
                            if (isCompleted)
                              InkWell(
                                onTap: () => notifier.openTaskFile(task),
                                child: const Padding(
                                  padding: EdgeInsets.all(4),
                                  child: Icon(Icons.play_arrow_rounded, size: 16, color: AppColors.primary),
                                ),
                              )
                            else if (task.status == DownloadStatus.paused || notifier.canPause(task))
                              InkWell(
                                onTap: () => notifier.togglePauseResume(task),
                                child: Padding(
                                  padding: const EdgeInsets.all(4),
                                  child: Icon(
                                    task.status == DownloadStatus.paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                                    size: 16,
                                  ),
                                ),
                              ),
                            InkWell(
                              onTap: () => notifier.openTaskFolder(task),
                              child: const Padding(
                                padding: EdgeInsets.all(4),
                                child: Icon(Icons.folder_open_rounded, size: 16),
                              ),
                            ),
                            InkWell(
                              onTap: () => notifier.deleteTask(task.id),
                              child: const Padding(
                                padding: EdgeInsets.all(4),
                                child: Icon(Icons.delete_outline_rounded, size: 16),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  // ==================== 空状态占位 ====================

  Widget _buildEmptyState(
      BuildContext context, WorkspaceNotifier notifier, bool isDark) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: context.appColors.panelElevated,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.cloud_download_outlined,
              size: 32,
              color: context.appColors.textSubtle,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            AppStrings.tr('ws_empty_title'),
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: context.appColors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            AppStrings.tr('ws_empty_subtitle'),
            style: TextStyle(
              fontSize: 12,
              color: context.appColors.textMuted,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          ElevatedButton.icon(
            onPressed: notifier.pasteFromClipboard,
            icon: const Icon(Icons.content_paste_rounded, size: 15),
            label: Text(AppStrings.tr('ws_paste_clipboard_btn'), style: const TextStyle(fontSize: 12)),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppSpacing.radiusRound),
              ),
            ),
          ),
        ],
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
          size: 24,
          color: colors.textSubtle,
        ),
      ),
    );
  }

  // ==================== 热门发现流 ====================

  Widget _buildTrendingWorkspace(BuildContext context, bool isDark) {
    return Consumer(
      builder: (context, ref, _) {
        final list = ref.watch(homeProvider).trendingVideos;

        return Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(
            title: Text(AppStrings.tr('ws_trending_title'), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
            backgroundColor: Colors.transparent,
            elevation: 0,
            actions: [
              IconButton(
                icon: const Icon(Icons.refresh_rounded, size: 18),
                onPressed: () =>
                    ref.read(homeProvider.notifier).refreshTrendingVideos(),
              ),
            ],
          ),
          body: list.isEmpty
              ? const Center(child: CircularProgressIndicator())
              : GridView.builder(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 260,
                    crossAxisSpacing: AppSpacing.md,
                    mainAxisSpacing: AppSpacing.md,
                    childAspectRatio: 1.25,
                  ),
                  itemCount: list.length,
                  itemBuilder: (context, index) {
                    final video = list[index];
                    return InkWell(
                      onTap: () =>
                          ref.read(homeProvider.notifier).openVideoDetail(video),
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              child: Container(
                decoration: BoxDecoration(
                  color: context.appColors.panelCard,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  border: Border.all(
                    color: context.appColors.panelBorderStrong,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(AppSpacing.radiusMd)),
                        child: CachedNetworkImage(
                          imageUrl: video.thumbnail ?? '',
                          fit: BoxFit.cover,
                          width: double.infinity,
                          errorWidget: (_, __, ___) => _buildPlaceholderThumb(isDark),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(8.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            video.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                          ),
                          Text(
                            video.author ?? AppStrings.tr('ws_popular_creator'),
                            style: TextStyle(
                              fontSize: 10,
                              color: context.appColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
        );
      },
    );
  }
}
