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
import '../../../utils/utils.dart';
import '../../../widgets/local_video_thumbnail.dart';
import '../../history/providers/records_provider.dart';

/// 桌面端活动记录中心弹窗（从顶栏右侧历史图标打开，不占用顶部功能 Tab）
class DesktopRecordsDialog extends ConsumerStatefulWidget {
  const DesktopRecordsDialog({
    super.key,
    this.initialType = RecordType.parse,
    this.onReparseUrl,
    this.onSendToConvert,
    this.onSendToCompress,
  });

  final RecordType initialType;
  final ValueChanged<String>? onReparseUrl;
  final ValueChanged<String>? onSendToConvert;
  final ValueChanged<String>? onSendToCompress;

  static Future<void> show(
    BuildContext context, {
    RecordType initialType = RecordType.parse,
    ValueChanged<String>? onReparseUrl,
    ValueChanged<String>? onSendToConvert,
    ValueChanged<String>? onSendToCompress,
  }) {
    return showDialog(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.42),
      builder: (context) => DesktopRecordsDialog(
        initialType: initialType,
        onReparseUrl: onReparseUrl,
        onSendToConvert: onSendToConvert,
        onSendToCompress: onSendToCompress,
      ),
    );
  }

  @override
  ConsumerState<DesktopRecordsDialog> createState() =>
      _DesktopRecordsDialogState();
}

class _DesktopRecordsDialogState extends ConsumerState<DesktopRecordsDialog> {
  final TextEditingController _searchController = TextEditingController();
  final DateFormat _timeFormat = DateFormat('MM-dd HH:mm');
  late final RecordsScope _scope =
      RecordsScope.desktopDialog(widget.initialType);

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
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final closeOnLeft = theme.platform == TargetPlatform.macOS;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 28),
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minWidth: 560,
          maxWidth: 820,
          minHeight: 420,
          maxHeight: 620,
        ),
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: theme.dividerColor.withValues(alpha: isDark ? 0.28 : 0.5),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.2),
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHeader(context, state, notifier, closeOnLeft),
              Divider(
                height: 1,
                color: theme.dividerColor.withValues(alpha: 0.4),
              ),
              _buildCategoryBar(context, state, notifier),
              _buildFilterToolbar(context, state, notifier),
              if (state.activeType == RecordType.compress &&
                  state.compressStats.successCount > 0)
                _buildCompressSummary(context, state.compressStats),
              Expanded(
                child: _buildBody(context, state, notifier),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(
    BuildContext context,
    RecordsState state,
    RecordsNotifier notifier,
    bool closeOnLeft,
  ) {
    final theme = Theme.of(context);
    final closeBtn = IconButton(
      tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
      iconSize: 18,
      splashRadius: 16,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
      icon: Icon(
        Icons.close_rounded,
        color: theme.colorScheme.onSurface.withValues(alpha: 0.65),
      ),
      onPressed: () => Navigator.of(context).pop(),
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      child: Row(
        children: [
          if (closeOnLeft) ...[
            closeBtn,
            const SizedBox(width: 8),
          ],
          Icon(
            Icons.history_rounded,
            size: 19,
            color: theme.primaryColor,
          ),
          const SizedBox(width: 8),
          Text(
            AppStrings.tr('records_center_title'),
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: theme.colorScheme.onSurface,
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: theme.primaryColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '${state.totalCount}',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: theme.primaryColor,
              ),
            ),
          ),
          const Spacer(),
          if (state.records.isNotEmpty)
            TextButton.icon(
              onPressed: () => _confirmClearCategory(context, notifier),
              icon: const Icon(Icons.delete_sweep_outlined, size: 16),
              label: Text(
                AppStrings.tr('records_clear_category'),
                style: const TextStyle(fontSize: 12),
              ),
              style: TextButton.styleFrom(
                foregroundColor:
                    theme.colorScheme.onSurface.withValues(alpha: 0.65),
                visualDensity: VisualDensity.compact,
              ),
            ),
          if (!closeOnLeft) ...[
            const SizedBox(width: 4),
            closeBtn,
          ],
        ],
      ),
    );
  }

  Widget _buildCategoryBar(
    BuildContext context,
    RecordsState state,
    RecordsNotifier notifier,
  ) {
    final theme = Theme.of(context);
    final items = [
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

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Row(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: _buildCategoryChip(
                context: context,
                type: items[i].$1,
                icon: items[i].$2,
                label: items[i].$3,
                count: state.countFor(items[i].$1),
                selected: state.activeType == items[i].$1,
                onTap: () => notifier.setActiveType(items[i].$1),
                primaryColor: theme.primaryColor,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCategoryChip({
    required BuildContext context,
    required RecordType type,
    required IconData icon,
    required String label,
    required int count,
    required bool selected,
    required VoidCallback onTap,
    required Color primaryColor,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? primaryColor.withValues(alpha: isDark ? 0.22 : 0.12)
              : theme.colorScheme.surfaceContainerHighest
                  .withValues(alpha: isDark ? 0.35 : 0.5),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected
                ? primaryColor.withValues(alpha: 0.75)
                : theme.dividerColor.withValues(alpha: 0.35),
            width: selected ? 1.2 : 1,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 16,
              color: selected
                  ? primaryColor
                  : theme.colorScheme.onSurface.withValues(alpha: 0.65),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: selected
                      ? primaryColor
                      : theme.colorScheme.onSurface.withValues(alpha: 0.8),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: selected
                    ? primaryColor.withValues(alpha: 0.18)
                    : theme.colorScheme.onSurface.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '$count',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: selected
                      ? primaryColor
                      : theme.colorScheme.onSurface.withValues(alpha: 0.6),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterToolbar(
    BuildContext context,
    RecordsState state,
    RecordsNotifier notifier,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final filters = <(RecordStatus?, String)>[
      (null, AppStrings.tr('records_filter_all')),
      (RecordStatus.success, AppStrings.tr('records_status_success')),
      (RecordStatus.failed, AppStrings.tr('records_status_failed')),
      (RecordStatus.canceled, AppStrings.tr('records_status_canceled')),
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
      child: Row(
        children: [
          Expanded(
            child: Container(
              height: 38,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest
                    .withValues(alpha: isDark ? 0.35 : 0.55),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: theme.dividerColor.withValues(alpha: 0.45),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.search_rounded,
                    size: 16,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      onChanged: notifier.setSearchKeyword,
                      textAlignVertical: TextAlignVertical.center,
                      style: TextStyle(
                        fontSize: 13,
                        color: theme.colorScheme.onSurface,
                      ),
                      decoration: InputDecoration(
                        hintText: AppStrings.tr('records_search_hint'),
                        hintStyle: TextStyle(
                          fontSize: 12.5,
                          color: theme.colorScheme.onSurface
                              .withValues(alpha: 0.45),
                        ),
                        filled: false,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        disabledBorder: InputBorder.none,
                        isDense: true,
                        contentPadding:
                            const EdgeInsets.symmetric(vertical: 9),
                      ),
                    ),
                  ),
                  if (state.searchKeyword.isNotEmpty)
                    InkWell(
                      onTap: () {
                        _searchController.clear();
                        notifier.setSearchKeyword('');
                      },
                      child: Icon(
                        Icons.close_rounded,
                        size: 15,
                        color:
                            theme.colorScheme.onSurface.withValues(alpha: 0.5),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 10),
          Flexible(
            flex: 0,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final filter in filters) ...[
                    const SizedBox(width: 4),
                    ChoiceChip(
                      label: Text(
                        filter.$2,
                        style: const TextStyle(fontSize: 11.5),
                      ),
                      selected: state.statusFilter == filter.$1,
                      onSelected: (_) => notifier.setStatusFilter(filter.$1),
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCompressSummary(
    BuildContext context,
    CompressRecordStats stats,
  ) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.success.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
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
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: AppColors.success,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    RecordsState state,
    RecordsNotifier notifier,
  ) {
    if (state.isLoading && state.records.isEmpty) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2.2));
    }

    if (state.records.isEmpty) {
      return _buildEmptyState(context, state.activeType);
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 16),
      itemCount: state.records.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        return _buildRecordRow(context, state.records[index], notifier);
      },
    );
  }

  Widget _buildEmptyState(BuildContext context, RecordType type) {
    final theme = Theme.of(context);
    final (IconData icon, String titleKey, String subKey) = switch (type) {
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

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 40,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.25),
            ),
            const SizedBox(height: 10),
            Text(
              AppStrings.tr(titleKey),
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.8),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              AppStrings.tr(subKey),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRecordRow(
    BuildContext context,
    ActivityRecord record,
    RecordsNotifier notifier,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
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

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest
            .withValues(alpha: isDark ? 0.25 : 0.35),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: theme.dividerColor.withValues(alpha: isDark ? 0.25 : 0.45),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildThumbnail(context, record),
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
                            style: TextStyle(
                              fontSize: 13,
                              height: 1.35,
                              fontWeight: FontWeight.w600,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _buildBadge(statusLabel, statusColor),
                  ],
                ),
                const SizedBox(height: 5),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: _buildMetadataTags(context, record),
                ),
                if (record.status == RecordStatus.failed &&
                    record.errorMessage != null &&
                    record.errorMessage!.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    record.errorMessage!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.error,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _timeFormat.format(record.createdAt),
                style: TextStyle(
                  fontSize: 10.5,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.45),
                ),
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: _buildActionButtons(context, record, notifier),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildThumbnail(BuildContext context, ActivityRecord record) {
    final theme = Theme.of(context);
    final IconData fallbackIcon = switch (record.type) {
      RecordType.parse => Icons.link_rounded,
      RecordType.download => Icons.movie_outlined,
      RecordType.convert => Icons.cached_rounded,
      RecordType.compress => Icons.compress_rounded,
    };

    Widget placeholder() => Container(
          color: theme.colorScheme.surfaceContainerHighest,
          alignment: Alignment.center,
          child: Icon(
            fallbackIcon,
            size: 20,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.45),
          ),
        );

    Widget child;
    if (record.thumbnail != null && record.thumbnail!.startsWith('http')) {
      child = CachedNetworkImage(
        imageUrl: record.thumbnail!,
        fit: BoxFit.cover,
        errorWidget: (_, __, ___) => placeholder(),
      );
    } else if ((record.type == RecordType.convert ||
            record.type == RecordType.compress ||
            record.type == RecordType.download) &&
        ((record.outputPath != null && record.outputPath!.isNotEmpty) ||
            (record.sourcePath != null && record.sourcePath!.isNotEmpty))) {
      final localPath = (record.status == RecordStatus.success &&
              record.outputPath != null &&
              record.outputPath!.isNotEmpty)
          ? record.outputPath!
          : (record.sourcePath ?? '');
      child = localPath.isNotEmpty
          ? LocalVideoThumbnail(
              filePath: localPath,
              width: 106,
              height: 64,
              borderRadius: BorderRadius.circular(8),
            )
          : placeholder();
    } else {
      child = placeholder();
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(width: 106, height: 64, child: child),
    );
  }

  List<Widget> _buildMetadataTags(BuildContext context, ActivityRecord record) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.6);
    final tags = <Widget>[];

    if (record.platform != null && record.platform!.isNotEmpty) {
      tags.add(_buildBadge(record.platform!, AppColors.info));
    }

    switch (record.type) {
      case RecordType.parse:
        final qCount = record.meta['qualityCount'];
        final fCount = record.meta['formatCount'];
        if (qCount is num || fCount is num) {
          tags.add(
            Text(
              AppStrings.tr(
                'records_parse_streams',
                params: {
                  'qualities': '${qCount ?? 0}',
                  'formats': '${fCount ?? 0}',
                },
              ),
              style: TextStyle(fontSize: 11, color: muted),
            ),
          );
        }
        if (record.metaAuthor != null && record.metaAuthor!.isNotEmpty) {
          tags.add(
            Text(
              record.metaAuthor!,
              style: TextStyle(fontSize: 11, color: muted),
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
          tags.add(_buildBadge(spec, theme.primaryColor));
        }
        if (record.outputSizeBytes != null && record.outputSizeBytes! > 0) {
          tags.add(
            Text(
              Utils.formatFileSize(record.outputSizeBytes!),
              style: TextStyle(fontSize: 11, color: muted),
            ),
          );
        }
        break;
      case RecordType.convert:
        final srcFmt = record.metaSourceFormat ?? '';
        final dstFmt = record.metaTargetFormat ?? '';
        if (dstFmt.isNotEmpty) {
          final label = srcFmt.isNotEmpty ? '$srcFmt → $dstFmt' : dstFmt;
          tags.add(_buildBadge(label, theme.primaryColor));
        }
        if (record.metaResolution != null &&
            record.metaResolution!.isNotEmpty) {
          tags.add(_buildBadge(record.metaResolution!, AppColors.info));
        }
        if (record.sourceSizeBytes != null && record.outputSizeBytes != null) {
          tags.add(
            Text(
              '${Utils.formatFileSize(record.sourceSizeBytes!)} → ${Utils.formatFileSize(record.outputSizeBytes!)}',
              style: TextStyle(fontSize: 11, color: muted),
            ),
          );
        }
        break;
      case RecordType.compress:
        final codec = record.metaCodec ?? '';
        final crf = record.meta['crf'];
        final spec = [
          if (codec.isNotEmpty) codec,
          if (crf != null) 'CRF $crf',
        ].join(' · ');
        if (spec.isNotEmpty) {
          tags.add(_buildBadge(spec, AppColors.info));
        }
        if (record.sourceSizeBytes != null && record.outputSizeBytes != null) {
          tags.add(
            Text(
              '${Utils.formatFileSize(record.sourceSizeBytes!)} → ${Utils.formatFileSize(record.outputSizeBytes!)}',
              style: TextStyle(fontSize: 11, color: muted),
            ),
          );
        }
        final ratio = record.savedRatio;
        if (ratio != null && ratio > 0) {
          tags.add(
            _buildBadge(
              AppStrings.tr(
                'records_saved_badge',
                params: {'ratio': ratio.toStringAsFixed(0)},
              ),
              AppColors.success,
            ),
          );
        }
        break;
    }

    if (tags.isEmpty && record.outputPath != null && record.outputPath!.isNotEmpty) {
      tags.add(
        Text(
          p.basename(record.outputPath!),
          style: TextStyle(fontSize: 11, color: muted),
        ),
      );
    }

    return tags;
  }

  Widget _buildBadge(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppSpacing.radiusXs),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }

  List<Widget> _buildActionButtons(
    BuildContext context,
    ActivityRecord record,
    RecordsNotifier notifier,
  ) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.6);
    final buttons = <Widget>[];

    Widget iconBtn({
      required IconData icon,
      required String tooltip,
      required VoidCallback onPressed,
      Color? color,
    }) {
      return IconButton(
        tooltip: tooltip,
        icon: Icon(icon, size: 17, color: color ?? muted),
        onPressed: onPressed,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
        splashRadius: 15,
      );
    }

    final hasSourceUrl =
        record.sourceUrl != null && record.sourceUrl!.trim().isNotEmpty;
    final hasOutputFile = record.status == RecordStatus.success &&
        record.outputPath != null &&
        record.outputPath!.trim().isNotEmpty;

    if (record.type == RecordType.parse) {
      if (hasSourceUrl) {
        buttons.add(
          iconBtn(
            icon: Icons.copy_rounded,
            tooltip: AppStrings.tr('records_action_copy_link'),
            onPressed: () => notifier.copySourceUrl(record),
          ),
        );
        if (widget.onReparseUrl != null) {
          buttons.add(
            iconBtn(
              icon: Icons.refresh_rounded,
              tooltip: AppStrings.tr('records_action_reparse'),
              color: theme.primaryColor,
              onPressed: () {
                Navigator.of(context).pop();
                widget.onReparseUrl!(record.sourceUrl!);
              },
            ),
          );
        }
      }
    } else {
      if (hasOutputFile) {
        buttons.add(
          iconBtn(
            icon: Icons.play_circle_outline_rounded,
            tooltip: AppStrings.tr('records_action_open_file'),
            color: theme.primaryColor,
            onPressed: () => notifier.openOutputFile(record),
          ),
        );
        buttons.add(
          iconBtn(
            icon: Icons.folder_open_rounded,
            tooltip: AppStrings.tr('records_action_open_folder'),
            onPressed: () => notifier.openOutputDirectory(record),
          ),
        );
        if (record.type == RecordType.download) {
          if (widget.onSendToConvert != null) {
            buttons.add(
              iconBtn(
                icon: Icons.cached_rounded,
                tooltip: AppStrings.tr('records_action_send_convert'),
                onPressed: () {
                  Navigator.of(context).pop();
                  widget.onSendToConvert!(record.outputPath!);
                },
              ),
            );
          }
          if (widget.onSendToCompress != null) {
            buttons.add(
              iconBtn(
                icon: Icons.compress_rounded,
                tooltip: AppStrings.tr('records_action_send_compress'),
                onPressed: () {
                  Navigator.of(context).pop();
                  widget.onSendToCompress!(record.outputPath!);
                },
              ),
            );
          }
        }
      } else if (record.type == RecordType.download && hasSourceUrl) {
        buttons.add(
          iconBtn(
            icon: Icons.copy_rounded,
            tooltip: AppStrings.tr('records_action_copy_link'),
            onPressed: () => notifier.copySourceUrl(record),
          ),
        );
        if (widget.onReparseUrl != null) {
          buttons.add(
            iconBtn(
              icon: Icons.refresh_rounded,
              tooltip: AppStrings.tr('records_action_reparse'),
              color: theme.primaryColor,
              onPressed: () {
                Navigator.of(context).pop();
                widget.onReparseUrl!(record.sourceUrl!);
              },
            ),
          );
        }
      }
    }

    buttons.add(
      iconBtn(
        icon: Icons.delete_outline_rounded,
        tooltip: AppStrings.tr('records_action_delete'),
        onPressed: () => notifier.deleteRecord(record.id),
      ),
    );

    return buttons;
  }
}
