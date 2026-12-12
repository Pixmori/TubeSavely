import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tubesavely/app/core/i18n/app_strings.dart';
import 'package:tubesavely/app/core/i18n/locale_provider.dart';
import 'package:tubesavely/app/core/providers/app_provider_container.dart';

void main() {
  test('LocaleNotifier switches between all 8 supported locales', () {
    final notifier = appProviderContainer.read(localeProvider.notifier);

    notifier.setLocale(const Locale('en', 'US'));
    expect(AppStrings.tr('download'), 'Download');

    notifier.setLocale(const Locale('zh', 'CN'));
    expect(AppStrings.tr('download'), '下载');

    notifier.setLocale(const Locale('zh', 'TW'));
    expect(AppStrings.tr('download'), '下載');

    notifier.setLocale(const Locale('ja', 'JP'));
    expect(AppStrings.tr('download'), isNotEmpty);
    expect(AppStrings.tr('download'), isNot('Download'));

    notifier.setLocale(const Locale('ko', 'KR'));
    expect(AppStrings.tr('download'), isNotEmpty);

    notifier.setLocale(const Locale('es', 'ES'));
    expect(AppStrings.tr('download'), 'Descargar');

    notifier.setLocale(const Locale('fr', 'FR'));
    expect(AppStrings.tr('download'), 'Télécharger');

    notifier.setLocale(const Locale('de', 'DE'));
    expect(AppStrings.tr('download'), 'Download');
    expect(AppStrings.tr('cancel'), 'Abbrechen');
  });

  test('All supported locales have complete key parity with en_US', () {
    final enKeys = AppStrings.keys['en_US']!.keys.toSet();
    for (final entry in AppStrings.keys.entries) {
      final missing = enKeys.difference(entry.value.keys.toSet());
      expect(missing, isEmpty, reason: 'Locale ${entry.key} missing keys: $missing');
    }
  });
}
