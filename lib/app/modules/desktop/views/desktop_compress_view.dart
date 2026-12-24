import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/app_services_providers.dart';
import '../../../data/models/video_compress_model.dart';
import '../../../utils/logger.dart';
import '../../../utils/utils.dart';
import '../../../widgets/local_video_thumbnail.dart';
import '../../video/compress/providers/compress_provider.dart';
import '../widgets/desktop_dropdown.dart';
import 'package:tubesavely/app/core/i18n/app_strings.dart';
import 'package:tubesavely/app/core/i18n/locale_provider.dart';

/// 桌面端专属视频压缩主页面（完全契合桌面端布局规范与风格）
class DesktopCompressView extends ConsumerStatefulWidget {
  const DesktopCompressView({super.key});

  @override
  ConsumerState<DesktopCompressView> createState() =>
      _DesktopCompressViewState();
}

class _DesktopCompressViewState extends ConsumerState<DesktopCompressView>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  Future<void> _pickVideoFiles() async {
    try {
      final result = await FilePicker.pickFiles(
        dialogTitle: AppStrings.tr('pick_video'),
        type: FileType.custom,
        allowedExtensions: [
          'mp4', 'mkv', 'mov', 'avi', 'flv', 'webm', 'ts', 'wmv', 'm4v', '3gp', 'rmvb'
        ],
      );

      if (result.isNotEmpty) {
        final paths = result
            .map((f) => f.path)
            .whereType<String>()
            .where((p) => p.isNotEmpty)
            .toList();

        if (paths.isNotEmpty) {
          await ref.read(compressProvider.notifier).addAndStart(paths);
        }
      }
    } catch (e) {
      Logger.e('Error picking video file for compression: $e');
      Utils.showSnackbar(AppStrings.tr('error'), e.toString());
    }
  }

  Future<void> _openFileDirectory(String? filePath) async {
    final trimmedFile = filePath?.trim() ?? '';
    if (trimmedFile.isNotEmpty && await File(trimmedFile).exists()) {
      if (Platform.isMacOS) {
        await Process.run('open', ['-R', trimmedFile]);
        return;
      }
      if (Platform.isWindows) {
        await Process.run('explorer.exe', ['/select,', trimmedFile.replaceAll('/', '\\')]);
        return;
      }
    }

    String dir = trimmedFile.isNotEmpty ? File(trimmedFile).parent.path : '';
    if (dir.isEmpty || !await Directory(dir).exists()) {
      dir = await ref.read(storageProvider).resolveCompressedDir();
    }

    if (Platform.isMacOS) {
      await Process.run('open', [dir]);
    } else if (Platform.isWindows) {
      await Process.run('explorer.exe', [dir.replaceAll('/', '\\')]);
    } else if (Platform.isLinux) {
      await Process.run('xdg-open', [dir]);
    }
  }

  String _formatFileSize(int bytes) {
    if (bytes <= 0) return '0 B';
    const suffixes = ['B', 'KB', 'MB', 'GB'];
    var i = 0;
    double d = bytes.toDouble();
    while (d >= 1024 && i < suffixes.length - 1) {
      d /= 1024;
      i++;
    }
    return '${d.toStringAsFixed(1)} ${suffixes[i]}';
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    ref.watch(localeProvider);
    final theme = Theme.of(context);
    final primaryColor = theme.primaryColor;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        children: [
          // 顶部操作栏（添加视频、开始压缩 / 预设模式下拉）
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: primaryColor, width: 0.8),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(50)),
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                    ),
                    onPressed: _pickVideoFiles,
                    child: Text(
                      AppStrings.tr('add_video'),
                      style: TextStyle(
                        color: primaryColor,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Builder(builder: (context) {
                    final compressState = ref.watch(compressProvider);
                    final hasPending = compressState.tasks.any(
                      (t) => t.status == CompressTaskStatus.pending,
                    );
                    final isProcessing = compressState.isProcessing;

                    if (!hasPending && !isProcessing) {
                      return const SizedBox.shrink();
                    }

                    return ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: primaryColor,
                        foregroundColor: Colors.white,
                        disabledBackgroundColor: primaryColor.withOpacity(0.65),
                        disabledForegroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(50)),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                      ),
                      onPressed: isProcessing
                          ? null
                          : () => ref.read(compressProvider.notifier).startBatchCompress(),
                      icon: isProcessing
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.play_arrow, size: 16),
                      label: Text(
                        isProcessing ? AppStrings.tr('compressing') : AppStrings.tr('start_compress'),
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
                      ),
                    );
                  }),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Builder(builder: (context) {
                    final completed = ref.watch(compressProvider).tasks.where(
                      (t) =>
                          t.status == CompressTaskStatus.completed ||
                          t.status == CompressTaskStatus.failed ||
                          t.status == CompressTaskStatus.canceled,
                    );
                    if (completed.isEmpty) return const SizedBox.shrink();

                    return Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: TextButton.icon(
                        onPressed: () =>
                            ref.read(compressProvider.notifier).clearCompleted(),
                        icon: Icon(
                          Icons.clear_all,
                          size: 16,
                          color: theme.colorScheme.onSurface.withOpacity(0.55),
                        ),
                        label: Text(
                          AppStrings.tr('clear_completed'),
                          style: TextStyle(
                            fontSize: 12,
                            color: theme.colorScheme.onSurface.withOpacity(0.65),
                          ),
                        ),
                      ),
                    );
                  }),
                  Text(
                    AppStrings.tr('compress_preset'),
                    style: TextStyle(
                      fontSize: 13,
                      color: theme.colorScheme.onSurface.withOpacity(0.8),
                    ),
                  ),
                  const SizedBox(width: 6),
                  _buildPresetDropdown(),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),

          // 主内容大卡片容器（细边框，圆角 8）
          Expanded(
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: theme.dividerColor.withOpacity(0.4), width: 0.8),
              ),
              child: Builder(builder: (context) {
                final tasks = ref.watch(compressProvider).tasks;
                if (tasks.isEmpty) {
                  // 空状态：居中大红胶囊按钮【选择视频】
                  return Center(
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: primaryColor,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(50)),
                        padding: const EdgeInsets.symmetric(horizontal: 36, vertical: 12),
                      ),
                      onPressed: _pickVideoFiles,
                      child: Text(
                        AppStrings.tr('pick_video'),
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
                      ),
                    ),
                  );
                }

                // 任务列表
                return ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: tasks.length,
                  itemBuilder: (context, index) {
                    final task = tasks[index];
                    return _buildTaskCard(task, key: ValueKey(task.id));
                  },
                );
              }),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPresetDropdown() {
    final currentPreset = ref.watch(compressProvider).config.preset;
    final selected = currentPreset == CompressPreset.custom
        ? CompressPreset.balanced
        : currentPreset;

    return DesktopDropdown<CompressPreset>(
      value: selected,
      minMenuWidth: 205,
      items: [
        DesktopDropdownItem(
          value: CompressPreset.balanced,
          label: AppStrings.tr('preset_quick'),
        ),
        DesktopDropdownItem(
          value: CompressPreset.quality,
          label: AppStrings.tr('preset_normal'),
        ),
        DesktopDropdownItem(
          value: CompressPreset.small,
          label: AppStrings.tr('preset_extreme'),
        ),
        DesktopDropdownItem(
          value: CompressPreset.targetSize,
          label: AppStrings.tr('preset_custom'),
        ),
      ],
      onChanged: (val) {
        if (val == CompressPreset.targetSize) {
          _showCustomSizeDialog();
        } else {
          ref.read(compressProvider.notifier).setPreset(val);
        }
      },
    );
  }

  void _showCustomSizeDialog() {
    final currentTarget = ref.read(compressProvider).config.targetSizeMB;
    final controller = TextEditingController(
      text: currentTarget != null ? currentTarget.toStringAsFixed(0) : '25',
    );

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppStrings.tr('target_size_prompt'), style: const TextStyle(fontSize: 16)),
        content: TextField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          autofocus: true,
          decoration: const InputDecoration(
            suffixText: 'MB',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(AppStrings.tr('cancel')),
          ),
          ElevatedButton(
            onPressed: () {
              final size = double.tryParse(controller.text.trim());
              if (size != null && size > 0) {
                ref
                    .read(compressProvider.notifier)
                    .setPreset(CompressPreset.targetSize);
                ref.read(compressProvider.notifier).setTargetSizeMB(size);
              }
              Navigator.of(ctx).pop();
            },
            child: Text(AppStrings.tr('confirm')),
          ),
        ],
      ),
    );
  }

  Widget _buildTaskCard(CompressTask task, {Key? key}) {
    final theme = Theme.of(context);
    final primaryColor = theme.primaryColor;
    final isCompressing = task.status == CompressTaskStatus.compressing;
    final isCompleted = task.status == CompressTaskStatus.completed;
    final isFailed = task.status == CompressTaskStatus.failed;

    String statusText;
    Color statusColor;

    if (isCompleted) {
      final savedPercent = (task.savedRatio != null && task.savedRatio! > 0)
          ? task.savedRatio!.toStringAsFixed(1)
          : '0';
      statusText = '${_formatFileSize(task.sourceSizeBytes)} → ${_formatFileSize(task.targetSizeBytes ?? 0)} (${AppStrings.tr('saved_size')} $savedPercent%)';
      statusColor = Colors.green.shade600;
    } else if (isFailed) {
      statusText = '${AppStrings.tr('compress_failed')}: ${task.errorMessage ?? ""}';
      statusColor = Colors.red.shade600;
    } else if (isCompressing) {
      final speedInfo = task.speed != null ? ' | ${task.speed}' : '';
      final etaInfo = task.eta != null ? ' | ETA: ${task.eta}' : '';
      statusText = '${AppStrings.tr('compressing')}$speedInfo$etaInfo';
      statusColor = primaryColor;
    } else {
      statusText = '${AppStrings.tr('original_size')}: ${_formatFileSize(task.sourceSizeBytes)}';
      statusColor = theme.colorScheme.onSurface.withOpacity(0.55);
    }

    return Container(
      key: key,
      margin: const EdgeInsets.only(bottom: 12),
      height: 104,
      padding: const EdgeInsets.fromLTRB(10, 10, 4, 10),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(8),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 左侧缩略图（与右侧标题、进度条上下对齐）
          LocalVideoThumbnail(
            filePath: task.sourcePath,
            width: 134,
            height: 84,
            borderRadius: BorderRadius.circular(6),
            placeholderBgColor: primaryColor.withValues(alpha: 0.08),
          ),
          const SizedBox(width: 14),

          // 中间文件信息与进度条
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                  SizedBox(
                    height: 36,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        task.fileName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.25,
                          fontWeight: FontWeight.bold,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                    ),
                  ),
                  Text(
                    statusText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: isCompleted ? FontWeight.w600 : FontWeight.normal,
                      color: statusColor,
                    ),
                  ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: isCompleted ? 1.0 : task.progress,
                            minHeight: 2.5,
                            backgroundColor: primaryColor.withOpacity(0.15),
                            valueColor: AlwaysStoppedAnimation<Color>(
                              isFailed ? Colors.red : (isCompleted ? Colors.green : primaryColor),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 2),
                        child: Text(
                          isCompleted
                              ? '100%'
                              : '${(task.progress * 100).toStringAsFixed(0)}%',
                          textHeightBehavior: const TextHeightBehavior(
                            applyHeightToFirstAscent: false,
                            applyHeightToLastDescent: false,
                          ),
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.0,
                            fontFeatures: const [FontFeature.tabularFigures()],
                            color: theme.colorScheme.onSurface.withOpacity(0.6),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
          ),
          const SizedBox(width: 8),

          // 右侧操作按钮组（开始/重新压缩 / 打开文件夹 / 删除）
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                iconSize: 24,
                splashRadius: 22,
                tooltip: isCompressing
                    ? AppStrings.tr('cancel')
                    : (isFailed ? AppStrings.tr('retry') : (isCompleted ? AppStrings.tr('completed') : AppStrings.tr('start_compress'))),
                icon: isCompressing
                    ? SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2.2, color: primaryColor),
                      )
                    : Icon(
                        isCompleted
                            ? Icons.check_circle_outline
                            : (isFailed ? Icons.replay : Icons.play_arrow_rounded),
                        color: isCompleted
                            ? Colors.green.shade600
                            : (isFailed ? Colors.red.shade600 : primaryColor),
                      ),
                onPressed: isCompressing
                    ? () => ref
                        .read(compressProvider.notifier)
                        .cancelTask(task.id)
                    : () => ref
                        .read(compressProvider.notifier)
                        .retryTask(task.id),
              ),
              IconButton(
                iconSize: 24,
                splashRadius: 22,
                tooltip: AppStrings.tr('open_folder_tooltip'),
                icon: Icon(
                  Icons.folder_open,
                  color: theme.colorScheme.onSurface.withOpacity(0.65),
                ),
                onPressed: () => _openFileDirectory(task.targetPath),
              ),
              IconButton(
                iconSize: 24,
                splashRadius: 22,
                tooltip: AppStrings.tr('delete'),
                icon: Icon(
                  Icons.delete_outline,
                  color: theme.colorScheme.onSurface.withOpacity(0.65),
                ),
                onPressed: () {
                  ref.read(compressProvider.notifier).removeTask(task.id);
                },
              ),
              const SizedBox(width: 8),
            ],
          ),
        ],
      ),
    );
  }
}
