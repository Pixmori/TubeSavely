import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/i18n/locale_provider.dart';
import '../../../core/providers/app_services_providers.dart';
import '../../../services/video_converter_service.dart';
import '../../../utils/logger.dart';
import '../../../utils/utils.dart';
import '../../../widgets/local_video_thumbnail.dart';
import '../widgets/desktop_dropdown.dart';
import 'package:tubesavely/app/core/i18n/app_strings.dart';

/// 桌面端专属转换主页面（完全兼容原生桌面端布局，对应截图 2 与截图 5）
class DesktopConvertView extends ConsumerStatefulWidget {
  const DesktopConvertView({super.key});

  @override
  ConsumerState<DesktopConvertView> createState() => _DesktopConvertViewState();
}

class _DesktopConvertViewState extends ConsumerState<DesktopConvertView>
    with AutomaticKeepAliveClientMixin {
  late final VideoConverterService _converterService =
      ref.read(videoConverterServiceProvider);

  String _targetFormat = 'AVI';
  final Map<String, int> _fileSizeCache = {};
  final List<String> _formats = [
    'AVI',
    'MP4',
    'MKV',
    'MOV',
    'WEBM',
    'MP3',
    'AAC',
    'FLAC',
    'WAV',
  ];

  @override
  void initState() {
    super.initState();
    try {
      final preferred = ref
          .read(storageProvider)
          .getDefaultVideoFormat()
          .toUpperCase();
      if (_formats.contains(preferred)) {
        _targetFormat = preferred;
      }
    } catch (_) {}
  }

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
        for (final file in result) {
          if (file.path != null && file.path!.isNotEmpty) {
            await _converterService.createTask(
              sourceFilePath: file.path!,
              format: _targetFormat.toLowerCase(),
              resolution: '720p',
            );
          }
        }
      }
    } catch (e) {
      Logger.e('Error picking video file: $e');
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
      dir = await ref.read(storageProvider).resolveConvertedDir();
    }

    if (Platform.isMacOS) {
      await Process.run('open', [dir]);
    } else if (Platform.isWindows) {
      await Process.run('explorer.exe', [dir.replaceAll('/', '\\')]);
    } else if (Platform.isLinux) {
      await Process.run('xdg-open', [dir]);
    }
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
          // 顶部操作栏（添加视频 / 转换成：AVI ▾）
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
                  style: TextStyle(color: primaryColor, fontSize: 13, fontWeight: FontWeight.w500),
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ListenableBuilder(
                    listenable: _converterService,
                    builder: (context, _) {
                      final finished = _converterService.conversionTasks
                          .where((t) =>
                              t.status == ConversionStatus.completed ||
                              t.status == ConversionStatus.failed ||
                              t.status == ConversionStatus.canceled)
                          .toList();
                      if (finished.isEmpty) return const SizedBox.shrink();
                      return Padding(
                        padding: const EdgeInsets.only(right: 12),
                        child: TextButton.icon(
                          onPressed: () {
                            for (final t in finished) {
                              _converterService.deleteTask(t.id);
                            }
                          },
                          icon: Icon(
                            Icons.clear_all,
                            size: 16,
                            color: theme.colorScheme.onSurface.withOpacity(0.55),
                          ),
                          label: Text(
                            AppStrings.tr('clear_completed'),
                            style: TextStyle(
                              fontSize: 12,
                              color:
                                  theme.colorScheme.onSurface.withOpacity(0.65),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  Text(
                    AppStrings.tr('convert_to'),
                    style: TextStyle(
                      fontSize: 13,
                      color: theme.colorScheme.onSurface.withOpacity(0.8),
                    ),
                  ),
                  const SizedBox(width: 6),
                  _buildFormatDropdown(),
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
              child: ListenableBuilder(
                listenable: _converterService,
                builder: (context, _) {
                  final tasks = _converterService.conversionTasks;
                  if (tasks.isEmpty) {
                    // 空状态：居中大红胶囊按钮【选择视频】（截图 2）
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

                  // 任务列表（截图 5）
                  return ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: tasks.length,
                    itemBuilder: (context, index) {
                      final task = tasks[index];
                      return _buildTaskCard(task, key: ValueKey(task.id));
                    },
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFormatDropdown() {
    final selected = _formats.contains(_targetFormat) ? _targetFormat : _formats.first;
    return DesktopDropdown<String>(
      value: selected,
      minMenuWidth: 110,
      items: _formats
          .map((item) => DesktopDropdownItem<String>(value: item, label: item))
          .toList(),
      onChanged: (val) {
        setState(() {
          _targetFormat = val;
        });
      },
    );
  }

  int _getFileSize(String path) {
    if (path.isEmpty) return 0;
    final cached = _fileSizeCache[path];
    if (cached != null && cached > 0) return cached;
    try {
      final file = File(path);
      final size = file.existsSync() ? file.lengthSync() : 0;
      if (size > 0) _fileSizeCache[path] = size;
      return size;
    } catch (_) {
      return 0;
    }
  }

  String _formatFileSize(int bytes) {
    if (bytes <= 0) return '0 B';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  Widget _buildTaskCard(ConversionTask task, {Key? key}) {
    final theme = Theme.of(context);
    final primaryColor = theme.primaryColor;
    final fileName = task.sourceFilePath.split(Platform.pathSeparator).last;
    final isConverting = task.status == ConversionStatus.converting;
    final isCompleted = task.status == ConversionStatus.completed;
    final isFailed = task.status == ConversionStatus.failed;

    final sourceBytes = _getFileSize(task.sourceFilePath);
    final targetMeta =
        '${task.format.toUpperCase()}${task.resolution.isNotEmpty && task.resolution != 'Original' ? ' · ${task.resolution}' : ''}';

    final String statusText;
    final Color statusColor;
    if (isCompleted) {
      final targetBytes = _getFileSize(task.targetFilePath);
      if (sourceBytes > 0 && targetBytes > 0) {
        statusText =
            '${_formatFileSize(sourceBytes)} → ${_formatFileSize(targetBytes)} ($targetMeta)';
      } else {
        statusText = '${AppStrings.tr('target_label')}: $targetMeta';
      }
      statusColor = Colors.green.shade600;
    } else if (isFailed) {
      statusText =
          '${AppStrings.tr('convert_failed')}: ${task.errorMessage ?? ""}';
      statusColor = Colors.red.shade600;
    } else if (isConverting) {
      statusText = (task.statusMessage?.isNotEmpty ?? false)
          ? task.statusMessage!
          : '${AppStrings.tr('converting')} ($targetMeta)';
      statusColor = primaryColor;
    } else {
      statusText = sourceBytes > 0
          ? '${AppStrings.tr('original_size')}: ${_formatFileSize(sourceBytes)} · ${AppStrings.tr('target_label')}: $targetMeta'
          : '${AppStrings.tr('target_label')}: $targetMeta';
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
            filePath: task.sourceFilePath,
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
                        fileName,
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

          // 右侧操作按钮组（重新转换 / 打开文件夹 / 删除）
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                iconSize: 24,
                splashRadius: 22,
                tooltip: isConverting
                    ? AppStrings.tr('cancel')
                    : (isFailed ? AppStrings.tr('retry') : (isCompleted ? AppStrings.tr('completed') : AppStrings.tr('convert_now'))),
                icon: isConverting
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
                onPressed: isConverting
                    ? () => _converterService.cancelTask(task.id)
                    : () {
                        _converterService.createTask(
                          sourceFilePath: task.sourceFilePath,
                          format: task.format,
                          resolution: task.resolution,
                          bitrate: task.bitrate,
                        );
                      },
              ),
              IconButton(
                iconSize: 24,
                splashRadius: 22,
                tooltip: AppStrings.tr('open_folder_tooltip'),
                icon: Icon(
                  Icons.folder_open,
                  color: theme.colorScheme.onSurface.withOpacity(0.65),
                ),
                onPressed: () => _openFileDirectory(task.targetFilePath),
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
                  _converterService.deleteTask(task.id, deleteFile: false);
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
