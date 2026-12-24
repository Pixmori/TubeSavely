import 'dart:convert';

/// 活动记录类型（解析 / 下载 / 转换 / 压缩）
enum RecordType {
  parse,
  download,
  convert,
  compress;

  static RecordType fromName(String? raw) {
    return RecordType.values.firstWhere(
      (e) => e.name == raw,
      orElse: () => RecordType.download,
    );
  }
}

/// 活动记录最终状态
enum RecordStatus {
  success,
  failed,
  canceled;

  static RecordStatus fromName(String? raw) {
    return RecordStatus.values.firstWhere(
      (e) => e.name == raw,
      orElse: () => RecordStatus.success,
    );
  }
}

/// 压缩记录汇总统计
class CompressRecordStats {
  final int successCount;
  final int totalSourceBytes;
  final int totalOutputBytes;

  const CompressRecordStats({
    this.successCount = 0,
    this.totalSourceBytes = 0,
    this.totalOutputBytes = 0,
  });

  int get totalSavedBytes {
    final diff = totalSourceBytes - totalOutputBytes;
    return diff > 0 ? diff : 0;
  }

  double get averageSavedRatio {
    if (totalSourceBytes <= 0 || totalSavedBytes <= 0) return 0.0;
    return (totalSavedBytes / totalSourceBytes) * 100.0;
  }
}

/// 统一操作活动记录模型（支持解析、下载、转换、压缩 4 类记录）
class ActivityRecord {
  final String id;
  final RecordType type;
  final RecordStatus status;
  final String title;
  final String? sourceUrl;
  final String? sourcePath;
  final String? outputPath;
  final String? thumbnail;
  final String? platform;
  final int? sourceSizeBytes;
  final int? outputSizeBytes;
  final int? durationMs;
  final String? errorMessage;
  final Map<String, dynamic> meta;
  final DateTime createdAt;
  final DateTime? completedAt;

  const ActivityRecord({
    required this.id,
    required this.type,
    required this.status,
    required this.title,
    this.sourceUrl,
    this.sourcePath,
    this.outputPath,
    this.thumbnail,
    this.platform,
    this.sourceSizeBytes,
    this.outputSizeBytes,
    this.durationMs,
    this.errorMessage,
    this.meta = const {},
    required this.createdAt,
    this.completedAt,
  });

  /// 节省的体积字节数（压缩记录常用）
  int get savedBytes {
    if (sourceSizeBytes == null ||
        outputSizeBytes == null ||
        sourceSizeBytes! <= 0) {
      return 0;
    }
    final diff = sourceSizeBytes! - outputSizeBytes!;
    return diff > 0 ? diff : 0;
  }

  /// 节省的体积百分比（0 ~ 100）
  double? get savedRatio {
    if (sourceSizeBytes == null ||
        outputSizeBytes == null ||
        sourceSizeBytes! <= 0) {
      return null;
    }
    final diff = sourceSizeBytes! - outputSizeBytes!;
    if (diff <= 0) return 0.0;
    return (diff / sourceSizeBytes!) * 100.0;
  }

  String? get metaStringQuality => meta['quality']?.toString();
  String? get metaStringFormat => meta['format']?.toString();
  String? get metaSourceFormat => meta['sourceFormat']?.toString();
  String? get metaTargetFormat => meta['targetFormat']?.toString();
  String? get metaResolution => meta['resolution']?.toString();
  String? get metaAuthor => meta['author']?.toString();
  String? get metaCodec => meta['codec']?.toString();
  String? get metaPreset => meta['preset']?.toString();
  int? get metaVideoDuration => meta['videoDuration'] is num
      ? (meta['videoDuration'] as num).toInt()
      : int.tryParse(meta['videoDuration']?.toString() ?? '');

  ActivityRecord copyWith({
    String? id,
    RecordType? type,
    RecordStatus? status,
    String? title,
    String? sourceUrl,
    String? sourcePath,
    String? outputPath,
    String? thumbnail,
    String? platform,
    int? sourceSizeBytes,
    int? outputSizeBytes,
    int? durationMs,
    String? errorMessage,
    Map<String, dynamic>? meta,
    DateTime? createdAt,
    DateTime? completedAt,
  }) {
    return ActivityRecord(
      id: id ?? this.id,
      type: type ?? this.type,
      status: status ?? this.status,
      title: title ?? this.title,
      sourceUrl: sourceUrl ?? this.sourceUrl,
      sourcePath: sourcePath ?? this.sourcePath,
      outputPath: outputPath ?? this.outputPath,
      thumbnail: thumbnail ?? this.thumbnail,
      platform: platform ?? this.platform,
      sourceSizeBytes: sourceSizeBytes ?? this.sourceSizeBytes,
      outputSizeBytes: outputSizeBytes ?? this.outputSizeBytes,
      durationMs: durationMs ?? this.durationMs,
      errorMessage: errorMessage ?? this.errorMessage,
      meta: meta ?? this.meta,
      createdAt: createdAt ?? this.createdAt,
      completedAt: completedAt ?? this.completedAt,
    );
  }

  Map<String, Object?> toDbMap() {
    return {
      'id': id,
      'type': type.name,
      'status': status.name,
      'title': title,
      'source_url': sourceUrl,
      'source_path': sourcePath,
      'output_path': outputPath,
      'thumbnail': thumbnail,
      'platform': platform,
      'source_size_bytes': sourceSizeBytes,
      'output_size_bytes': outputSizeBytes,
      'duration_ms': durationMs,
      'error_message': errorMessage,
      'meta_json': meta.isEmpty ? null : jsonEncode(meta),
      'created_at': createdAt.millisecondsSinceEpoch,
      'completed_at': completedAt?.millisecondsSinceEpoch,
    };
  }

  factory ActivityRecord.fromDbMap(Map<String, Object?> map) {
    Map<String, dynamic> decodedMeta = const {};
    final rawMeta = map['meta_json'] as String?;
    if (rawMeta != null && rawMeta.isNotEmpty) {
      try {
        final parsed = jsonDecode(rawMeta);
        if (parsed is Map) {
          decodedMeta = Map<String, dynamic>.from(parsed);
        }
      } catch (_) {}
    }

    int? readInt(Object? value) {
      if (value is int) return value;
      if (value is num) return value.toInt();
      if (value is String) return int.tryParse(value);
      return null;
    }

    final createdMs =
        readInt(map['created_at']) ?? DateTime.now().millisecondsSinceEpoch;
    final completedMs = readInt(map['completed_at']);

    return ActivityRecord(
      id: (map['id'] ?? '').toString(),
      type: RecordType.fromName(map['type']?.toString()),
      status: RecordStatus.fromName(map['status']?.toString()),
      title: (map['title'] ?? '').toString(),
      sourceUrl: map['source_url'] as String?,
      sourcePath: map['source_path'] as String?,
      outputPath: map['output_path'] as String?,
      thumbnail: map['thumbnail'] as String?,
      platform: map['platform'] as String?,
      sourceSizeBytes: readInt(map['source_size_bytes']),
      outputSizeBytes: readInt(map['output_size_bytes']),
      durationMs: readInt(map['duration_ms']),
      errorMessage: map['error_message'] as String?,
      meta: decodedMeta,
      createdAt: DateTime.fromMillisecondsSinceEpoch(createdMs),
      completedAt: completedMs != null
          ? DateTime.fromMillisecondsSinceEpoch(completedMs)
          : null,
    );
  }
}
