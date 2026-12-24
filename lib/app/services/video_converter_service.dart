import 'dart:io';
import 'dart:async';
import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import '../core/providers/app_provider_container.dart';
import '../core/providers/app_services_providers.dart' as providers;
import '../data/providers/storage_provider.dart';
import '../utils/logger.dart';
import '../utils/utils.dart';
import 'record_service.dart';
import 'video_processing/desktop_video_processing_service.dart';
import 'video_processing/video_processing_service.dart';
import 'video_processing/video_processing_factory.dart';
import 'package:tubesavely/app/core/i18n/app_strings.dart';

/// 视频转换任务状态
enum ConversionStatus {
  pending, // 等待中
  converting, // 转换中
  completed, // 已完成
  failed, // 失败
  canceled // 已取消
}

/// 视频转换任务模型
class ConversionTask {
  final String id;
  final String sourceFilePath;
  final String targetFilePath;
  final String format;
  final String resolution;
  final int bitrate;
  final ConversionStatus status;
  final DateTime createdAt;
  final DateTime? updatedAt;
  final DateTime? completedAt;
  final double progress;
  final String? errorMessage;
  final String? statusMessage;
  final int? speed; // 转换速度，单位kbps

  ConversionTask({
    required this.id,
    required this.sourceFilePath,
    required this.targetFilePath,
    required this.format,
    required this.resolution,
    required this.bitrate,
    this.status = ConversionStatus.pending,
    required this.createdAt,
    this.updatedAt,
    this.completedAt,
    this.progress = 0.0,
    this.errorMessage,
    this.statusMessage,
    this.speed,
  });

  ConversionTask copyWith({
    String? id,
    String? sourceFilePath,
    String? targetFilePath,
    String? format,
    String? resolution,
    int? bitrate,
    ConversionStatus? status,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? completedAt,
    double? progress,
    String? errorMessage,
    String? statusMessage,
    int? speed,
  }) {
    return ConversionTask(
      id: id ?? this.id,
      sourceFilePath: sourceFilePath ?? this.sourceFilePath,
      targetFilePath: targetFilePath ?? this.targetFilePath,
      format: format ?? this.format,
      resolution: resolution ?? this.resolution,
      bitrate: bitrate ?? this.bitrate,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      completedAt: completedAt ?? this.completedAt,
      progress: progress ?? this.progress,
      errorMessage: errorMessage ?? this.errorMessage,
      statusMessage: statusMessage ?? this.statusMessage,
      speed: speed ?? this.speed,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'sourceFilePath': sourceFilePath,
      'targetFilePath': targetFilePath,
      'format': format,
      'resolution': resolution,
      'bitrate': bitrate,
      'status': status.index,
      'createdAt': createdAt.millisecondsSinceEpoch,
      'updatedAt': updatedAt?.millisecondsSinceEpoch,
      'completedAt': completedAt?.millisecondsSinceEpoch,
      'progress': progress,
      'errorMessage': errorMessage,
      'statusMessage': statusMessage,
      'speed': speed,
    };
  }

  factory ConversionTask.fromJson(Map<String, dynamic> json) {
    return ConversionTask(
      id: json['id'],
      sourceFilePath: json['sourceFilePath'],
      targetFilePath: json['targetFilePath'],
      format: json['format'],
      resolution: json['resolution'],
      bitrate: json['bitrate'],
      status: ConversionStatus.values[json['status']],
      createdAt: DateTime.fromMillisecondsSinceEpoch(json['createdAt']),
      updatedAt: json['updatedAt'] != null
          ? DateTime.fromMillisecondsSinceEpoch(json['updatedAt'])
          : null,
      completedAt: json['completedAt'] != null
          ? DateTime.fromMillisecondsSinceEpoch(json['completedAt'])
          : null,
      progress: json['progress'],
      errorMessage: json['errorMessage'],
      statusMessage: json['statusMessage'],
      speed: json['speed'],
    );
  }
}

/// 视频转换服务
///
/// 负责管理视频转换任务，包括创建、取消和删除任务
class VideoConverterService with ChangeNotifier {
  final StorageProvider _storageProvider;
  final RecordService _recordService;
  final Directory? _outputDirectory;
  late final VideoProcessingService _videoProcessingService;

  VideoConverterService({
    StorageProvider? storageProvider,
    RecordService? recordService,
    VideoProcessingService? videoProcessingService,
    Directory? outputDirectory,
  })  : _storageProvider = storageProvider ??
            appProviderContainer.read(providers.storageProvider),
        _recordService = recordService ??
            appProviderContainer.read(providers.recordServiceProvider),
        _outputDirectory = outputDirectory {
    _videoProcessingService =
        videoProcessingService ?? VideoProcessingFactory.getService();
    currentTask.addListener(notifyListeners);
    isConverting.addListener(notifyListeners);
  }

  void _recordConversion(
    ConversionTask task, {
    int? sourceSizeBytes,
    int? outputSizeBytes,
  }) {
    unawaited(
      _recordService
          .recordConversion(
            task: task,
            sourceSizeBytes: sourceSizeBytes,
            outputSizeBytes: outputSizeBytes,
          )
          .then<void>((_) {}, onError: (Object e, StackTrace _) {
            Logger.w('Failed to record conversion history: $e');
          }),
    );
  }

  // 当前转换任务列表
  final List<ConversionTask> conversionTasks = <ConversionTask>[];

  // 当前正在执行的任务
  final ValueNotifier<ConversionTask?> currentTask =
      ValueNotifier<ConversionTask?>(null);

  // 是否正在转换
  final ValueNotifier<bool> isConverting = ValueNotifier<bool>(false);

  int _lastTaskId = 0;
  Completer<void>? _activeCancellation;
  Completer<void>? _activeCompletion;

  /// 初始化服务
  Future<VideoConverterService> init() async {
    Logger.d('VideoConverterService initialized');

    // 检查服务是否可用
    final isAvailable = await _videoProcessingService.isAvailable();
    Logger.d('Video processing service available: $isAvailable');

    // 加载已有的转换任务
    await _loadTasks();

    return this;
  }

  /// 创建视频转换任务
  ///
  /// [sourceFilePath] 源文件路径
  /// [format] 目标格式
  /// [resolution] 分辨率
  /// [bitrate] 比特率
  /// 返回创建的转换任务
  Future<ConversionTask?> createTask({
    required String sourceFilePath,
    required String format,
    String resolution = '720p',
    int bitrate = 1500,
  }) async {
    try {
      // 检查源文件是否存在
      final sourceFile = File(sourceFilePath);
      if (!await sourceFile.exists()) {
        throw Exception('Source file does not exist: $sourceFilePath');
      }

      // 检查 FFmpeg 环境是否就绪，未安装则弹出友好引导
      final isAvailable = await _videoProcessingService.isAvailable();
      if (!isAvailable) {
        if (_videoProcessingService is DesktopVideoProcessingService) {
          final installed = await _videoProcessingService.promptInstallFFmpeg();
          if (!installed) {
            Utils.showSnackbar(AppStrings.tr('tips'), AppStrings.tr('ffmpeg_not_found'));
            return null;
          }
        }
      }

      // 创建唯一ID
      final now = DateTime.now().microsecondsSinceEpoch;
      _lastTaskId = now > _lastTaskId ? now : _lastTaskId + 1;
      final taskId = _lastTaskId.toString();

      // 创建目标文件路径
      final targetFilePath = await _getTargetFilePath(sourceFilePath, format, taskId);

      // 创建转换任务
      final ConversionTask task = ConversionTask(
        id: taskId,
        sourceFilePath: sourceFilePath,
        targetFilePath: targetFilePath,
        format: format,
        resolution: resolution,
        bitrate: bitrate,
        status: ConversionStatus.pending,
        createdAt: DateTime.now(),
      );

      // 保存任务
      await _addTask(task);

      // 如果当前没有正在执行的任务，则开始执行
      unawaited(_processNextTask());

      return task;
    } catch (e) {
      Logger.e('Error creating conversion task: $e');
      Utils.showSnackbar(AppStrings.tr('convert_failed'), e.toString(), isError: true);
      return null;
    }
  }

  /// 取消转换任务
  ///
  /// [taskId] 任务ID
  /// 返回是否成功
  Future<bool> cancelTask(String taskId) async {
    try {
      final taskIndex = conversionTasks.indexWhere((task) => task.id == taskId);

      if (taskIndex != -1) {
        final task = conversionTasks[taskIndex];

        // 只有等待中或转换中的任务才能取消
        if (task.status != ConversionStatus.pending &&
            task.status != ConversionStatus.converting) {
          return false;
        }

        if (currentTask.value?.id == taskId) {
          final cancellation = _activeCancellation;
          if (cancellation == null) return false;
          if (!cancellation.isCompleted) cancellation.complete();
          await _activeCompletion!.future;
          return getTask(taskId)?.status == ConversionStatus.canceled;
        }

        // 更新任务状态
        final updatedTask = task.copyWith(
          status: ConversionStatus.canceled,
          updatedAt: DateTime.now(),
        );

        await _updateTask(updatedTask);
        _recordConversion(updatedTask);

        return true;
      }

      return false;
    } catch (e) {
      Logger.e('Error canceling conversion task: $e');
      return false;
    }
  }

  /// 删除转换任务
  ///
  /// [taskId] 任务ID
  /// [deleteFile] 是否同时删除文件
  /// 返回是否成功
  Future<bool> deleteTask(String taskId, {bool deleteFile = false}) async {
    try {
      final taskIndex = conversionTasks.indexWhere((task) => task.id == taskId);

      if (taskIndex != -1) {
        var task = conversionTasks[taskIndex];

        // 如果是当前正在执行的任务，则先取消
        if (currentTask.value?.id == taskId) {
          final completion = _activeCompletion!.future;
          await cancelTask(taskId);
          await completion;
          final finishedTask = getTask(taskId);
          if (finishedTask == null) return false;
          task = finishedTask;
        }

        // 如果需要删除文件
        if (deleteFile &&
            task.status == ConversionStatus.completed &&
            task.targetFilePath.isNotEmpty &&
            !conversionTasks.any((other) =>
                other.id != taskId && other.targetFilePath == task.targetFilePath)) {
          final file = File(task.targetFilePath);
          if (await file.exists()) {
            await file.delete();
          }
        }

        // 从存储中删除任务
        await _removeTask(taskId);

        return true;
      }

      return false;
    } catch (e) {
      Logger.e('Error deleting conversion task: $e');
      return false;
    }
  }

  /// 获取转换任务列表
  List<ConversionTask> getTasks() {
    return conversionTasks;
  }

  /// 获取转换任务
  ///
  /// [taskId] 任务ID
  /// 返回转换任务，未找到返回null
  ConversionTask? getTask(String taskId) {
    final index = conversionTasks.indexWhere((task) => task.id == taskId);
    if (index != -1) {
      return conversionTasks[index];
    }
    return null;
  }

  /// 加载任务列表
  Future<void> _loadTasks() async {
    try {
      final tasks = _storageProvider.getConversionTasks();
      conversionTasks
        ..clear()
        ..addAll(tasks);
      notifyListeners();

      // 检查是否有未完成的任务
      final pendingTasks = tasks
          .where((task) =>
              task.status == ConversionStatus.pending ||
              task.status == ConversionStatus.converting)
          .toList();

      if (pendingTasks.isNotEmpty) {
        // 将所有未完成任务重置为等待状态
        for (final task in pendingTasks) {
          final updatedTask = task.copyWith(
            status: ConversionStatus.pending,
            updatedAt: DateTime.now(),
          );
          await _updateTask(updatedTask);
        }

        // 开始处理下一个任务
        unawaited(_processNextTask());
      }
    } catch (e) {
      Logger.e('Error loading conversion tasks: $e');
    }
  }

  /// 添加任务到列表和存储
  Future<void> _addTask(ConversionTask task) async {
    conversionTasks.add(task);
    notifyListeners();
    await _storageProvider.addConversionTask(task);
  }

  /// 更新任务
  Future<void> _updateTask(ConversionTask task, {bool saveToStorage = true}) async {
    final index = conversionTasks.indexWhere((t) => t.id == task.id);
    if (index != -1) {
      conversionTasks[index] = task;
      notifyListeners();
      if (saveToStorage) {
        await _storageProvider.updateConversionTask(task);
      }
    }
  }

  /// 从列表和存储中移除任务
  Future<void> _removeTask(String taskId) async {
    conversionTasks.removeWhere((task) => task.id == taskId);
    notifyListeners();
    await _storageProvider.removeConversionTask(taskId);
  }

  /// 获取目标文件路径
  Future<String> _getTargetFilePath(
      String sourceFilePath, String format, String taskId) async {
    final sourceFileNameWithoutExt = p.basenameWithoutExtension(sourceFilePath);

    // 优先使用注入目录（测试），否则统一走 <根目录>/converted
    final convertDir = _outputDirectory ??
        Directory(await _storageProvider.resolveConvertedDir());

    // 确保目录存在
    if (!await convertDir.exists()) {
      await convertDir.create(recursive: true);
    }

    final stem = '${sourceFileNameWithoutExt}_converted_$taskId';
    var path = p.join(convertDir.path, '$stem.$format');
    var suffix = 1;
    while (await FileSystemEntity.type(path) != FileSystemEntityType.notFound ||
        conversionTasks.any((task) => task.targetFilePath == path)) {
      path = p.join(convertDir.path, '${stem}_${suffix++}.$format');
    }
    return path;
  }

  /// 处理下一个任务
  Future<void> _processNextTask() async {
    if (_activeCompletion != null) return;
    final task = conversionTasks.firstWhereOrNull(
      (task) => task.status == ConversionStatus.pending,
    );
    if (task == null) return;

    final cancellation = Completer<void>();
    final completion = Completer<void>();
    _activeCancellation = cancellation;
    _activeCompletion = completion;
    currentTask.value = task;
    isConverting.value = true;

    try {
      await _convertVideo(task, cancellation);
      if (cancellation.isCompleted) {
        final canceledTask = (getTask(task.id) ?? task).copyWith(
          status: ConversionStatus.canceled,
          updatedAt: DateTime.now(),
        );
        await _updateTask(canceledTask);
        _recordConversion(canceledTask);
      }
    } catch (e) {
      Logger.e('Error processing conversion task ${task.id}: $e');
    } finally {
      _activeCancellation = null;
      currentTask.value = null;
      isConverting.value = false;
      _activeCompletion = null;
      completion.complete();
      unawaited(_processNextTask());
    }
  }

  /// 转换视频
  Future<void> _convertVideo(
    ConversionTask task,
    Completer<void> cancellation,
  ) async {
    Directory? temporaryDirectory;
    String? reservedOutput;
    int? sourceSizeBytes;
    try {
      var updatedTask = task.copyWith(
        status: ConversionStatus.converting,
        progress: 0.0,
        updatedAt: DateTime.now(),
      );
      await _updateTask(updatedTask);
      if (cancellation.isCompleted) return;

      final sourceFile = File(task.sourceFilePath);
      if (!await sourceFile.exists()) {
        throw Exception('Source file does not exist: ${task.sourceFilePath}');
      }
      sourceSizeBytes = await sourceFile.length();
      if (sourceSizeBytes <= 0) {
        throw Exception('Source file is empty: ${task.sourceFilePath}');
      }
      try {
        final randomAccessFile = await sourceFile.open(mode: FileMode.read);
        await randomAccessFile.close();
      } catch (e) {
        throw Exception('Source file is not readable: ${task.sourceFilePath}, Error: $e');
      }

      final mediaInfo =
          await _videoProcessingService.getMediaInfo(task.sourceFilePath);
      final duration = double.tryParse(mediaInfo?['duration'].toString() ?? '') ?? 0.0;
      if (cancellation.isCompleted) return;

      // 旧任务可能共用输出路径。已有成品始终保留。
      var targetPath = task.targetFilePath;
      if (await FileSystemEntity.type(targetPath) != FileSystemEntityType.notFound ||
          conversionTasks.any((other) =>
              other.id != task.id && other.targetFilePath == targetPath)) {
        targetPath = await _getTargetFilePath(task.sourceFilePath, task.format, task.id);
        updatedTask = updatedTask.copyWith(targetFilePath: targetPath);
        await _updateTask(updatedTask);
      }
      final targetFile = File(targetPath);
      try {
        await targetFile.parent.create(recursive: true);
        temporaryDirectory = await targetFile.parent.createTemp('.tubesavely-');
      } catch (e) {
        throw Exception('Target directory is not writable: ${targetFile.parent.path}, Error: $e');
      }
      if (cancellation.isCompleted) return;

      final temporaryPath = p.join(temporaryDirectory.path, p.basename(targetPath));
      final options = _buildConversionOptions(task, mediaInfo: mediaInfo);
      var lastProgressTime = DateTime.now();
      Exception? conversionError;
      final outputPath = await _videoProcessingService.convertVideo(
        task.sourceFilePath,
        temporaryPath,
        options: options,
        cancellation: cancellation.future,
        onProgress: (type, progress) {
          if (cancellation.isCompleted || _activeCancellation != cancellation ||
              duration <= 0) return;

          final clampedProgress = progress.clamp(0.0, 100.0) / 100.0;
          final now = DateTime.now();
          if (now.difference(lastProgressTime).inMilliseconds < 250 &&
              clampedProgress < 1.0) return;
          lastProgressTime = now;
          updatedTask = updatedTask.copyWith(
            progress: clampedProgress,
            statusMessage: AppStrings.tr('convert_converting_status', params: {
              'progress': (clampedProgress * 100).toStringAsFixed(1),
            }),
            updatedAt: now,
          );
          unawaited(_updateTask(updatedTask, saveToStorage: false));
        },
        onFailure: (error) => conversionError = error,
      );
      if (cancellation.isCompleted) return;
      if (outputPath == null) {
        throw conversionError ?? Exception('Conversion failed with null output path');
      }
      final outputFile = File(temporaryPath);
      final outputSizeBytes =
          await outputFile.exists() ? await outputFile.length() : 0;
      if (outputSizeBytes <= 0) {
        throw Exception('Output file does not exist or is empty: $temporaryPath');
      }
      if (cancellation.isCompleted) return;

      // 提交成品后，删除操作会等待任务完成再处理正式文件。
      _activeCancellation = null;
      await targetFile.create(exclusive: true);
      reservedOutput = targetPath;
      await outputFile.rename(targetPath);
      reservedOutput = null;
      final completedTask = updatedTask.copyWith(
        status: ConversionStatus.completed,
        progress: 1.0,
        completedAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );
      await _updateTask(completedTask);
      _recordConversion(
        completedTask,
        sourceSizeBytes: sourceSizeBytes,
        outputSizeBytes: outputSizeBytes,
      );
    } catch (e) {
      if (cancellation.isCompleted) return;
      _activeCancellation = null;
      Logger.e('Error converting video: $e');

      var message = AppStrings.tr('convert_failed');
      if (e.toString().contains('Source file does not exist')) {
        message = AppStrings.tr('convert_source_not_found');
      } else if (e.toString().contains('Source file is empty')) {
        message = AppStrings.tr('convert_source_empty');
      } else if (e.toString().contains('Source file is not readable')) {
        message = AppStrings.tr('convert_source_unreadable');
      } else if (e.toString().contains('Target directory is not writable')) {
        message = AppStrings.tr('convert_target_unwritable');
      } else if (e.toString().contains('Output file does not exist or is empty')) {
        message = AppStrings.tr('convert_output_empty');
      }

      final failedTask = (getTask(task.id) ?? task).copyWith(
        status: ConversionStatus.failed,
        errorMessage: 'Error: $e',
        updatedAt: DateTime.now(),
      );
      await _updateTask(failedTask);
      _recordConversion(failedTask, sourceSizeBytes: sourceSizeBytes);
      Utils.showSnackbar(AppStrings.tr('convert_failed'), message, isError: true);
    } finally {
      try {
        if (reservedOutput != null) await File(reservedOutput).delete();
        await temporaryDirectory?.delete(recursive: true);
      } catch (e) {
        Logger.w('Could not clean up conversion task ${task.id}: $e');
      }
    }
  }

  /// 判断当前任务是否能够采用 Stream Copy 极速直通复用模式
  bool _canUseStreamCopy(ConversionTask task, Map<String, dynamic>? mediaInfo) {
    if (mediaInfo == null) return false;

    final targetFormat = task.format.toLowerCase();
    // 仅针对常见主流支持直通的通用封装格式
    if (!['mp4', 'mkv', 'mov'].contains(targetFormat)) {
      return false;
    }

    final sourceVideoCodec = mediaInfo['codec']?.toString().toLowerCase() ?? '';
    final sourceAudioCodec = mediaInfo['audioCodec']?.toString().toLowerCase() ?? '';

    // 视频流编码需为 H.264 或 HEVC/H.265
    final isVideoCompatible = sourceVideoCodec.contains('h264') ||
        sourceVideoCodec.contains('avc') ||
        sourceVideoCodec.contains('hevc') ||
        sourceVideoCodec.contains('h265');

    if (!isVideoCompatible) return false;

    // 音频流编码为 AAC 或 MP3
    final isAudioCompatible = sourceAudioCodec.isEmpty ||
        sourceAudioCodec.contains('aac') ||
        sourceAudioCodec.contains('mp3');

    if (!isAudioCompatible) return false;

    // 分辨率检查：'原画质' 或源视频高度与目标分辨率预设高度基本一致（误差不超过 32 像素），则无需重采样缩放
    final sourceHeight = int.tryParse(mediaInfo['height']?.toString() ?? '0') ?? 0;
    if (task.resolution != '原画质' && sourceHeight > 0) {
      int targetHeight = 720;
      switch (task.resolution) {
        case '480p':
          targetHeight = 480;
          break;
        case '720p':
          targetHeight = 720;
          break;
        case '1080p':
          targetHeight = 1080;
          break;
        case '2K':
          targetHeight = 1440;
          break;
        case '4K':
          targetHeight = 2160;
          break;
      }

      if ((sourceHeight - targetHeight).abs() > 32) {
        return false;
      }
    }

    return true;
  }

  /// 构建转换选项
  Map<String, dynamic> _buildConversionOptions(ConversionTask task, {Map<String, dynamic>? mediaInfo}) {
    // 1. 若满足直通条件，直接返回 copyStream
    if (_canUseStreamCopy(task, mediaInfo)) {
      return {
        'copyStream': true,
      };
    }

    // 解析分辨率（'原画质' 不强制缩放宽高）
    int? width, height;
    switch (task.resolution) {
      case '原画质':
        break;
      case '480p':
        width = 854;
        height = 480;
        break;
      case '720p':
        width = 1280;
        height = 720;
        break;
      case '1080p':
        width = 1920;
        height = 1080;
        break;
      case '2K':
        width = 2560;
        height = 1440;
        break;
      case '4K':
        width = 3840;
        height = 2160;
        break;
      default:
        width = 1280;
        height = 720;
        break;
    }

    // 创建选项映射，默认预设从 medium 优化为 faster，大幅提升转换性能
    final Map<String, dynamic> options = {
      if (width != null && height != null) 'width': width,
      if (width != null && height != null) 'height': height,
      'videoBitrate': '${task.bitrate}k',
      'audioBitrate': '128k',
      'preset': 'faster',
    };

    final isMac = Platform.isMacOS;

    // 根据格式设置不同的编码器
    switch (task.format.toLowerCase()) {
      case 'mp4':
        options['videoCodec'] = isMac ? 'h264_videotoolbox' : 'libx264';
        options['audioCodec'] = 'aac';
        options['profile'] = 'high';
        options['level'] = '4.0';
        options['movflags'] = '+faststart';
        options['metadata'] = {'title': 'Converted with TubeSavely'};
        break;
      case 'webm':
        options['videoCodec'] = 'libvpx-vp9';
        options['audioCodec'] = 'libopus';
        options['deadline'] = 'good';
        options['cpuUsed'] = 2;
        options['audioSampleRate'] = 48000;
        break;
      case 'gif':
        options['fps'] = 10;
        options['loop'] = 0;
        options['extractAudio'] = false;
        break;
      case 'mkv':
        options['videoCodec'] = isMac ? 'hevc_videotoolbox' : 'libx265';
        options['audioCodec'] = 'aac';
        options['crf'] = 23;
        break;
      case 'avi':
        options['videoCodec'] = 'mpeg4';
        options['audioCodec'] = 'libmp3lame';
        options['quality'] = 5;
        break;
      case 'mov':
        options['videoCodec'] = isMac ? 'h264_videotoolbox' : 'libx264';
        options['audioCodec'] = 'aac';
        options['profile'] = 'high';
        break;
      case 'ogg':
        options['videoCodec'] = 'libtheora';
        options['audioCodec'] = 'libvorbis';
        options['videoQuality'] = 7;
        options['audioQuality'] = 5;
        break;
      case 'mp3':
        options['extractAudio'] = true;
        options['audioCodec'] = 'libmp3lame';
        options['audioQuality'] = 2;
        options['audioSampleRate'] = 44100;
        break;
      case 'wav':
        options['extractAudio'] = true;
        options['audioCodec'] = 'pcm_s16le';
        options['audioSampleRate'] = 44100;
        break;
      case 'aac':
        options['extractAudio'] = true;
        options['audioCodec'] = 'aac';
        options['audioBitrate'] = '192k';
        options['audioSampleRate'] = 44100;
        break;
      case 'flac':
        options['extractAudio'] = true;
        options['audioCodec'] = 'flac';
        options['audioSampleRate'] = 44100;
        break;
      default:
        options['videoCodec'] = isMac ? 'h264_videotoolbox' : 'libx264';
        options['audioCodec'] = 'aac';
        options['preset'] = 'faster';
        break;
    }

    return options;
  }
}
