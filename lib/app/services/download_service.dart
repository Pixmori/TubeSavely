import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:background_downloader/background_downloader.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:tubesavely/app/core/i18n/app_strings.dart';
import 'package:tubesavely/app/core/providers/app_provider_container.dart';
import 'package:tubesavely/app/core/providers/app_services_providers.dart'
    as providers;
import 'package:tubesavely/app/data/models/download_task_model.dart';
import 'package:tubesavely/app/data/models/video_model.dart';
import '../data/providers/storage_provider.dart';
import '../utils/logger.dart';
import '../utils/utils.dart';
import 'media_download_request.dart';

class DownloadService with ChangeNotifier {
  final StorageProvider _storageProvider;
  final List<DownloadTaskModel> tasks = <DownloadTaskModel>[];
  final Map<String, Task> _taskCache = {};
  final Set<String> _retryingTasks = {};
  final Map<String, http.Client> _relayClients = {};
  final Set<String> _cancelledRelayTasks = {};
  final Future<bool> Function(DownloadTask) _enqueue;

  DownloadService({
    StorageProvider? storageProvider,
    Future<bool> Function(DownloadTask)? enqueue,
  })
      : _storageProvider = storageProvider ??
            appProviderContainer.read(providers.storageProvider),
        _enqueue = enqueue ?? ((task) => FileDownloader().enqueue(task));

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

          tasks[index] = existingTask.copyWith(
            status: newStatus,
            savePath: resolvedPath,
            totalBytes: total,
            downloadedBytes: downloaded,
            completedAt: newStatus == DownloadStatus.completed
                ? DateTime.now()
                : existingTask.completedAt,
          );
          notifyListeners();
          await _persistTasks();

          if (update.status == TaskStatus.failed) {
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
            if (t.status == DownloadStatus.downloading) {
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

  Future<String> getDefaultDownloadPath() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}${Platform.pathSeparator}downloads');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir.path;
  }

  Future<DownloadTaskModel?> enqueueNewTask(
    VideoModel video, {
    required String quality,
    required String format,
    String? savePath,
  }) async {
    try {
      final String taskId = DateTime.now().millisecondsSinceEpoch.toString();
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
      final String fileName =
          '${cleanTitle}_$quality.${mediaRequest.outputExtension}';

      // 确保默认下载目录在 applicationDocuments/downloads 下，与 FileDownloader baseDirectory 一致
      final docsDir = await getApplicationDocumentsDirectory();
      BaseDirectory baseDir = BaseDirectory.applicationDocuments;
      String subDirectory = 'downloads';
      String resolvedDirPath =
          '${docsDir.path}${Platform.pathSeparator}$subDirectory';
      if (savePath != null && savePath.isNotEmpty) {
        if (Directory(savePath).existsSync()) {
          resolvedDirPath = savePath;
        } else if (savePath.endsWith('.$format')) {
          resolvedDirPath = File(savePath).parent.path;
        }
        if (resolvedDirPath.startsWith(docsDir.path)) {
          subDirectory = resolvedDirPath
              .substring(docsDir.path.length)
              .replaceAll(RegExp(r'^[/\\]+'), '');
        } else {
          baseDir = BaseDirectory.root;
          subDirectory = resolvedDirPath;
        }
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
        allowPause: mediaRequest.method == 'GET',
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
          tasks[idx] = tasks[idx].copyWith(status: DownloadStatus.failed);
          notifyListeners();
          await _persistTasks();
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
    final task = _taskCache[taskId];
    if (task != null) {
      return await FileDownloader().resume(task as DownloadTask);
    }
    return false;
  }

  Future<bool> cancelTask(String taskId) async {
    final relayClient = _relayClients[taskId];
    if (relayClient != null) {
      _cancelledRelayTasks.add(taskId);
      relayClient.close();
      _updateTask(taskId, status: DownloadStatus.canceled);
      return true;
    }
    return await FileDownloader().cancelTaskWithId(taskId);
  }

  void _updateTask(String taskId,
      {DownloadStatus? status, int? totalBytes, int? downloadedBytes}) {
    final index = tasks.indexWhere((task) => task.id == taskId);
    if (index == -1) return;
    tasks[index] = tasks[index].copyWith(
      status: status,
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
    try {
      _updateTask(taskId, status: DownloadStatus.downloading);
      final request = http.Request('POST', Uri.parse(mediaRequest.url));
      request.headers.addAll(mediaRequest.headers);
      request.body = jsonEncode(mediaRequest.body);
      final response = await client.send(request);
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

      sink = File(targetPath).openWrite();
      var received = 0;
      var lastNotify = DateTime.now();
      await for (final chunk
          in response.stream.timeout(const Duration(seconds: 60))) {
        if (_cancelledRelayTasks.contains(taskId)) {
          throw StateError('cancelled');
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
      _updateTask(taskId,
          status: DownloadStatus.completed,
          totalBytes: received,
          downloadedBytes: received);
      await _persistTasks();
    } catch (e) {
      try {
        await sink?.close();
      } catch (_) {}
      sink = null;
      if (_cancelledRelayTasks.contains(taskId)) {
        _updateTask(taskId, status: DownloadStatus.canceled);
      } else {
        Logger.e('Relay download failed ($taskId): $e');
        _updateTask(taskId, status: DownloadStatus.failed);
        Utils.showSnackbar(
          AppStrings.tr('download_failed'),
          '${taskModel.title}: $e',
          isError: true,
        );
      }
      try {
        final partial = File(targetPath);
        if (await partial.exists()) await partial.delete();
      } catch (_) {}
      await _persistTasks();
    } finally {
      _relayClients.remove(taskId);
      _cancelledRelayTasks.remove(taskId);
      client.close();
    }
  }

  Future<bool> retryTask(String taskId) async {
    if (!_retryingTasks.add(taskId)) return false;
    try {
      return await _retryTask(taskId);
    } finally {
      _retryingTasks.remove(taskId);
    }
  }

  Future<bool> _retryTask(String taskId) async {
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
          status: DownloadStatus.pending, downloadedBytes: 0);
      final index = tasks.indexWhere((t) => t.id == task.id);
      if (index != -1) tasks[index] = pending;
      notifyListeners();
      await _persistTasks();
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
