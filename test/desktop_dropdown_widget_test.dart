import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tubesavely/app/core/i18n/locale_provider.dart';
import 'package:tubesavely/app/core/providers/app_provider_container.dart';
import 'package:tubesavely/app/core/providers/app_services_providers.dart';
import 'package:tubesavely/app/data/models/video_compress_model.dart';
import 'package:tubesavely/app/data/models/video_model.dart';
import 'package:tubesavely/app/modules/desktop/views/desktop_download_view.dart';
import 'package:tubesavely/app/data/providers/storage_provider.dart';
import 'package:tubesavely/app/modules/desktop/views/desktop_compress_view.dart';
import 'package:tubesavely/app/modules/desktop/views/desktop_convert_view.dart';
import 'package:tubesavely/app/modules/desktop/views/desktop_setting_dialog.dart';
import 'package:tubesavely/app/modules/video/compress/providers/compress_provider.dart';
import 'package:tubesavely/app/services/video_compress_service.dart';
import 'package:tubesavely/app/services/video_converter_service.dart';

class _FakeStorageProvider implements StorageProvider {
  final Map<String, dynamic> _settings = {};
  final Map<String, dynamic> _data = {};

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
  Future<void> saveData(String key, dynamic value) async {
    _data[key] = value;
  }

  @override
  dynamic getData(String key, {dynamic defaultValue}) {
    return _data[key] ?? defaultValue;
  }

  @override
  String getDownloadPath() => (_settings['download_path'] as String?) ?? '';

  @override
  Future<void> setDownloadPath(String path) async {
    _settings['download_path'] = path;
  }

  @override
  Future<String> resolveBaseOutputDir() async {
    final saved = getDownloadPath().trim();
    return saved.isNotEmpty ? saved : '/tmp/TubeSavely';
  }

  @override
  ThemeMode? getThemeMode() => ThemeMode.light;

  @override
  Future<void> setThemeModeName(String mode) async {}

  @override
  String getDefaultVideoFormat() =>
      (_settings['default_video_format'] as String?) ?? 'mp4';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeVideoConverterService extends ChangeNotifier
    implements VideoConverterService {
  @override
  final List<ConversionTask> conversionTasks = <ConversionTask>[];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeVideoCompressService implements VideoCompressService {
  @override
  bool get isAvailable => true;

  @override
  Future<String> getDefaultOutputDir() async => '/tmp';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('desktop downloads strip a trailing media extension only', () {
    for (final title in ['clip.mp4', 'clip.MOV ', 'clip']) {
      final item = DesktopDownloadItem(
        video: VideoModel(title: title, url: 'https://example.com/clip.mp4'),
      );
      expect(item.downloadFileName, 'clip_Original.mp4');
    }
    final item = DesktopDownloadItem(
      video: VideoModel(title: 'Episode 1.2', url: 'https://example.com/video'),
      selectedQuality: '1080p',
      selectedFormat: 'MKV',
    );
    expect(item.downloadFileName, 'Episode 1.2_1080p.mkv');
  });

  setUp(() {
    appProviderContainer
        .read(localeProvider.notifier)
        .setLocale(const Locale('zh', 'CN'));
  });

  testWidgets('DesktopSettingDialog dropdowns open, select, and persist', (
    tester,
  ) async {
    final storage = _FakeStorageProvider();
    final container = ProviderContainer(
      overrides: [
        storageProvider.overrideWithValue(storage),
      ],
    );
    addTearDown(container.dispose);
    container
        .read(localeProvider.notifier)
        .setLocale(const Locale('zh', 'CN'));

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          locale: Locale('zh', 'CN'),
          home: Scaffold(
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
    expect(container.read(localeProvider), const Locale('en', 'US'));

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
    final storage = _FakeStorageProvider();
    final converter = _FakeVideoConverterService();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageProvider.overrideWithValue(storage),
          videoConverterServiceProvider.overrideWithValue(converter),
        ],
        child: const MaterialApp(
          locale: Locale('zh', 'CN'),
          home: Scaffold(body: DesktopConvertView()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('MP4'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('MP3').last);
    await tester.pumpAndSettle();
    expect(find.text('MP3'), findsOneWidget);
  });

  testWidgets('DesktopCompressView preset dropdown opens and selects preset', (
    tester,
  ) async {
    final compressService = _FakeVideoCompressService();
    final container = ProviderContainer(
      overrides: [
        videoCompressServiceProvider.overrideWithValue(compressService),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          locale: Locale('zh', 'CN'),
          home: Scaffold(body: DesktopCompressView()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(container.read(compressProvider).config.preset,
        CompressPreset.balanced);
    await tester.tap(find.text('快速压缩 (推荐)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('极致压缩 (体积最小)').last);
    await tester.pumpAndSettle();
    expect(
        container.read(compressProvider).config.preset, CompressPreset.small);
  });
}
