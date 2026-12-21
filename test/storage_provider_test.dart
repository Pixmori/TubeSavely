import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tubesavely/app/data/models/download_task_model.dart';
import 'package:tubesavely/app/data/models/user_model.dart';
import 'package:tubesavely/app/data/models/video_model.dart';
import 'package:tubesavely/app/data/providers/storage_provider.dart';
import 'package:tubesavely/app/services/video_converter_service.dart';
import 'package:tubesavely/app/utils/constants.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late StorageProvider storage;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    storage = StorageProvider();
    await storage.init();
  });

  test('settings and theme persistence round-trip', () async {
    await storage.saveSetting('download_path', '/tmp/downloads');
    await storage.saveSetting('default_video_quality', 2160);
    await storage.saveSetting('default_video_format', 'mkv');
    await storage.saveThemeMode(ThemeMode.dark);

    expect(storage.getDownloadPath(), '/tmp/downloads');
    expect(storage.getDefaultVideoQuality(), 2160);
    expect(storage.getDefaultVideoFormat(), 'mkv');
    expect(storage.getThemeMode(), ThemeMode.dark);
  });

  test('user info, history, favorites, download and conversion tasks round-trip',
      () async {
    final user = UserModel(
      id: 1,
      username: 'tester',
      email: 'tester@example.com',
      credits: 42,
    );
    await storage.saveUserInfo(user);
    expect(storage.getUserInfo()?.email, 'tester@example.com');

    final video = VideoModel(
      id: 'v1',
      title: 'Sample Video',
      url: 'https://example.com/v1',
      platform: 'youtube',
      qualities: [
        VideoQuality(
          label: '1080P',
          width: 1920,
          height: 1080,
          bitrate: 5000000,
          url: 'https://example.com/1080p.mp4',
        ),
        VideoQuality(
          label: '720P',
          width: 1280,
          height: 720,
          bitrate: 2500000,
          url: 'https://example.com/720p.mp4',
        ),
      ],
      formats: [
        VideoFormat(
          label: 'MP4',
          mimeType: 'video/mp4',
          url: 'https://example.com/v1.mp4',
        ),
      ],
    );

    await storage.addToDownloadHistory(video);
    expect(storage.getDownloadHistory().length, 1);
    expect(storage.resolvePreferredQuality(video), '1080P');
    expect(storage.resolvePreferredFormat(video), 'MP4');

    final favNow = await storage.toggleFavoriteVideo(video);
    expect(favNow, isTrue);
    expect(storage.isVideoFavorited(video.url), isTrue);

    final downloadTask = DownloadTaskModel(
      id: 't1',
      videoId: 'v1',
      title: 'Sample Download',
      url: 'https://example.com/file.mp4',
      savePath: '/tmp/file.mp4',
      status: DownloadStatus.pending,
      createdAt: DateTime(2026, 1, 1),
    );
    await storage.addDownloadTask(downloadTask);
    expect(storage.getDownloadTasks().length, 1);

    final convTask = ConversionTask(
      id: 'c1',
      sourceFilePath: '/tmp/in.mp4',
      targetFilePath: '/tmp/out.mp3',
      format: 'mp3',
      resolution: '1080p',
      bitrate: 320,
      status: ConversionStatus.pending,
      createdAt: DateTime(2026, 1, 1),
    );
    await storage.addConversionTask(convTask);
    expect(storage.getConversionTasks().length, 1);
  });

  test('migrates legacy GetStorage.gs json into SharedPreferences once',
      () async {
    final tmpDir = await Directory.systemTemp.createTemp('gs_migrate_test');
    addTearDown(() => tmpDir.delete(recursive: true));

    final gsFile = File('${tmpDir.path}/GetStorage.gs');
    await gsFile.writeAsString(jsonEncode({
      'settings': jsonEncode({
        'download_path': '/legacy/downloads',
        'default_video_quality': 1080,
      }),
      'theme_mode': ThemeMode.dark.index,
      'locale': 'en_US',
    }));

    await storage.migrateLegacyGetStorageIfNeeded(legacyFilePath: gsFile.path);

    expect(storage.getDownloadPath(), '/legacy/downloads');
    expect(storage.getDefaultVideoQuality(), 1080);
    expect(storage.getThemeMode(), ThemeMode.dark);
    expect(storage.getData('locale'), 'en_US');
  });

  test(
    'migration preserves current values and restores missing legacy tasks',
    () async {
      await storage.saveData('locale', 'ja_JP');
      final tmpDir = await Directory.systemTemp.createTemp('gs_migrate_test');
      addTearDown(() => tmpDir.delete(recursive: true));
      final gsFile = File('${tmpDir.path}/GetStorage.gs');
      final task = DownloadTaskModel(
        id: 'legacy-task',
        videoId: 'v1',
        title: 'Legacy Download',
        url: 'https://example.com/file.mp4',
        status: DownloadStatus.pending,
        createdAt: DateTime(2026, 1, 1),
      );
      await gsFile.writeAsString(
        jsonEncode({
          'locale': 'en_US',
          'settings': jsonEncode({'download_path': '/legacy/downloads'}),
          'download_tasks': jsonEncode([task.toJson()]),
        }),
      );

      final migration = storage.migrateLegacyGetStorageIfNeeded(
        legacyFilePath: gsFile.path,
      );
      expect(
        storage.migrateLegacyGetStorageIfNeeded(legacyFilePath: gsFile.path),
        same(migration),
      );
      await migration;

      expect(storage.getData('locale'), 'ja_JP');
      expect(storage.getDownloadPath(), '/legacy/downloads');
      expect(storage.getDownloadTasks().single.id, 'legacy-task');

      await storage.removeDownloadTask('legacy-task');
      await storage.migrateLegacyGetStorageIfNeeded(
        legacyFilePath: gsFile.path,
      );
      expect(storage.getDownloadTasks(), isEmpty);
    },
  );

  test('migrates a preference token and clears secure storage on logout',
      () async {
    const key = Constants.STORAGE_USER_TOKEN;
    const keychain = FlutterSecureStorage();
    FlutterSecureStorage.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, 'previous-token');

    expect(await storage.getUserToken(), 'previous-token');
    expect(await keychain.read(key: key), 'previous-token');
    expect(prefs.containsKey(key), isFalse);

    await storage.saveUserToken('replacement-token');
    expect(await storage.getUserToken(), 'replacement-token');
    expect(prefs.containsKey(key), isFalse);
    await storage.clearUserToken();
    expect(await storage.getUserToken(), isNull);
    expect(await keychain.read(key: key), isNull);
  });
}
