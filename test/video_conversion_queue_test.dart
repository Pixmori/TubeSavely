import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tubesavely/app/data/providers/storage_provider.dart';
import 'package:tubesavely/app/services/video_converter_service.dart';
import 'package:tubesavely/app/services/video_processing/video_processing_service.dart';

class _Conversion {
  _Conversion(this.path, this.cancellation);

  final String path;
  final Future<void> cancellation;
  final finished = Completer<String?>();
}

class _VideoProcessor implements VideoProcessingService {
  final jobs = List.generate(2, (_) => Completer<_Conversion>());
  int count = 0;

  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<Map<String, dynamic>?> getMediaInfo(String filePath) async => {
    'duration': '1.0',
  };

  @override
  Future<String?> convertVideo(
    String sourcePath,
    String outputPath, {
    Map<String, dynamic>? options,
    VideoProcessingProgressCallback? onProgress,
    VideoProcessingFailureCallback? onFailure,
    Future<void>? cancellation,
  }) async {
    final job = _Conversion(outputPath, cancellation!);
    jobs[count++].complete(job);
    return job.finished.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('concurrent conversion writes preserve unrelated tasks', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = StorageProvider();
    await storage.init();
    final first = ConversionTask(
      id: 'first',
      sourceFilePath: '/input/first.mov',
      targetFilePath: '/output/first.mp4',
      format: 'mp4',
      resolution: '720p',
      bitrate: 1500,
      status: ConversionStatus.pending,
      createdAt: DateTime(2026),
    );
    final second = first.copyWith(id: 'second');
    final third = first.copyWith(id: 'third');

    await Future.wait([
      storage.addConversionTask(first),
      storage.addConversionTask(second),
      storage.updateConversionTask(
        first.copyWith(status: ConversionStatus.completed),
      ),
      storage.removeConversionTask(second.id),
      storage.addConversionTask(third),
    ]);

    final tasks = storage.getConversionTasks();
    expect(tasks.map((task) => task.id), ['first', 'third']);
    expect(tasks.first.status, ConversionStatus.completed);
  });

  test(
    'same-name outputs stay separate and cancellation waits for the session',
    () async {
      SharedPreferences.setMockInitialValues({});
      final storage = StorageProvider();
      await storage.init();
      final directory = await Directory.systemTemp.createTemp(
        'conversion_queue',
      );
      addTearDown(() => directory.delete(recursive: true));
      final original = await Directory(
        p.join(directory.path, 'original'),
      ).create();
      final second = await Directory(p.join(directory.path, 'second')).create();
      final firstSource = await File(
        p.join(original.path, 'clip.mov'),
      ).writeAsString('source one');
      final secondSource = await File(
        p.join(second.path, 'clip.mov'),
      ).writeAsString('source two');
      final output = await Directory(p.join(directory.path, 'output')).create();
      final existing = await File(
        p.join(output.path, 'clip_converted.mp4'),
      ).writeAsString('existing output');
      final processor = _VideoProcessor();
      final service = VideoConverterService(
        storageProvider: storage,
        videoProcessingService: processor,
        outputDirectory: output,
      );
      addTearDown(service.dispose);
      // Simulate resuming a legacy task whose target now contains an older result.
      final legacy = ConversionTask(
        id: 'legacy',
        sourceFilePath: firstSource.path,
        targetFilePath: existing.path,
        format: 'mp4',
        resolution: '原画质',
        bitrate: 1500,
        status: ConversionStatus.pending,
        createdAt: DateTime(2026),
      );
      await storage.addConversionTask(legacy);
      await service.init();
      final first = await processor.jobs[0].future.timeout(
        const Duration(seconds: 5),
      );
      final nextTask = (await service.createTask(
        sourceFilePath: secondSource.path,
        format: 'mp4',
      ))!;
      final firstTask = service.getTask(legacy.id)!;
      expect(firstTask.targetFilePath, isNot(existing.path));
      expect(firstTask.targetFilePath, isNot(nextTask.targetFilePath));
      await File(first.path).writeAsString('partial output');

      final cancel = service.cancelTask(firstTask.id);
      await first.cancellation.timeout(const Duration(seconds: 5));
      expect(processor.count, 1);
      expect(await File(first.path).exists(), isTrue);
      first.finished.complete(null);
      expect(await cancel, isTrue);
      expect(await File(first.path).exists(), isFalse);

      final next = await processor.jobs[1].future.timeout(
        const Duration(seconds: 5),
      );
      final idle = Completer<void>();
      service.isConverting.addListener(() {
        if (!service.isConverting.value && !idle.isCompleted) idle.complete();
      });
      await File(next.path).writeAsString('second output');
      next.finished.complete(next.path);
      await idle.future.timeout(const Duration(seconds: 5));

      expect(await existing.readAsString(), 'existing output');
      expect(
        await File(nextTask.targetFilePath).readAsString(),
        'second output',
      );
      expect(storage.getConversionTasks().map((task) => task.status), [
        ConversionStatus.canceled,
        ConversionStatus.completed,
      ]);
    },
  );
}
