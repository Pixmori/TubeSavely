import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:toastification/toastification.dart';
import 'package:tubesavely/app/core/i18n/app_strings.dart';
import 'package:tubesavely/app/core/i18n/locale_provider.dart';
import 'package:tubesavely/app/core/providers/app_services_providers.dart';
import 'package:tubesavely/app/data/models/activity_record_model.dart';
import 'package:tubesavely/app/data/models/video_compress_model.dart';
import 'package:tubesavely/app/data/models/video_model.dart';
import 'package:tubesavely/app/data/providers/storage_provider.dart';
import 'package:tubesavely/app/modules/desktop/views/desktop_records_dialog.dart';
import 'package:tubesavely/app/modules/history/providers/records_provider.dart';
import 'package:tubesavely/app/modules/video/compress/providers/compress_provider.dart';
import 'package:tubesavely/app/services/record_service.dart';
import 'package:tubesavely/app/services/video_converter_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  Future<RecordService> createTestRecordService({
    StorageProvider? storage,
  }) async {
    final service = RecordService(
      storageProvider: storage,
      databaseFactory: databaseFactoryFfiNoIsolate,
      databasePath: inMemoryDatabasePath,
    );
    await service.init();
    return service;
  }

  group('RecordService (SQLite)', () {
    test('records all 4 categories, filters, searches, and aggregates stats',
        () async {
      final service = await createTestRecordService();
      addTearDown(service.close);

      expect(service.isUsingSqlite, isTrue);

      // 1. Parse records (success + failed)
      await service.recordParse(
        url: 'https://www.youtube.com/watch?v=abc123',
        video: VideoModel(
          id: 'abc123',
          title: 'Flutter Demo Video',
          url: 'https://www.youtube.com/watch?v=abc123',
          platform: 'YouTube',
          author: 'Flutter Team',
          duration: 180,
          qualities: [
            VideoQuality(
              label: '1080P',
              width: 1920,
              height: 1080,
              bitrate: 5000000,
              url: 'https://cdn.example.com/1080.mp4',
            ),
          ],
          formats: [
            VideoFormat(
              label: 'MP4',
              mimeType: 'video/mp4',
              url: 'https://cdn.example.com/1080.mp4',
            ),
          ],
        ),
        success: true,
        durationMs: 420,
        parseSource: 'backend',
      );
      await service.recordParse(
        url: 'https://invalid.example.com/bad',
        success: false,
        errorMessage: 'Unsupported URL',
      );

      // 2. Download record
      await service.recordDownload(
        title: 'Flutter Demo Video',
        sourceUrl: 'https://www.youtube.com/watch?v=abc123',
        outputPath: '/tmp/flutter_demo.mp4',
        platform: 'YouTube',
        quality: '1080P',
        format: 'MP4',
        fileSizeBytes: 25 * 1024 * 1024,
        status: RecordStatus.success,
      );

      // 3. Conversion record
      await service.recordConversion(
        task: ConversionTask(
          id: 'conv_1',
          sourceFilePath: '/tmp/input.mkv',
          targetFilePath: '/tmp/output.mp4',
          format: 'mp4',
          resolution: '1080p',
          bitrate: 2500,
          status: ConversionStatus.completed,
          createdAt: DateTime.now().subtract(const Duration(seconds: 5)),
          completedAt: DateTime.now(),
        ),
        sourceSizeBytes: 50 * 1024 * 1024,
        outputSizeBytes: 42 * 1024 * 1024,
      );

      // 4. Compression records (1 success, 1 canceled)
      await service.recordCompression(
        task: CompressTask(
          id: 'comp_1',
          sourcePath: '/tmp/raw.mp4',
          targetPath: '/tmp/raw_compressed.mp4',
          fileName: 'raw.mp4',
          sourceSizeBytes: 100 * 1024 * 1024,
          targetSizeBytes: 40 * 1024 * 1024,
          durationSeconds: 120,
          width: 1920,
          height: 1080,
          config: const CompressConfig(
            preset: CompressPreset.balanced,
            codec: VideoCodecType.h265,
            crf: 26,
          ),
          status: CompressTaskStatus.completed,
          progress: 1.0,
          createdAt: DateTime.now().subtract(const Duration(seconds: 8)),
          completedAt: DateTime.now(),
        ),
      );
      await service.recordCompression(
        task: CompressTask(
          id: 'comp_2',
          sourcePath: '/tmp/cancel.mp4',
          targetPath: '/tmp/cancel_compressed.mp4',
          fileName: 'cancel.mp4',
          sourceSizeBytes: 80 * 1024 * 1024,
          durationSeconds: 60,
          width: 1280,
          height: 720,
          config: const CompressConfig(),
          status: CompressTaskStatus.canceled,
          createdAt: DateTime.now(),
        ),
      );

      final counts = await service.getCounts();
      expect(counts[RecordType.parse], 2);
      expect(counts[RecordType.download], 1);
      expect(counts[RecordType.convert], 1);
      expect(counts[RecordType.compress], 2);

      final failedParses = await service.queryRecords(
        type: RecordType.parse,
        status: RecordStatus.failed,
      );
      expect(failedParses.length, 1);
      expect(failedParses.first.errorMessage, 'Unsupported URL');

      final searchMatches = await service.queryRecords(
        type: RecordType.parse,
        keyword: 'Flutter',
      );
      expect(searchMatches.length, 1);
      expect(searchMatches.first.metaAuthor, 'Flutter Team');

      final stats = await service.getCompressStats();
      expect(stats.successCount, 1);
      expect(stats.totalSavedBytes, 60 * 1024 * 1024);
      expect(stats.averageSavedRatio, closeTo(60.0, 0.1));

      await service.clearRecords(type: RecordType.parse);
      expect((await service.getCounts())[RecordType.parse], 0);
      expect((await service.getCounts())[RecordType.download], 1);
    });

    test('migrates legacy SharedPreferences download_history once', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = StorageProvider();
      await storage.init();
      await storage.addToDownloadHistory(
        VideoModel(
          id: 'legacy_1',
          title: 'Legacy Video',
          url: 'https://www.bilibili.com/video/BV1xx411c7mD',
          platform: 'Bilibili',
          createdAt: DateTime(2026, 1, 1),
        ),
      );

      final service = await createTestRecordService(storage: storage);
      addTearDown(service.close);

      final downloads = await service.queryRecords(type: RecordType.download);
      expect(downloads.length, 1);
      expect(downloads.first.title, 'Legacy Video');
      expect(storage.getSetting('records_legacy_migrated_v1'), isTrue);
    });

    test('deleteRecords optionally removes output file on disk', () async {
      final tempDir = await Directory.systemTemp.createTemp('record_test_');
      addTearDown(() => tempDir.delete(recursive: true));

      final outputFile = File(p.join(tempDir.path, 'out.mp4'));
      await outputFile.writeAsBytes([1, 2, 3, 4]);

      final service = await createTestRecordService();
      addTearDown(service.close);

      final rec = await service.recordDownload(
        title: 'Temp File',
        outputPath: outputFile.path,
        fileSizeBytes: 4,
        status: RecordStatus.success,
      );

      await service.deleteRecords([rec.id], deleteLocalFiles: true);
      expect(await outputFile.exists(), isFalse);
      expect(await service.queryRecords(type: RecordType.download), isEmpty);
    });

    test('SQLite LIKE search escapes % and _ literally', () async {
      final service = await createTestRecordService();
      addTearDown(service.close);

      await service.recordDownload(
        title: 'promo_50%_off.mp4',
        status: RecordStatus.success,
      );
      await service.recordDownload(
        title: 'promoX500Xoff.mp4',
        status: RecordStatus.success,
      );

      final matches = await service.queryRecords(
        type: RecordType.download,
        keyword: '50%',
      );
      expect(matches.map((r) => r.title), ['promo_50%_off.mp4']);

      final underscoreMatches = await service.queryRecords(
        type: RecordType.download,
        keyword: '_50',
      );
      expect(underscoreMatches.map((r) => r.title), ['promo_50%_off.mp4']);
    });
  });

  test('recordsProvider isolates state across RecordsScope instances', () async {
    final service = await createTestRecordService();
    addTearDown(service.close);

    final container = ProviderContainer(
      overrides: [recordServiceProvider.overrideWithValue(service)],
    );
    addTearDown(container.dispose);

    final sub1 = container.listen(
      recordsProvider(RecordsScope.mobileTransfers),
      (_, __) {},
    );
    final sub2 = container.listen(
      recordsProvider(RecordsScope.mobileHistory),
      (_, __) {},
    );
    addTearDown(sub1.close);
    addTearDown(sub2.close);

    expect(
      container.read(recordsProvider(RecordsScope.mobileTransfers)).activeType,
      RecordType.download,
    );
    expect(
      container.read(recordsProvider(RecordsScope.mobileHistory)).activeType,
      RecordType.parse,
    );

    container
        .read(recordsProvider(RecordsScope.mobileHistory).notifier)
        .setActiveType(RecordType.compress);
    container
        .read(recordsProvider(RecordsScope.mobileHistory).notifier)
        .setSearchKeyword('clip');

    expect(
      container.read(recordsProvider(RecordsScope.mobileTransfers)).activeType,
      RecordType.download,
    );
    expect(
      container
          .read(recordsProvider(RecordsScope.mobileTransfers))
          .searchKeyword,
      isEmpty,
    );
  });

  test('removing an unstarted pending compress task does not log canceled',
      () async {
    final tempDir = await Directory.systemTemp.createTemp('compress_pending_');
    addTearDown(() => tempDir.delete(recursive: true));
    final sampleFile = File(p.join(tempDir.path, 'clip.mp4'));
    await sampleFile.writeAsBytes(List.filled(1024, 1));

    final recordService = await createTestRecordService();
    addTearDown(recordService.close);

    final container = ProviderContainer(
      overrides: [recordServiceProvider.overrideWithValue(recordService)],
    );
    addTearDown(container.dispose);

    final notifier = container.read(compressProvider.notifier);
    await notifier.addVideoFiles([sampleFile.path]);
    expect(container.read(compressProvider).tasks.length, 1);

    final pendingId = container.read(compressProvider).tasks.first.id;
    notifier.removeTask(pendingId);
    expect(container.read(compressProvider).tasks, isEmpty);

    final compressRecords = await recordService.queryRecords(
      type: RecordType.compress,
    );
    expect(compressRecords, isEmpty);
  });

  test('CompressTask JSON round-trip preserves fields and config', () {
    final task = CompressTask(
      id: 't1',
      sourcePath: '/in.mp4',
      targetPath: '/out.mp4',
      fileName: 'in.mp4',
      sourceSizeBytes: 5000,
      targetSizeBytes: 2000,
      durationSeconds: 30.5,
      width: 1920,
      height: 1080,
      config: const CompressConfig(
        preset: CompressPreset.small,
        codec: VideoCodecType.h265,
        resolution: CompressResolution.r720p,
        crf: 28,
        targetSizeMB: 25,
        audioBitrateKbps: 96,
        enableHardwareAcceleration: false,
      ),
      status: CompressTaskStatus.completed,
      progress: 1.0,
      createdAt: DateTime(2026, 6, 1, 12, 0),
      completedAt: DateTime(2026, 6, 1, 12, 1),
    );

    final restored = CompressTask.fromJson(task.toJson());
    expect(restored.id, task.id);
    expect(restored.targetSizeBytes, 2000);
    expect(restored.config.preset, CompressPreset.small);
    expect(restored.config.codec, VideoCodecType.h265);
    expect(restored.config.resolution, CompressResolution.r720p);
    expect(restored.config.targetSizeMB, 25);
    expect(restored.status, CompressTaskStatus.completed);
  });

  testWidgets('DesktopRecordsDialog displays 4 categories and triggers reparse',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    late RecordService recordService;
    await tester.runAsync(() async {
      recordService = await createTestRecordService();
      await recordService.recordParse(
        url: 'https://www.youtube.com/watch?v=test123',
        video: VideoModel(
          id: 'test123',
          title: 'Parsed Demo Title',
          url: 'https://www.youtube.com/watch?v=test123',
          platform: 'YouTube',
        ),
        success: true,
      );
      await recordService.recordDownload(
        title: 'Downloaded Clip',
        sourceUrl: 'https://example.com/v.mp4',
        outputPath: '/tmp/v.mp4',
        quality: '1080P',
        format: 'MP4',
        fileSizeBytes: 1024 * 1024,
        status: RecordStatus.success,
      );
    });
    addTearDown(() => tester.runAsync(recordService.close));

    String? reparsedUrl;
    final container = ProviderContainer(
      overrides: [recordServiceProvider.overrideWithValue(recordService)],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: ToastificationWrapper(
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => DesktopRecordsDialog.show(
                    context,
                    initialType: RecordType.parse,
                    onReparseUrl: (url) => reparsedUrl = url,
                  ),
                  child: const Text('Open Records'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Records'));
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.tr('records_tab_parse')), findsOneWidget);
    expect(find.text(AppStrings.tr('records_tab_download')), findsOneWidget);
    expect(find.text(AppStrings.tr('records_tab_convert')), findsOneWidget);
    expect(find.text(AppStrings.tr('records_tab_compress')), findsOneWidget);
    expect(find.text('Parsed Demo Title'), findsOneWidget);

    // Switch to Download records
    await tester.tap(find.text(AppStrings.tr('records_tab_download')));
    await tester.pumpAndSettle();
    expect(find.text('Downloaded Clip'), findsOneWidget);

    // Switch back to Parse and tap Re-parse
    await tester.tap(find.text(AppStrings.tr('records_tab_parse')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(AppStrings.tr('records_action_reparse')));
    await tester.pumpAndSettle();
    expect(reparsedUrl, 'https://www.youtube.com/watch?v=test123');
  });

  testWidgets(
      'DesktopRecordsDialog renders without overflow at 800x600 in German',
      (tester) async {
    tester.view.physicalSize = const Size(800, 600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    late RecordService recordService;
    await tester.runAsync(() async {
      recordService = await createTestRecordService();
    });
    addTearDown(() => tester.runAsync(recordService.close));

    final container = ProviderContainer(
      overrides: [recordServiceProvider.overrideWithValue(recordService)],
    );
    addTearDown(container.dispose);
    container.read(localeProvider.notifier).setLocale(const Locale('de', 'DE'));

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: ToastificationWrapper(
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => DesktopRecordsDialog.show(
                    context,
                    initialType: RecordType.compress,
                  ),
                  child: const Text('Open DE Records'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open DE Records'));
    await tester.pumpAndSettle();

    expect(find.byType(DesktopRecordsDialog), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test(
      'StorageProvider resolves downloads, converted, and compressed subdirs under TubeSavely in configured root',
      () async {
    final tempRoot = await Directory.systemTemp.createTemp('unified_dirs_');
    addTearDown(() => tempRoot.delete(recursive: true));

    SharedPreferences.setMockInitialValues({});
    final storage = StorageProvider();
    await storage.init();
    await storage.setDownloadPath(tempRoot.path);

    final downloadsDir = await storage.resolveDownloadsDir();
    final convertedDir = await storage.resolveConvertedDir();
    final compressedDir = await storage.resolveCompressedDir();

    final expectedBase = p.join(tempRoot.path, 'TubeSavely');
    expect(storage.getDownloadPath(), expectedBase);
    expect(downloadsDir, p.join(expectedBase, 'downloads'));
    expect(convertedDir, p.join(expectedBase, 'converted'));
    expect(compressedDir, p.join(expectedBase, 'compressed'));
    expect(await Directory(downloadsDir).exists(), isTrue);
    expect(await Directory(convertedDir).exists(), isTrue);
    expect(await Directory(compressedDir).exists(), isTrue);

    // Selecting an existing TubeSavely folder should not nest TubeSavely/TubeSavely
    await storage.setDownloadPath(expectedBase);
    expect(await storage.resolveBaseOutputDir(), expectedBase);
  });
}
