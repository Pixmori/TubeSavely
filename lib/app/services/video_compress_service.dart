import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/ffprobe_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:path/path.dart' as p;
import '../core/i18n/app_strings.dart';
import '../core/providers/app_provider_container.dart';
import '../core/providers/app_services_providers.dart' as providers;
import '../data/models/video_compress_model.dart';
import '../data/providers/storage_provider.dart';
import '../utils/logger.dart';
import '../widgets/ffmpeg_install_dialog.dart';
import 'media_output.dart';
import 'video_processing/ffmpeg_command_builder.dart';
import 'video_processing/ffmpeg_installer_service.dart';

/// 视频压缩核心服务
class VideoCompressService {
  final StorageProvider _storageProvider;
  String? _ffmpegPath;
  String? _ffprobePath;
  bool _isInitialized = false;

  /// 正在运行的进程字典 (taskId -> Process)
  final Map<String, Process> _runningProcesses = {};

  /// 移动端正在运行的 FFmpegKit 会话 ID (taskId -> sessionId)
  final Map<String, int> _runningMobileSessions = {};
  final Map<String, bool> _canceled = {};

  bool get _isMobile => Platform.isAndroid || Platform.isIOS;

  bool get isAvailable => _isMobile ? _isInitialized : _ffmpegPath != null;

  VideoCompressService({StorageProvider? storageProvider})
      : _storageProvider = storageProvider ??
            appProviderContainer.read(providers.storageProvider) {
    initEnvironment();
  }

  void onInit() {
    initEnvironment();
  }

  /// 初始化并检测系统中的 FFmpeg / FFprobe
  Future<bool> initEnvironment() async {
    try {
      if (_isMobile) {
        final session = await FFmpegKit.execute('-version');
        final rc = await session.getReturnCode();
        _isInitialized = ReturnCode.isSuccess(rc);
        Logger.d('VideoCompressService mobile FFmpegKit ready: $_isInitialized');
        return _isInitialized;
      }

      final installer = FFmpegInstallerService();
      _ffmpegPath = await installer.getFFmpegPath();
      _ffprobePath = await installer.getFFprobePath();
      _isInitialized = true;
      Logger.d('VideoCompressService initialized: ffmpeg=$_ffmpegPath, ffprobe=$_ffprobePath');
      return _ffmpegPath != null;
    } catch (e) {
      Logger.e('Failed to detect FFmpeg/FFprobe: $e');
      _isInitialized = true;
      return false;
    }
  }

  /// 弹出友好的安装指引对话框（跨平台适用）
  Future<bool> promptInstallFFmpeg() async {
    final installer = FFmpegInstallerService();
    if (await installer.isFFmpegInstalled()) {
      await initEnvironment();
      return true;
    }

    final result = await FFmpegInstallDialog.show();

    if (result == true) {
      _isInitialized = false;
      await initEnvironment();
      return _ffmpegPath != null;
    }
    return false;
  }

  /// 获取默认压缩输出目录（统一走 <根目录>/compressed）
  Future<String> getDefaultOutputDir() async {
    try {
      return await _storageProvider.resolveCompressedDir();
    } catch (e) {
      Logger.e('Error getting default output dir: $e');
      return Directory.current.path;
    }
  }

  /// 解析输入视频信息 (宽高、时长、体积)
  Future<Map<String, dynamic>> probeVideoInfo(String filePath) async {
    final file = File(filePath);
    final size = await file.length();
    int width = 1920;
    int height = 1080;
    double duration = 0.0;

    if (_isMobile) {
      try {
        final session = await FFprobeKit.getMediaInformation(filePath);
        final info = session.getMediaInformation();
        if (info != null) {
          duration = double.tryParse(info.getDuration() ?? '0') ?? 0.0;
          for (final s in info.getStreams()) {
            if (s.getType() == 'video') {
              width = s.getWidth() ?? 1920;
              height = s.getHeight() ?? 1080;
              break;
            }
          }
        }
      } catch (e) {
        Logger.w('Failed to probe video via mobile FFprobeKit: $e');
      }
      return {
        'size': size,
        'width': width,
        'height': height,
        'duration': duration,
      };
    }

    if (_ffprobePath == null) {
      await initEnvironment();
    }

    if (_ffprobePath != null) {
      try {
        final result = await Process.run(_ffprobePath!, [
          '-v',
          'quiet',
          '-print_format',
          'json',
          '-show_format',
          '-show_streams',
          filePath,
        ]);

        if (result.exitCode == 0) {
          final data = jsonDecode(result.stdout.toString()) as Map<String, dynamic>;
          if (data.containsKey('format')) {
            final format = data['format'] as Map<String, dynamic>;
            duration = double.tryParse(format['duration']?.toString() ?? '0') ?? 0.0;
          }
          if (data.containsKey('streams')) {
            final streams = data['streams'] as List<dynamic>;
            for (final s in streams) {
              if (s['codec_type'] == 'video') {
                width = int.tryParse(s['width']?.toString() ?? '1920') ?? 1920;
                height = int.tryParse(s['height']?.toString() ?? '1080') ?? 1080;
                break;
              }
            }
          }
        }
      } catch (e) {
        Logger.w('Failed to probe video via ffprobe: $e');
      }
    }

    return {
      'size': size,
      'width': width,
      'height': height,
      'duration': duration,
    };
  }

  /// 执行压缩任务
  Future<({String path, int bytes})> compressVideo({
    required CompressTask task,
    required void Function(double progress, String? speed, String? eta) onProgress,
  }) async {
    if (_canceled.containsKey(task.id)) {
      throw StateError('Compression already running');
    }
    _canceled[task.id] = false;
    Directory? workDir;
    try {
      final parent = await File(task.targetPath).parent.create(recursive: true);
      workDir = await parent.createTemp('.compress-');
      final temporaryFile = File(p.join(workDir.path, p.basename(task.targetPath)));
      await _runCompression(
        task: task.copyWith(targetPath: temporaryFile.path),
        onProgress: onProgress,
      );
      final bytes = await temporaryFile.length();
      if (bytes == 0) throw StateError('Compressed output is empty');
      if (_canceled[task.id] == true) throw StateError('Compression canceled');
      final path = await publishMediaOutput(temporaryFile, task.targetPath);
      return (path: path, bytes: bytes);
    } finally {
      try {
        await workDir?.delete(recursive: true);
      } catch (e) {
        Logger.w('Could not clean up compression ${task.id}: $e');
      } finally {
        _canceled.remove(task.id);
      }
    }
  }

  Future<void> _runCompression({
    required CompressTask task,
    required void Function(double progress, String? speed, String? eta) onProgress,
  }) async {
    if (!_isMobile && _ffmpegPath == null) {
      final ready = await initEnvironment();
      if (!ready || _ffmpegPath == null) {
        final installed = await promptInstallFFmpeg();
        if (!installed || _ffmpegPath == null) {
          throw Exception(AppStrings.tr('ffmpeg_not_found_compress'));
        }
      }
    }

    final sourceFile = File(task.sourcePath);
    if (!await sourceFile.exists()) {
      throw Exception(
        AppStrings.tr('compress_source_not_found', params: {'path': task.sourcePath}),
      );
    }

    if (_canceled[task.id] == true) throw StateError('Compression canceled');

    // 构建命令行参数
    final args = FFmpegCommandBuilder.build(
      sourcePath: task.sourcePath,
      outputPath: task.targetPath,
      config: task.config,
      durationSeconds: task.durationSeconds,
      originalWidth: task.width,
      originalHeight: task.height,
    );

    if (_isMobile) {
      await _compressVideoMobile(
        task: task,
        args: args,
        onProgress: onProgress,
      );
      return;
    }

    Logger.d('Starting compression: $_ffmpegPath ${args.join(" ")}');

    final process = await Process.start(_ffmpegPath!, args);
    _runningProcesses[task.id] = process;
    if (_canceled[task.id] == true) process.kill();

    final progressTimeRegex = RegExp(r'time=(\d+):(\d+):(\d+\.?\d*)');
    final speedRegex = RegExp(r'speed=\s*([\d\.]+)x');

    process.stderr
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((line) {
      // 提取已处理的时间
      final timeMatch = progressTimeRegex.firstMatch(line);
      if (timeMatch != null && task.durationSeconds > 0) {
        final hours = double.tryParse(timeMatch.group(1) ?? '0') ?? 0;
        final minutes = double.tryParse(timeMatch.group(2) ?? '0') ?? 0;
        final seconds = double.tryParse(timeMatch.group(3) ?? '0') ?? 0;
        final currentSeconds = hours * 3600 + minutes * 60 + seconds;

        final progress = (currentSeconds / task.durationSeconds).clamp(0.0, 0.99);

        // 提取速度
        String? speedStr;
        final speedMatch = speedRegex.firstMatch(line);
        double speedVal = 1.0;
        if (speedMatch != null) {
          speedStr = '${speedMatch.group(1)}x';
          speedVal = double.tryParse(speedMatch.group(1) ?? '1') ?? 1.0;
        }

        // 计算剩余时间
        String? etaStr;
        if (speedVal > 0) {
          final remainingSeconds = (task.durationSeconds - currentSeconds) / speedVal;
          if (remainingSeconds > 0) {
            final remMin = (remainingSeconds / 60).floor();
            final remSec = (remainingSeconds % 60).round();
            etaStr = remMin > 0
                ? AppStrings.tr('eta_min_sec', params: {'min': '$remMin', 'sec': '$remSec'})
                : AppStrings.tr('eta_sec', params: {'sec': '$remSec'});
          }
        }

        onProgress(progress, speedStr, etaStr);
      }
    });

    final exitCode = await process.exitCode;
    _runningProcesses.remove(task.id);

    if (exitCode != 0) {
      throw Exception(
        AppStrings.tr('ffmpeg_compress_failed', params: {'code': '$exitCode'}),
      );
    }

  }

  /// 移动端基于 FFmpegKit 执行压缩
  Future<void> _compressVideoMobile({
    required CompressTask task,
    required List<String> args,
    required void Function(double progress, String? speed, String? eta)
        onProgress,
  }) async {
    Logger.d('Starting mobile compression: ffmpeg ${args.join(" ")}');
    final completer = Completer<void>();

    final session = await FFmpegKit.executeWithArgumentsAsync(
      args,
      (completedSession) async {
        final rc = await completedSession.getReturnCode();
        _runningMobileSessions.remove(task.id);
        if (ReturnCode.isSuccess(rc)) {
          completer.complete();
        } else {
          completer.completeError(
            Exception(
              AppStrings.tr(
                'ffmpeg_compress_failed',
                params: {'code': '${rc?.getValue()}'},
              ),
            ),
          );
        }
      },
      null,
      (statistics) {
        if (task.durationSeconds > 0) {
          final currentSec = statistics.getTime() / 1000.0;
          final progress =
              (currentSec / task.durationSeconds).clamp(0.0, 0.99);
          final speedVal = statistics.getSpeed();
          final speedStr =
              speedVal > 0 ? '${speedVal.toStringAsFixed(2)}x' : null;
          String? etaStr;
          if (speedVal > 0) {
            final rem = (task.durationSeconds - currentSec) / speedVal;
            if (rem > 0) {
              final m = (rem / 60).floor();
              final s = (rem % 60).round();
              etaStr = m > 0
                  ? AppStrings.tr('eta_min_sec', params: {'min': '$m', 'sec': '$s'})
                  : AppStrings.tr('eta_sec', params: {'sec': '$s'});
            }
          }
          onProgress(progress, speedStr, etaStr);
        }
      },
    );

    final sessionId = session.getSessionId();
    if (sessionId != null && !completer.isCompleted) {
      _runningMobileSessions[task.id] = sessionId;
      if (_canceled[task.id] == true) FFmpegKit.cancel(sessionId);
    }

    return completer.future;
  }

  /// 取消压缩任务
  void cancelTask(String taskId) {
    if (_canceled.containsKey(taskId)) _canceled[taskId] = true;
    final sessionId = _runningMobileSessions.remove(taskId);
    if (sessionId != null) {
      FFmpegKit.cancel(sessionId);
      Logger.d('Mobile FFmpeg session $sessionId for task $taskId cancelled');
    }
    final process = _runningProcesses.remove(taskId);
    if (process != null) {
      process.kill();
      Logger.d('Process for task $taskId killed');
    }
  }
}
