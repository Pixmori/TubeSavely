import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../data/models/video_model.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_spacing.dart';
import '../../../theme/app_text_styles.dart';
import '../../../utils/utils.dart';
import '../../../widgets/empty_state.dart';
import '../../../widgets/studio_widgets.dart';
import '../controllers/history_controller.dart';

/// 下载历史视图 (Studio Obsidian & Alabaster)
class HistoryView extends GetView<HistoryController> {
  final bool embedded;

  const HistoryView({super.key, this.embedded = false});

  @override
  Widget build(BuildContext context) {
    final content = SafeArea(
      top: !embedded,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.pagePaddingHorizontal,
          vertical: AppSpacing.sm,
        ),
        child: Column(
          children: [
            _buildSearchAndBatchBar(context),
            const SizedBox(height: AppSpacing.md),
            Expanded(child: _buildHistoryList(context)),
          ],
        ),
      ),
    );

    if (embedded) return content;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('历史记录'),
        actions: [
          Obx(() => IconButton(
                icon: Icon(
                  controller.isEditing.value
                      ? Icons.check_rounded
                      : Icons.checklist_rounded,
                ),
                onPressed: controller.toggleEditMode,
              )),
        ],
      ),
      body: content,
    );
  }

  Widget _buildSearchAndBatchBar(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Obx(() {
      if (controller.isEditing.value) {
        final selectedCount = controller.selectedItems.length;
        return StudioCard(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          borderRadius: 12,
          child: Row(
            children: [
              TextButton.icon(
                onPressed: controller.selectAll,
                icon: const Icon(Icons.select_all_rounded, size: 17),
                label: const Text('全选', style: TextStyle(fontSize: 13)),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: selectedCount > 0 ? controller.deleteSelected : null,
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

      return Container(
        height: 44,
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1A1A22) : const Color(0xFFF4F4F5),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: context.appBorder, width: 1),
        ),
        child: TextField(
          onChanged: controller.searchHistory,
          style: AppTextStyles.bodyMedium.copyWith(
            color: context.appTextPrimary,
          ),
          decoration: InputDecoration(
            hintText: '搜索历史标题或来源平台...',
            hintStyle: AppTextStyles.bodySmall.copyWith(
              color: context.appTextSecondary,
            ),
            prefixIcon: Icon(
              Icons.search_rounded,
              size: 18,
              color: context.appTextSecondary,
            ),
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            filled: false,
            contentPadding: const EdgeInsets.symmetric(vertical: 11),
          ),
        ),
      );
    });
  }

  Widget _buildHistoryList(BuildContext context) {
    return Obx(() {
      final list = controller.historyList;
      if (list.isEmpty) {
        return const EmptyState(
          icon: Icons.history_rounded,
          title: '暂无解析/下载历史',
          subtitle: '已解析或下载过的视频会保存在这里，方便随时回看',
        );
      }

      return ListView.separated(
        padding: const EdgeInsets.only(bottom: AppSpacing.xl),
        itemCount: list.length,
        separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.md),
        itemBuilder: (context, index) =>
            _buildHistoryCard(context, list[index]),
      );
    });
  }

  Widget _buildHistoryCard(BuildContext context, VideoModel video) {
    final isEditing = controller.isEditing.value;
    final isSelected = controller.selectedItems.contains(video.id);

    return StudioCard(
      padding: const EdgeInsets.all(12),
      borderColor: isSelected ? AppColors.primary : null,
      onTap: isEditing
          ? () => controller.toggleSelectItem(video)
          : () => controller.viewVideoDetail(video),
      onLongPress: () {
        if (!isEditing) {
          controller.toggleEditMode();
          controller.toggleSelectItem(video);
        }
      },
      child: Row(
        children: [
          if (isEditing) ...[
            Checkbox(
              value: isSelected,
              activeColor: AppColors.primary,
              onChanged: (_) => controller.toggleSelectItem(video),
            ),
            const SizedBox(width: 4),
          ],
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              width: 96,
              height: 58,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CachedNetworkImage(
                    imageUrl: video.thumbnail ?? '',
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
                  if ((video.duration ?? 0) > 0)
                    Positioned(
                      right: 4,
                      bottom: 4,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.72),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          Utils.formatDuration(
                            Duration(seconds: video.duration!),
                          ),
                          style: AppTextStyles.dataSmall.copyWith(
                            color: Colors.white,
                            fontSize: 9,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  video.title,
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
                    if (video.platform != null && video.platform!.isNotEmpty) ...[
                      StudioStatusBadge(
                        label: video.platform!,
                        color: AppColors.info,
                      ),
                      const SizedBox(width: 6),
                    ],
                    Expanded(
                      child: Text(
                        video.author ?? '未知创作者',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.labelSmall.copyWith(
                          color: context.appTextSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (!isEditing)
            Icon(
              Icons.chevron_right_rounded,
              color: context.appTextSecondary,
              size: 20,
            ),
        ],
      ),
    );
  }
}
