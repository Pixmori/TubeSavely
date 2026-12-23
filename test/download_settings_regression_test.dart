import 'dart:async';
import 'dart:io';

import 'package:background_downloader/background_downloader.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:toastification/toastification.dart';
import 'package:tubesavely/app/core/providers/app_services_providers.dart';
import 'package:tubesavely/app/data/models/download_task_model.dart';
import 'package:tubesavely/app/data/models/video_model.dart';
import 'package:tubesavely/app/data/providers/storage_provider.dart';
import 'package:tubesavely/app/data/repositories/download_repository.dart';
import 'package:tubesavely/app/modules/settings/providers/settings_provider.dart';
import 'package:tubesavely/app/services/download_service.dart';
import 'package:tubesavely/app/services/record_service.dart';

class _DownloadTestStorage extends StorageProvider {
  @override
  Future<String?> getUserToken() async => null;
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = binding.defaultBinaryMessenger;
  const paths = MethodChannel('plugins.flutter.io/path_provider');

  tearDown(() => messenger.setMockMethodCallHandler(paths, null));

  testWidgets(
    'native downloads preserve same-name files and report a rejected 403 retry',
    (tester) async {
      await tester.pumpWidget(
        const ToastificationWrapper(child: MaterialApp(home: Scaffold())),
      );
      await tester.runAsync(() async {
        final directory = await Directory.systemTemp.createTemp(
          'native-download-test-',
        );
        addTearDown(() => directory.delete(recursive: true));
        messenger.setMockMethodCallHandler(paths, (_) async => directory.path);
        SharedPreferences.setMockInitialValues({});
        final storage = _DownloadTestStorage();
        await storage.init();
        sqfliteFfiInit();
        final records = RecordService(
          databaseFactory: databaseFactoryFfiNoIsolate,
        );
        await records.init();
        addTearDown(records.close);

        final downloader = FileDownloader();
        addTearDown(downloader.resetUpdates);
        final enqueued = <DownloadTask>[];
        final service = DownloadService(
          storageProvider: storage,
          recordService: records,
          enqueue: (task) async {
            enqueued.add(task);
            return enqueued.length < 3;
          },
        );
        await service.init();
        final video = VideoModel(
          title: 'Same title',
          url: 'https://example.test/video.mp4',
        );
        final first = (await service.enqueueNewTask(
          video,
          quality: '1080P',
          format: 'mp4',
        ))!;
        final second = (await service.enqueueNewTask(
          video,
          quality: '1080P',
          format: 'mp4',
        ))!;
        final existing = await File(first.savePath!).writeAsString('existing');

        void emit(TaskStatusUpdate update) =>
            downloader.downloaderForTesting.updates.add(update);
        Future<void> waitUntil(bool Function() condition) async {
          final ready = Completer<void>();
          void check() {
            if (condition() && !ready.isCompleted) ready.complete();
          }

          service.addListener(check);
          try {
            check();
            await ready.future.timeout(const Duration(seconds: 5));
          } finally {
            service.removeListener(check);
          }
        }

        final firstNative = enqueued[0];
        final secondNative = enqueued[1];
        final firstStaged = await firstNative.filePath();
        final secondStaged = await secondNative.filePath();
        expect(firstStaged, isNot(secondStaged));
        expect(firstStaged, isNot(existing.path));
        await File(firstStaged).writeAsString('first');
        await File(secondStaged).writeAsString('second');
        emit(TaskStatusUpdate(firstNative, TaskStatus.complete));
        emit(TaskStatusUpdate(secondNative, TaskStatus.complete));
        await waitUntil(
          () => service.tasks.every(
            (task) => task.status == DownloadStatus.completed,
          ),
        );
        expect(await existing.readAsString(), 'existing');
        expect(
          await File(service.tasks.first.savePath!).readAsString(),
          'first',
        );
        expect(
          await File(service.tasks.last.savePath!).readAsString(),
          'second',
        );

        service.tasks[1] = second.copyWith(status: DownloadStatus.downloading);
        emit(
          TaskStatusUpdate(
            secondNative,
            TaskStatus.failed,
            null,
            null,
            null,
            403,
          ),
        );
        await waitUntil(
          () => service.tasks.last.status == DownloadStatus.failed,
        );
        expect(enqueued.last.headers['User-Agent'], 'TubeSavely/1.2.0');
      });
    },
  );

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

  for (final scenario in [
    (
      name: 'HTTP failure preserves original',
      wifiOnly: false,
      response: 503,
      dropWifi: false,
    ),
    (
      name: 'resuming a paused relay keeps both files on a name collision',
      wifiOnly: false,
      response: 200,
      dropWifi: false,
    ),
    (
      name: 'Wi-Fi-only relay sends nothing on cellular',
      wifiOnly: true,
      response: 200,
      dropWifi: false,
    ),
    (
      name: 'a relay stops when it switches from Wi-Fi to cellular',
      wifiOnly: true,
      response: 200,
      dropWifi: true,
    ),
  ]) {
    testWidgets(scenario.name, (tester) async {
      await tester.pumpWidget(
        const ToastificationWrapper(child: MaterialApp(home: Scaffold())),
      );
      await tester.runAsync(() async {
        final directory = await Directory.systemTemp.createTemp('relay-test-');
        addTearDown(() => directory.delete(recursive: true));
        final original = await File.fromUri(
          directory.uri.resolve('movie.mp4'),
        ).writeAsString('original');
        messenger.setMockMethodCallHandler(
          paths,
          (call) async => call.method == 'getApplicationDocumentsDirectory'
              ? directory.path
              : null,
        );
        const connectivity = MethodChannel(
          'dev.fluttercommunity.plus/connectivity',
        );
        const connectivityEvents = EventChannel(
          'dev.fluttercommunity.plus/connectivity_status',
        );
        messenger.setMockMethodCallHandler(
          connectivity,
          (_) async => [scenario.dropWifi ? 'wifi' : 'mobile'],
        );
        final events = Completer<MockStreamHandlerEventSink>();
        messenger.setMockStreamHandler(
          connectivityEvents,
          MockStreamHandler.inline(
            onListen: (_, sink) => events.complete(sink),
          ),
        );

        SharedPreferences.setMockInitialValues({});
        final storage = _DownloadTestStorage();
        await storage.init();
        await storage.saveSetting('wifi_only', scenario.wifiOnly);
        final service = DownloadService(
          storageProvider: storage,
          recordService: RecordService(),
        );
        addTearDown(service.dispose);
        final resume = !scenario.wifiOnly && scenario.response == 200;
        final repository = DownloadRepository(
          downloadService: service,
          storageProvider: storage,
        );
        service.tasks.add(
          DownloadTaskModel(
            id: 'relay',
            videoId: 'movie',
            title: 'Movie',
            url: 'https://example.invalid/watch',
            requestUrl: 'https://example.invalid/download',
            requestBody: {'url': 'https://example.invalid/watch'},
            savePath: original.path,
            status: resume ? DownloadStatus.paused : DownloadStatus.failed,
            createdAt: DateTime(2026),
          ),
        );

        var requests = 0;
        final accepted = await http.runWithClient(
          () => resume
              ? repository.resumeDownloadTask('relay')
              : service.retryTask('relay'),
          () => MockClient((request) async {
            expect(request.method, 'POST');
            requests++;
            if (scenario.dropWifi) {
              (await events.future).success(['mobile']);
              await Future<void>.delayed(const Duration(milliseconds: 20));
            }
            return http.Response(
              scenario.response == 200 ? 'downloaded' : '{"msg":"unavailable"}',
              scenario.response,
              headers: {
                'content-type': scenario.response == 200
                    ? 'video/mp4'
                    : 'application/json',
              },
            );
          }),
        );
        expect(accepted, isTrue);
        final status = scenario.wifiOnly || scenario.response != 200
            ? DownloadStatus.failed
            : DownloadStatus.completed;
        for (var i = 0; i < 100; i++) {
          if (storage.getDownloadTasks().single.status == status) break;
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
        expect(storage.getDownloadTasks().single.status, status);
        expect(requests, scenario.wifiOnly && !scenario.dropWifi ? 0 : 1);
        expect(await original.readAsString(), 'original');
        if (status == DownloadStatus.completed) {
          final saved = File(service.tasks.single.savePath!);
          expect(saved.path, isNot(original.path));
          expect(await saved.readAsString(), 'downloaded');
        }
      });
    });
  }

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
