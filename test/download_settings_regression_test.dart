import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:background_downloader/background_downloader.dart';
import 'package:connectivity_plus_platform_interface/connectivity_plus_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:toastification/toastification.dart';
import 'package:tubesavely/app/core/i18n/app_strings.dart';
import 'package:tubesavely/app/core/providers/app_services_providers.dart';
import 'package:tubesavely/app/data/models/activity_record_model.dart';
import 'package:tubesavely/app/data/models/download_task_model.dart';
import 'package:tubesavely/app/data/models/video_model.dart';
import 'package:tubesavely/app/data/providers/storage_provider.dart';
import 'package:tubesavely/app/data/repositories/download_repository.dart';
import 'package:tubesavely/app/modules/desktop/views/desktop_download_view.dart';
import 'package:tubesavely/app/modules/settings/providers/settings_provider.dart';
import 'package:tubesavely/app/modules/tasks/providers/tasks_provider.dart';
import 'package:tubesavely/app/services/download_service.dart';
import 'package:tubesavely/app/services/media_output.dart';
import 'package:tubesavely/app/services/record_service.dart';
import 'package:tubesavely/app/utils/constants.dart';

// Use a fresh platform per test instead of the singleton EventChannel stream.
// The native downloader may listen to connectivity before any relay starts.
class _TestConnectivity extends ConnectivityPlatform {
  final _changes = StreamController<List<ConnectivityResult>>.broadcast();
  List<ConnectivityResult> current = [ConnectivityResult.wifi];

  @override
  Future<List<ConnectivityResult>> checkConnectivity() async => current;

  @override
  Stream<List<ConnectivityResult>> get onConnectivityChanged => _changes.stream;

  void changeTo(ConnectivityResult result) {
    current = [result];
    _changes.add(current);
  }

  Future<void> dispose() => _changes.close();
}

class _DelayedClient extends MockClient {
  bool closed = false;

  _DelayedClient(super.fn);

  @override
  void close() {
    closed = true;
    super.close();
  }
}

class _DownloadTestStorage extends StorageProvider {
  @override
  Future<String?> getUserToken() async => null;
}

class _DownloadTestRecords extends RecordService {
  final outcomes = <ActivityRecord>[];

  @override
  Future<ActivityRecord> addRecord(ActivityRecord record) async {
    outcomes.add(record);
    return record;
  }
}

class _SlowDownloadStorage extends _DownloadTestStorage {
  final started = Completer<void>();
  final release = Completer<void>();

  @override
  Future<void> saveDownloadTasks(List<DownloadTaskModel> tasks) async {
    if (!started.isCompleted) {
      started.complete();
      await release.future;
    }
    await super.saveDownloadTasks(tasks);
  }
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = binding.defaultBinaryMessenger;
  const paths = MethodChannel('plugins.flutter.io/path_provider');
  late ConnectivityPlatform previousConnectivity;
  late _TestConnectivity connectivity;

  setUp(() {
    previousConnectivity = ConnectivityPlatform.instance;
    connectivity = _TestConnectivity();
    ConnectivityPlatform.instance = connectivity;
    // The downloader can retain a native connectivity listener independently
    // of the app's ConnectivityPlatform instance. Mock the platform channels
    // as well, so that listener cannot escape the widget-test environment.
    messenger.setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/connectivity'),
      (_) async => ['wifi'],
    );
    messenger.setMockStreamHandler(
      const EventChannel('dev.fluttercommunity.plus/connectivity_status'),
      MockStreamHandler.inline(onListen: (_, sink) => sink.success(['wifi'])),
    );
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/connectivity'),
      null,
    );
    messenger.setMockStreamHandler(
      const EventChannel('dev.fluttercommunity.plus/connectivity_status'),
      null,
    );
    ConnectivityPlatform.instance = previousConnectivity;
    unawaited(connectivity.dispose());
  });

  test('an invalid task does not hide the remaining downloads', () async {
    final valid = DownloadTaskModel(
      id: 'valid',
      title: 'Valid',
      videoId: '',
      url: 'https://example.test/movie.mp4',
      createdAt: DateTime(2026),
    ).toJson();
    SharedPreferences.setMockInitialValues({
      'download_tasks': jsonEncode([
        valid,
        {...valid, 'created_at': 'invalid'},
      ]),
    });
    final storage = _DownloadTestStorage();
    await storage.init();
    expect(storage.getDownloadTasks().single.id, 'valid');
  });

  test(
    'native partial responses must prove the assembled file is complete',
    () async {
      final dir = await Directory.systemTemp.createTemp('native-range-');
      addTearDown(() => dir.delete(recursive: true));
      final file = await File.fromUri(
        dir.uri.resolve('media.mp4'),
      ).writeAsBytes([0, 0, 0, 8, 102, 116, 121, 112]);
      Future<int> validate(String? range) => validateDownloadedMedia(
        file,
        partialResponse: true,
        headers: {
          'content-range': ?range,
          'content-length': '4',
        },
      );
      expect(await validate('bytes 4-7/8'), 8);
      for (final range in [
        null,
        'bytes 100-107/*',
        'bytes 4-7/9',
        'bytes 2-5/8',
        'bytes 9-7/8',
        'invalid/8',
      ]) {
        await expectLater(validate(range), throwsStateError);
      }
    },
  );

  test('orphaned pending native tasks can be restarted', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = _DownloadTestStorage();
    await storage.init();
    await storage.saveDownloadTasks([
      for (final id in ['orphan', 'queued'])
        DownloadTaskModel(
          id: id,
          title: 'Video',
          videoId: '',
          url: 'https://example.test/video.mp4',
          createdAt: DateTime(2026),
          status: DownloadStatus.pending,
        ),
    ]);
    messenger.setMockMethodCallHandler(
      paths,
      (_) async => Directory.systemTemp.path,
    );
    final service = DownloadService(
      storageProvider: storage,
      recordService: _DownloadTestRecords(),
      enqueue: (_) async => true,
    );
    addTearDown(FileDownloader().resetUpdates);
    addTearDown(service.dispose);
    await service.init(activeTaskIds: () async => ['queued']);
    expect(service.tasks.first.status, DownloadStatus.paused);
    expect(service.tasks.last.status, DownloadStatus.pending);
    expect(storage.getDownloadTasks().first.status, DownloadStatus.paused);
    expect(await service.retryTask('orphan'), isTrue);
  });

  testWidgets(
    'deleting a desktop download aborts HTTP and prevents publication',
    (tester) async {
      final directory = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('desktop-delete-'),
      ))!;
      addTearDown(() => directory.delete(recursive: true));
      messenger.setMockMethodCallHandler(paths, (_) async => directory.path);
      SharedPreferences.setMockInitialValues({});
      final storage = _DownloadTestStorage();
      await storage.init();
      final records = _DownloadTestRecords();
      final controller = DesktopDownloadController();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            storageProvider.overrideWithValue(storage),
            recordServiceProvider.overrideWithValue(records),
          ],
          child: MaterialApp(
            home: Scaffold(body: DesktopDownloadView(controller: controller)),
          ),
        ),
      );
      expect(
        await controller.parseUrl('https://example.test/track.mp3'),
        isTrue,
      );
      await tester.pump();
      late Completer<void> started;
      late Completer<http.Response> response;
      final client = _DelayedClient((_) {
        started.complete();
        return response.future;
      });
      final start = tester.widget<IconButton>(
        find.widgetWithIcon(IconButton, Icons.file_download_outlined),
      );
      await tester.runAsync(() async {
        started = Completer<void>();
        response = Completer<http.Response>();
        http.runWithClient(start.onPressed!, () => client);
        await started.future.timeout(const Duration(seconds: 4));
      });
      await tester.pump();
      await tester.tap(find.byIcon(Icons.delete_outline));
      final closedOnDelete = client.closed;
      response.complete(http.Response('\x00audio', 200));
      await tester.runAsync(() async {
        final output = Directory(await storage.resolveDownloadsDir());
        for (var i = 0; i < 100 && !await output.list().isEmpty; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
        expect(await output.list().toList(), isEmpty);
      });
      expect(closedOnDelete, isTrue);
      expect(
        records.outcomes.where((r) => r.type == RecordType.download),
        isEmpty,
      );
    },
  );

  testWidgets('batch deletion retains only failed selections', (tester) async {
    await tester.pumpWidget(
      const ToastificationWrapper(child: MaterialApp(home: Scaffold())),
    );
    SharedPreferences.setMockInitialValues({});
    final storage = _DownloadTestStorage();
    await storage.init();
    final service = DownloadService(
      storageProvider: storage,
      recordService: _DownloadTestRecords(),
    );
    addTearDown(service.dispose);
    final container = ProviderContainer(
      overrides: [
        storageProvider.overrideWithValue(storage),
        downloadServiceProvider.overrideWithValue(service),
      ],
    );
    addTearDown(container.dispose);
    final notifier = container.read(tasksProvider.notifier);
    for (final id in ['missing', 'done']) {
      final task = DownloadTaskModel(
        id: id,
        title: id,
        videoId: '',
        url: 'https://example.test/video.mp4',
        createdAt: DateTime(2026),
        status: DownloadStatus.completed,
      );
      if (id == 'done') service.tasks.add(task);
      notifier.toggleSelectItem(task);
    }
    await notifier.deleteSelected();
    expect(service.tasks, isEmpty);
    expect(container.read(tasksProvider).selectedItems, {'missing'});
    // Toastification inserts the message after the overlay's first frame.
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      find.textContaining("${AppStrings.tr('tasks_delete_fail')} (1)"),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  });

  test('download validation rejects HTML and truncated responses', () async {
    final dir = await Directory.systemTemp.createTemp('media-validation-');
    addTearDown(() => dir.delete(recursive: true));
    final file = File.fromUri(dir.uri.resolve('movie.mp4'));
    await file.writeAsString('<html>Sign in</html>');
    await expectLater(validateDownloadedMedia(file), throwsStateError);
    await file.writeAsBytes([0, 0, 0, 8, 102, 116, 121, 112]);
    await expectLater(
      validateDownloadedMedia(file, headers: {'content-length': '9'}),
      throwsStateError,
    );
    expect(
      await validateDownloadedMedia(file, headers: {'content-length': '8'}),
      8,
    );
  });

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
        final records = _DownloadTestRecords();
        addTearDown(records.dispose);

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
        final source = await Directory.fromUri(
          directory.uri.resolve('custom'),
        ).create();
        await storage.setDownloadPath(source.path);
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
        expect(
          File(first.savePath!).parent.path,
          await storage.resolveDownloadsDir(),
        );
        expect(
          File(second.savePath!).parent.path,
          File(first.savePath!).parent.path,
        );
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
        await File(firstStaged).writeAsString('\x00first');
        await File(secondStaged).writeAsString('\x00second');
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
          '\x00first',
        );
        expect(
          await File(service.tasks.last.savePath!).readAsString(),
          '\x00second',
        );

        service.tasks[1] = second.copyWith(status: DownloadStatus.downloading);
        emit(
          TaskStatusUpdate(
            secondNative,
            TaskStatus.failed,
            TaskHttpException('Forbidden', 403),
          ),
        );
        await waitUntil(
          () => service.tasks.last.status == DownloadStatus.failed,
        );
        expect(
          enqueued.last.headers['User-Agent'],
          'TubeSavely/${Constants.APP_VERSION}',
        );
        for (
          var i = 0;
          i < 50 &&
              !records.outcomes.any((r) => r.status == RecordStatus.failed);
          i++
        ) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
        expect(records.outcomes.last.errorMessage, 'Forbidden');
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
        connectivity.current = [
          scenario.dropWifi ? ConnectivityResult.wifi : ConnectivityResult.mobile,
        ];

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
              connectivity.changeTo(ConnectivityResult.mobile);
              await Future<void>.delayed(const Duration(milliseconds: 20));
            }
            return http.Response(
              scenario.response == 200
                  ? '\x00downloaded'
                  : '{"msg":"unavailable"}',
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
        if (status == DownloadStatus.failed) {
          expect(storage.getDownloadTasks().single.errorMessage, isNotEmpty);
        }
        expect(requests, scenario.wifiOnly && !scenario.dropWifi ? 0 : 1);
        expect(await original.readAsString(), 'original');
        if (status == DownloadStatus.completed) {
          final saved = File(service.tasks.single.savePath!);
          expect(saved.path, isNot(original.path));
          expect(await saved.readAsString(), '\x00downloaded');
        }
      });
    });
  }

  test('retry submits the current Wi-Fi policy', () async {
    final dir = await Directory.systemTemp.createTemp('retry-wifi-');
    addTearDown(() => dir.delete(recursive: true));
    messenger.setMockMethodCallHandler(paths, (_) async => dir.path);
    SharedPreferences.setMockInitialValues({});
    final storage = _DownloadTestStorage();
    await storage.init();
    await storage.saveSetting('wifi_only', false);
    final submitted = <DownloadTask>[];
    final service = DownloadService(
      storageProvider: storage,
      recordService: _DownloadTestRecords(),
      enqueue: (task) async {
        submitted.add(task);
        return submitted.length > 1;
      },
    );
    await service.enqueueNewTask(
      VideoModel(title: 'Video', url: 'https://example.test/video.mp4'),
      quality: '1080P',
      format: 'mp4',
    );
    expect(submitted.single.requiresWiFi, isFalse);
    await storage.saveSetting('wifi_only', true);
    expect(await service.retryTask(service.tasks.single.id), isTrue);
    expect(submitted.last.requiresWiFi, isTrue);
  });

  test('deleting a pending task prevents its request', () async {
    final dir = await Directory.systemTemp.createTemp('pending-start-');
    addTearDown(() => dir.delete(recursive: true));
    messenger.setMockMethodCallHandler(paths, (_) async => dir.path);
    SharedPreferences.setMockInitialValues({});
    final storage = _SlowDownloadStorage();
    await storage.init();
    final submitted = <DownloadTask>[];
    final service = DownloadService(
      storageProvider: storage,
      recordService: _DownloadTestRecords(),
      enqueue: (task) async {
        submitted.add(task);
        return true;
      },
    );
    final pending = service.enqueueNewTask(
      VideoModel(title: 'Video', url: 'https://example.test/video.mp4'),
      quality: '1080P',
      format: 'mp4',
    );
    await storage.started.future;
    final deleting = service.deleteTask(service.tasks.single.id);
    storage.release.complete();
    expect(await deleting, isTrue);
    expect(await pending, isNull);
    expect(submitted, isEmpty);
    expect(storage.getDownloadTasks(), isEmpty);
  });

  testWidgets('cache cleanup preserves download partials', (tester) async {
    await tester.pumpWidget(
      const ToastificationWrapper(child: MaterialApp(home: Scaffold())),
    );
    await tester.runAsync(() async {
      final dir = await Directory.systemTemp.createTemp('clear-cache-');
      addTearDown(() => dir.delete(recursive: true));
      messenger.setMockMethodCallHandler(paths, (_) async => dir.path);
      final partial = await File.fromUri(
        dir.uri.resolve('com.bbflight.background_downloader123'),
      ).writeAsString('partial');
      final thumbDir = await Directory.fromUri(
        dir.uri.resolve('tubesavely_thumbs'),
      ).create();
      final thumb = await File.fromUri(
        thumbDir.uri.resolve('test.jpg'),
      ).writeAsString('cache');
      SharedPreferences.setMockInitialValues({});
      final storage = _DownloadTestStorage();
      await storage.init();
      final container = ProviderContainer(
        overrides: [storageProvider.overrideWithValue(storage)],
      );
      addTearDown(container.dispose);
      final sub = container.listen(settingsProvider, (_, _) {});
      addTearDown(sub.close);
      await container.read(settingsProvider.notifier).clearCache();
      expect(await partial.exists(), isTrue);
      expect(await thumb.exists(), isFalse);
    });
  });

  test('only full responses and binary media are accepted', () async {
    final dir = await Directory.systemTemp.createTemp('media-response-');
    addTearDown(() => dir.delete(recursive: true));
    final file = File.fromUri(dir.uri.resolve('test.mp4'));
    for (final body in [
      '<!-- error --><html/>',
      '#EXTM3U\nsegment.ts',
      'Access denied',
    ]) {
      await file.writeAsString(body);
      await expectLater(
        validateDownloadedMedia(file, headers: {'content-type': 'video/mp4'}),
        throwsStateError,
      );
    }
    final bytes = [0, 0, 0, 8, 102, 116, 121, 112];
    http.StreamedResponse response(String range) => http.StreamedResponse(
      Stream.value(bytes),
      206,
      headers: {'content-range': range},
    );
    await expectLater(
      writeMediaResponse(response('bytes 0-7/16'), file, onProgress: (_) {}),
      throwsStateError,
    );
    await writeMediaResponse(response('bytes 0-7/8'), file, onProgress: (_) {});
    expect(await file.readAsBytes(), bytes);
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
