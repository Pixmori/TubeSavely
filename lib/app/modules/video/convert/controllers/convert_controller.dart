import 'dart:io';

import 'package:file_picker/file_picker.dart';
// import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:open_file/open_file.dart';
import 'package:path_provider/path_provider.dart';
import 'package:tubesavely/app/data/models/download_task_model.dart';
import 'package:tubesavely/app/data/repositories/video_converter_repository.dart';
import 'package:tubesavely/app/services/download_service.dart';
import 'package:tubesavely/app/services/video_converter_service.dart';
import 'package:tubesavely/app/utils/logger.dart';
import 'package:tubesavely/app/utils/media_export_helper.dart';
import 'package:tubesavely/app/utils/utils.dart';

class ConvertController extends GetxController {
  final VideoConverterRepository _videoConverterRepository =
      Get.find<VideoConverterRepository>();
  final VideoConverterService _videoConverterService =
      Get.find<VideoConverterService>();

  // 选择的视频文件
  final RxList<File> selectedFiles = <File>[].obs;

  // 转换任务列表
  final RxList<ConversionTask> conversionTasks = <ConversionTask>[].obs;

  // 选择的格式
  final RxString selectedFormat = 'mp4'.obs;

  // 选择的分辨率
  final RxString selectedResolution = '原画质'.obs;

  // 可用的格式
  final List<String> availableFormats = [
    'mp4',
    'mkv',
    'avi',
    'mov',
    'webm',
    'mp3'
  ];

  // 可用的分辨率
  final List<String> availableResolutions = [
    '原画质',
    '480p',
    '720p',
    '1080p',
    '2K',
    '4K'
  ];

  // 是否正在加载
  final RxBool isLoading = false.obs;

  @override
  void onInit() {
    super.onInit();
    _loadConversionTasks();
    final args = Get.arguments;
    if (args is Map && args['filePath'] is String) {
      addDownloadedFile(args['filePath'] as String);
    }
  }

  /// 获取本地已下载且文件存在的任务列表
  List<DownloadTaskModel> getCompletedDownloads() {
    if (!Get.isRegistered<DownloadService>()) return [];
    return Get.find<DownloadService>().tasks.where((task) {
      final path = task.savePath;
      return task.status == DownloadStatus.completed &&
          path != null &&
          path.isNotEmpty &&
          File(path).existsSync();
    }).toList();
  }

  /// 从已下载任务中导入文件（去重）
  void addDownloadedFile(String filePath) {
    final file = File(filePath);
    if (!file.existsSync()) {
      Utils.showSnackbar('提示', '文件不存在，无法导入', isError: true);
      return;
    }
    if (!selectedFiles.any((f) => f.path == filePath)) {
      selectedFiles.add(file);
    }
  }

  // 加载转换任务
  void _loadConversionTasks() {
    conversionTasks.assignAll(_videoConverterService.getTasks());
    // 监听任务列表变化
    ever(_videoConverterService.conversionTasks, (tasks) {
      conversionTasks.assignAll(tasks);
    });
  }

  // 选择视频文件
  Future<void> pickVideoFiles() async {
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.video,
      );

      if (result.isNotEmpty) {
        final files = result
            .where((file) => file.path != null)
            .map((file) => File(file.path!))
            .toList();

        if (files.isNotEmpty) {
          selectedFiles.addAll(files);
        }
      }
    } catch (e) {
      Logger.e('Error picking video files: $e');
      Utils.showSnackbar('错误', '选择视频文件时出错: $e', isError: true);
    }
  }

  // 移除选择的文件
  void removeFile(File file) {
    selectedFiles.remove(file);
  }

  // 清空选择的文件
  void clearFiles() {
    selectedFiles.clear();
  }

  // 设置格式
  void setFormat(String format) {
    selectedFormat.value = format;
  }

  // 设置分辨率
  void setResolution(String resolution) {
    selectedResolution.value = resolution;
  }

  // 转换视频
  Future<bool> convertVideo(File file, {bool showSuccessToast = true}) async {
    try {
      isLoading.value = true;

      final task = await _videoConverterRepository.createConversionTask(
        sourceFilePath: file.path,
        format: selectedFormat.value,
        resolution: selectedResolution.value,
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
      isLoading.value = false;
    }
  }

  // 转换所有选择的视频
  Future<void> convertAllVideos() async {
    if (selectedFiles.isEmpty) {
      Utils.showSnackbar('提示', '请先选择视频文件');
      return;
    }

    try {
      isLoading.value = true;

      var addedCount = 0;
      for (final file in List<File>.from(selectedFiles)) {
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
      isLoading.value = false;
    }
  }

  // 取消转换任务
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

  // 删除转换任务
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

  // 打开输出文件夹
  Future<void> openOutputFolder() async {
    try {
      final appDir = await getApplicationDocumentsDirectory();
      final convertDir = Directory('${appDir.path}/converted');

      if (await convertDir.exists()) {
        if (Platform.isAndroid) {
          // 在 Android 上使用 Storage Access Framework 打开文件夹
          final List<ConversionTask> tasks =
              _videoConverterRepository.getConversionTasks();
          if (tasks.isNotEmpty) {
            // 尝试打开最新转换文件的文件夹
            final completedTasks = tasks
                .where((task) => task.status == ConversionStatus.completed)
                .toList();
            if (completedTasks.isEmpty) {
              Utils.showSnackbar('提示', '没有已完成的转换任务');
              return;
            }

            final latestTask = completedTasks.reduce((a, b) =>
                (a.updatedAt ?? DateTime.now())
                        .isAfter(b.updatedAt ?? DateTime.now())
                    ? a
                    : b);

            if (latestTask.targetFilePath.isNotEmpty) {
              final file = File(latestTask.targetFilePath);
              if (await file.exists()) {
                // 打开文件所在的文件夹
                await OpenFile.open(file.path);
                return;
              }
            }
          }

          // 如果没有文件或无法打开，显示提示
          Utils.showSnackbar('提示', '转换文件保存在: ${convertDir.path}');
        } else if (Platform.isIOS) {
          // 在 iOS 上使用文件共享打开最新转换的文件
          final List<ConversionTask> tasks =
              _videoConverterRepository.getConversionTasks();
          if (tasks.isNotEmpty) {
            final completedTasks = tasks
                .where((task) => task.status == ConversionStatus.completed);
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
          }

          Utils.showSnackbar('提示', '转换文件保存在: ${convertDir.path}');
        } else {
          // 在桌面平台上，我们可以直接打开文件夹
          await OpenFile.open(convertDir.path);
        }
      } else {
        // 如果文件夹不存在，创建它
        await convertDir.create(recursive: true);
        Utils.showSnackbar('提示', '输出文件夹已创建: ${convertDir.path}');
      }
    } catch (e) {
      Logger.e('Error opening output folder: $e');
      Utils.showSnackbar('错误', '打开输出文件夹时出错: $e', isError: true);
    }
  }

  // 打开文件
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

  // 打开文件所在位置
  Future<void> openFileLocation(String filePath) async {
    try {
      final file = File(filePath);
      if (await file.exists()) {
        final directory = file.parent;

        if (Platform.isAndroid || Platform.isIOS) {
          // 移动平台上，显示文件路径
          Utils.showSnackbar('文件位置', directory.path);

          // 尝试打开文件管理器（可能不支持）
          try {
            await OpenFile.open(directory.path);
          } catch (e) {
            Logger.d('无法直接打开文件夹，这在移动平台上是正常的: $e');
          }
        } else {
          // 桌面平台上，直接打开文件夹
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

  /// 导出转换产物到系统相册/下载目录
  Future<void> exportFile(String filePath) async {
    await MediaExportHelper.exportFile(filePath);
  }

  // 重试转换任务
  Future<void> retryTask(ConversionTask task) async {
    try {
      // 先删除旧任务
      await _videoConverterRepository.deleteConversionTask(task.id);

      // 创建新任务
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
