import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:open_file/open_file.dart';

import '../../../../core/i18n/app_strings.dart';
import '../../../../core/providers/app_services_providers.dart';
import '../../../../data/models/download_task_model.dart';
import '../../../../data/providers/storage_provider.dart';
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
    'aac',
    'flac',
    'wav',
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
  late final StorageProvider _storageProvider;

  @override
  ConvertState build() {
    _videoConverterRepository = ref.read(videoConverterRepositoryProvider);
    _videoConverterService = ref.read(videoConverterServiceProvider);
    _downloadService = ref.read(downloadServiceProvider);
    _storageProvider = ref.read(storageProvider);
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
      Utils.showSnackbar(AppStrings.tr('tips'), AppStrings.tr('convert_file_missing_import'), isError: true);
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
      Utils.showSnackbar(AppStrings.tr('error'), AppStrings.tr('convert_pick_file_error', params: {'error': '$e'}), isError: true);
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
          Utils.showSnackbar(AppStrings.tr('success'), AppStrings.tr('convert_added_to_queue'));
        }
        removeFile(file);
        return true;
      } else {
        Utils.showSnackbar(AppStrings.tr('error'), AppStrings.tr('convert_create_fail'), isError: true);
        return false;
      }
    } catch (e) {
      Logger.e('Error converting video: $e');
      Utils.showSnackbar(
        AppStrings.tr('error'),
        '${AppStrings.tr('convert_failed')}: $e',
        isError: true,
      );
      return false;
    } finally {
      state = state.copyWith(isLoading: false);
    }
  }

  Future<void> convertAllVideos() async {
    if (state.selectedFiles.isEmpty) {
      Utils.showSnackbar(AppStrings.tr('tips'), AppStrings.tr('convert_select_file_first'));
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
        Utils.showSnackbar(AppStrings.tr('success'), AppStrings.tr('convert_all_added'));
      }
    } catch (e) {
      Logger.e('Error converting all videos: $e');
      Utils.showSnackbar(AppStrings.tr('error'), AppStrings.tr('convert_error_detail', params: {'error': '$e'}), isError: true);
    } finally {
      state = state.copyWith(isLoading: false);
    }
  }

  Future<void> cancelTask(String taskId) async {
    try {
      final success =
          await _videoConverterRepository.cancelConversionTask(taskId);
      if (success) {
        Utils.showSnackbar(AppStrings.tr('success'), AppStrings.tr('convert_canceled_ok'));
      } else {
        Utils.showSnackbar(AppStrings.tr('error'), AppStrings.tr('convert_cancel_fail'), isError: true);
      }
    } catch (e) {
      Logger.e('Error canceling conversion task: $e');
      Utils.showSnackbar(AppStrings.tr('error'), AppStrings.tr('convert_cancel_error', params: {'error': '$e'}), isError: true);
    }
  }

  Future<void> deleteTask(String taskId, {bool deleteFile = false}) async {
    try {
      final success = await _videoConverterRepository.deleteConversionTask(
        taskId,
        deleteFile: deleteFile,
      );
      if (success) {
        Utils.showSnackbar(AppStrings.tr('success'), AppStrings.tr('convert_deleted_ok'));
      } else {
        Utils.showSnackbar(AppStrings.tr('error'), AppStrings.tr('convert_delete_fail'), isError: true);
      }
    } catch (e) {
      Logger.e('Error deleting conversion task: $e');
      Utils.showSnackbar(AppStrings.tr('error'), AppStrings.tr('convert_delete_error', params: {'error': '$e'}), isError: true);
    }
  }

  Future<void> openOutputFolder() async {
    try {
      final convertPath = await _storageProvider.resolveConvertedDir();
      final convertDir = Directory(convertPath);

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
          Utils.showSnackbar(AppStrings.tr('tips'), AppStrings.tr('convert_saved_in', params: {'path': convertDir.path}));
        } else {
          await OpenFile.open(convertDir.path);
        }
      } else {
        await convertDir.create(recursive: true);
        Utils.showSnackbar(AppStrings.tr('tips'), AppStrings.tr('convert_dir_created', params: {'path': convertDir.path}));
      }
    } catch (e) {
      Logger.e('Error opening output folder: $e');
      Utils.showSnackbar(AppStrings.tr('error'), AppStrings.tr('convert_open_dir_error', params: {'error': '$e'}), isError: true);
    }
  }

  Future<void> openFile(String filePath) async {
    try {
      final file = File(filePath);
      if (await file.exists()) {
        await OpenFile.open(filePath);
      } else {
        Utils.showSnackbar(AppStrings.tr('error'), AppStrings.tr('file_not_exist'), isError: true);
      }
    } catch (e) {
      Logger.e('Error opening file: $e');
      Utils.showSnackbar(AppStrings.tr('error'), AppStrings.tr('open_file_error', params: {'error': '$e'}), isError: true);
    }
  }

  Future<void> openFileLocation(String filePath) async {
    try {
      final file = File(filePath);
      if (await file.exists()) {
        final directory = file.parent;
        if (Platform.isAndroid || Platform.isIOS) {
          Utils.showSnackbar(AppStrings.tr('file_location'), directory.path);
          try {
            await OpenFile.open(directory.path);
          } catch (e) {
            Logger.d('无法直接打开文件夹，这在移动平台上是正常的: $e');
          }
        } else {
          await OpenFile.open(directory.path);
        }
      } else {
        Utils.showSnackbar(AppStrings.tr('error'), AppStrings.tr('file_not_exist'), isError: true);
      }
    } catch (e) {
      Logger.e('Error opening file location: $e');
      Utils.showSnackbar(AppStrings.tr('error'), AppStrings.tr('open_location_error', params: {'error': '$e'}), isError: true);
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
        Utils.showSnackbar(AppStrings.tr('success'), AppStrings.tr('convert_requeued'));
      } else {
        Utils.showSnackbar(AppStrings.tr('error'), AppStrings.tr('convert_retry_fail'), isError: true);
      }
    } catch (e) {
      Logger.e('Error retrying conversion task: $e');
      Utils.showSnackbar(AppStrings.tr('error'), AppStrings.tr('convert_retry_error', params: {'error': '$e'}), isError: true);
    }
  }
}

final convertProvider = NotifierProvider<ConvertNotifier, ConvertState>(
  ConvertNotifier.new,
);
