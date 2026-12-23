import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:background_downloader/background_downloader.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:tubesavely/app/core/i18n/app_strings.dart';
import 'package:tubesavely/app/core/providers/app_provider_container.dart';
import 'package:tubesavely/app/core/providers/app_services_providers.dart'
    as providers;
import 'package:tubesavely/app/data/models/activity_record_model.dart';
import 'package:tubesavely/app/data/models/download_task_model.dart';
import 'package:tubesavely/app/data/models/video_model.dart';
import '../data/providers/storage_provider.dart';
import '../utils/logger.dart';
import '../utils/system_proxy.dart';
import '../utils/utils.dart';
import 'media_output.dart';
import 'media_download_request.dart';
import 'record_service.dart';

class DownloadService with ChangeNotifier {
  final StorageProvider _storageProvider;
  final RecordService _recordService;
  final List<DownloadTaskModel> tasks = <DownloadTaskModel>[];
  final Map<String, Task> _taskCache = {};
  final Set<String> _retryingTasks = {};
  final Set<String> _cleanHeaderRetriedTasks = {};
  final Map<String, void Function()?> _cancelManagedDownloads = {};
  final Set<String> _cancelledManagedTasks = {};
  final Future<bool> Function(DownloadTask) _enqueue;

  DownloadService({
    StorageProvider? storageProvider,
    RecordService? recordService,
    Future<bool> Function(DownloadTask)? enqueue,
  })  : _storageProvider = storageProvider ??
            appProviderContainer.read(providers.storageProvider),
        _recordService = recordService ??
            appProviderContainer.read(providers.recordServiceProvider),
        _enqueue = enqueue ?? ((task) => FileDownloader().enqueue(task));

  void _recordDownloadOutcome(
    DownloadTaskModel task,
    RecordStatus status, {
    String? errorMessage,
  }) {
    final elapsedMs = DateTime.now().difference(task.createdAt).inMilliseconds;
    final originalUrl = task.requestBody?['url']?.toString().trim();
    final resolvedSourceUrl =
        (originalUrl != null && originalUrl.isNotEmpty) ? originalUrl : task.url;
    unawaited(
      _recordService
          .recordDownload(
            title: task.title,
            sourceUrl: resolvedSourceUrl,
            outputPath: status == RecordStatus.success ? task.savePath : null,
            thumbnail: task.thumbnail,
            platform: task.platform,
            quality: task.quality,
            format: task.format,
            fileSizeBytes: task.totalBytes > 0
                ? task.totalBytes
                : task.downloadedBytes,
            status: status,
            errorMessage: errorMessage ?? task.errorMessage,
            videoId: task.videoId,
            durationMs: elapsedMs > 0 ? elapsedMs : null,
          )
          .then<void>((_) {}, onError: (Object e, StackTrace _) {
            Logger.w('Failed to record download history: $e');
          }),
    );
  }

  Future<DownloadService> init() async {
    _loadPersistedTasks();
    final downloader = FileDownloader();
    downloader.updates.asyncMap(_handleNativeUpdate).listen((_) {},
        onError: (Object error) {
      Logger.w('Could not process download update: $error');
    });
    if (Platform.isAndroid || Platform.isIOS) {
      await downloader.resumeFromBackground();
    }
    return this;
  }

  Future<void> _handleNativeUpdate(TaskUpdate update) async {
    final nativeTask = update.task;
    final taskId = nativeTask.taskId;
    final staged = nativeTask.filename == _stagedFilename(taskId);
    final index = tasks.indexWhere((task) => task.id == taskId);
    if (index == -1) {
      if (staged &&
          update is TaskStatusUpdate &&
          update.status == TaskStatus.complete) {
        final file = File(await nativeTask.filePath());
        if (await file.exists()) await file.delete();
      }
      return;
    }
    _taskCache[taskId] = nativeTask;
    final existing = tasks[index];

    if (update is TaskProgressUpdate) {
      final expected = update.expectedFileSize > 0
          ? update.expectedFileSize
          : existing.totalBytes;
      final downloaded = expected > 0 && update.progress >= 0
          ? (expected * update.progress).toInt()
          : existing.downloadedBytes;
      tasks[index] =
          existing.copyWith(downloadedBytes: downloaded, totalBytes: expected);
      notifyListeners();
      return;
    }
    if (update is! TaskStatusUpdate) return;

    var status = _convertStatus(update.status);
    var savePath = existing.savePath;
    var total = existing.totalBytes;
    var downloaded = existing.downloadedBytes;
    String? outputError;
    if (status == DownloadStatus.completed) {
      if (existing.status == DownloadStatus.completed) return;
      try {
        final file = File(await nativeTask.filePath());
        total = downloaded = await file.length();
        if (staged && total == 0) {
          await file.delete();
          throw StateError('The downloaded media file is empty');
        }
        // The native job writes to a private name in the destination directory.
        savePath = staged
            ? await publishMediaOutput(
                file, p.join(file.parent.path, _targetFilename(existing)))
            : file.path;
      } catch (e) {
        status = DownloadStatus.failed;
        outputError = '$e';
      }
    }

    final currentIndex = tasks.indexWhere((task) => task.id == taskId);
    if (currentIndex == -1) return;
    final updated = tasks[currentIndex].copyWith(
      status: status,
      savePath: savePath,
      totalBytes: total,
      downloadedBytes: downloaded,
      completedAt: status == DownloadStatus.completed ? DateTime.now() : null,
      errorMessage: outputError,
    );
    tasks[currentIndex] = updated;
    if (update.status == TaskStatus.failed &&
        update.responseStatusCode == 403 &&
        existing.requestBody == null &&
        nativeTask is DownloadTask &&
        _cleanHeaderRetriedTasks.add(taskId)) {
      Logger.w('Download got HTTP 403 ($taskId), retrying with clean headers');
      final retry = nativeTask
          .copyWith(headers: const {'User-Agent': 'TubeSavely/1.2.0'});
      if (await _enqueueRetry(updated, retry)) return;
      if (!tasks.any((task) => identical(task, updated))) return;
    } else {
      notifyListeners();
      await _persistTasks();
    }

    if (status == DownloadStatus.completed) {
      _cleanHeaderRetriedTasks.remove(taskId);
      _recordDownloadOutcome(updated, RecordStatus.success);
    } else if (status == DownloadStatus.canceled) {
      _cleanHeaderRetriedTasks.remove(taskId);
      _recordDownloadOutcome(updated, RecordStatus.canceled);
    } else if (status == DownloadStatus.failed) {
      final desc = outputError ?? update.exception?.description ?? '';
      final code = update.responseStatusCode;
      Logger.e(
          'Download failed ($taskId): code=$code, desc=$desc, url=${existing.url}');
      var reason = desc.isNotEmpty
          ? desc
          : (code != null
              ? 'HTTP $code'
              : AppStrings.tr('network_error_or_timeout'));
      if (desc.trim().startsWith('{')) {
        try {
          final parsed = jsonDecode(desc);
          if (parsed is Map && parsed['msg'] != null) {
            reason = parsed['msg'].toString();
          }
        } catch (_) {}
      }
      _recordDownloadOutcome(updated, RecordStatus.failed,
          errorMessage: reason);
      Utils.showSnackbar(
        AppStrings.tr('download_failed'),
        '${existing.title}: $reason',
        isError: true,
      );
    }
  }

  String _stagedFilename(String taskId) =>
      '.tubesavely-download-${Uri.encodeComponent(taskId)}.part';

  String _targetFilename(DownloadTaskModel task) {
    final path = task.savePath;
    if (path != null && path.isNotEmpty) return p.basename(path);
    final extension = (task.format ?? 'mp4').replaceAll(
      RegExp(r'[^a-zA-Z0-9]'),
      '',
    );
    return '${Uri.encodeComponent(task.id)}.$extension';
  }

  bool _usesManagedDownload(DownloadTaskModel task) =>
      task.requestBody != null ||
      MediaDownloadRequest.isHlsUrl(task.requestUrl ?? task.url);

  void _loadPersistedTasks() {
    try {
      final saved = _storageProvider.getDownloadTasks();
      if (saved.isNotEmpty) {
        // 将上次遗留的 downloading 状态重置为 paused，避免假活跃状态
        tasks
          ..clear()
          ..addAll(
            saved.map((t) {
              if (t.status == DownloadStatus.downloading ||
                  (t.status == DownloadStatus.pending &&
                      _usesManagedDownload(t))) {
                return t.copyWith(status: DownloadStatus.paused);
              }
              return t;
            }),
          );
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> _persistTasks() async {
    try {
      await _storageProvider.saveDownloadTasks(tasks.toList());
    } catch (_) {}
  }

  DownloadStatus _convertStatus(TaskStatus status) {
    switch (status) {
      case TaskStatus.enqueued:
        return DownloadStatus.pending;
      case TaskStatus.running:
        return DownloadStatus.downloading;
      case TaskStatus.paused:
        return DownloadStatus.paused;
      case TaskStatus.complete:
        return DownloadStatus.completed;
      case TaskStatus.canceled:
        return DownloadStatus.canceled;
      case TaskStatus.failed:
      case TaskStatus.notFound:
        return DownloadStatus.failed;
      default:
        return DownloadStatus.pending;
    }
  }

  Future<String> getDefaultDownloadPath() {
    return _storageProvider.resolveDownloadsDir();
  }

  Future<DownloadTaskModel?> enqueueNewTask(
    VideoModel video, {
    required String quality,
    required String format,
    String? savePath,
  }) async {
    try {
      final String taskId = DateTime.now().microsecondsSinceEpoch.toString();
      String downloadUrl = '';
      if (video.qualities.isNotEmpty) {
        final selectedQuality = video.qualities.firstWhere(
          (q) => q.label == quality,
          orElse: () => video.qualities.first,
        );
        downloadUrl = selectedQuality.url;
      } else if (video.formats.isNotEmpty) {
        final selectedFormat = video.formats.firstWhere(
          (f) => f.label == format,
          orElse: () => video.formats.first,
        );
        downloadUrl = selectedFormat.url;
      }

      if (downloadUrl.isEmpty) {
        downloadUrl = video.url;
      }

      // 移除非法字符，保留中文、英文和常规符号
      String cleanTitle = video.title
          .replaceAll(RegExp(r'[\\/:*?"<>|\r\n\t]+'), '_')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      if (cleanTitle.length > 80) {
        cleanTitle = cleanTitle.substring(0, 80).trim();
      }
      final storage = _storageProvider;
      final token = await storage.getUserToken();
      final mediaRequest = MediaDownloadRequest.forVideo(
        video,
        token,
        quality: quality,
        format: format,
        includeAudio: storage.getMergeAudio(),
      );
      final safeQuality = quality.replaceAll(
        RegExp(r'[\\/:*?"<>|\r\n\t]+'),
        '_',
      );
      final String fileName =
          '${cleanTitle}_$safeQuality.${mediaRequest.outputExtension}';

      // 统一按方案 1 落入 <根目录>/downloads
      final docsDir = await getApplicationDocumentsDirectory();
      final configuredBase = await storage.resolveBaseOutputDir();
      final defaultDownloadsDir = await storage.resolveDownloadsDir();
      String resolvedDirPath = defaultDownloadsDir;
      if (savePath != null && savePath.isNotEmpty) {
        final trimmed = savePath.replaceAll(RegExp(r'[/\\]+$'), '');
        if (trimmed != configuredBase) {
          if (Directory(savePath).existsSync()) {
            resolvedDirPath = savePath;
          } else if (savePath.endsWith('.$format')) {
            resolvedDirPath = File(savePath).parent.path;
          }
        }
      }
      BaseDirectory baseDir = BaseDirectory.applicationDocuments;
      String subDirectory = 'downloads';
      if (p.isWithin(docsDir.path, resolvedDirPath)) {
        subDirectory = p.relative(resolvedDirPath, from: docsDir.path);
      } else {
        baseDir = BaseDirectory.root;
        subDirectory = resolvedDirPath;
      }
      final targetDir = Directory(resolvedDirPath);
      if (!await targetDir.exists()) {
        await targetDir.create(recursive: true);
      }
      final fullFilePath = '$resolvedDirPath${Platform.pathSeparator}$fileName';

      final DownloadTaskModel taskModel = DownloadTaskModel(
        id: taskId,
        videoId: video.id ?? '',
        title: video.title,
        url: downloadUrl,
        thumbnail: video.thumbnail,
        platform: video.platform,
        quality: quality,
        format: mediaRequest.isDirectHls ? 'mp4' : format,
        savePath: fullFilePath,
        requestUrl: mediaRequest.url,
        requestBody: mediaRequest.body,
        totalBytes: mediaRequest.estimatedBytes,
        status: DownloadStatus.pending,
        createdAt: DateTime.now(),
      );

      tasks.add(taskModel);
      notifyListeners();
      await _persistTasks();

      if (mediaRequest.body != null || mediaRequest.isDirectHls) {
        unawaited(_startManagedDownload(taskModel, mediaRequest, fullFilePath));
        return taskModel;
      }

      final DownloadTask bgTask = DownloadTask(
        taskId: taskId,
        url: mediaRequest.url,
        headers: mediaRequest.headers,
        filename: _stagedFilename(taskId),
        directory: subDirectory,
        baseDirectory: baseDir,
        updates: Updates.statusAndProgress,
        requiresWiFi: storage.getWifiOnly(),
        retries: 3,
        allowPause: false,
        metaData: taskId,
      );

      _taskCache[taskId] = bgTask;
      var enqueued = false;
      try {
        enqueued = await _enqueue(bgTask);
      } catch (e) {
        Logger.e('Could not enqueue download $taskId: $e');
      }
      if (!enqueued) {
        Logger.e('FileDownloader().enqueue returned false for $taskId');
        final idx = tasks.indexWhere((t) => t.id == taskId);
        if (idx != -1) {
          final failedTask = tasks[idx].copyWith(status: DownloadStatus.failed);
          tasks[idx] = failedTask;
          notifyListeners();
          await _persistTasks();
          _recordDownloadOutcome(
            failedTask,
            RecordStatus.failed,
            errorMessage: 'Enqueue failed',
          );
        }
        return null;
      }
      return taskModel;
    } catch (e) {
      Logger.e('enqueueNewTask error: $e');
      return null;
    }
  }

  Future<bool> pauseTask(String taskId) async {
    final task = _taskCache[taskId];
    if (task != null) {
      return await FileDownloader().pause(task as DownloadTask);
    }
    return false;
  }

  Future<bool> resumeTask(String taskId) async {
    final index = tasks.indexWhere((task) => task.id == taskId);
    if (index == -1) return false;
    final task = tasks[index];
    if (task.status != DownloadStatus.paused &&
        task.status != DownloadStatus.failed) {
      return false;
    }
    if (_usesManagedDownload(task) || task.status == DownloadStatus.failed) {
      return retryTask(taskId);
    }
    final downloader = FileDownloader();
    final nativeTask = _taskCache[taskId] ?? await downloader.taskForId(taskId);
    return nativeTask is DownloadTask &&
        await downloader
            .resume(nativeTask.copyWith(filename: _stagedFilename(taskId)));
  }

  Future<bool> cancelTask(String taskId) async {
    if (_cancelManagedDownloads.containsKey(taskId)) {
      final cancel = _cancelManagedDownloads[taskId];
      if (cancel == null ||
          !tasks.any(
            (task) =>
                task.id == taskId &&
                (task.status == DownloadStatus.pending ||
                    task.status == DownloadStatus.downloading),
          )) {
        return false;
      }
      _cancelledManagedTasks.add(taskId);
      cancel();
      _updateTask(taskId, status: DownloadStatus.canceled);
      return true;
    }
    return await FileDownloader().cancelTaskWithId(taskId);
  }

  void _updateTask(
    String taskId, {
    DownloadStatus? status,
    String? savePath,
    int? totalBytes,
    int? downloadedBytes,
  }) {
    final index = tasks.indexWhere((task) => task.id == taskId);
    if (index == -1) return;
    tasks[index] = tasks[index].copyWith(
      status: status,
      savePath: savePath,
      totalBytes: totalBytes,
      downloadedBytes: downloadedBytes,
      completedAt: status == DownloadStatus.completed
          ? DateTime.now()
          : tasks[index].completedAt,
    );
    notifyListeners();
  }

  Future<void> _startManagedDownload(
    DownloadTaskModel taskModel,
    MediaDownloadRequest mediaRequest,
    String targetPath,
  ) async {
    final taskId = taskModel.id;
    final client = mediaRequest.isDirectHls ? null : http.Client();
    _cancelManagedDownloads[taskId] = client?.close ?? () {};
    Directory? workDir;
    StreamSubscription<List<ConnectivityResult>>? networkSubscription;
    var wifiUnavailable = false;
    bool interrupted() =>
        wifiUnavailable || _cancelledManagedTasks.contains(taskId);
    void requireWifi(List<ConnectivityResult> results) {
      if (results.contains(ConnectivityResult.wifi)) return;
      wifiUnavailable = true;
      _cancelManagedDownloads[taskId]?.call();
    }

    try {
      if (_storageProvider.getWifiOnly()) {
        final connectivity = Connectivity();
        networkSubscription = connectivity.onConnectivityChanged.listen(
          requireWifi,
          onError: (Object _) => requireWifi(const []),
        );
        requireWifi(await connectivity.checkConnectivity());
        if (wifiUnavailable) {
          throw StateError(AppStrings.tr('settings_wifi_only'));
        }
      }
      if (interrupted()) throw StateError('Download interrupted');
      _updateTask(taskId, status: DownloadStatus.downloading);
      workDir = await Directory(p.dirname(targetPath)).createTemp('.download-');
      final temporaryFile = File(p.join(workDir.path, p.basename(targetPath)));
      if (interrupted()) throw StateError('Download interrupted');
      if (client == null) {
        await _downloadHls(taskId, mediaRequest, temporaryFile, interrupted);
      } else {
        await _streamRelay(
          taskId,
          client,
          mediaRequest,
          temporaryFile,
          interrupted,
        );
      }
      final received = await temporaryFile.length();
      if (received == 0) throw StateError('The downloaded media file is empty');
      if (interrupted()) throw StateError('Download interrupted');
      _cancelManagedDownloads[taskId] = null;
      final publishedPath = await publishMediaOutput(temporaryFile, targetPath);
      _updateTask(
        taskId,
        status: DownloadStatus.completed,
        savePath: publishedPath,
        totalBytes: received,
        downloadedBytes: received,
      );
      await _persistTasks();
      final completedTask = tasks.cast<DownloadTaskModel?>().firstWhere(
            (t) => t?.id == taskId,
            orElse: () => taskModel.copyWith(
              status: DownloadStatus.completed,
              totalBytes: received,
              downloadedBytes: received,
              savePath: publishedPath,
            ),
          );
      if (completedTask != null) {
        _recordDownloadOutcome(completedTask, RecordStatus.success);
      }
    } catch (e) {
      final currentTask = tasks.cast<DownloadTaskModel?>().firstWhere(
            (t) => t?.id == taskId,
            orElse: () => taskModel,
          );
      if (_cancelledManagedTasks.contains(taskId)) {
        _updateTask(taskId, status: DownloadStatus.canceled);
        if (currentTask != null) {
          _recordDownloadOutcome(currentTask, RecordStatus.canceled);
        }
      } else {
        final reason = wifiUnavailable
            ? AppStrings.tr('settings_wifi_only')
            : (e is StateError ? e.message : '$e');
        Logger.e('Download failed ($taskId): $reason');
        _updateTask(taskId, status: DownloadStatus.failed);
        if (currentTask != null) {
          _recordDownloadOutcome(
            currentTask,
            RecordStatus.failed,
            errorMessage: reason,
          );
        }
        Utils.showSnackbar(
          AppStrings.tr('download_failed'),
          '${taskModel.title}: $reason',
          isError: true,
        );
      }
    } finally {
      await networkSubscription?.cancel();
      try {
        await workDir?.delete(recursive: true);
      } catch (e) {
        Logger.w('Could not clean up download $taskId: $e');
      }
      _cancelManagedDownloads.remove(taskId);
      _cancelledManagedTasks.remove(taskId);
      client?.close();
      await _persistTasks();
    }
  }

  Future<void> _streamRelay(
    String taskId,
    http.Client client,
    MediaDownloadRequest mediaRequest,
    File output,
    bool Function() interrupted,
  ) async {
    final request = http.Request('POST', Uri.parse(mediaRequest.url))
      ..headers.addAll(mediaRequest.headers)
      ..body = jsonEncode(mediaRequest.body);
    final response =
        await client.send(request).timeout(const Duration(seconds: 180));
    if (interrupted()) throw StateError('Download interrupted');
    final contentType = response.headers['content-type'] ?? '';
    if (response.statusCode >= 400 ||
        contentType.contains('json') ||
        contentType.contains('text/')) {
      var message = response.statusCode >= 400
          ? 'HTTP ${response.statusCode}'
          : AppStrings.tr('dl_failed_retry');
      try {
        final decoded = jsonDecode(
          await response.stream.bytesToString().timeout(
                const Duration(seconds: 60),
              ),
        );
        if (decoded is Map && decoded['msg'] != null) {
          message = decoded['msg'].toString();
        }
      } catch (_) {}
      throw StateError(message);
    }

    var total =
        int.tryParse(response.headers['x-estimated-content-length'] ?? '') ?? 0;
    if (total <= 0) total = response.contentLength ?? 0;
    if (total <= 0) total = mediaRequest.estimatedBytes;
    if (total > 0) _updateTask(taskId, totalBytes: total);

    final sink = output.openWrite();
    var received = 0;
    var lastNotify = DateTime.now();
    try {
      await for (final chunk in response.stream.timeout(
        const Duration(seconds: 60),
      )) {
        if (interrupted()) throw StateError('Download interrupted');
        sink.add(chunk);
        received += chunk.length;
        final now = DateTime.now();
        if (now.difference(lastNotify).inMilliseconds >= 250) {
          lastNotify = now;
          _updateTask(
            taskId,
            downloadedBytes: received,
            totalBytes: total > received ? total : received,
          );
        }
      }
      await sink.flush();
    } finally {
      await sink.close();
    }
    if (response.headers['content-encoding'] == null &&
        response.contentLength != null &&
        received != response.contentLength) {
      throw StateError('The downloaded media file is incomplete');
    }
  }

  Future<void> _downloadHls(
    String taskId,
    MediaDownloadRequest request,
    File output,
    bool Function() interrupted,
  ) async {
    await SystemProxy.refresh();
    final proxy = SystemProxy.httpProxyUrl;
    Future<bool> run(List<String> codecArgs) async {
      if (interrupted()) return false;
      final result = Completer<bool>();
      final session = await FFmpegKit.executeWithArgumentsAsync(
        [
          '-y',
          '-xerror',
          '-rw_timeout',
          '15000000',
          '-protocol_whitelist',
          'http,https,httpproxy,tcp,tls,crypto',
          if (proxy != null) ...['-http_proxy', proxy],
          if (request.headers['User-Agent'] case final userAgent?) ...[
            '-user_agent',
            userAgent,
          ],
          if (request.headers['Referer'] case final referer?) ...[
            '-referer',
            referer,
          ],
          '-i',
          request.url,
          ...codecArgs,
          '-movflags',
          '+faststart',
          '-f',
          'mp4',
          output.path,
        ],
        (completed) async {
          try {
            result.complete(
              ReturnCode.isSuccess(await completed.getReturnCode()),
            );
          } catch (e, stack) {
            result.completeError(e, stack);
          }
        },
      );
      final sessionId = session.getSessionId();
      if (sessionId != null && !result.isCompleted) {
        void cancel() => unawaited(FFmpegKit.cancel(sessionId));
        _cancelManagedDownloads[taskId] = cancel;
        if (interrupted()) cancel();
      }
      return await result.future &&
          await output.exists() &&
          await output.length() > 0;
    }

    if (await run(['-c', 'copy'])) return;
    if (await run(['-c:v', 'libx264', '-preset', 'fast', '-c:a', 'aac']))
      return;
    throw StateError(AppStrings.tr('dl_hls_failed'));
  }

  Future<bool> retryTask(String taskId) async {
    if (_cancelManagedDownloads.containsKey(taskId)) return false;
    if (!_retryingTasks.add(taskId)) return false;
    try {
      return await _retryTask(taskId);
    } finally {
      _retryingTasks.remove(taskId);
    }
  }

  Future<bool> _retryTask(String taskId) async {
    _cleanHeaderRetriedTasks.remove(taskId);
    final index = tasks.indexWhere((t) => t.id == taskId);
    if (index == -1) return false;
    final task = tasks[index];
    if (task.status == DownloadStatus.pending ||
        task.status == DownloadStatus.downloading) return false;
    final cached = _taskCache[taskId];
    if (!_usesManagedDownload(task) && cached is DownloadTask) {
      return _enqueueRetry(task, cached);
    }

    final fileName = _targetFilename(task);
    final docsDir = await getApplicationDocumentsDirectory();
    BaseDirectory baseDir = BaseDirectory.applicationDocuments;
    String subDirectory = 'downloads';
    if (task.savePath != null && task.savePath!.isNotEmpty) {
      final parentDir = File(task.savePath!).parent.path;
      if (p.isWithin(docsDir.path, parentDir)) {
        subDirectory = p.relative(parentDir, from: docsDir.path);
      } else if (parentDir.isNotEmpty) {
        baseDir = BaseDirectory.root;
        subDirectory = parentDir;
      }
    }
    final storage = _storageProvider;
    final isPostRelay = task.requestBody != null &&
        task.requestUrl != null &&
        task.requestUrl!.isNotEmpty;
    final token = isPostRelay ? await storage.getUserToken() : null;
    final targetUrl = (task.requestUrl != null && task.requestUrl!.isNotEmpty)
        ? task.requestUrl!
        : task.url;
    final source = Uri.tryParse(task.url);
    final headers = isPostRelay
        ? <String, String>{
            'Content-Type': 'application/json',
            'Accept': '*/*',
            if (token != null && token.isNotEmpty)
              'Authorization': 'Bearer $token',
          }
        : <String, String>{
            'User-Agent':
                'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36',
            if (source != null && source.host.isNotEmpty)
              'Referer': '${source.scheme}://${source.host}/',
          };
    final mediaRequest = MediaDownloadRequest(
      targetUrl,
      headers,
      task.requestBody,
      estimatedBytes: task.totalBytes,
    );
    if (isPostRelay || mediaRequest.isDirectHls) {
      var filePath = task.savePath != null && task.savePath!.isNotEmpty
          ? task.savePath!
          : p.join(await getDefaultDownloadPath(), fileName);
      if (mediaRequest.isDirectHls) filePath = p.setExtension(filePath, '.mp4');
      final pending = task.copyWith(
        status: DownloadStatus.pending,
        downloadedBytes: 0,
        savePath: filePath,
        format: mediaRequest.isDirectHls ? 'mp4' : null,
      );
      final index = tasks.indexWhere((t) => t.id == task.id);
      if (index == -1 || !identical(tasks[index], task)) return false;
      tasks[index] = pending;
      notifyListeners();
      await _persistTasks();
      if (!tasks.any((t) => identical(t, pending))) return false;
      unawaited(_startManagedDownload(pending, mediaRequest, filePath));
      return true;
    }
    final bgTask = DownloadTask(
      taskId: task.id,
      url: targetUrl,
      headers: headers,
      filename: fileName,
      directory: subDirectory,
      baseDirectory: baseDir,
      updates: Updates.statusAndProgress,
      requiresWiFi: storage.getWifiOnly(),
      retries: 3,
      allowPause: true,
      metaData: task.id,
    );
    return _enqueueRetry(task, bgTask);
  }

  Future<bool> _enqueueRetry(
    DownloadTaskModel previous,
    DownloadTask download,
  ) async {
    final index = tasks.indexWhere((task) => task.id == previous.id);
    if (index == -1 || !identical(tasks[index], previous)) return false;

    final pending = previous.copyWith(
      status: DownloadStatus.pending,
      downloadedBytes: 0,
    );
    final staged = download.copyWith(
      filename: _stagedFilename(download.taskId),
    );
    _taskCache[previous.id] = staged;
    tasks[index] = pending;
    notifyListeners();
    await _persistTasks();

    try {
      if (!tasks.any((task) => identical(task, pending))) return false;
      if (await _enqueue(staged)) return true;
    } catch (e) {
      Logger.e('Could not enqueue retry for ${previous.id}: $e');
    }

    final pendingIndex = tasks.indexWhere((task) => identical(task, pending));
    if (pendingIndex != -1) {
      tasks[pendingIndex] = previous;
      notifyListeners();
      await _persistTasks();
    }
    return false;
  }

  Future<bool> deleteTask(String taskId) async {
    await cancelTask(taskId);
    tasks.removeWhere((task) => task.id == taskId);
    notifyListeners();
    _taskCache.remove(taskId);
    await _persistTasks();
    return true;
  }
}
