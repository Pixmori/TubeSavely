import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 全局主题模式 Notifier。
class ThemeModeNotifier extends Notifier<ThemeMode> {
  @override
  ThemeMode build() => ThemeMode.system;

  void setThemeMode(ThemeMode mode) {
    state = mode;
  }

  void switchTheme() {
    if (state == ThemeMode.light) {
      state = ThemeMode.dark;
    } else {
      state = ThemeMode.light;
    }
  }
}

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);

class _SystemBrightnessObserver with WidgetsBindingObserver {
  _SystemBrightnessObserver(this.onChanged);

  final VoidCallback onChanged;

  @override
  void didChangePlatformBrightness() => onChanged();
}

final _systemBrightnessProvider = Provider<Brightness>((ref) {
  final binding = WidgetsBinding.instance;
  final observer = _SystemBrightnessObserver(ref.invalidateSelf);
  binding.addObserver(observer);
  ref.onDispose(() => binding.removeObserver(observer));
  return binding.platformDispatcher.platformBrightness;
});

/// 供无 BuildContext 场景读取当前是否为暗黑模式。
final isDarkModeProvider = Provider<bool>((ref) {
  final mode = ref.watch(themeModeProvider);
  if (mode == ThemeMode.system) {
    return ref.watch(_systemBrightnessProvider) == Brightness.dark;
  }
  return mode == ThemeMode.dark;
});
