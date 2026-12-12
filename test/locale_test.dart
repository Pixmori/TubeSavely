import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tubesavely/app/core/i18n/app_strings.dart';
import 'package:tubesavely/app/core/i18n/locale_provider.dart';
import 'package:tubesavely/app/core/providers/app_provider_container.dart';

void main() {
  test('LocaleNotifier switches between all 4 supported locales', () {
    final notifier = appProviderContainer.read(localeProvider.notifier);

    notifier.setLocale(const Locale('en', 'US'));
    expect(AppStrings.tr('download'), 'Download');

    notifier.setLocale(const Locale('ja', 'JP'));
    expect(AppStrings.tr('download'), isNotEmpty);
    expect(AppStrings.tr('download'), isNot('Download'));

    notifier.setLocale(const Locale('ko', 'KR'));
    expect(AppStrings.tr('download'), isNotEmpty);

    notifier.setLocale(const Locale('zh', 'CN'));
    expect(AppStrings.tr('download'), '下载');
  });
}
