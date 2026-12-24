import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;

import '../../../core/i18n/app_strings.dart';
import '../../../core/i18n/locale_provider.dart';
import '../../../data/models/activity_record_model.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_spacing.dart';
import '../../../theme/app_text_styles.dart';
import '../../../utils/utils.dart';
import '../../../widgets/empty_state.dart';
import '../../../widgets/local_video_thumbnail.dart';
import '../../../widgets/studio_widgets.dart';
import '../../home/providers/home_provider.dart';
import '../providers/records_provider.dart';

/// 移动端活动记录中心视图（解析 / 下载 / 转换 / 压缩 4 分类）
class HistoryView extends ConsumerStatefulWidget {
  final bool embedded;
  final RecordType initialType;
  final RecordsScope? scope;

  const HistoryView({
    super.key,
    this.embedded = false,
    this.initialType = RecordType.parse,
    this.scope,
  });

  @override
  ConsumerState<HistoryView> createState() => _HistoryViewState();
}

class _HistoryViewState extends ConsumerState<HistoryView> {
  final TextEditingController _searchController = TextEditingController();
  final DateFormat _timeFormat = DateFormat('MM-dd HH:mm');

  RecordsScope get _scope =>
      widget.scope ??
      (widget.embedded
          ? RecordsScope(
              id: 'mobile_transfers',
              initialType: widget.initialType,
            )
          : RecordsScope(
              id: 'mobile_history',
              initialType: widget.initialType,
            ));

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _confirmClearCategory(
    BuildContext context,
    RecordsNotifier notifier,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppStrings.tr('records_clear_confirm_title')),
        content: Text(AppStrings.tr('records_clear_confirm_msg')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(AppStrings.tr('cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(AppStrings.tr('confirm')),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await notifier.clearCurrentCategory();
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(localeProvider);
    final state = ref.watch(recordsProvider(_scope));
    final notifier = ref.read(recordsProvider(_scope).notifier);

    final content = SafeArea(
      top: !widget.embedded,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.pagePaddingHorizontal,
          vertical: AppSpacing.sm,
        ),
        child: Column(
          children: [
            _buildCategoryStrip(context, state, notifier),
            const SizedBox(height: AppSpacing.sm),
            _buildSearchAndBatchBar(context, state, notifier),
            if (!state.isEditing) ...[
              const SizedBox(height: AppSpacing.xs),
              _buildStatusFilterRow(context, state, notifier),
            ],
            if (state.activeType == RecordType.compress &&
                state.compressStats.successCount > 0) ...[
              const SizedBox(height: AppSpacing.xs),
              _buildCompressSummary(context, state.compressStats),
            ],
            const SizedBox(height: AppSpacing.sm),
            Expanded(child: _buildRecordsList(context, state, notifier)),
          ],
        ),
      ),
    );

    if (widget.embedded) return content;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(AppStrings.tr('records_center_title')),
        actions: [
          if (state.records.isNotEmpty && !state.isEditing)
            IconButton(
              tooltip: AppStrings.tr('records_clear_category'),
              icon: const Icon(Icons.delete_sweep_outlined, size: 21),
              onPressed: () => _confirmClearCategory(context, notifier),
            ),
          IconButton(
            icon: Icon(
              state.isEditing ? Icons.check_rounded : Icons.checklist_rounded,
            ),
            onPressed: notifier.toggleEditMode,
          ),
        ],
      ),
      body: content,
    );
  }

  Widget _buildCategoryStrip(
    BuildContext context,
    RecordsState state,
    RecordsNotifier notifier,
  ) {
    final categories = [
      (RecordType.parse, Icons.link_rounded, AppStrings.tr('records_tab_parse')),
      (
        RecordType.download,
        Icons.file_download_outlined,
        AppStrings.tr('records_tab_download'),
      ),
      (
        RecordType.convert,
        Icons.cached_rounded,
        AppStrings.tr('records_tab_convert'),
      ),
      (
        RecordType.compress,
        Icons.compress_rounded,
        AppStrings.tr('records_tab_compress'),
      ),
    ];

    return SizedBox(
      height: 36,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: categories.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final (type, icon, label) = categories[index];
          final selected = state.activeType == type;
          final count = state.countFor(type);

          return InkWell(
            onTap: () => notifier.setActiveType(type),
            borderRadius: BorderRadius.circular(18),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: selected
                    ? AppColors.primary.withValues(alpha: 0.14)
                    : context.appInputFill,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: selected ? AppColors.primary : context.appBorder,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    icon,
                    size: 15,
                    color: selected
                        ? AppColors.primary
                        : context.appTextSecondary,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    label,
                    style: AppTextStyles.labelMedium.copyWith(
                      color:
                          selected ? AppColors.primary : context.appTextPrimary,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                  if (count > 0) ...[
                    const SizedBox(width: 5),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: selected
                            ? AppColors.primary.withValues(alpha: 0.2)
                            : context.appBorder,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '$count',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: selected
                              ? AppColors.primary
                              : context.appTextSecondary,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildSearchAndBatchBar(
    BuildContext context,
    RecordsState state,
    RecordsNotifier notifier,
  ) {
    if (state.isEditing) {
      final selectedCount = state.selectedIds.length;
      return StudioCard(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        borderRadius: 12,
        child: Row(
          children: [
            TextButton.icon(
              onPressed: notifier.selectAll,
              icon: const Icon(Icons.select_all_rounded, size: 17),
              label: Text(
                AppStrings.tr('common_select_all'),
                style: const TextStyle(fontSize: 13),
              ),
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
                AppStrings.tr(
                  'common_delete_count',
                  params: {'count': '$selectedCount'},
                ),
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
      height: 42,
      decoration: BoxDecoration(
        color: context.appInputFill,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.appBorder, width: 1),
      ),
      child: TextField(
        controller: _searchController,
        onChanged: notifier.setSearchKeyword,
        style: AppTextStyles.bodyMedium.copyWith(
          color: context.appTextPrimary,
        ),
        decoration: InputDecoration(
          hintText: AppStrings.tr('records_search_hint'),
          hintStyle: AppTextStyles.bodySmall.copyWith(
            color: context.appTextSecondary,
          ),
          prefixIcon: Icon(
            Icons.search_rounded,
            size: 18,
            color: context.appTextSecondary,
          ),
          suffixIcon: state.searchKeyword.isNotEmpty
              ? IconButton(
                  icon: Icon(
                    Icons.close_rounded,
                    size: 17,
                    color: context.appTextSecondary,
                  ),
                  onPressed: () {
                    _searchController.clear();
                    notifier.setSearchKeyword('');
                  },
                )
              : null,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          filled: false,
          contentPadding: const EdgeInsets.symmetric(vertical: 10),
        ),
      ),
    );
  }

  Widget _buildStatusFilterRow(
    BuildContext context,
    RecordsState state,
    RecordsNotifier notifier,
  ) {
    final filters = <(RecordStatus?, String)>[
      (null, AppStrings.tr('records_filter_all')),
      (RecordStatus.success, AppStrings.tr('records_status_success')),
      (RecordStatus.failed, AppStrings.tr('records_status_failed')),
      (RecordStatus.canceled, AppStrings.tr('records_status_canceled')),
    ];

    return Row(
      children: [
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final filter in filters) ...[
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(
                        filter.$2,
                        style: const TextStyle(fontSize: 11.5),
                      ),
                      selected: state.statusFilter == filter.$1,
                      onSelected: (_) => notifier.setStatusFilter(filter.$1),
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (widget.embedded && state.records.isNotEmpty)
          IconButton(
            tooltip: AppStrings.tr('records_clear_category'),
            icon: Icon(
              Icons.delete_sweep_outlined,
              size: 19,
              color: context.appTextSecondary,
            ),
            onPressed: () => _confirmClearCategory(context, notifier),
            visualDensity: VisualDensity.compact,
          ),
      ],
    );
  }

  Widget _buildCompressSummary(
    BuildContext context,
    CompressRecordStats stats,
  ) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.success.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.success.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.savings_outlined,
            size: 16,
            color: AppColors.success,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              AppStrings.tr(
                'records_compress_summary',
                params: {
                  'count': '${stats.successCount}',
                  'saved': Utils.formatFileSize(stats.totalSavedBytes),
                  'ratio': stats.averageSavedRatio.toStringAsFixed(1),
                },
              ),
              style: AppTextStyles.labelSmall.copyWith(
                color: AppColors.success,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecordsList(
    BuildContext context,
    RecordsState state,
    RecordsNotifier notifier,
  ) {
    if (state.isLoading && state.records.isEmpty) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2.2));
    }

    if (state.records.isEmpty) {
      final (IconData icon, String titleKey, String subKey) =
          switch (state.activeType) {
        RecordType.parse => (
            Icons.link_off_rounded,
            'records_empty_parse',
            'records_empty_parse_sub',
          ),
        RecordType.download => (
            Icons.cloud_download_outlined,
            'records_empty_download',
            'records_empty_download_sub',
          ),
        RecordType.convert => (
            Icons.cached_rounded,
            'records_empty_convert',
            'records_empty_convert_sub',
          ),
        RecordType.compress => (
            Icons.compress_rounded,
            'records_empty_compress',
            'records_empty_compress_sub',
          ),
      };

      return EmptyState(
        icon: icon,
        title: AppStrings.tr(titleKey),
        subtitle: AppStrings.tr(subKey),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.only(bottom: AppSpacing.xl),
      itemCount: state.records.length,
      separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.sm),
      itemBuilder: (context, index) =>
          _buildRecordCard(context, state.records[index], state, notifier),
    );
  }

  Widget _buildRecordCard(
    BuildContext context,
    ActivityRecord record,
    RecordsState state,
    RecordsNotifier notifier,
  ) {
    final isEditing = state.isEditing;
    final isSelected = state.selectedIds.contains(record.id);
    final (Color statusColor, String statusLabel) = switch (record.status) {
      RecordStatus.success => (
          AppColors.success,
          AppStrings.tr('records_status_success'),
        ),
      RecordStatus.failed => (
          AppColors.error,
          AppStrings.tr('records_status_failed'),
        ),
      RecordStatus.canceled => (
          AppColors.warning,
          AppStrings.tr('records_status_canceled'),
        ),
    };

    return StudioCard(
      padding: const EdgeInsets.all(12),
      borderColor: isSelected ? AppColors.primary : null,
      onTap: isEditing
          ? () => notifier.toggleSelect(record.id)
          : () => _handleCardTap(record, notifier),
      onLongPress: () {
        if (!isEditing) {
          notifier.toggleEditMode();
          notifier.toggleSelect(record.id);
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
                  onChanged: (_) => notifier.toggleSelect(record.id),
                ),
                const SizedBox(width: 2),
              ],
              _buildThumb(context, record),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: SizedBox(
                            height: 36,
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                record.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyles.titleSmall.copyWith(
                                  color: context.appTextPrimary,
                                  fontWeight: FontWeight.w600,
                                  height: 1.25,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        StudioStatusBadge(
                          label: statusLabel,
                          color: statusColor,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: _buildMetaWidgets(context, record),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (record.status == RecordStatus.failed &&
              record.errorMessage != null &&
              record.errorMessage!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              record.errorMessage!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.labelSmall.copyWith(color: AppColors.error),
            ),
          ],
          if (!isEditing) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Text(
                  _timeFormat.format(record.createdAt),
                  style: AppTextStyles.labelSmall.copyWith(
                    color: context.appTextSecondary,
                  ),
                ),
                const Spacer(),
                ..._buildQuickActions(context, record, notifier),
              ],
            ),
          ],
        ],
      ),
    );
  }

  void _handleCardTap(ActivityRecord record, RecordsNotifier notifier) {
    if (record.type == RecordType.parse &&
        record.sourceUrl != null &&
        record.sourceUrl!.isNotEmpty) {
      ref.read(homeProvider.notifier).parseVideo(record.sourceUrl!);
    } else if (record.status == RecordStatus.success &&
        record.outputPath != null &&
        record.outputPath!.isNotEmpty) {
      notifier.openOutputFile(record);
    } else if (record.sourceUrl != null && record.sourceUrl!.isNotEmpty) {
      notifier.copySourceUrl(record);
    }
  }

  Widget _buildThumb(BuildContext context, ActivityRecord record) {
    final IconData fallbackIcon = switch (record.type) {
      RecordType.parse => Icons.link_rounded,
      RecordType.download => Icons.movie_outlined,
      RecordType.convert => Icons.cached_rounded,
      RecordType.compress => Icons.compress_rounded,
    };

    Widget placeholder() => Container(
          color: Theme.of(context).colorScheme.surfaceContainer,
          alignment: Alignment.center,
          child: Icon(
            fallbackIcon,
            color: context.appTextSecondary,
            size: 20,
          ),
        );

    Widget content;
    if (record.thumbnail != null && record.thumbnail!.startsWith('http')) {
      content = CachedNetworkImage(
        imageUrl: record.thumbnail!,
        fit: BoxFit.cover,
        errorWidget: (_, __, ___) => placeholder(),
      );
    } else {
      final localPath = (record.status == RecordStatus.success &&
              record.outputPath != null &&
              record.outputPath!.isNotEmpty)
          ? record.outputPath!
          : (record.sourcePath ?? '');
      content = localPath.isNotEmpty
          ? LocalVideoThumbnail(
              filePath: localPath,
              width: 102,
              height: 62,
              borderRadius: BorderRadius.circular(10),
            )
          : placeholder();
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(width: 102, height: 62, child: content),
    );
  }

  List<Widget> _buildMetaWidgets(BuildContext context, ActivityRecord record) {
    final widgets = <Widget>[];
    if (record.platform != null && record.platform!.isNotEmpty) {
      widgets.add(
        StudioStatusBadge(label: record.platform!, color: AppColors.info),
      );
    }

    switch (record.type) {
      case RecordType.parse:
        final author = record.metaAuthor;
        if (author != null && author.isNotEmpty) {
          widgets.add(
            Text(
              author,
              style: AppTextStyles.labelSmall
                  .copyWith(color: context.appTextSecondary),
            ),
          );
        }
        break;
      case RecordType.download:
        final spec = [record.metaStringQuality, record.metaStringFormat]
            .whereType<String>()
            .where((s) => s.isNotEmpty)
            .join(' · ');
        if (spec.isNotEmpty) {
          widgets.add(
            StudioStatusBadge(label: spec, color: AppColors.primary),
          );
        }
        if (record.outputSizeBytes != null && record.outputSizeBytes! > 0) {
          widgets.add(
            Text(
              Utils.formatFileSize(record.outputSizeBytes!),
              style: AppTextStyles.labelSmall
                  .copyWith(color: context.appTextSecondary),
            ),
          );
        }
        break;
      case RecordType.convert:
        final srcFmt = record.metaSourceFormat ?? '';
        final dstFmt = record.metaTargetFormat ?? '';
        if (dstFmt.isNotEmpty) {
          widgets.add(
            StudioStatusBadge(
              label: srcFmt.isNotEmpty ? '$srcFmt → $dstFmt' : dstFmt,
              color: AppColors.primary,
            ),
          );
        }
        if (record.sourceSizeBytes != null && record.outputSizeBytes != null) {
          widgets.add(
            Text(
              '${Utils.formatFileSize(record.sourceSizeBytes!)} → ${Utils.formatFileSize(record.outputSizeBytes!)}',
              style: AppTextStyles.labelSmall
                  .copyWith(color: context.appTextSecondary),
            ),
          );
        }
        break;
      case RecordType.compress:
        if (record.sourceSizeBytes != null && record.outputSizeBytes != null) {
          widgets.add(
            Text(
              '${Utils.formatFileSize(record.sourceSizeBytes!)} → ${Utils.formatFileSize(record.outputSizeBytes!)}',
              style: AppTextStyles.labelSmall
                  .copyWith(color: context.appTextSecondary),
            ),
          );
        }
        final ratio = record.savedRatio;
        if (ratio != null && ratio > 0) {
          widgets.add(
            StudioStatusBadge(
              label: AppStrings.tr(
                'records_saved_badge',
                params: {'ratio': ratio.toStringAsFixed(0)},
              ),
              color: AppColors.success,
            ),
          );
        }
        break;
    }

    if (widgets.isEmpty &&
        record.outputPath != null &&
        record.outputPath!.isNotEmpty) {
      widgets.add(
        Text(
          p.basename(record.outputPath!),
          style: AppTextStyles.labelSmall
              .copyWith(color: context.appTextSecondary),
        ),
      );
    }

    return widgets;
  }

  List<Widget> _buildQuickActions(
    BuildContext context,
    ActivityRecord record,
    RecordsNotifier notifier,
  ) {
    final actions = <Widget>[];
    final hasUrl =
        record.sourceUrl != null && record.sourceUrl!.trim().isNotEmpty;
    final hasOutput = record.status == RecordStatus.success &&
        record.outputPath != null &&
        record.outputPath!.trim().isNotEmpty;

    Widget btn({
      required IconData icon,
      required String tooltip,
      required VoidCallback onPressed,
      Color? color,
    }) {
      return IconButton(
        tooltip: tooltip,
        icon: Icon(icon, size: 18, color: color ?? context.appTextSecondary),
        onPressed: onPressed,
        visualDensity: VisualDensity.compact,
        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
        padding: EdgeInsets.zero,
      );
    }

    if (record.type == RecordType.parse && hasUrl) {
      actions.add(
        btn(
          icon: Icons.copy_rounded,
          tooltip: AppStrings.tr('records_action_copy_link'),
          onPressed: () => notifier.copySourceUrl(record),
        ),
      );
      actions.add(
        btn(
          icon: Icons.refresh_rounded,
          tooltip: AppStrings.tr('records_action_reparse'),
          color: AppColors.primary,
          onPressed: () =>
              ref.read(homeProvider.notifier).parseVideo(record.sourceUrl!),
        ),
      );
    } else if (hasOutput) {
      actions.add(
        btn(
          icon: Icons.play_circle_outline_rounded,
          tooltip: AppStrings.tr('records_action_open_file'),
          color: AppColors.primary,
          onPressed: () => notifier.openOutputFile(record),
        ),
      );
      actions.add(
        btn(
          icon: Icons.ios_share_rounded,
          tooltip: AppStrings.tr('records_action_export'),
          onPressed: () => notifier.exportOutputFile(record),
        ),
      );
    } else if (hasUrl) {
      actions.add(
        btn(
          icon: Icons.copy_rounded,
          tooltip: AppStrings.tr('records_action_copy_link'),
          onPressed: () => notifier.copySourceUrl(record),
        ),
      );
    }

    actions.add(
      btn(
        icon: Icons.delete_outline_rounded,
        tooltip: AppStrings.tr('records_action_delete'),
        onPressed: () => notifier.deleteRecord(record.id),
      ),
    );

    return actions;
  }
}
