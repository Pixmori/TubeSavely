import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:background_downloader/background_downloader.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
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
  final Map<String, http.Client> _relayClients = {};
  final Set<String> _cancelledRelayTasks = {};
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
    FileDownloader().updates.listen((update) async {
      _taskCache[update.task.taskId] = update.task;
      final index = tasks.indexWhere((task) => task.id == update.task.taskId);
      if (index != -1) {
        final existingTask = tasks[index];
        if (update is TaskStatusUpdate) {
          final newStatus = _convertStatus(update.status);
          String? resolvedPath = existingTask.savePath;
          int total = existingTask.totalBytes;
          int downloaded = existingTask.downloadedBytes;

          if (update.status == TaskStatus.complete) {
            try {
              final filePath = await update.task.filePath();
              if (filePath.isNotEmpty) {
                resolvedPath = filePath;
                final file = File(filePath);
                if (await file.exists()) {
                  final len = await file.length();
                  if (len > 0) {
                    total = len;
                    downloaded = len;
                  }
                }
              }
            } catch (_) {}
          }

          if (update.status == TaskStatus.failed &&
              update.responseStatusCode == 403 &&
              existingTask.requestBody == null &&
              _taskCache[existingTask.id] is DownloadTask &&
              _cleanHeaderRetriedTasks.add(existingTask.id)) {
            final prevTask = _taskCache[existingTask.id] as DownloadTask;
            final cleanTask = prevTask.copyWith(
              headers: const {'User-Agent': 'TubeSavely/1.2.0'},
            );
            _taskCache[existingTask.id] = cleanTask;
            Logger.w(
                'Download got HTTP 403 (${existingTask.id}), retrying with clean headers: ${existingTask.url}');
            unawaited(_enqueueRetry(existingTask, cleanTask));
            return;
          }

          final updatedTask = existingTask.copyWith(
            status: newStatus,
            savePath: resolvedPath,
            totalBytes: total,
            downloadedBytes: downloaded,
            completedAt: newStatus == DownloadStatus.completed
                ? DateTime.now()
                : existingTask.completedAt,
          );
          tasks[index] = updatedTask;
          notifyListeners();
          await _persistTasks();

          if (update.status == TaskStatus.complete) {
            _cleanHeaderRetriedTasks.remove(existingTask.id);
            _recordDownloadOutcome(updatedTask, RecordStatus.success);
          } else if (update.status == TaskStatus.canceled) {
            _cleanHeaderRetriedTasks.remove(existingTask.id);
            _recordDownloadOutcome(updatedTask, RecordStatus.canceled);
          } else if (update.status == TaskStatus.failed ||
              update.status == TaskStatus.notFound) {
            final desc = update.exception?.description ?? '';
            final code = update.responseStatusCode;
            Logger.e(
                'Download failed (${existingTask.id}): code=$code, desc=$desc, url=${existingTask.url}');
            String reason = desc.isNotEmpty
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
            _recordDownloadOutcome(
              updatedTask,
              RecordStatus.failed,
              errorMessage: reason,
            );
            Utils.showSnackbar(
              AppStrings.tr('download_failed'),
              '${existingTask.title}: $reason',
              isError: true,
            );
          }
        } else if (update is TaskProgressUpdate) {
          final expected = update.expectedFileSize > 0
              ? update.expectedFileSize
              : existingTask.totalBytes;
          final downloaded = expected > 0 && update.progress >= 0
              ? (expected * update.progress).toInt()
              : existingTask.downloadedBytes;
          tasks[index] = existingTask.copyWith(
            downloadedBytes: downloaded,
            totalBytes: expected,
          );
          notifyListeners();
        }
      }
    });
    return this;
  }

  void _loadPersistedTasks() {
    try {
      final saved = _storageProvider.getDownloadTasks();
      if (saved.isNotEmpty) {
        // 将上次遗留的 downloading 状态重置为 paused，避免假活跃状态
        tasks
          ..clear()
          ..addAll(saved.map((t) {
            if (t.status == DownloadStatus.downloading ||
                (t.status == DownloadStatus.pending && t.requestBody != null)) {
              return t.copyWith(status: DownloadStatus.paused);
            }
            return t;
          }));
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
          video, token,
          quality: quality,
          format: format,
          includeAudio: storage.getMergeAudio());
      final safeQuality = quality.replaceAll(RegExp(r'[\\/:*?"<>|\r\n\t]+'), '_');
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
      if (resolvedDirPath.startsWith(docsDir.path)) {
        subDirectory = resolvedDirPath
            .substring(docsDir.path.length)
            .replaceAll(RegExp(r'^[/\\]+'), '');
      } else {
        baseDir = BaseDirectory.root;
        subDirectory = resolvedDirPath;
      }
      final targetDir = Directory(resolvedDirPath);
      if (!await targetDir.exists()) {
        await targetDir.create(recursive: true);
      }
      final fullFilePath =
          '$resolvedDirPath${Platform.pathSeparator}$fileName';

      final DownloadTaskModel taskModel = DownloadTaskModel(
        id: taskId,
        videoId: video.id ?? '',
        title: video.title,
        url: downloadUrl,
        thumbnail: video.thumbnail,
        platform: video.platform,
        quality: quality,
        format: format,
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

      final DownloadTask bgTask = DownloadTask(
        taskId: taskId,
        url: mediaRequest.url,
        headers: mediaRequest.headers,
        post: mediaRequest.body != null ? jsonEncode(mediaRequest.body) : null,
        filename: fileName,
        directory: subDirectory,
        baseDirectory: baseDir,
        updates: Updates.statusAndProgress,
        requiresWiFi: storage.getWifiOnly(),
        retries: 3,
        allowPause: false,
        metaData: taskId,
      );

      if (mediaRequest.body != null) {
        unawaited(_startRelayDownload(taskModel, mediaRequest, fullFilePath));
        return taskModel;
      }

      _taskCache[taskId] = bgTask;
      final enqueued = await FileDownloader().enqueue(bgTask);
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
    if (task.requestBody != null || task.status == DownloadStatus.failed) {
      return retryTask(taskId);
    }
    final downloader = FileDownloader();
    final nativeTask = _taskCache[taskId] ?? await downloader.taskForId(taskId);
    return nativeTask is DownloadTask && await downloader.resume(nativeTask);
  }

  Future<bool> cancelTask(String taskId) async {
    final relayClient = _relayClients[taskId];
    if (relayClient != null) {
      if (!tasks.any((task) =>
          task.id == taskId &&
          (task.status == DownloadStatus.pending ||
              task.status == DownloadStatus.downloading))) {
        return false;
      }
      _cancelledRelayTasks.add(taskId);
      relayClient.close();
      _updateTask(taskId, status: DownloadStatus.canceled);
      return true;
    }
    return await FileDownloader().cancelTaskWithId(taskId);
  }

  void _updateTask(String taskId,
      {DownloadStatus? status,
      String? savePath,
      int? totalBytes,
      int? downloadedBytes}) {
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

  /// Stream a server-relay (POST) download, reporting real progress from
  /// bytes received against the server estimated size.
  Future<void> _startRelayDownload(DownloadTaskModel taskModel,
      MediaDownloadRequest mediaRequest, String targetPath) async {
    final taskId = taskModel.id;
    final client = http.Client();
    _relayClients[taskId] = client;
    IOSink? sink;
    Directory? workDir;
    StreamSubscription<List<ConnectivityResult>>? networkSubscription;
    var wifiUnavailable = false;
    void requireWifi(List<ConnectivityResult> results) {
      if (results.contains(ConnectivityResult.wifi)) return;
      wifiUnavailable = true;
      client.close();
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
      if (_cancelledRelayTasks.contains(taskId)) throw StateError('cancelled');
      _updateTask(taskId, status: DownloadStatus.downloading);
      final request = http.Request('POST', Uri.parse(mediaRequest.url));
      request.headers.addAll(mediaRequest.headers);
      request.body = jsonEncode(mediaRequest.body);
      final response =
          await client.send(request).timeout(const Duration(seconds: 180));
      if (wifiUnavailable || _cancelledRelayTasks.contains(taskId)) {
        throw StateError('Download interrupted');
      }
      if (response.statusCode >= 400) {
        var message = 'HTTP ${response.statusCode}';
        try {
          final decoded = jsonDecode(await response.stream.bytesToString());
          if (decoded is Map && decoded['msg'] != null) {
            message = decoded['msg'].toString();
          }
        } catch (_) {}
        throw StateError(message);
      }
      final contentType = response.headers['content-type'] ?? '';
      if (contentType.contains('json') || contentType.contains('text/')) {
        var message = AppStrings.tr('dl_failed_retry');
        try {
          final decoded = jsonDecode(await response.stream.bytesToString());
          if (decoded is Map && decoded['msg'] != null) {
            message = decoded['msg'].toString();
          }
        } catch (_) {}
        throw StateError(message);
      }
      var total = int.tryParse(
              response.headers['x-estimated-content-length'] ?? '') ??
          0;
      if (total <= 0) total = response.contentLength ?? 0;
      if (total <= 0) total = mediaRequest.estimatedBytes;
      if (total > 0) _updateTask(taskId, totalBytes: total);

      workDir = await Directory(p.dirname(targetPath)).createTemp('.download-');
      final temporaryFile = File(p.join(workDir.path, p.basename(targetPath)));
      sink = temporaryFile.openWrite();
      var received = 0;
      var lastNotify = DateTime.now();
      await for (final chunk
          in response.stream.timeout(const Duration(seconds: 60))) {
        if (wifiUnavailable || _cancelledRelayTasks.contains(taskId)) {
          throw StateError('Download interrupted');
        }
        sink.add(chunk);
        received += chunk.length;
        final now = DateTime.now();
        if (now.difference(lastNotify).inMilliseconds >= 250) {
          lastNotify = now;
          _updateTask(taskId,
              downloadedBytes: received,
              totalBytes: total > received ? total : received);
        }
      }
      await sink.flush();
      await sink.close();
      sink = null;
      if (received == 0) throw StateError('The downloaded media file is empty');
      if (response.headers['content-encoding'] == null &&
          response.contentLength != null &&
          received != response.contentLength) {
        throw StateError('The downloaded media file is incomplete');
      }
      if (wifiUnavailable || _cancelledRelayTasks.contains(taskId)) {
        throw StateError('Download interrupted');
      }
      final publishedPath =
          await publishMediaOutput(temporaryFile, targetPath);
      _updateTask(taskId,
          status: DownloadStatus.completed,
          savePath: publishedPath,
          totalBytes: received,
          downloadedBytes: received);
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
      try {
        await sink?.close();
      } catch (_) {}
      sink = null;
      final currentTask = tasks.cast<DownloadTaskModel?>().firstWhere(
            (t) => t?.id == taskId,
            orElse: () => taskModel,
          );
      if (_cancelledRelayTasks.contains(taskId)) {
        _updateTask(taskId, status: DownloadStatus.canceled);
        if (currentTask != null) {
          _recordDownloadOutcome(currentTask, RecordStatus.canceled);
        }
      } else {
        final reason = wifiUnavailable
            ? AppStrings.tr('settings_wifi_only')
            : (e is StateError ? e.message : '$e');
        Logger.e('Relay download failed ($taskId): $reason');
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
        Logger.w('Could not clean up relay download $taskId: $e');
      }
      _relayClients.remove(taskId);
      _cancelledRelayTasks.remove(taskId);
      client.close();
      await _persistTasks();
    }
  }

  Future<bool> retryTask(String taskId) async {
    if (_relayClients.containsKey(taskId)) return false;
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
    final cached = _taskCache[taskId];
    if (cached is DownloadTask) {
      return _enqueueRetry(task, cached);
    }

    final fileName = task.savePath != null && task.savePath!.isNotEmpty
        ? task.savePath!.split(RegExp(r'[/\\]')).last
        : '${task.title}_${task.quality}.${task.format}';
    final docsDir = await getApplicationDocumentsDirectory();
    BaseDirectory baseDir = BaseDirectory.applicationDocuments;
    String subDirectory = 'downloads';
    if (task.savePath != null && task.savePath!.isNotEmpty) {
      final parentDir = File(task.savePath!).parent.path;
      if (parentDir.startsWith(docsDir.path)) {
        subDirectory = parentDir
            .substring(docsDir.path.length)
            .replaceAll(RegExp(r'^[/\\]+'), '');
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
    if (isPostRelay) {
      final filePath = task.savePath != null && task.savePath!.isNotEmpty
          ? task.savePath!
          : '${docsDir.path}${Platform.pathSeparator}downloads${Platform.pathSeparator}$fileName';
      final pending = task.copyWith(
          status: DownloadStatus.pending, downloadedBytes: 0, savePath: filePath);
      final index = tasks.indexWhere((t) => t.id == task.id);
      if (index == -1 || !identical(tasks[index], task)) return false;
      tasks[index] = pending;
      notifyListeners();
      await _persistTasks();
      if (!tasks.any((t) => identical(t, pending))) return false;
      unawaited(_startRelayDownload(
        pending,
        MediaDownloadRequest(targetUrl, headers, task.requestBody,
            estimatedBytes: task.totalBytes),
        filePath,
      ));
      return true;
    }
    final bgTask = DownloadTask(
      taskId: task.id,
      url: targetUrl,
      headers: headers,
      post: isPostRelay ? jsonEncode(task.requestBody) : null,
      filename: fileName,
      directory: subDirectory,
      baseDirectory: baseDir,
      updates: Updates.statusAndProgress,
      requiresWiFi: storage.getWifiOnly(),
      retries: 3,
      allowPause: !isPostRelay,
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

    final pending = previous.copyWith(status: DownloadStatus.pending);
    _taskCache[previous.id] = download;
    tasks[index] = pending;
    notifyListeners();
    await _persistTasks();

    try {
      if (!tasks.any((task) => identical(task, pending))) return false;
      if (await _enqueue(download)) return true;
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
