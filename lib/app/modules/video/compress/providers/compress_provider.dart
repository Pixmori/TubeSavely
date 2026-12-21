import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:open_file/open_file.dart';
import 'package:path/path.dart' as p;

import '../../../../core/i18n/app_strings.dart';
import '../../../../core/providers/app_services_providers.dart';
import '../../../../data/models/video_compress_model.dart';
import '../../../../services/record_service.dart';
import '../../../../services/video_compress_service.dart';
import '../../../../utils/logger.dart';
import '../../../../utils/media_export_helper.dart';
import '../../../../utils/utils.dart';

@immutable
class CompressState {
  final CompressConfig config;
  final List<CompressTask> tasks;
  final bool isProcessing;
  final String outputDir;

  const CompressState({
    this.config = const CompressConfig(),
    this.tasks = const [],
    this.isProcessing = false,
    this.outputDir = '',
  });

  double get totalSavedMB {
    final bytes = tasks.fold<int>(0, (sum, t) => sum + t.savedBytes);
    return bytes / (1024 * 1024);
  }

  int get completedCount =>
      tasks.where((t) => t.status == CompressTaskStatus.completed).length;

  CompressState copyWith({
    CompressConfig? config,
    List<CompressTask>? tasks,
    bool? isProcessing,
    String? outputDir,
  }) {
    return CompressState(
      config: config ?? this.config,
      tasks: tasks ?? this.tasks,
      isProcessing: isProcessing ?? this.isProcessing,
      outputDir: outputDir ?? this.outputDir,
    );
  }
}

class CompressNotifier extends Notifier<CompressState> {
  late final VideoCompressService _compressService;
  late final RecordService _recordService;
  final Set<String> _activeTaskIds = <String>{};
  final Set<String> _canceledTaskIds = <String>{};

  @override
  CompressState build() {
    _compressService = ref.read(videoCompressServiceProvider);
    _recordService = ref.read(recordServiceProvider);
    Future.microtask(_initOutputDir);
    ref.onDispose(() {
      for (final taskId in _activeTaskIds) {
        _compressService.cancelTask(taskId);
      }
      _activeTaskIds.clear();
      _canceledTaskIds.clear();
    });
    return const CompressState();
  }

  void _recordCompression(CompressTask task) {
    unawaited(
      _recordService
          .recordCompression(task: task)
          .then<void>((_) {}, onError: (Object e, StackTrace _) {
            Logger.w('Failed to record compression history: $e');
          }),
    );
  }

  Future<void> _initOutputDir() async {
    final dir = await _compressService.getDefaultOutputDir();
    if (!ref.mounted) return;
    state = state.copyWith(outputDir: dir);
  }

  /// 在设置页修改根目录后同步刷新未自定义过的压缩输出目录
  Future<void> syncDefaultOutputDir() async {
    if (state.config.customOutputDir != null &&
        state.config.customOutputDir!.isNotEmpty) {
      return;
    }
    await _initOutputDir();
  }

  Future<void> chooseOutputDir() async {
    final selectedDir = await FilePicker.getDirectoryPath();
    if (selectedDir != null && selectedDir.isNotEmpty) {
      state = state.copyWith(
        outputDir: selectedDir,
        config: state.config.copyWith(customOutputDir: selectedDir),
      );
    }
  }

  Future<void> openOutputFolder() async {
    if (state.outputDir.isNotEmpty) {
      final dir = Directory(state.outputDir);
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      await OpenFile.open(state.outputDir);
    }
  }

  void setPreset(CompressPreset preset) {
    state = state.copyWith(
      config: state.config.copyWith(
        preset: preset,
        crf: CompressConfig.defaultCrfFor(preset),
        resolution: CompressConfig.defaultResolutionFor(preset),
      ),
    );
  }

  void setResolution(CompressResolution resolution) {
    state = state.copyWith(
      config: state.config.copyWith(resolution: resolution),
    );
  }

  void setCodec(VideoCodecType codec) {
    state = state.copyWith(
      config: state.config.copyWith(codec: codec),
    );
  }

  void setCrf(int crf) {
    state = state.copyWith(
      config: state.config.copyWith(crf: crf),
    );
  }

  void setTargetSizeMB(double mb) {
    state = state.copyWith(
      config: state.config.copyWith(targetSizeMB: mb),
    );
  }

  void setHardwareAcceleration(bool enable) {
    state = state.copyWith(
      config: state.config.copyWith(enableHardwareAcceleration: enable),
    );
  }

  Future<void> pickVideos() async {
    try {
      final result = await FilePicker.pickFiles(type: FileType.video);
      if (result.isNotEmpty) {
        final validPaths = result
            .map((f) => f.path)
            .whereType<String>()
            .where((path) => path.isNotEmpty)
            .toList();
        if (validPaths.isNotEmpty) {
          await addVideoFiles(validPaths);
        }
      }
    } catch (e) {
      Logger.e('Error picking videos: $e');
      Utils.showSnackbar(AppStrings.tr('error'), AppStrings.tr('compress_pick_error', params: {'error': '$e'}));
    }
  }

  Future<void> addVideoFiles(List<String> filePaths) async {
    for (final path in filePaths) {
      if (state.tasks.any((t) =>
          t.sourcePath == path && t.status != CompressTaskStatus.completed)) {
        continue;
      }

      final file = File(path);
      if (!await file.exists()) continue;

      final fileName = p.basename(path);
      final ext = p.extension(path);
      final nameWithoutExt = p.basenameWithoutExtension(path);

      final info = await _compressService.probeVideoInfo(path);
      final customDir = state.config.customOutputDir?.trim();
      final outDir = (customDir != null && customDir.isNotEmpty)
          ? customDir
          : await _compressService.getDefaultOutputDir();
      final targetPath = p.join(outDir, '${nameWithoutExt}_compressed$ext');

      final task = CompressTask(
        id: '${DateTime.now().microsecondsSinceEpoch}_${state.tasks.length + 1}',
        sourcePath: path,
        targetPath: targetPath,
        fileName: fileName,
        sourceSizeBytes: info['size'] as int,
        durationSeconds: (info['duration'] as num).toDouble(),
        width: info['width'] as int,
        height: info['height'] as int,
        config: state.config,
        createdAt: DateTime.now(),
      );

      state = state.copyWith(tasks: [...state.tasks, task]);
    }
  }

  void _updateTask(
    String taskId,
    CompressTask Function(CompressTask current) updater,
  ) {
    final idx = state.tasks.indexWhere((t) => t.id == taskId);
    if (idx == -1) return;
    final next = [...state.tasks];
    next[idx] = updater(next[idx]);
    state = state.copyWith(tasks: next);
  }

  Future<void> startBatchCompress() async {
    if (state.isProcessing) return;

    final pendingTasks = state.tasks
        .where((t) => t.status == CompressTaskStatus.pending)
        .toList();
    if (pendingTasks.isEmpty) {
      Utils.showSnackbar(AppStrings.tr('tips'), AppStrings.tr('compress_no_pending_tasks'));
      return;
    }

    state = state.copyWith(isProcessing: true);

    try {
      final taskIds = state.tasks
          .where((t) => t.status == CompressTaskStatus.pending)
          .map((t) => t.id)
          .toList();

      for (final taskId in taskIds) {
        final currentTask =
            state.tasks.where((t) => t.id == taskId).firstOrNull;
        if (currentTask == null ||
            currentTask.status != CompressTaskStatus.pending) {
          continue;
        }

        _activeTaskIds.add(taskId);
        _updateTask(
          taskId,
          (t) => t.copyWith(
            status: CompressTaskStatus.compressing,
            config: state.config,
          ),
        );

        try {
          final startedTask =
              state.tasks.firstWhere((t) => t.id == taskId);
          final output = await _compressService.compressVideo(
            task: startedTask,
            onProgress: (progress, speed, eta) {
              _updateTask(taskId, (t) {
                if (t.status != CompressTaskStatus.compressing) return t;
                return t.copyWith(progress: progress, speed: speed, eta: eta);
              });
            },
          );

          _activeTaskIds.remove(taskId);
          if (_canceledTaskIds.remove(taskId)) {
            continue;
          }
          _updateTask(
            taskId,
            (t) => t.copyWith(
              status: CompressTaskStatus.completed,
              progress: 1.0,
              targetPath: output.path,
              targetSizeBytes: output.bytes,
              completedAt: DateTime.now(),
            ),
          );
          final finished =
              state.tasks.where((t) => t.id == taskId).firstOrNull;
          if (finished != null) {
            _recordCompression(finished);
          }
        } catch (e) {
          _activeTaskIds.remove(taskId);
          if (_canceledTaskIds.remove(taskId)) {
            continue;
          }
          Logger.e('Compression error for ${currentTask.fileName}: $e');
          _updateTask(
            taskId,
            (t) => t.copyWith(
              status: CompressTaskStatus.failed,
              errorMessage: e.toString(),
              completedAt: DateTime.now(),
            ),
          );
          final failed =
              state.tasks.where((t) => t.id == taskId).firstOrNull;
          if (failed != null) {
            _recordCompression(failed);
          }
        }
      }
    } finally {
      state = state.copyWith(isProcessing: false);
    }
  }

  void cancelTask(String taskId, {bool recordPending = false}) {
    final existing = state.tasks.where((t) => t.id == taskId).firstOrNull;
    final wasRunning = _activeTaskIds.remove(taskId);
    if (wasRunning) {
      _canceledTaskIds.add(taskId);
    }
    _compressService.cancelTask(taskId);
    if (existing != null &&
        (existing.status == CompressTaskStatus.pending ||
            existing.status == CompressTaskStatus.compressing ||
            existing.status == CompressTaskStatus.analyzing)) {
      final isRunningStatus =
          existing.status == CompressTaskStatus.compressing ||
              existing.status == CompressTaskStatus.analyzing ||
              wasRunning;
      final canceledTask = existing.copyWith(
        status: CompressTaskStatus.canceled,
        errorMessage: AppStrings.tr('status_canceled'),
        completedAt: DateTime.now(),
      );
      _updateTask(taskId, (_) => canceledTask);
      if (isRunningStatus || recordPending) {
        _recordCompression(canceledTask);
      }
    }
  }

  Future<void> retryTask(String taskId) async {
    _updateTask(
      taskId,
      (t) => t.copyWith(
        status: CompressTaskStatus.pending,
        progress: 0.0,
        errorMessage: null,
      ),
    );
    await startBatchCompress();
  }

  Future<void> addAndStart(List<String> filePaths) async {
    await addVideoFiles(filePaths);
    await startBatchCompress();
  }

  void removeTask(String taskId) {
    cancelTask(taskId, recordPending: false);
    state = state.copyWith(
      tasks: state.tasks.where((t) => t.id != taskId).toList(),
    );
  }

  void clearCompleted() {
    state = state.copyWith(
      tasks: state.tasks
          .where((t) =>
              t.status != CompressTaskStatus.completed &&
              t.status != CompressTaskStatus.failed &&
              t.status != CompressTaskStatus.canceled)
          .toList(),
    );
  }

  Future<void> openFile(String targetPath) async {
    if (await File(targetPath).exists()) {
      await OpenFile.open(targetPath);
    } else {
      Utils.showSnackbar(AppStrings.tr('tips'), AppStrings.tr('file_not_exist'));
    }
  }

  Future<void> exportFile(String targetPath) async {
    await MediaExportHelper.exportFile(targetPath);
  }
}

final compressProvider = NotifierProvider<CompressNotifier, CompressState>(
  CompressNotifier.new,
);
