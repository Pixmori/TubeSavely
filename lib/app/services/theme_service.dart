import 'dart:ui' show PlatformDispatcher, Brightness;

import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../core/providers/app_provider_container.dart';
import '../core/providers/app_services_providers.dart' as providers;
import '../core/theme/theme_provider.dart';
import '../data/providers/storage_provider.dart';
import '../utils/logger.dart';

/// 主题服务（Phase 5 将彻底迁至 themeModeProvider）
class ThemeService {
  static ThemeService get to => Get.find<ThemeService>();

  final StorageProvider _storageProvider;

  ThemeService({StorageProvider? storageProvider})
      : _storageProvider = storageProvider ??
            appProviderContainer.read(providers.storageProvider);

  // 当前主题模式
  final Rx<ThemeMode> themeMode = ThemeMode.system.obs;

  /// 初始化服务
  Future<ThemeService> init() async {
    Logger.d('ThemeService initialized');

    final savedThemeMode = _storageProvider.getThemeMode();
    if (savedThemeMode != null) {
      themeMode.value = savedThemeMode;
      appProviderContainer
          .read(themeModeProvider.notifier)
          .setThemeMode(savedThemeMode);
    }

    return this;
  }

  /// 切换主题模式
  Future<void> switchTheme() async {
    if (themeMode.value == ThemeMode.light) {
      await setThemeMode(ThemeMode.dark);
    } else {
      await setThemeMode(ThemeMode.light);
    }
  }

  /// 设置主题模式
  Future<void> setThemeMode(ThemeMode mode) async {
    themeMode.value = mode;
    appProviderContainer.read(themeModeProvider.notifier).setThemeMode(mode);
    await _storageProvider.saveThemeMode(mode);
  }

  /// 是否是暗色主题
  bool get isDarkMode {
    if (themeMode.value == ThemeMode.system) {
      return PlatformDispatcher.instance.platformBrightness == Brightness.dark;
    }
    return themeMode.value == ThemeMode.dark;
  }
}
