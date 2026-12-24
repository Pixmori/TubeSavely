import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart' as sqflite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../data/models/activity_record_model.dart';
import '../data/models/video_compress_model.dart';
import '../data/models/video_model.dart';
import '../data/providers/storage_provider.dart';
import '../utils/logger.dart';
import 'video_converter_service.dart';

/// 统一活动记录服务（基于 SQLite 持久化解析、下载、转换、压缩 4 类记录）
class RecordService with ChangeNotifier {
  static const String _tableName = 'activity_records';
  static const String _dbFileName = 'tubesavely_records.db';
  static const String _legacyMigratedKey = 'records_legacy_migrated_v1';
  static const int _dbVersion = 1;

  static bool _ffiInitialized = false;

  final StorageProvider? _storageProvider;
  final DatabaseFactory? _customFactory;
  final String? _customDbPath;

  Database? _db;
  Future<void>? _initFuture;
  bool _useMemoryFallback = false;
  final List<ActivityRecord> _memoryRecords = [];
  int _lastIdSeq = 0;

  RecordService({
    StorageProvider? storageProvider,
    DatabaseFactory? databaseFactory,
    String? databasePath,
  })  : _storageProvider = storageProvider,
        _customFactory = databaseFactory,
        _customDbPath = databasePath;

  bool get isUsingSqlite => _db != null && !_useMemoryFallback;

  String _nextId(RecordType type) {
    final now = DateTime.now().microsecondsSinceEpoch;
    _lastIdSeq = now > _lastIdSeq ? now : _lastIdSeq + 1;
    return '${type.name}_$_lastIdSeq';
  }

  /// 初始化数据库并执行一次性历史迁移（可安全重复调用）
  Future<RecordService> init() async {
    if (_db != null || _useMemoryFallback) return this;
    final pending = _initFuture ??= _openDatabase();
    try {
      await pending;
    } catch (e) {
      Logger.w('RecordService falling back to in-memory store: $e');
      _useMemoryFallback = true;
    } finally {
      if (identical(_initFuture, pending)) {
        _initFuture = null;
      }
    }
    return this;
  }

  Future<void> _ensureReady() async {
    if (_db == null && !_useMemoryFallback) {
      await init();
    }
  }

  Future<void> _openDatabase() async {
    final DatabaseFactory factory;
    final String dbPath;

    if (_customFactory != null) {
      factory = _customFactory;
      dbPath = _customDbPath ?? inMemoryDatabasePath;
    } else if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
      factory = sqflite.databaseFactory;
      final dirPath = _customDbPath != null
          ? p.dirname(_customDbPath)
          : await sqflite.getDatabasesPath();
      dbPath = _customDbPath ?? p.join(dirPath, _dbFileName);
    } else {
      if (!_ffiInitialized) {
        sqfliteFfiInit();
        _ffiInitialized = true;
      }
      factory = databaseFactoryFfi;
      if (_customDbPath != null) {
        dbPath = _customDbPath;
      } else {
        final supportDir = await getApplicationSupportDirectory();
        final dbDir = Directory(p.join(supportDir.path, 'db'));
        if (!await dbDir.exists()) {
          await dbDir.create(recursive: true);
        }
        dbPath = p.join(dbDir.path, _dbFileName);
      }
    }

    _db = await factory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: _dbVersion,
        onCreate: (db, version) async {
          await _createSchema(db);
        },
        onUpgrade: (db, oldVersion, newVersion) async {
          await _createSchema(db);
        },
      ),
    );

    await _migrateLegacyHistoryIfNeeded();
    Logger.d('RecordService SQLite initialized at $dbPath');
  }

  Future<void> _createSchema(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $_tableName (
        id TEXT PRIMARY KEY,
        type TEXT NOT NULL,
        status TEXT NOT NULL,
        title TEXT NOT NULL,
        source_url TEXT,
        source_path TEXT,
        output_path TEXT,
        thumbnail TEXT,
        platform TEXT,
        source_size_bytes INTEGER,
        output_size_bytes INTEGER,
        duration_ms INTEGER,
        error_message TEXT,
        meta_json TEXT,
        created_at INTEGER NOT NULL,
        completed_at INTEGER
      )
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_activity_records_type_created
      ON $_tableName (type, created_at DESC)
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_activity_records_created
      ON $_tableName (created_at DESC)
    ''');
  }

  /// 一次性将旧版 SharedPreferences 中的 download_history 迁移进记录库
  Future<void> _migrateLegacyHistoryIfNeeded() async {
    final storage = _storageProvider;
    if (storage == null) return;
    try {
      await storage.init();
      if (storage.getSetting(_legacyMigratedKey, defaultValue: false) == true) {
        return;
      }

      final legacyVideos = storage.getDownloadHistory();
      if (legacyVideos.isNotEmpty) {
        final existing = await queryRecords(
          type: RecordType.download,
          limit: 500,
        );
        final existingUrls =
            existing.map((r) => r.sourceUrl).whereType<String>().toSet();

        for (final video in legacyVideos) {
          if (video.url.isEmpty || existingUrls.contains(video.url)) continue;
          final createdAt = video.createdAt ?? DateTime.now();
          final record = ActivityRecord(
            id: _nextId(RecordType.download),
            type: RecordType.download,
            status: RecordStatus.success,
            title: video.title.isNotEmpty ? video.title : video.url,
            sourceUrl: video.url,
            thumbnail: video.thumbnail,
            platform: video.platform,
            meta: {
              if (video.id != null && video.id!.isNotEmpty) 'videoId': video.id,
              if (video.author != null && video.author!.isNotEmpty)
                'author': video.author,
              if (video.duration != null) 'videoDuration': video.duration,
              'migrated': true,
            },
            createdAt: createdAt,
            completedAt: createdAt,
          );
          await _insertRaw(record);
          existingUrls.add(video.url);
        }
      }

      await storage.saveSetting(_legacyMigratedKey, true);
    } catch (e) {
      Logger.w('Legacy download history migration skipped: $e');
    }
  }

  Future<void> _insertRaw(ActivityRecord record) async {
    if (_db != null && !_useMemoryFallback) {
      await _db!.insert(
        _tableName,
        record.toDbMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } else {
      _memoryRecords.removeWhere((r) => r.id == record.id);
      _memoryRecords.add(record);
    }
  }

  /// 写入任意一条活动记录并通知监听者
  Future<ActivityRecord> addRecord(ActivityRecord record) async {
    await _ensureReady();
    await _insertRaw(record);
    notifyListeners();
    return record;
  }

  // ==================== 4 类记录快捷写入 ====================

  /// 记录一次链接解析
  Future<ActivityRecord> recordParse({
    required String url,
    VideoModel? video,
    required bool success,
    String? errorMessage,
    int? durationMs,
    String? parseSource,
  }) {
    final now = DateTime.now();
    final title = (video?.title.trim().isNotEmpty == true)
        ? video!.title.trim()
        : _fallbackTitleFromUrl(url);
    final record = ActivityRecord(
      id: _nextId(RecordType.parse),
      type: RecordType.parse,
      status: success ? RecordStatus.success : RecordStatus.failed,
      title: title,
      sourceUrl: url,
      thumbnail: video?.thumbnail,
      platform: video?.platform ?? _detectPlatformHint(url),
      durationMs: durationMs,
      errorMessage: errorMessage,
      meta: {
        if (video?.id != null && video!.id!.isNotEmpty) 'videoId': video.id,
        if (video?.author != null && video!.author!.isNotEmpty)
          'author': video.author,
        if (video?.duration != null) 'videoDuration': video!.duration,
        if (video != null) 'qualityCount': video.qualities.length,
        if (video != null) 'formatCount': video.formats.length,
        if (parseSource != null) 'parseSource': parseSource,
      },
      createdAt: now,
      completedAt: now,
    );
    return addRecord(record);
  }

  /// 记录一次下载结果（成功 / 失败 / 取消）
  Future<ActivityRecord> recordDownload({
    required String title,
    String? sourceUrl,
    String? outputPath,
    String? thumbnail,
    String? platform,
    String? quality,
    String? format,
    int? fileSizeBytes,
    required RecordStatus status,
    String? errorMessage,
    String? videoId,
    int? durationMs,
    bool? recoded,
  }) {
    final now = DateTime.now();
    final resolvedTitle = title.trim().isNotEmpty
        ? title.trim()
        : (outputPath != null && outputPath.isNotEmpty
            ? p.basename(outputPath)
            : _fallbackTitleFromUrl(sourceUrl ?? ''));
    final record = ActivityRecord(
      id: _nextId(RecordType.download),
      type: RecordType.download,
      status: status,
      title: resolvedTitle,
      sourceUrl: sourceUrl,
      outputPath: outputPath,
      thumbnail: thumbnail,
      platform: platform ??
          (sourceUrl != null ? _detectPlatformHint(sourceUrl) : null),
      outputSizeBytes: (fileSizeBytes != null && fileSizeBytes > 0)
          ? fileSizeBytes
          : null,
      durationMs: durationMs,
      errorMessage: errorMessage,
      meta: {
        if (videoId != null && videoId.isNotEmpty) 'videoId': videoId,
        if (quality != null && quality.isNotEmpty) 'quality': quality,
        if (format != null && format.isNotEmpty)
          'format': format.toUpperCase(),
        if (recoded == true) 'recoded': true,
      },
      createdAt: now,
      completedAt: now,
    );
    return addRecord(record);
  }

  /// 记录一次格式转换结果（成功 / 失败 / 取消）
  Future<ActivityRecord> recordConversion({
    required ConversionTask task,
    int? sourceSizeBytes,
    int? outputSizeBytes,
  }) async {
    int? resolvedSourceSize = sourceSizeBytes;
    int? resolvedOutputSize = outputSizeBytes;
    try {
      if (resolvedSourceSize == null && task.sourceFilePath.isNotEmpty) {
        final f = File(task.sourceFilePath);
        if (await f.exists()) resolvedSourceSize = await f.length();
      }
      if (resolvedOutputSize == null &&
          task.status == ConversionStatus.completed &&
          task.targetFilePath.isNotEmpty) {
        final f = File(task.targetFilePath);
        if (await f.exists()) resolvedOutputSize = await f.length();
      }
    } catch (_) {}

    final now = DateTime.now();
    final status = switch (task.status) {
      ConversionStatus.completed => RecordStatus.success,
      ConversionStatus.canceled => RecordStatus.canceled,
      _ => RecordStatus.failed,
    };
    final sourceExt = p
        .extension(task.sourceFilePath)
        .replaceFirst('.', '')
        .toUpperCase();
    final elapsedMs = (task.completedAt ?? now)
        .difference(task.createdAt)
        .inMilliseconds;

    final record = ActivityRecord(
      id: _nextId(RecordType.convert),
      type: RecordType.convert,
      status: status,
      title: p.basename(task.sourceFilePath),
      sourcePath: task.sourceFilePath,
      outputPath: task.targetFilePath,
      sourceSizeBytes:
          (resolvedSourceSize != null && resolvedSourceSize > 0)
              ? resolvedSourceSize
              : null,
      outputSizeBytes:
          (resolvedOutputSize != null && resolvedOutputSize > 0)
              ? resolvedOutputSize
              : null,
      durationMs: elapsedMs > 0 ? elapsedMs : null,
      errorMessage: task.errorMessage,
      meta: {
        if (sourceExt.isNotEmpty) 'sourceFormat': sourceExt,
        'targetFormat': task.format.toUpperCase(),
        'resolution': task.resolution,
        'bitrate': task.bitrate,
      },
      createdAt: task.createdAt,
      completedAt: task.completedAt ?? now,
    );
    return addRecord(record);
  }

  /// 记录一次视频压缩结果（成功 / 失败 / 取消）
  Future<ActivityRecord> recordCompression({
    required CompressTask task,
  }) {
    final now = DateTime.now();
    final status = switch (task.status) {
      CompressTaskStatus.completed => RecordStatus.success,
      CompressTaskStatus.canceled => RecordStatus.canceled,
      _ => RecordStatus.failed,
    };
    final elapsedMs = (task.completedAt ?? now)
        .difference(task.createdAt)
        .inMilliseconds;

    final record = ActivityRecord(
      id: _nextId(RecordType.compress),
      type: RecordType.compress,
      status: status,
      title: task.fileName.isNotEmpty
          ? task.fileName
          : p.basename(task.sourcePath),
      sourcePath: task.sourcePath,
      outputPath: status == RecordStatus.success ? task.targetPath : null,
      sourceSizeBytes: task.sourceSizeBytes > 0 ? task.sourceSizeBytes : null,
      outputSizeBytes:
          (task.targetSizeBytes != null && task.targetSizeBytes! > 0)
              ? task.targetSizeBytes
              : null,
      durationMs: elapsedMs > 0 ? elapsedMs : null,
      errorMessage: task.errorMessage,
      meta: {
        'preset': task.config.preset.name,
        'codec': task.config.codec.name.toUpperCase(),
        'resolution': task.config.resolution.name,
        'crf': task.config.crf,
        if (task.config.targetSizeMB != null)
          'targetSizeMB': task.config.targetSizeMB,
        if (task.savedRatio != null)
          'savedRatio': double.parse(task.savedRatio!.toStringAsFixed(1)),
      },
      createdAt: task.createdAt,
      completedAt: task.completedAt ?? now,
    );
    return addRecord(record);
  }

  // ==================== 查询 / 统计 / 删除 ====================

  Future<List<ActivityRecord>> queryRecords({
    RecordType? type,
    RecordStatus? status,
    String keyword = '',
    int limit = 200,
    int offset = 0,
  }) async {
    await _ensureReady();
    final trimmed = keyword.trim();

    if (_db != null && !_useMemoryFallback) {
      final whereParts = <String>[];
      final whereArgs = <Object?>[];

      if (type != null) {
        whereParts.add('type = ?');
        whereArgs.add(type.name);
      }
      if (status != null) {
        whereParts.add('status = ?');
        whereArgs.add(status.name);
      }
      if (trimmed.isNotEmpty) {
        final escaped = trimmed
            .replaceAll(r'\', r'\\')
            .replaceAll('%', r'\%')
            .replaceAll('_', r'\_');
        final like = '%$escaped%';
        whereParts.add(
          "(title LIKE ? ESCAPE '\\' OR source_url LIKE ? ESCAPE '\\' OR platform LIKE ? ESCAPE '\\' OR source_path LIKE ? ESCAPE '\\' OR output_path LIKE ? ESCAPE '\\' OR meta_json LIKE ? ESCAPE '\\')",
        );
        whereArgs.addAll([like, like, like, like, like, like]);
      }

      final rows = await _db!.query(
        _tableName,
        where: whereParts.isEmpty ? null : whereParts.join(' AND '),
        whereArgs: whereArgs.isEmpty ? null : whereArgs,
        orderBy: 'created_at DESC',
        limit: limit,
        offset: offset,
      );
      return rows.map(ActivityRecord.fromDbMap).toList();
    }

    final lower = trimmed.toLowerCase();
    final filtered = _memoryRecords.where((r) {
      if (type != null && r.type != type) return false;
      if (status != null && r.status != status) return false;
      if (lower.isEmpty) return true;
      return r.title.toLowerCase().contains(lower) ||
          (r.sourceUrl?.toLowerCase().contains(lower) ?? false) ||
          (r.platform?.toLowerCase().contains(lower) ?? false) ||
          (r.sourcePath?.toLowerCase().contains(lower) ?? false) ||
          (r.outputPath?.toLowerCase().contains(lower) ?? false) ||
          r.meta.toString().toLowerCase().contains(lower);
    }).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    if (offset >= filtered.length) return const [];
    final end = (offset + limit).clamp(0, filtered.length);
    return filtered.sublist(offset, end);
  }

  /// 获取 4 类记录各自总数
  Future<Map<RecordType, int>> getCounts() async {
    await _ensureReady();
    final counts = {
      for (final t in RecordType.values) t: 0,
    };

    if (_db != null && !_useMemoryFallback) {
      final rows = await _db!.rawQuery(
        'SELECT type, COUNT(*) AS cnt FROM $_tableName GROUP BY type',
      );
      for (final row in rows) {
        final type = RecordType.fromName(row['type']?.toString());
        final cnt = (row['cnt'] as num?)?.toInt() ?? 0;
        counts[type] = cnt;
      }
      return counts;
    }

    for (final r in _memoryRecords) {
      counts[r.type] = (counts[r.type] ?? 0) + 1;
    }
    return counts;
  }

  /// 获取压缩记录的累计统计信息
  Future<CompressRecordStats> getCompressStats() async {
    await _ensureReady();

    if (_db != null && !_useMemoryFallback) {
      final rows = await _db!.rawQuery('''
        SELECT
          COUNT(*) AS cnt,
          COALESCE(SUM(source_size_bytes), 0) AS total_source,
          COALESCE(SUM(output_size_bytes), 0) AS total_output
        FROM $_tableName
        WHERE type = ? AND status = ?
          AND source_size_bytes IS NOT NULL
          AND output_size_bytes IS NOT NULL
      ''', [RecordType.compress.name, RecordStatus.success.name]);
      if (rows.isEmpty) return const CompressRecordStats();
      final row = rows.first;
      return CompressRecordStats(
        successCount: (row['cnt'] as num?)?.toInt() ?? 0,
        totalSourceBytes: (row['total_source'] as num?)?.toInt() ?? 0,
        totalOutputBytes: (row['total_output'] as num?)?.toInt() ?? 0,
      );
    }

    int count = 0;
    int source = 0;
    int output = 0;
    for (final r in _memoryRecords) {
      if (r.type == RecordType.compress &&
          r.status == RecordStatus.success &&
          r.sourceSizeBytes != null &&
          r.outputSizeBytes != null) {
        count++;
        source += r.sourceSizeBytes!;
        output += r.outputSizeBytes!;
      }
    }
    return CompressRecordStats(
      successCount: count,
      totalSourceBytes: source,
      totalOutputBytes: output,
    );
  }

  /// 按 ID 批量删除记录（可选同时删除输出文件）
  Future<void> deleteRecords(
    Iterable<String> ids, {
    bool deleteLocalFiles = false,
  }) async {
    final idList = ids.where((id) => id.isNotEmpty).toList();
    if (idList.isEmpty) return;
    await _ensureReady();

    if (deleteLocalFiles) {
      final recordsToDelete = await _findByIds(idList);
      for (final record in recordsToDelete) {
        final outputPath = record.outputPath;
        if (outputPath != null && outputPath.isNotEmpty) {
          try {
            final file = File(outputPath);
            if (await file.exists()) {
              await file.delete();
            }
          } catch (e) {
            Logger.w('Failed to delete local file $outputPath: $e');
          }
        }
      }
    }

    if (_db != null && !_useMemoryFallback) {
      const chunkSize = 500;
      for (var i = 0; i < idList.length; i += chunkSize) {
        final end =
            (i + chunkSize) > idList.length ? idList.length : (i + chunkSize);
        final chunk = idList.sublist(i, end);
        final placeholders = List.filled(chunk.length, '?').join(',');
        await _db!.delete(
          _tableName,
          where: 'id IN ($placeholders)',
          whereArgs: chunk,
        );
      }
    } else {
      final idSet = idList.toSet();
      _memoryRecords.removeWhere((r) => idSet.contains(r.id));
    }

    notifyListeners();
  }

  Future<List<ActivityRecord>> _findByIds(List<String> ids) async {
    if (ids.isEmpty) return const [];
    if (_db != null && !_useMemoryFallback) {
      const chunkSize = 500;
      final results = <ActivityRecord>[];
      for (var i = 0; i < ids.length; i += chunkSize) {
        final end = (i + chunkSize) > ids.length ? ids.length : (i + chunkSize);
        final chunk = ids.sublist(i, end);
        final placeholders = List.filled(chunk.length, '?').join(',');
        final rows = await _db!.query(
          _tableName,
          where: 'id IN ($placeholders)',
          whereArgs: chunk,
        );
        results.addAll(rows.map(ActivityRecord.fromDbMap));
      }
      return results;
    }
    final idSet = ids.toSet();
    return _memoryRecords.where((r) => idSet.contains(r.id)).toList();
  }

  /// 清空某个分类或全部记录
  Future<void> clearRecords({RecordType? type}) async {
    await _ensureReady();
    if (_db != null && !_useMemoryFallback) {
      if (type != null) {
        await _db!.delete(
          _tableName,
          where: 'type = ?',
          whereArgs: [type.name],
        );
      } else {
        await _db!.delete(_tableName);
      }
    } else {
      if (type != null) {
        _memoryRecords.removeWhere((r) => r.type == type);
      } else {
        _memoryRecords.clear();
      }
    }
    notifyListeners();
  }

  Future<void> close() async {
    final db = _db;
    _db = null;
    if (db != null && db.isOpen) {
      await db.close();
    }
  }

  String _fallbackTitleFromUrl(String url) {
    final uri = Uri.tryParse(url);
    if (uri != null && uri.host.isNotEmpty) {
      final lastSeg =
          uri.pathSegments.isNotEmpty ? uri.pathSegments.last : '';
      if (lastSeg.isNotEmpty) return '${uri.host} · $lastSeg';
      return uri.host;
    }
    return url.isNotEmpty ? url : 'Untitled';
  }

  String? _detectPlatformHint(String url) {
    final lower = url.toLowerCase();
    if (lower.contains('youtube.com') || lower.contains('youtu.be')) {
      return 'YouTube';
    }
    if (lower.contains('bilibili.com') || lower.contains('b23.tv')) {
      return 'Bilibili';
    }
    if (lower.contains('tiktok.com')) return 'TikTok';
    if (lower.contains('douyin.com')) return '抖音';
    if (lower.contains('instagram.com')) return 'Instagram';
    if (lower.contains('twitter.com') || lower.contains('x.com')) {
      return 'X / Twitter';
    }
    if (lower.contains('xiaohongshu.com') || lower.contains('xhslink.com')) {
      return '小红书';
    }
    if (lower.contains('kuaishou.com')) return '快手';
    return null;
  }
}
