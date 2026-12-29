import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tubesavely/app/core/providers/app_services_providers.dart';
import 'package:tubesavely/app/data/models/activity_record_model.dart';
import 'package:tubesavely/app/data/providers/storage_provider.dart';
import 'package:tubesavely/app/modules/desktop/views/desktop_download_view.dart';
import 'package:tubesavely/app/services/record_service.dart';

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

// The desktop HTTP cancellation path does not use FileDownloader. Run it in
// its own test isolate, not after native downloader tests that initialize the
// singleton and retain asynchronous platform-connectivity listeners.
void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = binding.defaultBinaryMessenger;
  const paths = MethodChannel('plugins.flutter.io/path_provider');

  tearDown(() => messenger.setMockMethodCallHandler(paths, null));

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
}
