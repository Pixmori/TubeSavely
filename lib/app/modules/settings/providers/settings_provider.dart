import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/i18n/app_strings.dart';
import '../../../core/i18n/locale_provider.dart';
import '../../../core/providers/app_services_providers.dart' as providers;
import '../../../core/theme/theme_provider.dart';
import '../../../data/providers/storage_provider.dart';
import '../../../services/theme_service.dart';
import '../../../services/translation_service.dart';
import '../../../utils/constants.dart';
import '../../../utils/logger.dart';
import '../../../utils/utils.dart';
import '../../../widgets/app_about_dialog.dart';

class SettingsState {
  final bool isDarkMode;
  final String currentLanguage;
  final String downloadPath;
  final bool wifiOnly;
  final bool autoDownload;
  final bool showNotification;
  final int defaultVideoQuality;
  final String defaultVideoFormat;
  final String cacheSize;

  const SettingsState({
    this.isDarkMode = false,
    this.currentLanguage = 'zh_CN',
    this.downloadPath = '',
    this.wifiOnly = true,
    this.autoDownload = false,
    this.showNotification = true,
    this.defaultVideoQuality = 1080,
    this.defaultVideoFormat = 'mp4',
    this.cacheSize = '0 MB',
  });

  SettingsState copyWith({
    bool? isDarkMode,
    String? currentLanguage,
    String? downloadPath,
    bool? wifiOnly,
    bool? autoDownload,
    bool? showNotification,
    int? defaultVideoQuality,
    String? defaultVideoFormat,
    String? cacheSize,
  }) {
    return SettingsState(
      isDarkMode: isDarkMode ?? this.isDarkMode,
      currentLanguage: currentLanguage ?? this.currentLanguage,
      downloadPath: downloadPath ?? this.downloadPath,
      wifiOnly: wifiOnly ?? this.wifiOnly,
      autoDownload: autoDownload ?? this.autoDownload,
      showNotification: showNotification ?? this.showNotification,
      defaultVideoQuality: defaultVideoQuality ?? this.defaultVideoQuality,
      defaultVideoFormat: defaultVideoFormat ?? this.defaultVideoFormat,
      cacheSize: cacheSize ?? this.cacheSize,
    );
  }
}

class SettingsNotifier extends Notifier<SettingsState> {
  StorageProvider get _storageProvider =>
      ref.read(providers.storageProvider);
  ThemeService get _themeService => ThemeService.to;
  TranslationService get _translationService =>
      TranslationService(storageProvider: _storageProvider);

  @override
  SettingsState build() {
    Logger.d('SettingsNotifier initialized');
    final isDark = ref.watch(isDarkModeProvider);
    final locale = ref.watch(localeProvider);
    final lang = locale.countryCode != null && locale.countryCode!.isNotEmpty
        ? '${locale.languageCode}_${locale.countryCode}'
        : locale.languageCode;

    final initialState = SettingsState(
      isDarkMode: isDark,
      currentLanguage: lang,
      downloadPath: _storageProvider.getSetting(
        'download_path',
        defaultValue: Constants.DEFAULT_DOWNLOAD_PATH,
      ),
      wifiOnly: _storageProvider.getSetting(
        'wifi_only',
        defaultValue: Constants.DEFAULT_WIFI_ONLY,
      ),
      autoDownload: _storageProvider.getSetting(
        'auto_download',
        defaultValue: Constants.DEFAULT_AUTO_DOWNLOAD,
      ),
      showNotification: _storageProvider.getSetting(
        'show_notification',
        defaultValue: Constants.DEFAULT_NOTIFICATION,
      ),
      defaultVideoQuality: _storageProvider.getSetting(
        'default_video_quality',
        defaultValue: Constants.DEFAULT_VIDEO_QUALITY,
      ),
      defaultVideoFormat: _storageProvider.getSetting(
        'default_video_format',
        defaultValue: Constants.DEFAULT_VIDEO_FORMAT,
      ),
    );

    final lifecycle = ref;
    Future.microtask(() async {
      if (lifecycle.mounted) await calculateCacheSize();
    });
    return initialState;
  }

  void toggleTheme() {
    _themeService.switchTheme();
  }

  void setLanguage(String languageCode, String? countryCode) {
    final locale = countryCode != null
        ? Locale(languageCode, countryCode)
        : Locale(languageCode);
    _translationService.updateLocale(locale);
  }

  Future<void> selectDownloadPath() async {
    try {
      final directory = await getApplicationDocumentsDirectory();
      final selectedDirectory = '${directory.path}/downloads';

      final dir = Directory(selectedDirectory);
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }

      if (!ref.mounted) return;
      state = state.copyWith(downloadPath: selectedDirectory);
      await _storageProvider.saveSetting('download_path', selectedDirectory);
      if (ref.mounted) {
        Utils.showSnackbar(
          AppStrings.tr('success'),
          AppStrings.tr('settings_download_path_updated'),
        );
      }
    } catch (e) {
      Logger.e('选择下载路径时出错: $e');
      if (ref.mounted) {
        Utils.showSnackbar(
          AppStrings.tr('error'),
          AppStrings.tr('settings_download_path_error', params: {'error': '$e'}),
          isError: true,
        );
      }
    }
  }

  Future<void> setWifiOnly(bool value) async {
    state = state.copyWith(wifiOnly: value);
    await _storageProvider.saveSetting('wifi_only', value);
  }

  Future<void> setAutoDownload(bool value) async {
    state = state.copyWith(autoDownload: value);
    await _storageProvider.saveSetting('auto_download', value);
  }

  Future<void> setShowNotification(bool value) async {
    state = state.copyWith(showNotification: value);
    await _storageProvider.saveSetting('show_notification', value);
  }

  Future<void> setDefaultVideoQuality(int quality) async {
    state = state.copyWith(defaultVideoQuality: quality);
    await _storageProvider.saveSetting('default_video_quality', quality);
  }

  Future<void> setDefaultVideoFormat(String format) async {
    state = state.copyWith(defaultVideoFormat: format);
    await _storageProvider.saveSetting('default_video_format', format);
  }

  Future<void> calculateCacheSize() async {
    final lifecycle = ref;
    if (!lifecycle.mounted) return;
    try {
      final tempDir = await getTemporaryDirectory();
      final cacheDir = await getApplicationCacheDirectory();

      final tempSize = await _calculateDirSize(tempDir);
      final cacheSize = await _calculateDirSize(cacheDir);

      if (!lifecycle.mounted) return;
      final totalSize = tempSize + cacheSize;
      state = state.copyWith(cacheSize: Utils.formatFileSize(totalSize));
    } catch (e) {
      Logger.e('计算缓存大小时出错: $e');
      if (lifecycle.mounted) {
        state = state.copyWith(cacheSize: AppStrings.tr('unknown'));
      }
    }
  }

  Future<int> _calculateDirSize(Directory dir) async {
    int size = 0;
    try {
      final entities = dir.listSync(recursive: true);
      for (final entity in entities) {
        if (entity is File) {
          size += await entity.length();
        }
      }
    } catch (e) {
      Logger.e('计算目录大小时出错: $e');
    }
    return size;
  }

  Future<void> clearCache() async {
    try {
      final tempDir = await getTemporaryDirectory();
      final cacheDir = await getApplicationCacheDirectory();

      await _deleteDirectoryContents(tempDir);
      await _deleteDirectoryContents(cacheDir);

      await calculateCacheSize();
      if (ref.mounted) {
        Utils.showSnackbar(
          AppStrings.tr('success'),
          AppStrings.tr('settings_cache_cleared'),
        );
      }
    } catch (e) {
      Logger.e('清除缓存时出错: $e');
      if (ref.mounted) {
        Utils.showSnackbar(
          AppStrings.tr('error'),
          AppStrings.tr('settings_cache_clear_error', params: {'error': '$e'}),
          isError: true,
        );
      }
    }
  }

  Future<void> _deleteDirectoryContents(Directory directory) async {
    try {
      final entities = directory.listSync();
      for (final entity in entities) {
        if (entity is Directory) {
          await _deleteDirectoryContents(entity);
          await entity.delete();
        } else if (entity is File) {
          await entity.delete();
        }
      }
    } catch (e) {
      Logger.e('删除目录内容时出错: $e');
    }
  }

  void showAboutApp() {
    AppAboutDialog.show();
  }

  void showPrivacyPolicy() {
    Utils.launchURL(Constants.PRIVACY_URL);
  }

  void showTermsOfService() {
    Utils.launchURL(Constants.TERMS_URL);
  }
}

final settingsProvider =
    NotifierProvider.autoDispose<SettingsNotifier, SettingsState>(
  SettingsNotifier.new,
);
