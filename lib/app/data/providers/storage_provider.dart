import 'dart:convert';
import 'dart:io';

import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../services/media_download_request.dart';
import '../../services/video_converter_service.dart';
import '../../utils/constants.dart';
import '../../utils/logger.dart';
import '../models/download_task_model.dart';
import '../models/user_model.dart';
import '../models/video_model.dart';

class StorageProvider {
  static const String _favoritesKey = 'favorite_videos';
  static const String _legacyMigratedKey = 'legacy_gs_migrated_v1';

  SharedPreferences? _prefs;
  final FlutterSecureStorage _secureStorage = const FlutterSecureStorage(
    mOptions: MacOsOptions(usesDataProtectionKeychain: false),
  );
  Future<void>? _initFuture;
  Future<void>? _legacyMigration;
  final Map<String, Future<void>> _pendingWrites = {};

  Future<void> _serializeWrite(String key, Future<void> Function() action) {
    final previous = _pendingWrites[key] ?? Future<void>.value();
    final write = previous.then((_) => action());
    final tail = write.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    _pendingWrites[key] = tail;
    return write.whenComplete(() {
      if (identical(_pendingWrites[key], tail)) _pendingWrites.remove(key);
    });
  }

  /// 初始化并预加载 SharedPreferences 实例（可安全重复调用）。
  Future<void> init({SharedPreferences? prefs}) async {
    if (prefs != null) {
      _prefs = prefs;
      return;
    }
    if (_prefs != null) return;
    final pending = _initFuture ??= () async {
      _prefs = await SharedPreferences.getInstance();
    }();
    try {
      await pending;
    } catch (_) {
      if (identical(_initFuture, pending)) _initFuture = null;
      rethrow;
    }
  }

  Future<SharedPreferences> _ensurePrefs() async {
    if (_prefs != null) return _prefs!;
    await init();
    return _prefs!;
  }

  /// 一次性迁移旧版 GetStorage.gs 数据到 SharedPreferences。
  ///
  /// 保留已写入的新值，补齐旧版数据中仍缺失的键。
  Future<void> migrateLegacyGetStorageIfNeeded({String? legacyFilePath}) {
    return _legacyMigration ??= _migrateLegacyGetStorage(legacyFilePath)
        .whenComplete(() {
          _legacyMigration = null;
        });
  }

  Future<void> _migrateLegacyGetStorage(String? legacyFilePath) async {
    final prefs = await _ensurePrefs();
    if (prefs.getBool(_legacyMigratedKey) == true) return;

    try {
      final File legacyFile;
      if (legacyFilePath != null && legacyFilePath.isNotEmpty) {
        legacyFile = File(legacyFilePath);
      } else {
        final docsDir = await getApplicationDocumentsDirectory();
        legacyFile = File('${docsDir.path}/GetStorage.gs');
      }

      final rawContent = await legacyFile.exists()
          ? await legacyFile.readAsString()
          : '';
      final decoded = rawContent.trim().isEmpty
          ? <String, dynamic>{}
          : jsonDecode(rawContent);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Invalid legacy storage data');
      }
      for (final entry in decoded.entries) {
        final key = entry.key;
        final value = entry.value;
        if (key == _legacyMigratedKey || value == null) continue;
        if (key == Constants.STORAGE_USER_TOKEN) {
          if (value is String &&
              value.isNotEmpty &&
              await getUserToken() == null) {
            await saveUserToken(value);
          }
          continue;
        }
        if (prefs.containsKey(key)) continue;
        if (!await _writeData(prefs, key, value)) {
          throw StateError('Could not migrate preference $key');
        }
      }
      if (!await prefs.setBool(_legacyMigratedKey, true)) {
        throw StateError('Could not record legacy migration completion');
      }
    } catch (e) {
      // SharedPreferences updates its cache before the platform write completes.
      Logger.w('Legacy GetStorage migration skipped: $e');
      try {
        await prefs.reload();
      } catch (reloadError) {
        Logger.w('Could not reload preferences after migration: $reloadError');
      }
    }
  }

  Future<void> saveUserToken(String token) =>
      _serializeWrite(Constants.STORAGE_USER_TOKEN, () async {
        final prefs = await _ensurePrefs();
        await _secureStorage.write(
          key: Constants.STORAGE_USER_TOKEN,
          value: token,
        );
        await prefs.remove(Constants.STORAGE_USER_TOKEN);
      });

  Future<String?> getUserToken() async {
    const key = Constants.STORAGE_USER_TOKEN;
    String? token;
    await _serializeWrite(key, () async {
      final prefs = await _ensurePrefs();
      final legacyToken = prefs.getString(key);
      // The macOS build that wrote preferences could leave an older keychain token behind.
      final secureToken = Platform.isMacOS && legacyToken != null
          ? null
          : await _secureStorage.read(key: key);
      if (secureToken != null && secureToken.isNotEmpty) {
        token = secureToken;
      } else if (legacyToken != null) {
        if (legacyToken.isEmpty) {
          await _secureStorage.delete(key: key);
        } else {
          await _secureStorage.write(key: key, value: legacyToken);
          token = legacyToken;
        }
      }
      if (legacyToken != null) await prefs.remove(key);
    });
    return token;
  }

  Future<void> clearUserToken() =>
      _serializeWrite(Constants.STORAGE_USER_TOKEN, () async {
        final prefs = await _ensurePrefs();
        await _secureStorage.delete(key: Constants.STORAGE_USER_TOKEN);
        await prefs.remove(Constants.STORAGE_USER_TOKEN);
      });

  Future<void> saveUserInfo(UserModel user) async {
    final prefs = await _ensurePrefs();
    await prefs.setString(Constants.STORAGE_USER_INFO, jsonEncode(user.toJson()));
  }

  UserModel? getUserInfo() {
    final userJson = _prefs?.getString(Constants.STORAGE_USER_INFO);
    if (userJson == null) return null;
    try {
      return UserModel.fromJson(jsonDecode(userJson));
    } catch (e) {
      return null;
    }
  }

  Future<void> clearUserData() async {
    await clearUserToken();
    final prefs = await _ensurePrefs();
    await prefs.remove(Constants.STORAGE_USER_INFO);
  }

  // 下载历史
  Future<void> saveDownloadHistory(List<VideoModel> videos) =>
      _serializeWrite(Constants.STORAGE_DOWNLOAD_HISTORY,
          () => _saveDownloadHistory(videos));

  Future<void> _saveDownloadHistory(List<VideoModel> videos) async {
    final prefs = await _ensurePrefs();
    final List<Map<String, dynamic>> jsonList =
        videos.map((video) => video.toJson()).toList();
    await prefs.setString(
      Constants.STORAGE_DOWNLOAD_HISTORY,
      jsonEncode(jsonList),
    );
  }

  Future<void> addToDownloadHistory(VideoModel video) =>
      _serializeWrite(Constants.STORAGE_DOWNLOAD_HISTORY, () async {
        await _ensurePrefs();
        final history = getDownloadHistory();
        if (history.any((item) => item.url == video.url)) return;
        await _saveDownloadHistory([...history, video]);
      });

  Future<void> removeFromDownloadHistory(Set<String> urls) =>
      _serializeWrite(Constants.STORAGE_DOWNLOAD_HISTORY, () async {
        await _ensurePrefs();
        final history = getDownloadHistory();
        history.removeWhere((video) => urls.contains(video.url));
        await _saveDownloadHistory(history);
      });

  List<VideoModel> getDownloadHistory() {
    final historyJson = _prefs?.getString(Constants.STORAGE_DOWNLOAD_HISTORY);
    if (historyJson == null) return [];
    try {
      final List<dynamic> jsonList = jsonDecode(historyJson);
      return jsonList.map((json) => VideoModel.fromJson(json)).toList();
    } catch (e) {
      return [];
    }
  }

  Future<void> clearDownloadHistory() =>
      _serializeWrite(Constants.STORAGE_DOWNLOAD_HISTORY, () async {
        final prefs = await _ensurePrefs();
        await prefs.remove(Constants.STORAGE_DOWNLOAD_HISTORY);
      });

  // 下载任务
  Future<void> saveDownloadTasks(List<DownloadTaskModel> tasks) =>
      _serializeWrite(Constants.STORAGE_DOWNLOAD_TASKS, () async {
    final prefs = await _ensurePrefs();
    final List<Map<String, dynamic>> jsonList =
        tasks.map((task) => task.toJson()).toList();
    await prefs.setString(
      Constants.STORAGE_DOWNLOAD_TASKS,
      jsonEncode(jsonList),
    );
  });

  Future<void> addDownloadTask(DownloadTaskModel task) async {
    final List<DownloadTaskModel> tasks = getDownloadTasks();
    tasks.add(task);
    await saveDownloadTasks(tasks);
  }

  Future<void> updateDownloadTask(DownloadTaskModel task) async {
    final List<DownloadTaskModel> tasks = getDownloadTasks();
    final index = tasks.indexWhere((t) => t.id == task.id);
    if (index != -1) {
      tasks[index] = task;
      await saveDownloadTasks(tasks);
    }
  }

  Future<void> removeDownloadTask(String taskId) async {
    final List<DownloadTaskModel> tasks = getDownloadTasks();
    tasks.removeWhere((task) => task.id == taskId);
    await saveDownloadTasks(tasks);
  }

  List<DownloadTaskModel> getDownloadTasks() {
    final tasksJson = _prefs?.getString(Constants.STORAGE_DOWNLOAD_TASKS);
    if (tasksJson == null) return [];
    final tasks = <DownloadTaskModel>[];
    try {
      final entries = jsonDecode(tasksJson);
      if (entries is! List) return tasks;
      for (final entry in entries) {
        try {
          if (entry is Map<String, dynamic>) {
            tasks.add(DownloadTaskModel.fromJson(entry));
          }
        } catch (e) {
          Logger.w('Skipped an unreadable download task: ${e.runtimeType}');
        }
      }
    } on FormatException {
      Logger.w('Could not decode stored download tasks');
    }
    return tasks;
  }

  // 主题设置
  Future<void> saveThemeMode(ThemeMode mode) async {
    final prefs = await _ensurePrefs();
    await prefs.setInt(Constants.STORAGE_THEME_KEY, mode.index);
  }

  ThemeMode? getThemeMode() {
    final index = _prefs?.getInt(Constants.STORAGE_THEME_KEY);
    if (index == null || index < 0 || index >= ThemeMode.values.length) {
      return null;
    }
    return ThemeMode.values[index];
  }

  Future<void> setThemeModeName(String mode) async {
    if (mode == 'dark') {
      await saveThemeMode(ThemeMode.dark);
    } else if (mode == 'light') {
      await saveThemeMode(ThemeMode.light);
    } else {
      await saveThemeMode(ThemeMode.system);
    }
  }

  // 下载路径设置便捷方法
  String getDownloadPath() {
    return getSetting('download_path', defaultValue: '') as String? ?? '';
  }

  /// 解析统一根目录（未设置时默认 <Documents>/TubeSavely；自定义目录统一落到 <目录>/TubeSavely）
  Future<String> resolveBaseOutputDir() async {
    var base = getDownloadPath().trim().replaceAll(RegExp(r'[/\\]+$'), '');
    if (base.isEmpty) {
      final docs = await getApplicationDocumentsDirectory();
      final docsPath = docs.path.replaceAll(RegExp(r'[/\\]+$'), '');
      base = p.join(docsPath, 'TubeSavely');
      await setDownloadPath(base);
    } else {
      if (base.endsWith(':')) {
        base = '$base${Platform.pathSeparator}';
      }
      if (p.basename(base).toLowerCase() != 'tubesavely') {
        base = p.join(base, 'TubeSavely');
        await setDownloadPath(base);
      }
    }
    final dir = Directory(base);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return base;
  }

  Future<String> _resolveSubOutputDir(String subDir) async {
    final base = await resolveBaseOutputDir();
    final dir = Directory(p.join(base, subDir));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir.path;
  }

  /// 下载输出目录：<根目录>/downloads
  Future<String> resolveDownloadsDir() => _resolveSubOutputDir('downloads');

  /// 转换输出目录：<根目录>/converted
  Future<String> resolveConvertedDir() => _resolveSubOutputDir('converted');

  /// 压缩输出目录：<根目录>/compressed
  Future<String> resolveCompressedDir() => _resolveSubOutputDir('compressed');

  int getDefaultVideoQuality() {
    final val = getSetting('default_video_quality',
        defaultValue: Constants.DEFAULT_VIDEO_QUALITY);
    if (val is int) return val;
    if (val is num) return val.toInt();
    final str = val?.toString().trim().toUpperCase() ?? '';
    if (str == '4K') return 2160;
    if (str == '2K') return 1440;
    return int.tryParse(str.replaceAll('P', '')) ??
        Constants.DEFAULT_VIDEO_QUALITY;
  }

  String getDefaultVideoFormat() {
    final val = getSetting('default_video_format',
        defaultValue: Constants.DEFAULT_VIDEO_FORMAT);
    final str = val?.toString().trim().toLowerCase() ?? '';
    return str.isNotEmpty ? str : Constants.DEFAULT_VIDEO_FORMAT;
  }

  bool getWifiOnly() {
    return getSetting('wifi_only', defaultValue: Constants.DEFAULT_WIFI_ONLY) ==
        true;
  }

  bool getAutoDownload() {
    return getSetting('auto_download',
            defaultValue: Constants.DEFAULT_AUTO_DOWNLOAD) ==
        true;
  }

  bool getMergeAudio() {
    return getSetting('desktop_merge_audio', defaultValue: true) == true;
  }

  bool getAutoRecode() {
    return getSetting('desktop_auto_recode', defaultValue: false) == true;
  }

  /// 按用户设置的默认分辨率从解析结果中匹配最接近的清晰度标签
  String resolvePreferredQuality(VideoModel video, {String fallback = '1080P', String? format}) {
    final qualities = MediaDownloadRequest.qualitiesFor(video, format ?? resolvePreferredFormat(video));
    if (qualities.isEmpty) return fallback;
    final target = getDefaultVideoQuality();
    final exact = qualities.firstWhereOrNull((q) {
      final minDim = (q.width > 0 && q.height > 0 && q.width < q.height)
          ? q.width
          : q.height;
      return minDim == target ||
          q.label.toLowerCase() == '${target}p' ||
          (target == 2160 && q.label.toUpperCase() == '4K') ||
          (target == 1440 && q.label.toUpperCase() == '2K');
    });
    if (exact != null) return exact.label;

    // 若无精确匹配，优先选不超过目标分辨率的最高清晰度，否则取第一项
    VideoQuality? bestUnder;
    int bestDim = -1;
    for (final q in qualities) {
      final dim = (q.width > 0 && q.height > 0 && q.width < q.height)
          ? q.width
          : q.height;
      if (dim > 0 && dim <= target && dim > bestDim) {
        bestDim = dim;
        bestUnder = q;
      }
    }
    return bestUnder?.label ?? qualities.first.label;
  }

  /// 按用户设置的默认格式从解析结果中匹配格式标签
  String resolvePreferredFormat(VideoModel video, {String fallback = 'MP4'}) {
    final formats = MediaDownloadRequest.availableFormats(video);
    final target = getDefaultVideoFormat().toLowerCase();
    final preferred = formats.contains(target) ? target : formats.first;
    return video.formats
        .where((format) => format.label.toLowerCase() == preferred)
        .firstOrNull?.label ?? preferred.toUpperCase();
  }

  // 收藏视频管理
  List<VideoModel> getFavoriteVideos() {
    final raw = _prefs?.getString(_favoritesKey);
    if (raw == null) return [];
    try {
      final List<dynamic> jsonList = jsonDecode(raw);
      return jsonList.map((json) => VideoModel.fromJson(json)).toList();
    } catch (e) {
      return [];
    }
  }

  bool isVideoFavorited(String url) {
    return getFavoriteVideos().any((v) => v.url == url);
  }

  Future<bool> toggleFavoriteVideo(VideoModel video) async {
    final prefs = await _ensurePrefs();
    final favorites = getFavoriteVideos();
    final idx = favorites.indexWhere((v) => v.url == video.url);
    bool nowFavorited;
    if (idx >= 0) {
      favorites.removeAt(idx);
      nowFavorited = false;
    } else {
      favorites.insert(0, video);
      nowFavorited = true;
    }
    final jsonList = favorites.map((v) => v.toJson()).toList();
    await prefs.setString(_favoritesKey, jsonEncode(jsonList));
    return nowFavorited;
  }

  Future<void> setDownloadPath(String path) async {
    await saveSetting('download_path', path);
  }

  // 应用设置
  Future<void> saveSetting(String key, dynamic value) async {
    final prefs = await _ensurePrefs();
    final Map<String, dynamic> settings = getSettings();
    settings[key] = value;
    await prefs.setString(Constants.STORAGE_SETTINGS, jsonEncode(settings));
  }

  dynamic getSetting(String key, {dynamic defaultValue}) {
    final settings = getSettings();
    return settings[key] ?? defaultValue;
  }

  Map<String, dynamic> getSettings() {
    final settingsJson = _prefs?.getString(Constants.STORAGE_SETTINGS);
    if (settingsJson == null) return {};
    try {
      final decoded = jsonDecode(settingsJson);
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
      return {};
    } catch (e) {
      return {};
    }
  }

  // 通用方法
  Future<void> saveData(String key, dynamic value) async {
    final prefs = await _ensurePrefs();
    await _writeData(prefs, key, value);
  }

  Future<bool> _writeData(SharedPreferences prefs, String key, dynamic value) {
    if (value == null) {
      return prefs.remove(key);
    } else if (value is String) {
      return prefs.setString(key, value);
    } else if (value is int) {
      return prefs.setInt(key, value);
    } else if (value is double) {
      return prefs.setDouble(key, value);
    } else if (value is bool) {
      return prefs.setBool(key, value);
    } else if (value is List<String>) {
      return prefs.setStringList(key, value);
    } else {
      return prefs.setString(key, jsonEncode(value));
    }
  }

  dynamic getData(String key, {dynamic defaultValue}) {
    final value = _prefs?.get(key);
    if (value == null) return defaultValue;
    if (value is String) {
      final trimmed = value.trim();
      if ((trimmed.startsWith('{') && trimmed.endsWith('}')) ||
          (trimmed.startsWith('[') && trimmed.endsWith(']'))) {
        try {
          return jsonDecode(value);
        } catch (_) {
          return value;
        }
      }
    }
    return value;
  }

  Future<void> removeData(String key) async {
    final prefs = await _ensurePrefs();
    await prefs.remove(key);
  }

  Future<void> clearAll() async {
    final prefs = await _ensurePrefs();
    await prefs.clear();
  }

  // 视频转换任务
  Future<void> saveConversionTasks(List<ConversionTask> tasks) =>
      _serializeWrite(Constants.STORAGE_CONVERSION_TASKS,
          () => _saveConversionTasks(tasks));

  Future<void> _saveConversionTasks(List<ConversionTask> tasks) async {
    final prefs = await _ensurePrefs();
    final List<Map<String, dynamic>> jsonList =
        tasks.map((task) => task.toJson()).toList();
    await prefs.setString(
      Constants.STORAGE_CONVERSION_TASKS,
      jsonEncode(jsonList),
    );
  }

  Future<void> addConversionTask(ConversionTask task) =>
      _serializeWrite(Constants.STORAGE_CONVERSION_TASKS, () async {
        await _ensurePrefs();
        await _saveConversionTasks([...getConversionTasks(), task]);
      });

  Future<void> updateConversionTask(ConversionTask task) =>
      _serializeWrite(Constants.STORAGE_CONVERSION_TASKS, () async {
        await _ensurePrefs();
        final tasks = getConversionTasks();
        final index = tasks.indexWhere((t) => t.id == task.id);
        if (index == -1) return;
        tasks[index] = task;
        await _saveConversionTasks(tasks);
      });

  Future<void> removeConversionTask(String taskId) =>
      _serializeWrite(Constants.STORAGE_CONVERSION_TASKS, () async {
        await _ensurePrefs();
        final tasks = getConversionTasks();
        tasks.removeWhere((task) => task.id == taskId);
        await _saveConversionTasks(tasks);
      });

  List<ConversionTask> getConversionTasks() {
    final tasksJson = _prefs?.getString(Constants.STORAGE_CONVERSION_TASKS);
    if (tasksJson == null) return [];
    try {
      final List<dynamic> jsonList = jsonDecode(tasksJson);
      return jsonList.map((json) => ConversionTask.fromJson(json)).toList();
    } catch (e) {
      return [];
    }
  }
}
