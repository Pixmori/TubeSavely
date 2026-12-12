import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_strings.dart';
import '../../../../core/i18n/locale_provider.dart';
import '../../../../theme/app_colors.dart';
import '../../../../theme/app_spacing.dart';
import '../../../../widgets/adaptive/adaptive_scaffold.dart';
import '../../../../widgets/adaptive/responsive_layout.dart';
import '../providers/compress_provider.dart';
import 'widgets/compress_settings_panel.dart';
import 'widgets/compress_task_card.dart';

/// 现代化响应式视频压缩视图（移动端 & 桌面端通用，移除 ScreenUtil 强依赖）
class CompressView extends ConsumerWidget {
  const CompressView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(localeProvider);
    final theme = Theme.of(context);

    return AdaptiveScaffold(
      appBar: AppBar(
        title: Text(
          AppStrings.tr('compress_title'),
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.folder_open_rounded),
            tooltip: AppStrings.tr('open_output_dir'),
            onPressed: () =>
                ref.read(compressProvider.notifier).openOutputFolder(),
          ),
          IconButton(
            icon: const Icon(Icons.clear_all_rounded),
            tooltip: AppStrings.tr('clear_completed'),
            onPressed: () =>
                ref.read(compressProvider.notifier).clearCompleted(),
          ),
        ],
      ),
      cupertinoNavBar: CupertinoNavigationBar(
        middle: Text(AppStrings.tr('compress_title')),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CupertinoButton(
              padding: EdgeInsets.zero,
              onPressed: () =>
                  ref.read(compressProvider.notifier).openOutputFolder(),
              child: const Icon(CupertinoIcons.folder, size: 22),
            ),
          ],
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
                  ? _buildMobileLayout(context, ref)
                  : _buildDesktopLayout(context, ref),
            );
          },
        ),
      ),
    );
  }

  /// PC 桌面端宽屏双栏布局
  Widget _buildDesktopLayout(BuildContext context, WidgetRef ref) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 左侧：压缩参数设置面板 (380px)
        const SizedBox(
          width: 380,
          child: SingleChildScrollView(
            child: CompressSettingsPanel(),
          ),
        ),
        const SizedBox(width: AppSpacing.xl),

        // 右侧：导入区、任务队列、实时统计
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeaderActionBar(context, ref),
              const SizedBox(height: AppSpacing.md),
              Expanded(child: _buildTaskList(context, ref)),
            ],
          ),
        ),
      ],
    );
  }

  /// 移动端单栏滚动布局
  Widget _buildMobileLayout(BuildContext context, WidgetRef ref) {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildHeaderActionBar(context, ref),
          const SizedBox(height: AppSpacing.md),
          const CompressSettingsPanel(),
          const SizedBox(height: AppSpacing.lg),
          Text(AppStrings.tr('compress_queue'),
              style: Theme.of(context)
                  .textTheme
                  .titleSmall
                  ?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: AppSpacing.sm),
          _buildTaskList(context, ref),
          const SizedBox(height: AppSpacing.xxl),
        ],
      ),
    );
  }

  /// 顶部操作卡片与添加视频入口
  Widget _buildHeaderActionBar(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final compressState = ref.watch(compressProvider);

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        border: Border.all(
          color: context.appPanelBorder,
          width: 1,
        ),
        boxShadow: AppSpacing.shadowSm,
      ),
      child: Row(
        children: [
          Expanded(
            child: ElevatedButton.icon(
              onPressed: () =>
                  ref.read(compressProvider.notifier).pickVideos(),
              icon: const Icon(Icons.add_photo_alternate_rounded, size: 18),
              label: Text(AppStrings.tr('compress_add_files')),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                ),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Row(
            children: [
              _buildStatPill(AppStrings.tr('compress_stat_queue'), '${compressState.tasks.length}'),
              const SizedBox(width: AppSpacing.xs),
              _buildStatPill(AppStrings.tr('status_completed'), '${compressState.completedCount}'),
              if (compressState.totalSavedMB > 0) ...[
                const SizedBox(width: AppSpacing.xs),
                _buildStatPill(
                  AppStrings.tr('compress_stat_saved'),
                  '${compressState.totalSavedMB.toStringAsFixed(1)} MB',
                  isHighlight: true,
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatPill(String label, String value, {bool isHighlight = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: isHighlight
            ? AppColors.success.withValues(alpha: 0.12)
            : AppColors.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$label: ',
            style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: isHighlight ? AppColors.success : AppColors.primary,
            ),
          ),
        ],
      ),
    );
  }

  /// 任务列表
  Widget _buildTaskList(BuildContext context, WidgetRef ref) {
    final tasks = ref.watch(compressProvider).tasks;
    if (tasks.isEmpty) {
      return _buildEmptyState(context);
    }

    final isMobile = MediaQuery.of(context).size.width < 850;

    return ListView.separated(
      shrinkWrap: isMobile,
      physics: isMobile
          ? const NeverScrollableScrollPhysics()
          : const AlwaysScrollableScrollPhysics(),
      itemCount: tasks.length,
      separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.sm),
      itemBuilder: (context, index) {
        final task = tasks[index];
        return CompressTaskCard(task: task);
      },
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      height: 220,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        border: Border.all(
          color: context.appPanelBorder,
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.video_collection_outlined,
            size: 40,
            color: AppColors.textTertiary,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            AppStrings.tr('compress_empty_title'),
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            AppStrings.tr('compress_empty_sub'),
            style: theme.textTheme.labelSmall?.copyWith(
              color: AppColors.textSecondary,
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }
}
