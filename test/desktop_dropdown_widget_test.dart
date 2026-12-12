import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:tubesavely/app/core/i18n/locale_provider.dart';
import 'package:tubesavely/app/core/providers/app_provider_container.dart';
import 'package:tubesavely/app/data/models/video_compress_model.dart';
import 'package:tubesavely/app/data/providers/storage_provider.dart';
import 'package:tubesavely/app/modules/desktop/views/desktop_compress_view.dart';
import 'package:tubesavely/app/modules/desktop/views/desktop_convert_view.dart';
import 'package:tubesavely/app/modules/desktop/views/desktop_setting_dialog.dart';
import 'package:tubesavely/app/modules/video/compress/controllers/compress_controller.dart';
import 'package:tubesavely/app/services/translation_service.dart';
import 'package:tubesavely/app/services/video_compress_service.dart';
import 'package:tubesavely/app/services/video_converter_service.dart';
import 'package:tubesavely/app/translations/app_translations.dart';

class _FakeStorageProvider extends GetxService implements StorageProvider {
  final Map<String, dynamic> _settings = {};

  @override
  Future<void> saveSetting(String key, dynamic value) async {
    _settings[key] = value;
  }

  @override
  dynamic getSetting(String key, {dynamic defaultValue}) {
    if (_settings.containsKey(key)) return _settings[key];
    return defaultValue;
  }

  @override
  String getDownloadPath() => (_settings['download_path'] as String?) ?? '';

  @override
  Future<void> setDownloadPath(String path) async {
    _settings['download_path'] = path;
  }

  @override
  ThemeMode? getThemeMode() => ThemeMode.light;

  @override
  Future<void> setThemeModeName(String mode) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeTranslationService extends GetxService implements TranslationService {
  Locale? _locale = const Locale('zh', 'CN');

  @override
  Locale? get locale => _locale;

  @override
  void updateLocale(Locale locale) {
    _locale = locale;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeVideoConverterService extends GetxService
    implements VideoConverterService {
  @override
  final RxList<ConversionTask> conversionTasks = <ConversionTask>[].obs;

  final RxBool isProcessing = false.obs;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeVideoCompressService extends GetxService
    implements VideoCompressService {
  @override
  bool get isAvailable => true;

  @override
  Future<String> getDefaultOutputDir() async => '/tmp';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUp(() {
    Get.testMode = true;
    Get.reset();
    appProviderContainer
        .read(localeProvider.notifier)
        .setLocale(const Locale('zh', 'CN'));
  });

  tearDown(() {
    Get.reset();
  });

  testWidgets('DesktopSettingDialog dropdowns open, select, and persist', (
    tester,
  ) async {
    final storage = _FakeStorageProvider();
    final translation = _FakeTranslationService();
    Get.put<StorageProvider>(storage);
    Get.put<TranslationService>(translation);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: appProviderContainer,
        child: GetMaterialApp(
          translations: AppTranslations(),
          locale: const Locale('zh', 'CN'),
          home: const Scaffold(
            body: SingleChildScrollView(child: DesktopSettingDialog()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 1. 语言下拉: 简体中文 -> English
    await tester.tap(find.text('简体中文'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('English').last);
    await tester.pumpAndSettle();
    expect(translation.locale, const Locale('en', 'US'));

    // 2. 分辨率下拉: 720P -> 4K
    await tester.tap(find.text('720P'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('4K').last);
    await tester.pumpAndSettle();
    expect(storage.getSetting('default_video_quality'), 2160);

    // 3. 转换格式下拉: MP4 -> MKV
    await tester.tap(find.text('MP4'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('MKV').last);
    await tester.pumpAndSettle();
    expect(storage.getSetting('default_video_format'), 'mkv');
  });

  testWidgets('DesktopConvertView format dropdown opens and selects MP3', (
    tester,
  ) async {
    Get.put<VideoConverterService>(_FakeVideoConverterService());

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: appProviderContainer,
        child: GetMaterialApp(
          translations: AppTranslations(),
          locale: const Locale('zh', 'CN'),
          home: const Scaffold(body: DesktopConvertView()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('AVI'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('MP3').last);
    await tester.pumpAndSettle();
    expect(find.text('MP3'), findsOneWidget);
  });

  testWidgets('DesktopCompressView preset dropdown opens and selects preset', (
    tester,
  ) async {
    Get.put<VideoCompressService>(_FakeVideoCompressService());
    final controller = Get.put<CompressController>(CompressController());

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: appProviderContainer,
        child: GetMaterialApp(
          translations: AppTranslations(),
          locale: const Locale('zh', 'CN'),
          home: const Scaffold(body: DesktopCompressView()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(controller.config.value.preset, CompressPreset.balanced);
    await tester.tap(find.text('快速压缩 (推荐)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('极致压缩 (体积最小)').last);
    await tester.pumpAndSettle();
    expect(controller.config.value.preset, CompressPreset.small);
  });
}
