import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tubesavely/app/core/theme/theme_provider.dart';

void main() {
  testWidgets('system brightness notifies theme consumers', (tester) async {
    final dispatcher = tester.binding.platformDispatcher;
    addTearDown(dispatcher.clearPlatformBrightnessTestValue);
    dispatcher.platformBrightnessTestValue = Brightness.light;
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final values = <bool>[];
    container.listen(
      isDarkModeProvider,
      (_, value) => values.add(value),
      fireImmediately: true,
    );

    dispatcher.platformBrightnessTestValue = Brightness.dark;
    await tester.pump();
    expect(container.read(isDarkModeProvider), isTrue);
    expect(values, [false, true]);

    final notifier = container.read(themeModeProvider.notifier);
    notifier.setThemeMode(ThemeMode.light);
    expect(container.read(isDarkModeProvider), isFalse);
    notifier.setThemeMode(ThemeMode.system);
    expect(container.read(isDarkModeProvider), isTrue);
  });
}
