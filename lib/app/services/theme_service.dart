import 'dart:ui' show PlatformDispatcher, Brightness;

import 'package:flutter/material.dart';

import '../core/providers/app_provider_container.dart';
import '../core/providers/app_services_providers.dart' as providers;
import '../core/theme/theme_provider.dart';
import '../data/providers/storage_provider.dart';
import '../utils/logger.dart';

/// 主题服务
class ThemeService {
  static final ThemeService to = ThemeService();

  final StorageProvider _storageProvider;

  ThemeService({StorageProvider? storageProvider})
      : _storageProvider = storageProvider ??
            appProviderContainer.read(providers.storageProvider);

  final ValueNotifier<ThemeMode> themeMode =
      ValueNotifier<ThemeMode>(ThemeMode.system);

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

  Future<void> switchTheme() async {
    if (themeMode.value == ThemeMode.light) {
      await setThemeMode(ThemeMode.dark);
    } else {
      await setThemeMode(ThemeMode.light);
    }
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    themeMode.value = mode;
    appProviderContainer.read(themeModeProvider.notifier).setThemeMode(mode);
    await _storageProvider.saveThemeMode(mode);
  }

  bool get isDarkMode {
    if (themeMode.value == ThemeMode.system) {
      return PlatformDispatcher.instance.platformBrightness == Brightness.dark;
    }
    return themeMode.value == ThemeMode.dark;
  }
}
