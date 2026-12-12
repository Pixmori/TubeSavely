import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/locale_provider.dart';
import '../../../core/providers/app_services_providers.dart';
import '../../../data/models/download_task_model.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_spacing.dart';
import '../../../theme/app_text_styles.dart';
import '../../../widgets/empty_state.dart';
import '../../../widgets/studio_widgets.dart';
import '../providers/tasks_provider.dart';

/// 下载任务视图 (Studio Obsidian & Alabaster)
class TasksView extends ConsumerWidget {
  final bool embedded;

  const TasksView({super.key, this.embedded = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(localeProvider);
    final uiState = ref.watch(tasksProvider);
    final notifier = ref.read(tasksProvider.notifier);
    final downloadService = ref.read(downloadServiceProvider);

    final content = SafeArea(
      top: !embedded,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.pagePaddingHorizontal,
          vertical: AppSpacing.sm,
        ),
        child: ListenableBuilder(
          listenable: downloadService,
          builder: (context, _) {
            return Column(
              children: [
                _buildTopActionBar(context, ref, uiState, notifier),
                const SizedBox(height: AppSpacing.sm),
                Expanded(
                  child: _buildTaskList(context, ref, uiState, notifier),
                ),
              ],
            );
          },
        ),
      ),
    );

    if (embedded) return content;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('下载任务'),
        actions: [
          IconButton(
            icon: Icon(
              uiState.isEditing
                  ? Icons.check_rounded
                  : Icons.checklist_rounded,
            ),
            onPressed: notifier.toggleEditMode,
          ),
        ],
      ),
      body: content,
    );
  }

  Widget _buildTopActionBar(
    BuildContext context,
    WidgetRef ref,
    TasksUiState uiState,
    TasksNotifier notifier,
  ) {
    final tasks = embedded ? notifier.activeTasks : notifier.downloadTasks;
    if (tasks.isEmpty) return const SizedBox.shrink();

    if (uiState.isEditing) {
      final selectedCount = uiState.selectedItems.length;
      return StudioCard(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        borderRadius: 12,
        child: Row(
          children: [
            TextButton.icon(
              onPressed: () => notifier.selectAll(activeOnly: embedded),
              icon: const Icon(Icons.select_all_rounded, size: 17),
              label: const Text('全选', style: TextStyle(fontSize: 13)),
            ),
            const Spacer(),
            TextButton.icon(
              onPressed: selectedCount > 0 ? notifier.deleteSelected : null,
              icon: Icon(
                Icons.delete_outline_rounded,
                size: 17,
                color: selectedCount > 0
                    ? AppColors.error
                    : context.appTextSecondary,
              ),
              label: Text(
                '删除 ($selectedCount)',
                style: TextStyle(
                  fontSize: 13,
                  color: selectedCount > 0
                      ? AppColors.error
                      : context.appTextSecondary,
                ),
              ),
            ),
          ],
        ),
      );
    }

    final active = notifier.downloadingTasksCount;
    final completed = notifier.completedTasksCount;

    return Row(
      children: [
        StudioStatusBadge(
          label: '活跃 $active',
          color: active > 0 ? AppColors.primary : context.appTextSecondary,
        ),
        const SizedBox(width: 6),
        StudioStatusBadge(
          label: '完成 $completed',
          color: AppColors.success,
        ),
        const Spacer(),
        TextButton.icon(
          onPressed: notifier.pauseAll,
          icon: const Icon(Icons.pause_rounded, size: 15),
          label: const Text('全部暂停', style: TextStyle(fontSize: 12)),
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ),
        const SizedBox(width: 4),
        TextButton.icon(
          onPressed: notifier.resumeAll,
          icon: const Icon(Icons.play_arrow_rounded, size: 15),
          label: const Text('全部继续', style: TextStyle(fontSize: 12)),
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ),
      ],
    );
  }

  Widget _buildTaskList(
    BuildContext context,
    WidgetRef ref,
    TasksUiState uiState,
    TasksNotifier notifier,
  ) {
    final tasks = embedded ? notifier.activeTasks : notifier.downloadTasks;
    if (tasks.isEmpty) {
      return EmptyState(
        icon: Icons.download_for_offline_outlined,
        title: embedded ? '暂无进行中的任务' : '暂无下载任务',
        subtitle: embedded
            ? '已完成的下载请切换到右侧“已完成”标签查看'
            : '在首页解析视频链接后即可添加到下载队列',
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.only(bottom: AppSpacing.xl),
      itemCount: tasks.length,
      separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.md),
      itemBuilder: (context, index) {
        final task = tasks[index];
        return KeyedSubtree(
          key: ValueKey(task.id),
          child: _buildTaskCard(context, uiState, notifier, task),
        );
      },
    );
  }

  Widget _buildTaskCard(
    BuildContext context,
    TasksUiState uiState,
    TasksNotifier notifier,
    DownloadTaskModel task,
  ) {
    final statusInfo = _statusMeta(context, task.status);
    final progress = task.totalBytes > 0
        ? (task.downloadedBytes / task.totalBytes).clamp(0.0, 1.0)
        : (task.status == DownloadStatus.completed ? 1.0 : 0.0);

    final isEditing = uiState.isEditing;
    final isSelected = uiState.selectedItems.contains(task.id);
    return StudioCard(
      padding: const EdgeInsets.all(14),
      borderColor: isSelected ? AppColors.primary : null,
      onTap: isEditing ? () => notifier.toggleSelectItem(task) : null,
      onLongPress: () {
        if (!isEditing) {
          notifier.toggleEditMode();
          notifier.toggleSelectItem(task);
        }
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (isEditing) ...[
                Checkbox(
                  value: isSelected,
                  activeColor: AppColors.primary,
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  onChanged: (_) => notifier.toggleSelectItem(task),
                ),
                const SizedBox(width: 6),
              ],
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 88,
                  height: 56,
                  child: CachedNetworkImage(
                    imageUrl: task.thumbnail ?? '',
                    fit: BoxFit.cover,
                    errorWidget: (_, __, ___) => Container(
                      color: Theme.of(context).colorScheme.surfaceContainer,
                      child: Icon(
                        Icons.movie_outlined,
                        color: context.appTextSecondary,
                        size: 20,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      task.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.titleSmall.copyWith(
                        color: context.appTextPrimary,
                        fontWeight: FontWeight.w600,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        StudioStatusBadge(
                          label: statusInfo.$1,
                          color: statusInfo.$2,
                        ),
                        const SizedBox(width: 6),
                        if (task.format != null || task.quality != null)
                          Text(
                            [
                              if (task.format != null) task.format!,
                              if (task.quality != null) task.quality!,
                            ].join(' · '),
                            style: AppTextStyles.dataSmall.copyWith(
                              color: context.appTextSecondary,
                              fontSize: 11,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          StudioProgressBar(progress: progress, color: statusInfo.$2),
          const SizedBox(height: 8),
          Row(
            children: [
              Text(
                _formatBytesPair(task.downloadedBytes, task.totalBytes),
                style: AppTextStyles.dataSmall.copyWith(
                  color: context.appTextSecondary,
                  fontSize: 11,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${(progress * 100).toStringAsFixed(1)}%',
                style: AppTextStyles.dataSmall.copyWith(
                  color: statusInfo.$2,
                  fontWeight: FontWeight.w700,
                  fontSize: 11,
                ),
              ),
              const Spacer(),
              if (task.status == DownloadStatus.downloading ||
                  task.status == DownloadStatus.pending)
                _actionIcon(
                  context,
                  icon: Icons.pause_rounded,
                  tooltip: '暂停',
                  onTap: () => notifier.pauseTask(task.id),
                ),
              if (task.status == DownloadStatus.paused)
                _actionIcon(
                  context,
                  icon: Icons.play_arrow_rounded,
                  tooltip: '继续',
                  color: AppColors.primary,
                  onTap: () => notifier.resumeTask(task.id),
                ),
              if (task.status == DownloadStatus.failed ||
                  task.status == DownloadStatus.canceled)
                _actionIcon(
                  context,
                  icon: Icons.refresh_rounded,
                  tooltip: '重试',
                  color: AppColors.primary,
                  onTap: () => notifier.retryTask(task.id),
                ),
              if (task.status == DownloadStatus.completed) ...[
                _actionIcon(
                  context,
                  icon: Icons.folder_open_rounded,
                  tooltip: '打开文件',
                  color: AppColors.success,
                  onTap: () => notifier.openTaskFile(task),
                ),
                _actionIcon(
                  context,
                  icon: Icons.save_alt_rounded,
                  tooltip: '保存到相册/下载',
                  color: AppColors.info,
                  onTap: () => notifier.exportTaskFile(task),
                ),
                _actionIcon(
                  context,
                  icon: Icons.transform_rounded,
                  tooltip: '去转换',
                  color: AppColors.primary,
                  onTap: () => notifier.convertTaskFile(task),
                ),
                _actionIcon(
                  context,
                  icon: Icons.link_rounded,
                  tooltip: '复制链接',
                  onTap: () => notifier.copyTaskLink(task),
                ),
              ],
              _actionIcon(
                context,
                icon: Icons.delete_outline_rounded,
                tooltip: '删除',
                color: AppColors.error,
                onTap: () => notifier.deleteTask(task.id),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _actionIcon(
    BuildContext context, {
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
    Color? color,
  }) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onTap,
      visualDensity: VisualDensity.compact,
      padding: const EdgeInsets.all(6),
      constraints: const BoxConstraints(),
      icon: Icon(
        icon,
        size: 19,
        color: color ?? context.appTextSecondary,
      ),
    );
  }

  (String, Color) _statusMeta(BuildContext context, DownloadStatus status) {
    switch (status) {
      case DownloadStatus.downloading:
        return ('下载中', AppColors.primary);
      case DownloadStatus.pending:
        return ('等待中', AppColors.info);
      case DownloadStatus.paused:
        return ('已暂停', AppColors.warning);
      case DownloadStatus.completed:
        return ('已完成', AppColors.success);
      case DownloadStatus.failed:
        return ('失败', AppColors.error);
      case DownloadStatus.canceled:
        return ('已取消', context.appTextSecondary);
    }
  }

  String _formatBytesPair(int downloaded, int total) {
    String fmt(int b) {
      if (b <= 0) return '0 B';
      if (b < 1024) return '$b B';
      if (b < 1024 * 1024) return '${(b / 1024).toStringAsFixed(1)} KB';
      if (b < 1024 * 1024 * 1024) {
        return '${(b / (1024 * 1024)).toStringAsFixed(1)} MB';
      }
      return '${(b / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
    }

    if (total <= 0) return fmt(downloaded);
    return '${fmt(downloaded)} / ${fmt(total)}';
  }
}
