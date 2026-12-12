import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 应用支持的语言列表。
const List<Locale> kSupportedLocales = [
  Locale('zh', 'CN'),
  Locale('en', 'US'),
  Locale('ja', 'JP'),
  Locale('ko', 'KR'),
];

/// 全局语言 Notifier。
class LocaleNotifier extends Notifier<Locale> {
  @override
  Locale build() {
    final deviceLocale = PlatformDispatcher.instance.locale;
    for (final supported in kSupportedLocales) {
      if (supported.languageCode == deviceLocale.languageCode) {
        return supported;
      }
    }
    return const Locale('zh', 'CN');
  }

  void setLocale(Locale locale) {
    state = locale;
  }
}

final localeProvider = NotifierProvider<LocaleNotifier, Locale>(
  LocaleNotifier.new,
);
