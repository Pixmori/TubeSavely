import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import '../providers/task_provider.dart';
import '../../../core/i18n/app_strings.dart';
import '../../../core/i18n/locale_provider.dart';
import '../../../core/navigation/app_navigator.dart';
import '../../../data/models/task_model.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_text_styles.dart';
import '../../../utils/utils.dart';
import '../../../widgets/adaptive/adaptive_scaffold.dart';

import 'package:flutter/cupertino.dart';

/// 任务视图
class TaskView extends ConsumerWidget {
  const TaskView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(localeProvider);
    final taskState = ref.watch(taskProvider);
    final notifier = ref.read(taskProvider.notifier);

    return AdaptiveScaffold(
      appBar: AppBar(
        title: Text(
          AppStrings.tr('task_my_tasks'),
          style: AppTextStyles.titleLarge,
        ),
        centerTitle: true,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.filter_list),
            onPressed: () => _showFilterDialog(notifier),
          ),
        ],
      ),
      cupertinoNavBar: CupertinoNavigationBar(
        middle: Text(AppStrings.tr('task_my_tasks')),
        trailing: CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: () => _showFilterDialog(notifier),
          child: const Icon(CupertinoIcons.slider_horizontal_3, size: 22),
        ),
      ),
      body: _buildBody(taskState, notifier),
    );
  }

  /// 构建主体
  Widget _buildBody(TaskState taskState, TaskNotifier notifier) {
    if (taskState.isLoading && taskState.tasks.isEmpty) {
      return const Center(
        child: CircularProgressIndicator(),
      );
    }

    if (taskState.tasks.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.assignment_outlined,
              size: 64.w,
              color: AppColors.textSecondary,
            ),
            SizedBox(height: 16.h),
            Text(
              AppStrings.tr('task_empty_title'),
              style: AppTextStyles.titleMedium.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            SizedBox(height: 8.h),
            Text(
              AppStrings.tr('task_empty_sub'),
              style: AppTextStyles.bodyMedium.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: notifier.refreshTasks,
      child: ListView.builder(
        padding: EdgeInsets.all(16.w),
        itemCount: taskState.tasks.length + (taskState.hasMore ? 1 : 0),
        itemBuilder: (context, index) {
          if (index == taskState.tasks.length) {
            return _buildLoadMoreItem(taskState, notifier);
          }
          return _buildTaskItem(taskState.tasks[index], notifier);
        },
      ),
    );
  }

  /// 构建任务项
  Widget _buildTaskItem(TaskModel task, TaskNotifier notifier) {
    return Card(
      margin: EdgeInsets.only(bottom: 16.h),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12.r),
      ),
      child: InkWell(
        onTap: () => _showTaskDetail(task, notifier),
        borderRadius: BorderRadius.circular(12.r),
        child: Padding(
          padding: EdgeInsets.all(16.w),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: 8.w,
                      vertical: 4.h,
                    ),
                    decoration: BoxDecoration(
                      color: _getStatusColor(task.status),
                      borderRadius: BorderRadius.circular(4.r),
                    ),
                    child: Text(
                      task.statusText,
                      style: AppTextStyles.labelSmall.copyWith(
                        color: AppColors.onPrimary,
                      ),
                    ),
                  ),
                  SizedBox(width: 8.w),
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: 8.w,
                      vertical: 4.h,
                    ),
                    decoration: BoxDecoration(
                      color: _getTypeColor(task.type),
                      borderRadius: BorderRadius.circular(4.r),
                    ),
                    child: Text(
                      task.typeText,
                      style: AppTextStyles.labelSmall.copyWith(
                        color: AppColors.onPrimary,
                      ),
                    ),
                  ),
                  Spacer(),
                  Text(
                    AppStrings.tr('credits_title', params: {'count': '${task.creditsCost}'}),
                    style: AppTextStyles.bodySmall.copyWith(
                      color: AppColors.warning,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              SizedBox(height: 8.h),
              Text(
                task.title,
                style: AppTextStyles.titleMedium.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (task.description != null && task.description!.isNotEmpty) ...[
                SizedBox(height: 4.h),
                Text(
                  task.description!,
                  style: AppTextStyles.bodyMedium,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
              SizedBox(height: 8.h),
              if (task.status == TaskStatus.processing) ...[
                LinearProgressIndicator(
                  value: task.progress,
                  backgroundColor: AppColors.surfaceVariant,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    AppColors.primary,
                  ),
                ),
                SizedBox(height: 4.h),
                Text(
                  task.progressText,
                  style: AppTextStyles.bodySmall,
                  textAlign: TextAlign.end,
                ),
              ],
              SizedBox(height: 8.h),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    AppStrings.tr('task_created_at', params: {'time': _formatDateTime(task.createdAt)}),
                    style: AppTextStyles.bodySmall.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  if (task.canCancel)
                    TextButton(
                      onPressed: () => _cancelTask(task, notifier),
                      child: Text(AppStrings.tr('task_cancel')),
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.error,
                        padding: EdgeInsets.symmetric(
                          horizontal: 8.w,
                          vertical: 4.h,
                        ),
                        minimumSize: Size(0, 0),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 构建加载更多项
  Widget _buildLoadMoreItem(TaskState taskState, TaskNotifier notifier) {
    if (taskState.isLoading) {
      return Container(
        padding: EdgeInsets.symmetric(vertical: 16.h),
        alignment: Alignment.center,
        child: const CircularProgressIndicator(),
      );
    }

    return Container(
      padding: EdgeInsets.symmetric(vertical: 16.h),
      alignment: Alignment.center,
      child: TextButton(
        onPressed: notifier.loadMoreTasks,
        child: Text(AppStrings.tr('load_more')),
      ),
    );
  }

  /// 显示任务详情
  void _showTaskDetail(TaskModel task, TaskNotifier notifier) {
    AppNavigator.showAppDialog<void>(
      builder: (dialogContext) => AlertDialog(
        title: Text(AppStrings.tr('task_detail_title')),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(AppStrings.tr('player_meta_title', params: {'title': task.title})),
              if (task.description != null) Text(AppStrings.tr('task_detail_desc', params: {'desc': task.description!})),
              Text(AppStrings.tr('task_detail_type', params: {'type': task.typeText})),
              Text(AppStrings.tr('task_detail_status', params: {'status': task.statusText})),
              Text(AppStrings.tr('task_detail_credits', params: {'credits': '${task.creditsCost}'})),
              Text(AppStrings.tr('task_created_at', params: {'time': _formatDateTime(task.createdAt)})),
              if (task.updatedAt != null)
                Text(AppStrings.tr('task_detail_updated', params: {'time': _formatDateTime(task.updatedAt!)})),
              if (task.completedAt != null)
                Text(AppStrings.tr('task_detail_completed', params: {'time': _formatDateTime(task.completedAt!)})),
              if (task.status == TaskStatus.failed && task.errorMessage != null)
                Text(AppStrings.tr('task_detail_error', params: {'error': task.errorMessage!})),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(AppStrings.tr('common_close')),
          ),
          if (task.canCancel)
            TextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop();
                _cancelTask(task, notifier);
              },
              child: Text(AppStrings.tr('task_cancel')),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.error,
              ),
            ),
        ],
      ),
    );
  }

  /// 取消任务
  void _cancelTask(TaskModel task, TaskNotifier notifier) {
    AppNavigator.showAppDialog<void>(
      builder: (dialogContext) => AlertDialog(
        title: Text(AppStrings.tr('task_cancel')),
        content: Text(AppStrings.tr('task_cancel_confirm')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(AppStrings.tr('cancel')),
          ),
          TextButton(
            onPressed: () async {
              Navigator.of(dialogContext).pop();
              final success = await notifier.cancelTask(task.id!);
              if (success) {
                Utils.showSnackbar(AppStrings.tr('success'), AppStrings.tr('tasks_canceled_ok'));
              } else {
                Utils.showSnackbar(AppStrings.tr('status_failed'), AppStrings.tr('task_cancel_fail_retry'), isError: true);
              }
            },
            child: Text(AppStrings.tr('confirm')),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.error,
            ),
          ),
        ],
      ),
    );
  }

  /// 显示筛选对话框
  void _showFilterDialog(TaskNotifier notifier) {
    AppNavigator.showAppDialog<void>(
      builder: (dialogContext) => AlertDialog(
        title: Text(AppStrings.tr('task_filter_title')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(AppStrings.tr('task_filter_all')),
              onTap: () {
                notifier.filterByTaskType(null);
                Navigator.of(dialogContext).pop();
              },
            ),
            ListTile(
              title: Text(AppStrings.tr('task_type_convert')),
              onTap: () {
                notifier.filterByTaskType(TaskType.convert);
                Navigator.of(dialogContext).pop();
              },
            ),
            ListTile(
              title: Text(AppStrings.tr('task_type_generate')),
              onTap: () {
                notifier.filterByTaskType(TaskType.generate);
                Navigator.of(dialogContext).pop();
              },
            ),
          ],
        ),
      ),
    );
  }

  /// 获取状态颜色
  Color _getStatusColor(TaskStatus status) {
    switch (status) {
      case TaskStatus.pending:
        return AppColors.info;
      case TaskStatus.processing:
        return AppColors.warning;
      case TaskStatus.completed:
        return AppColors.success;
      case TaskStatus.failed:
        return AppColors.error;
      case TaskStatus.canceled:
        return AppColors.textSecondary;
    }
  }

  /// 获取类型颜色
  Color _getTypeColor(TaskType type) {
    switch (type) {
      case TaskType.convert:
        return AppColors.accent;
      case TaskType.generate:
        return AppColors.primary;
    }
  }

  /// 格式化日期时间
  String _formatDateTime(DateTime dateTime) {
    return '${dateTime.year}-${dateTime.month.toString().padLeft(2, '0')}-${dateTime.day.toString().padLeft(2, '0')} ${dateTime.hour.toString().padLeft(2, '0')}:${dateTime.minute.toString().padLeft(2, '0')}';
  }
}
