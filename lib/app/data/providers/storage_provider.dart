import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:get/get.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../services/video_converter_service.dart';
import '../../utils/constants.dart';
import '../../utils/logger.dart';
import '../models/download_task_model.dart';
import '../models/user_model.dart';
import '../models/video_model.dart';

class StorageProvider extends GetxService {
  static const String _favoritesKey = 'favorite_videos';
  static const String _legacyMigratedKey = 'legacy_gs_migrated_v1';

  SharedPreferences? _prefs;
  final FlutterSecureStorage _secureStorage = const FlutterSecureStorage();
  Future<void>? _initFuture;

  /// 初始化并预加载 SharedPreferences 实例（可安全重复调用）。
  Future<void> init({SharedPreferences? prefs}) async {
    if (prefs != null) {
      _prefs = prefs;
      return;
    }
    if (_prefs != null) return;
    _initFuture ??= () async {
      _prefs = await SharedPreferences.getInstance();
    }();
    await _initFuture;
  }

  Future<SharedPreferences> _ensurePrefs() async {
    if (_prefs != null) return _prefs!;
    await init();
    return _prefs!;
  }

  /// 一次性迁移旧版 GetStorage.gs 数据到 SharedPreferences。
  ///
  /// 仅在未迁移过且关键业务键为空时尝试读取旧文件，避免重复触发桌面端目录权限提示。
  Future<void> migrateLegacyGetStorageIfNeeded({String? legacyFilePath}) async {
    try {
      final prefs = await _ensurePrefs();
      if (prefs.getBool(_legacyMigratedKey) == true) return;

      final hasExistingData = prefs.containsKey(Constants.STORAGE_SETTINGS) ||
          prefs.containsKey(Constants.STORAGE_DOWNLOAD_HISTORY) ||
          prefs.containsKey(Constants.STORAGE_USER_INFO) ||
          prefs.containsKey(Constants.STORAGE_THEME_KEY) ||
          prefs.containsKey('locale');
      if (hasExistingData) {
        await prefs.setBool(_legacyMigratedKey, true);
        return;
      }

      File? legacyFile;
      if (legacyFilePath != null && legacyFilePath.isNotEmpty) {
        legacyFile = File(legacyFilePath);
      } else {
        final docsDir = await getApplicationDocumentsDirectory();
        legacyFile = File('${docsDir.path}/GetStorage.gs');
      }

      if (!await legacyFile.exists()) {
        await prefs.setBool(_legacyMigratedKey, true);
        return;
      }

      final rawContent = await legacyFile.readAsString();
      if (rawContent.trim().isEmpty) {
        await prefs.setBool(_legacyMigratedKey, true);
        return;
      }

      final decoded = jsonDecode(rawContent);
      if (decoded is Map<String, dynamic>) {
        for (final entry in decoded.entries) {
          if (entry.key == Constants.STORAGE_USER_TOKEN &&
              entry.value is String &&
              (entry.value as String).isNotEmpty) {
            final existingToken =
                await _secureStorage.read(key: Constants.STORAGE_USER_TOKEN);
            if (existingToken == null || existingToken.isEmpty) {
              await _secureStorage.write(
                key: Constants.STORAGE_USER_TOKEN,
                value: entry.value as String,
              );
            }
            continue;
          }
          await saveData(entry.key, entry.value);
        }
      }
      await prefs.setBool(_legacyMigratedKey, true);
    } catch (e) {
      Logger.w('Legacy GetStorage migration skipped: $e');
    }
  }

  // 用户相关。认证令牌只保存在平台安全存储中。
  Future<void> saveUserToken(String token) async {
    await _secureStorage.write(
      key: Constants.STORAGE_USER_TOKEN,
      value: token,
    );
    final prefs = await _ensurePrefs();
    await prefs.remove(Constants.STORAGE_USER_TOKEN);
  }

  Future<String?> getUserToken() async {
    final secureToken =
        await _secureStorage.read(key: Constants.STORAGE_USER_TOKEN);
    if (secureToken != null && secureToken.isNotEmpty) {
      return secureToken;
    }

    final prefs = await _ensurePrefs();
    final legacyToken = prefs.getString(Constants.STORAGE_USER_TOKEN);
    if (legacyToken != null && legacyToken.isNotEmpty) {
      await saveUserToken(legacyToken);
      return legacyToken;
    }
    return null;
  }

  Future<void> clearUserToken() async {
    await _secureStorage.delete(key: Constants.STORAGE_USER_TOKEN);
    final prefs = await _ensurePrefs();
    await prefs.remove(Constants.STORAGE_USER_TOKEN);
  }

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
  Future<void> saveDownloadHistory(List<VideoModel> videos) async {
    final prefs = await _ensurePrefs();
    final List<Map<String, dynamic>> jsonList =
        videos.map((video) => video.toJson()).toList();
    await prefs.setString(
      Constants.STORAGE_DOWNLOAD_HISTORY,
      jsonEncode(jsonList),
    );
  }

  Future<void> addToDownloadHistory(VideoModel video) async {
    final List<VideoModel> history = getDownloadHistory();
    if (!history.any((v) => v.url == video.url)) {
      history.add(video);
      await saveDownloadHistory(history);
    }
  }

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

  Future<void> clearDownloadHistory() async {
    final prefs = await _ensurePrefs();
    await prefs.remove(Constants.STORAGE_DOWNLOAD_HISTORY);
  }

  // 下载任务
  Future<void> saveDownloadTasks(List<DownloadTaskModel> tasks) async {
    final prefs = await _ensurePrefs();
    final List<Map<String, dynamic>> jsonList =
        tasks.map((task) => task.toJson()).toList();
    await prefs.setString(
      Constants.STORAGE_DOWNLOAD_TASKS,
      jsonEncode(jsonList),
    );
  }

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
    try {
      final List<dynamic> jsonList = jsonDecode(tasksJson);
      return jsonList.map((json) => DownloadTaskModel.fromJson(json)).toList();
    } catch (e) {
      return [];
    }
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
  String resolvePreferredQuality(VideoModel video, {String fallback = '1080P'}) {
    if (video.qualities.isEmpty) return fallback;
    final target = getDefaultVideoQuality();
    final exact = video.qualities.firstWhereOrNull((q) {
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
    for (final q in video.qualities) {
      final dim = (q.width > 0 && q.height > 0 && q.width < q.height)
          ? q.width
          : q.height;
      if (dim > 0 && dim <= target && dim > bestDim) {
        bestDim = dim;
        bestUnder = q;
      }
    }
    return bestUnder?.label ?? video.qualities.first.label;
  }

  /// 按用户设置的默认格式从解析结果中匹配格式标签
  String resolvePreferredFormat(VideoModel video, {String fallback = 'MP4'}) {
    if (video.formats.isEmpty) return fallback;
    final target = getDefaultVideoFormat().toLowerCase();
    final matched = video.formats
        .firstWhereOrNull((f) => f.label.toLowerCase() == target);
    return matched?.label ?? video.formats.first.label;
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
    if (value == null) {
      await prefs.remove(key);
    } else if (value is String) {
      await prefs.setString(key, value);
    } else if (value is int) {
      await prefs.setInt(key, value);
    } else if (value is double) {
      await prefs.setDouble(key, value);
    } else if (value is bool) {
      await prefs.setBool(key, value);
    } else if (value is List<String>) {
      await prefs.setStringList(key, value);
    } else {
      await prefs.setString(key, jsonEncode(value));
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
  Future<void> saveConversionTasks(List<ConversionTask> tasks) async {
    final prefs = await _ensurePrefs();
    final List<Map<String, dynamic>> jsonList =
        tasks.map((task) => task.toJson()).toList();
    await prefs.setString(
      Constants.STORAGE_CONVERSION_TASKS,
      jsonEncode(jsonList),
    );
  }

  Future<void> addConversionTask(ConversionTask task) async {
    final List<ConversionTask> tasks = getConversionTasks();
    tasks.add(task);
    await saveConversionTasks(tasks);
  }

  Future<void> updateConversionTask(ConversionTask task) async {
    final List<ConversionTask> tasks = getConversionTasks();
    final index = tasks.indexWhere((t) => t.id == task.id);
    if (index != -1) {
      tasks[index] = task;
      await saveConversionTasks(tasks);
    }
  }

  Future<void> removeConversionTask(String taskId) async {
    final List<ConversionTask> tasks = getConversionTasks();
    tasks.removeWhere((task) => task.id == taskId);
    await saveConversionTasks(tasks);
  }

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
