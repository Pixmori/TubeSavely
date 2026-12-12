import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:open_file/open_file.dart';
import 'package:path_provider/path_provider.dart';

import '../../../../core/providers/app_services_providers.dart';
import '../../../../data/models/download_task_model.dart';
import '../../../../data/repositories/video_converter_repository.dart';
import '../../../../services/download_service.dart';
import '../../../../services/video_converter_service.dart';
import '../../../../utils/logger.dart';
import '../../../../utils/media_export_helper.dart';
import '../../../../utils/utils.dart';

@immutable
class ConvertState {
  final List<File> selectedFiles;
  final String selectedFormat;
  final String selectedResolution;
  final bool isLoading;

  const ConvertState({
    this.selectedFiles = const [],
    this.selectedFormat = 'mp4',
    this.selectedResolution = '原画质',
    this.isLoading = false,
  });

  ConvertState copyWith({
    List<File>? selectedFiles,
    String? selectedFormat,
    String? selectedResolution,
    bool? isLoading,
  }) {
    return ConvertState(
      selectedFiles: selectedFiles ?? this.selectedFiles,
      selectedFormat: selectedFormat ?? this.selectedFormat,
      selectedResolution: selectedResolution ?? this.selectedResolution,
      isLoading: isLoading ?? this.isLoading,
    );
  }
}

class ConvertNotifier extends Notifier<ConvertState> {
  static const List<String> availableFormats = [
    'mp4',
    'mkv',
    'avi',
    'mov',
    'webm',
    'mp3',
  ];

  static const List<String> availableResolutions = [
    '原画质',
    '480p',
    '720p',
    '1080p',
    '2K',
    '4K',
  ];

  late final VideoConverterRepository _videoConverterRepository;
  late final VideoConverterService _videoConverterService;
  late final DownloadService _downloadService;

  @override
  ConvertState build() {
    _videoConverterRepository = ref.read(videoConverterRepositoryProvider);
    _videoConverterService = ref.read(videoConverterServiceProvider);
    _downloadService = ref.read(downloadServiceProvider);
    return const ConvertState();
  }

  List<ConversionTask> get conversionTasks =>
      _videoConverterService.getTasks();

  List<DownloadTaskModel> getCompletedDownloads() {
    return _downloadService.tasks.where((task) {
      final path = task.savePath;
      return task.status == DownloadStatus.completed &&
          path != null &&
          path.isNotEmpty &&
          File(path).existsSync();
    }).toList();
  }

  void addDownloadedFile(String filePath) {
    final file = File(filePath);
    if (!file.existsSync()) {
      Utils.showSnackbar('提示', '文件不存在，无法导入', isError: true);
      return;
    }
    if (!state.selectedFiles.any((f) => f.path == filePath)) {
      state = state.copyWith(selectedFiles: [...state.selectedFiles, file]);
    }
  }

  Future<void> pickVideoFiles() async {
    try {
      final result = await FilePicker.pickFiles(type: FileType.video);
      if (result.isNotEmpty) {
        final files = result
            .where((file) => file.path != null)
            .map((file) => File(file.path!))
            .toList();
        if (files.isNotEmpty) {
          state = state.copyWith(
            selectedFiles: [...state.selectedFiles, ...files],
          );
        }
      }
    } catch (e) {
      Logger.e('Error picking video files: $e');
      Utils.showSnackbar('错误', '选择视频文件时出错: $e', isError: true);
    }
  }

  void removeFile(File file) {
    state = state.copyWith(
      selectedFiles:
          state.selectedFiles.where((f) => f.path != file.path).toList(),
    );
  }

  void clearFiles() {
    state = state.copyWith(selectedFiles: const []);
  }

  void setFormat(String format) {
    state = state.copyWith(selectedFormat: format);
  }

  void setResolution(String resolution) {
    state = state.copyWith(selectedResolution: resolution);
  }

  Future<bool> convertVideo(File file, {bool showSuccessToast = true}) async {
    try {
      state = state.copyWith(isLoading: true);

      final task = await _videoConverterRepository.createConversionTask(
        sourceFilePath: file.path,
        format: state.selectedFormat,
        resolution: state.selectedResolution,
      );

      if (task != null) {
        if (showSuccessToast) {
          Utils.showSnackbar('成功', '已添加到转换队列');
        }
        removeFile(file);
        return true;
      } else {
        Utils.showSnackbar('错误', '创建转换任务失败', isError: true);
        return false;
      }
    } catch (e) {
      Logger.e('Error converting video: $e');
      Utils.showSnackbar('错误', '转换视频时出错: $e', isError: true);
      return false;
    } finally {
      state = state.copyWith(isLoading: false);
    }
  }

  Future<void> convertAllVideos() async {
    if (state.selectedFiles.isEmpty) {
      Utils.showSnackbar('提示', '请先选择视频文件');
      return;
    }

    try {
      state = state.copyWith(isLoading: true);
      var addedCount = 0;
      for (final file in List<File>.from(state.selectedFiles)) {
        final ok = await convertVideo(file, showSuccessToast: false);
        if (ok) addedCount++;
      }
      if (addedCount > 0) {
        Utils.showSnackbar('成功', '所有视频已添加到转换队列');
      }
    } catch (e) {
      Logger.e('Error converting all videos: $e');
      Utils.showSnackbar('错误', '转换视频时出错: $e', isError: true);
    } finally {
      state = state.copyWith(isLoading: false);
    }
  }

  Future<void> cancelTask(String taskId) async {
    try {
      final success =
          await _videoConverterRepository.cancelConversionTask(taskId);
      if (success) {
        Utils.showSnackbar('成功', '已取消转换任务');
      } else {
        Utils.showSnackbar('错误', '取消转换任务失败', isError: true);
      }
    } catch (e) {
      Logger.e('Error canceling conversion task: $e');
      Utils.showSnackbar('错误', '取消转换任务时出错: $e', isError: true);
    }
  }

  Future<void> deleteTask(String taskId, {bool deleteFile = false}) async {
    try {
      final success = await _videoConverterRepository.deleteConversionTask(
        taskId,
        deleteFile: deleteFile,
      );
      if (success) {
        Utils.showSnackbar('成功', '已删除转换任务');
      } else {
        Utils.showSnackbar('错误', '删除转换任务失败', isError: true);
      }
    } catch (e) {
      Logger.e('Error deleting conversion task: $e');
      Utils.showSnackbar('错误', '删除转换任务时出错: $e', isError: true);
    }
  }

  Future<void> openOutputFolder() async {
    try {
      final appDir = await getApplicationDocumentsDirectory();
      final convertDir = Directory('${appDir.path}/converted');

      if (await convertDir.exists()) {
        if (Platform.isAndroid || Platform.isIOS) {
          final tasks = _videoConverterRepository.getConversionTasks();
          final completedTasks = tasks
              .where((task) => task.status == ConversionStatus.completed)
              .toList();
          if (completedTasks.isNotEmpty) {
            final latestTask = completedTasks.reduce((a, b) =>
                (a.updatedAt ?? DateTime.now())
                        .isAfter(b.updatedAt ?? DateTime.now())
                    ? a
                    : b);
            if (latestTask.targetFilePath.isNotEmpty) {
              final file = File(latestTask.targetFilePath);
              if (await file.exists()) {
                await OpenFile.open(file.path);
                return;
              }
            }
          }
          Utils.showSnackbar('提示', '转换文件保存在: ${convertDir.path}');
        } else {
          await OpenFile.open(convertDir.path);
        }
      } else {
        await convertDir.create(recursive: true);
        Utils.showSnackbar('提示', '输出文件夹已创建: ${convertDir.path}');
      }
    } catch (e) {
      Logger.e('Error opening output folder: $e');
      Utils.showSnackbar('错误', '打开输出文件夹时出错: $e', isError: true);
    }
  }

  Future<void> openFile(String filePath) async {
    try {
      final file = File(filePath);
      if (await file.exists()) {
        await OpenFile.open(filePath);
      } else {
        Utils.showSnackbar('错误', '文件不存在', isError: true);
      }
    } catch (e) {
      Logger.e('Error opening file: $e');
      Utils.showSnackbar('错误', '打开文件时出错: $e', isError: true);
    }
  }

  Future<void> openFileLocation(String filePath) async {
    try {
      final file = File(filePath);
      if (await file.exists()) {
        final directory = file.parent;
        if (Platform.isAndroid || Platform.isIOS) {
          Utils.showSnackbar('文件位置', directory.path);
          try {
            await OpenFile.open(directory.path);
          } catch (e) {
            Logger.d('无法直接打开文件夹，这在移动平台上是正常的: $e');
          }
        } else {
          await OpenFile.open(directory.path);
        }
      } else {
        Utils.showSnackbar('错误', '文件不存在', isError: true);
      }
    } catch (e) {
      Logger.e('Error opening file location: $e');
      Utils.showSnackbar('错误', '打开文件位置时出错: $e', isError: true);
    }
  }

  Future<void> exportFile(String filePath) async {
    await MediaExportHelper.exportFile(filePath);
  }

  Future<void> retryTask(ConversionTask task) async {
    try {
      await _videoConverterRepository.deleteConversionTask(task.id);
      final newTask = await _videoConverterRepository.createConversionTask(
        sourceFilePath: task.sourceFilePath,
        format: task.format,
        resolution: task.resolution,
      );
      if (newTask != null) {
        Utils.showSnackbar('成功', '已重新添加到转换队列');
      } else {
        Utils.showSnackbar('错误', '重试转换任务失败', isError: true);
      }
    } catch (e) {
      Logger.e('Error retrying conversion task: $e');
      Utils.showSnackbar('错误', '重试转换任务时出错: $e', isError: true);
    }
  }
}

final convertProvider = NotifierProvider<ConvertNotifier, ConvertState>(
  ConvertNotifier.new,
);
