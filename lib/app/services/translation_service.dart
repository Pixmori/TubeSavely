import 'package:flutter/material.dart';

import '../core/i18n/locale_provider.dart';
import '../core/providers/app_provider_container.dart';
import '../core/providers/app_services_providers.dart' as providers;
import '../data/providers/storage_provider.dart';

class TranslationService {
  static const String _key = 'locale';
  final StorageProvider _storage;

  TranslationService({StorageProvider? storageProvider})
      : _storage = storageProvider ??
            appProviderContainer.read(providers.storageProvider);

  /// 获取当前语言
  Locale? get locale {
    try {
      final dynamic raw = _storage.getData(_key);
      if (raw is! String || raw.isEmpty) return null;

      final parts = raw.split('_');
      if (parts.length == 2) {
        return Locale(parts[0], parts[1]);
      } else {
        return Locale(parts[0]);
      }
    } catch (_) {
      return null;
    }
  }

  /// 保存语言设置到本地存储
  Future<void> _saveLocale(Locale locale) async {
    if (locale.countryCode != null && locale.countryCode!.isNotEmpty) {
      await _storage.saveData(
          _key, '${locale.languageCode}_${locale.countryCode}');
    } else {
      await _storage.saveData(_key, locale.languageCode);
    }
  }

  /// 更新语言
  void updateLocale(Locale locale) {
    appProviderContainer.read(localeProvider.notifier).setLocale(locale);
    _saveLocale(locale);
  }

  /// 支持的语言列表
  List<Map<String, dynamic>> get supportedLocales => [
        {'name': 'English', 'locale': const Locale('en', 'US')},
        {'name': '简体中文', 'locale': const Locale('zh', 'CN')},
        {'name': '繁體中文', 'locale': const Locale('zh', 'TW')},
        {'name': '日本語', 'locale': const Locale('ja', 'JP')},
        {'name': '한국어', 'locale': const Locale('ko', 'KR')},
        {'name': 'Español', 'locale': const Locale('es', 'ES')},
        {'name': 'Français', 'locale': const Locale('fr', 'FR')},
        {'name': 'Deutsch', 'locale': const Locale('de', 'DE')},
      ];
}
