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
import '../utils/constants.dart';
import '../utils/logger.dart';
import '../utils/system_proxy.dart';
import '../utils/utils.dart';
import 'media_output.dart';
import 'media_download_request.dart';
import 'record_service.dart';

class DownloadService with ChangeNotifier {
  final StorageProvider _storageProvider;
  final RecordService _recordService;
  final _taskListChanges = ValueNotifier(0);
  StreamSubscription<void>? _nativeUpdates;
  final _taskProgress = <String, ValueNotifier<DownloadTaskModel>>{};

  Listenable get taskListChanges => _taskListChanges;

  ValueListenable<DownloadTaskModel> progressOf(DownloadTaskModel task) =>
      _taskProgress.putIfAbsent(task.id, () => ValueNotifier(task));

  void _notifyTaskList() {
    for (final task in tasks) {
      _taskProgress[task.id]?.value = task;
    }
    _taskListChanges.value++;
    notifyListeners();
  }

  void _notifyProgress(DownloadTaskModel task) {
    _taskProgress[task.id]?.value = task;
    notifyListeners();
  }

  @override
  void dispose() {
    unawaited(_nativeUpdates?.cancel());
    for (final progress in _taskProgress.values) {
      progress.dispose();
    }
    _taskListChanges.dispose();
    super.dispose();
  }

  final List<DownloadTaskModel> tasks = <DownloadTaskModel>[];
  final Map<String, Task> _taskCache = {};
  final Map<String, DateTime> _lastNativeProgress = {};
  final _pendingStarts = <String>{};
  final _nativeStarts = <String, Future<bool>>{};
  final _resumableTasks = <String>{};
  final Set<String> _retryingTasks = {};
  final Set<String> _cleanHeaderRetriedTasks = {};
  final Map<String, void Function()?> _cancelManagedDownloads = {};
  final Set<String> _cancelledManagedTasks = {};
  final Future<bool> Function(DownloadTask) _enqueue;
  Future<void>? _taskWrite;
  bool _taskWritePending = false;
  Future<void>? _notificationPermission;

  DownloadService({
    StorageProvider? storageProvider,
    RecordService? recordService,
    Future<bool> Function(DownloadTask)? enqueue,
  }) : _storageProvider =
           storageProvider ??
           appProviderContainer.read(providers.storageProvider),
       _recordService =
           recordService ??
           appProviderContainer.read(providers.recordServiceProvider),
       _enqueue = enqueue ?? ((task) => FileDownloader().enqueue(task));

  Future<bool> _enqueueNative(DownloadTask task) async {
    final start = Future<bool>.sync(() => _submitNative(task));
    _nativeStarts[task.taskId] = start;
    try {
      return await start;
    } finally {
      _nativeStarts.remove(task.taskId);
    }
  }

  Future<void> _requestNotificationPermission() async {
    if (!(Platform.isAndroid || Platform.isIOS) ||
        _storageProvider.getSetting('show_notification', defaultValue: true) !=
            true) {
      return;
    }
    await (_notificationPermission ??= () async {
      try {
        final permission = FileDownloader().permissions;
        final status = await permission.status(PermissionType.notifications);
        final firstAndroidRequest =
            Platform.isAndroid &&
            status == PermissionStatus.denied &&
            _storageProvider.getSetting('notification_permission_requested') !=
                true;
        if (status == PermissionStatus.undetermined || firstAndroidRequest) {
          await permission.request(PermissionType.notifications);
          if (Platform.isAndroid) {
            await _storageProvider.saveSetting(
              'notification_permission_requested',
              true,
            );
          }
        }
      } catch (e) {
        Logger.w(
          'Could not request download notification permission: ${e.runtimeType}',
        );
      }
    }());
  }

  Future<bool> _submitNative(DownloadTask task) {
    if ((Platform.isAndroid || Platform.isIOS) &&
        _storageProvider.getSetting('show_notification', defaultValue: true) ==
            true) {
      FileDownloader().configureNotificationForTask(
        task,
        running: TaskNotification(
          AppStrings.tr('downloading'),
          '{displayName}',
        ),
        error: TaskNotification(
          AppStrings.tr('download_failed'),
          '{displayName}',
        ),
        progressBar: true,
      );
    }
    return _enqueue(task);
  }

  void _recordDownloadOutcome(
    DownloadTaskModel task,
    RecordStatus status, {
    String? errorMessage,
  }) {
    final elapsedMs = DateTime.now().difference(task.createdAt).inMilliseconds;
    final originalUrl = (task.sourceUrl ?? task.requestBody?['url']?.toString())
        ?.trim();
    final resolvedSourceUrl = (originalUrl != null && originalUrl.isNotEmpty)
        ? originalUrl
        : task.url;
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
          .then<void>(
            (_) {},
            onError: (Object e, StackTrace _) {
              Logger.w('Failed to record download history: $e');
            },
          ),
    );
  }

  Future<DownloadService> init({
    Future<List<String>> Function()? activeTaskIds,
  }) async {
    if (_nativeUpdates != null) return this;
    _loadPersistedTasks();
    final pending = tasks
        .where((t) => t.status == DownloadStatus.pending)
        .toSet();
    final downloader = FileDownloader();
    _nativeUpdates = downloader.updates
        .asyncMap(_handleNativeUpdate)
        .listen(
          (_) {},
          onError: (Object error) {
            Logger.w('Could not process download update: $error');
          },
        );
    if (Platform.isAndroid || Platform.isIOS) {
      await downloader.resumeFromBackground();
    }
    if (pending.isNotEmpty) {
      // A process exit can split the local pending write from native enqueue.
      final active = (await (activeTaskIds ?? downloader.allTaskIds)()).toSet();
      var changed = false;
      for (final (index, task) in tasks.indexed) {
        if (pending.contains(task) && !active.contains(task.id)) {
          tasks[index] = task.copyWith(status: DownloadStatus.paused);
          changed = true;
        }
      }
      if (changed) {
        _notifyTaskList();
        await _persistTasks();
      }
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
      final now = DateTime.now();
      final last = _lastNativeProgress[taskId];
      if (last != null && now.difference(last).inMilliseconds < 250) return;
      _lastNativeProgress[taskId] = now;
      final expected = update.expectedFileSize > 0
          ? update.expectedFileSize
          : existing.totalBytes;
      final downloaded = expected > 0 && update.progress >= 0
          ? (expected * update.progress).toInt()
          : existing.downloadedBytes;
      tasks[index] = existing.copyWith(
        downloadedBytes: downloaded,
        totalBytes: expected,
      );
      _notifyProgress(tasks[index]);
      return;
    }
    if (update is! TaskStatusUpdate) return;
    _lastNativeProgress.remove(taskId);
    if (update.status != TaskStatus.running) _resumableTasks.remove(taskId);

    var status = _convertStatus(update.status);
    var savePath = existing.savePath;
    var total = existing.totalBytes;
    var downloaded = existing.downloadedBytes;
    String? outputError;
    if (status == DownloadStatus.completed) {
      if (existing.status == DownloadStatus.completed) return;
      try {
        final file = File(await nativeTask.filePath());
        try {
          total = downloaded = await validateDownloadedMedia(
            file,
            headers: update.responseHeaders,
            partialResponse: update.responseStatusCode == 206,
          );
        } catch (_) {
          if (staged && await file.exists()) await file.delete();
          rethrow;
        }
        // The native job writes to a private name in the destination directory.
        savePath = staged
            ? await publishMediaOutput(
                file,
                p.join(file.parent.path, _targetFilename(existing)),
              )
            : file.path;
      } catch (e) {
        status = DownloadStatus.failed;
        outputError = e is StateError
            ? e.message
            : AppStrings.tr('dl_failed_retry');
      }
    }

    final code =
        update.responseStatusCode ??
        switch (update.exception) {
          TaskHttpException(:final httpResponseCode)
              when httpResponseCode > 0 =>
            httpResponseCode,
          _ => null,
        };
    if (status == DownloadStatus.failed) {
      final desc = outputError ?? update.exception?.description ?? '';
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
      outputError = reason;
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
    if (status == DownloadStatus.downloading &&
        nativeTask is DownloadTask &&
        nativeTask.allowPause) {
      unawaited(_checkResumeSupport(nativeTask));
    }
    _taskProgress[taskId]?.value = updated;
    if (update.status == TaskStatus.failed &&
        code == 403 &&
        existing.requestBody == null &&
        nativeTask is DownloadTask &&
        _cleanHeaderRetriedTasks.add(taskId)) {
      Logger.w('Download got HTTP 403 ($taskId), retrying with clean headers');
      final retry = nativeTask.copyWith(
        headers: const {'User-Agent': 'TubeSavely/${Constants.APP_VERSION}'},
      );
      if (await _enqueueRetry(updated, retry)) return;
      if (!tasks.any((task) => identical(task, updated))) return;
    } else {
      _notifyTaskList();
      await _persistTasks();
    }

    if (status == DownloadStatus.completed) {
      _cleanHeaderRetriedTasks.remove(taskId);
      _recordDownloadOutcome(updated, RecordStatus.success);
    } else if (status == DownloadStatus.canceled) {
      _cleanHeaderRetriedTasks.remove(taskId);
      _recordDownloadOutcome(updated, RecordStatus.canceled);
    } else if (status == DownloadStatus.failed) {
      final reason = updated.errorMessage ?? AppStrings.tr('dl_failed_retry');
      _recordDownloadOutcome(
        updated,
        RecordStatus.failed,
        errorMessage: reason,
      );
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
        _notifyTaskList();
      }
    } catch (_) {}
  }

  Future<void> _persistTasks() {
    _taskWritePending = true;
    return _taskWrite ??= Future<void>.microtask(() async {
      try {
        while (_taskWritePending) {
          _taskWritePending = false;
          try {
            await _storageProvider.saveDownloadTasks(tasks.toList());
          } catch (e) {
            Logger.w('Could not persist download tasks: ${e.runtimeType}');
          }
        }
      } finally {
        _taskWrite = null;
      }
    });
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
    var selectingMedia = false;
    try {
      final String taskId = DateTime.now().microsecondsSinceEpoch.toString();
      String cleanTitle = video.title
          .replaceAll(RegExp(r'[\\/:*?"<>|\r\n\t]+'), '_')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      if (cleanTitle.length > 80) {
        cleanTitle = cleanTitle.substring(0, 80).trim();
      }
      final storage = _storageProvider;
      final token = await storage.getUserToken();
      selectingMedia = true;
      final mediaRequest = MediaDownloadRequest.forVideo(
        video,
        token,
        quality: quality,
        format: format,
        includeAudio: storage.getMergeAudio(),
      );
      selectingMedia = false;
      if (mediaRequest.body == null && !mediaRequest.isDirectHls) {
        await _requestNotificationPermission();
      }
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
        sourceUrl: video.url,
        title: video.title,
        url: mediaRequest.body == null ? mediaRequest.url : video.url,
        thumbnail: video.thumbnail,
        platform: video.platform,
        quality: quality,
        format: mediaRequest.outputExtension,
        savePath: fullFilePath,
        requestUrl: mediaRequest.url,
        requestBody: mediaRequest.body,
        totalBytes: mediaRequest.estimatedBytes,
        status: DownloadStatus.pending,
        createdAt: DateTime.now(),
      );

      _pendingStarts.add(taskId);
      tasks.add(taskModel);
      _notifyTaskList();
      await _persistTasks();
      if (!_pendingStarts.remove(taskId)) return null;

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
        allowPause: true,
        displayName: fileName,
        metaData: taskId,
      );

      _taskCache[taskId] = bgTask;
      var enqueued = false;
      try {
        enqueued = await _enqueueNative(bgTask);
      } catch (e) {
        Logger.e('Could not enqueue download $taskId: $e');
      }
      if (!enqueued) {
        Logger.e('FileDownloader().enqueue returned false for $taskId');
        final idx = tasks.indexWhere((t) => t.id == taskId);
        if (idx != -1) {
          final failedTask = tasks[idx].copyWith(
            status: DownloadStatus.failed,
            errorMessage: 'Enqueue failed',
          );
          tasks[idx] = failedTask;
          _notifyTaskList();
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
      if (selectingMedia && e is StateError) rethrow;
      Logger.e('enqueueNewTask error: $e');
      return null;
    }
  }

  bool canPause(DownloadTaskModel task) =>
      task.status == DownloadStatus.downloading &&
      _resumableTasks.contains(task.id);

  Future<void> _checkResumeSupport(DownloadTask native) async {
    try {
      final supported = await FileDownloader()
          .taskCanResume(native)
          .timeout(const Duration(seconds: 45), onTimeout: () => false);
      if (supported &&
          tasks.any(
            (task) =>
                task.id == native.taskId &&
                task.status == DownloadStatus.downloading,
          )) {
        _resumableTasks.add(native.taskId);
        _notifyTaskList();
      }
    } catch (e) {
      Logger.w('Could not check download resume support: ${e.runtimeType}');
    }
  }

  Future<bool> pauseTask(String taskId) async {
    final task = tasks.where((task) => task.id == taskId).firstOrNull;
    if (task == null || !canPause(task)) return false;
    final native = _taskCache[taskId];
    return native is DownloadTask && await FileDownloader().pause(native);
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
    if (nativeTask is DownloadTask &&
        await downloader.resume(
          nativeTask.copyWith(requiresWiFi: _storageProvider.getWifiOnly()),
        )) {
      return true;
    }
    return retryTask(taskId);
  }

  Future<bool> cancelTask(String taskId) async {
    if (_pendingStarts.remove(taskId)) {
      _updateTask(taskId, status: DownloadStatus.canceled);
      await _persistTasks();
      return true;
    }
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
    final start = _nativeStarts[taskId];
    if (start != null) {
      try {
        if (!await start) return false;
      } catch (_) {
        return false;
      }
    }
    return await FileDownloader().cancelTaskWithId(taskId);
  }

  void _updateTask(
    String taskId, {
    DownloadStatus? status,
    String? savePath,
    int? totalBytes,
    int? downloadedBytes,
    String? errorMessage,
  }) {
    final index = tasks.indexWhere((task) => task.id == taskId);
    if (index == -1) return;
    tasks[index] = tasks[index].copyWith(
      status: status,
      savePath: savePath,
      totalBytes: totalBytes,
      downloadedBytes: downloadedBytes,
      errorMessage: errorMessage,
      completedAt: status == DownloadStatus.completed
          ? DateTime.now()
          : tasks[index].completedAt,
    );
    if (status == null) {
      _notifyProgress(tasks[index]);
    } else {
      _taskProgress[taskId]?.value = tasks[index];
      _notifyTaskList();
    }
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
      final received = client == null
          ? await validateDownloadedMedia(temporaryFile)
          : await temporaryFile.length();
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
        _updateTask(
          taskId,
          status: DownloadStatus.failed,
          errorMessage: reason,
        );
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
    final response = await client
        .send(request)
        .timeout(const Duration(seconds: 180));
    if (interrupted()) throw StateError('Download interrupted');
    final contentType = response.headers['content-type']?.toLowerCase() ?? '';
    if (response.statusCode >= 400 ||
        contentType.contains('json') ||
        contentType.contains('text/')) {
      throw StateError(
        await readMediaError(
          response,
          response.statusCode >= 400
              ? 'HTTP ${response.statusCode}'
              : AppStrings.tr('dl_html_content_error'),
        ),
      );
    }

    var total = response.contentLength ?? 0;
    if (total <= 0)
      total =
          int.tryParse(response.headers['x-estimated-content-length'] ?? '') ??
          0;
    if (total <= 0) total = mediaRequest.estimatedBytes;
    if (total > 0) _updateTask(taskId, totalBytes: total);

    var lastNotify = DateTime.now();
    await writeMediaResponse(
      response,
      output,
      interrupted: interrupted,
      onProgress: (received) {
        final now = DateTime.now();
        if (now.difference(lastNotify).inMilliseconds >= 250) {
          lastNotify = now;
          _updateTask(taskId, downloadedBytes: received, totalBytes: total);
        }
      },
    );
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
        task.status == DownloadStatus.downloading)
      return false;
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
    final isPostRelay =
        task.requestBody != null &&
        task.requestUrl != null &&
        task.requestUrl!.isNotEmpty;
    final token = isPostRelay ? await storage.getUserToken() : null;
    final targetUrl = (task.requestUrl != null && task.requestUrl!.isNotEmpty)
        ? task.requestUrl!
        : task.url;
    final source = Uri.tryParse(task.sourceUrl ?? task.url);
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
      _pendingStarts.add(taskId);
      tasks[index] = pending;
      _notifyTaskList();
      await _persistTasks();
      if (!_pendingStarts.remove(taskId)) return false;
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
      requiresWiFi: _storageProvider.getWifiOnly(),
    );
    _taskCache[previous.id] = staged;
    _pendingStarts.add(previous.id);
    tasks[index] = pending;
    _notifyTaskList();
    await _persistTasks();

    try {
      if (!_pendingStarts.remove(previous.id)) return false;
      if (await _enqueueNative(staged)) return true;
    } catch (e) {
      Logger.e('Could not enqueue retry for ${previous.id}: $e');
    }

    final pendingIndex = tasks.indexWhere((task) => identical(task, pending));
    if (pendingIndex != -1) {
      tasks[pendingIndex] = previous;
      _notifyTaskList();
      await _persistTasks();
    }
    return false;
  }

  Future<bool> deleteTask(String taskId) async {
    final task = tasks.where((task) => task.id == taskId).firstOrNull;
    if (task == null) return false;
    if (task.status == DownloadStatus.pending ||
        task.status == DownloadStatus.downloading) {
      if (!await cancelTask(taskId)) return false;
    } else if (task.status == DownloadStatus.paused) {
      await cancelTask(taskId);
    }
    tasks.removeWhere((task) => task.id == taskId);
    _taskProgress.remove(taskId)?.dispose();
    _notifyTaskList();
    _taskCache.remove(taskId);
    _resumableTasks.remove(taskId);
    _lastNativeProgress.remove(taskId);
    await _persistTasks();
    return true;
  }
}
