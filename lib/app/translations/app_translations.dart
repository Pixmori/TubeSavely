import 'package:get/get.dart';

import '../core/i18n/app_strings.dart';

/// 应用程序全局多语言翻译词典（Phase 7 移除 GetX 时一并删除，词条已迁至 AppStrings）
class AppTranslations extends Translations {
  @override
  Map<String, Map<String, String>> get keys => AppStrings.keys;
}
