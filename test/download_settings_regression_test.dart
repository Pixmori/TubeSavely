import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tubesavely/app/core/providers/app_services_providers.dart';
import 'package:tubesavely/app/data/models/download_task_model.dart';
import 'package:tubesavely/app/data/providers/storage_provider.dart';
import 'package:tubesavely/app/modules/settings/providers/settings_provider.dart';
import 'package:tubesavely/app/services/download_service.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = binding.defaultBinaryMessenger;
  const paths = MethodChannel('plugins.flutter.io/path_provider');

  tearDown(() => messenger.setMockMethodCallHandler(paths, null));

  test('download retries restore status on rejection or exception', () async {
    messenger.setMockMethodCallHandler(paths, (_) async => '/tmp');
    SharedPreferences.setMockInitialValues({});
    final storage = StorageProvider();
    await storage.init();
    var enqueueCalls = 0;
    final service = DownloadService(
      storageProvider: storage,
      enqueue: (_) async {
        enqueueCalls++;
        if (enqueueCalls == 2) throw StateError('enqueue failed');
        return enqueueCalls == 3;
      },
    );
    addTearDown(service.dispose);
    service.tasks.add(
      DownloadTaskModel(
        id: 'retry-me',
        videoId: 'video',
        title: 'Video',
        url: 'https://example.com/video.mp4',
        savePath: '/tmp/video.mp4',
        status: DownloadStatus.failed,
        createdAt: DateTime(2026),
      ),
    );

    for (var i = 0; i < 2; i++) {
      expect(await service.retryTask('retry-me'), isFalse);
      expect(service.tasks.single.status, DownloadStatus.failed);
      expect(storage.getDownloadTasks().single.status, DownloadStatus.failed);
    }
    expect(await service.retryTask('retry-me'), isTrue);
    expect(service.tasks.single.status, DownloadStatus.pending);
  });

  test('a cache scan can finish after settings has been disposed', () async {
    final cache = await Directory.systemTemp.createTemp('settings-test');
    addTearDown(() => cache.delete(recursive: true));
    final pending = Completer<String>();
    messenger.setMockMethodCallHandler(paths, (_) => pending.future);
    SharedPreferences.setMockInitialValues({});
    final storage = StorageProvider();
    await storage.init();
    final container = ProviderContainer(
      overrides: [storageProvider.overrideWithValue(storage)],
    );
    addTearDown(container.dispose);
    final subscription = container.listen(settingsProvider, (_, _) {});
    final scan = container.read(settingsProvider.notifier).calculateCacheSize();
    subscription.close();
    await container.pump();
    expect(container.exists(settingsProvider), isFalse);

    pending.complete(cache.path);
    await scan;
  });
}
