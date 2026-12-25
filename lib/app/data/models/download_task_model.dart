import '../../core/i18n/app_strings.dart';

enum DownloadStatus {
  pending,
  downloading,
  paused,
  completed,
  failed,
  canceled,
}

class DownloadTaskModel {
  final String id;
  final String videoId;
  final String title;
  final String url;
  final String? sourceUrl;
  final String? thumbnail;
  final String? platform;
  final String? quality;
  final String? format;
  final String? savePath;
  final String? requestUrl;
  final Map<String, dynamic>? requestBody;
  final int totalBytes;
  final int downloadedBytes;
  final DownloadStatus status;
  final String? errorMessage;
  final DateTime createdAt;
  final DateTime? updatedAt;
  final DateTime? completedAt;

  DownloadTaskModel({
    required this.id,
    required this.videoId,
    required this.title,
    required this.url,
    this.sourceUrl,
    this.thumbnail,
    this.platform,
    this.quality,
    this.format,
    this.savePath,
    this.requestUrl,
    this.requestBody,
    this.totalBytes = 0,
    this.downloadedBytes = 0,
    this.status = DownloadStatus.pending,
    this.errorMessage,
    required this.createdAt,
    this.updatedAt,
    this.completedAt,
  });

  factory DownloadTaskModel.fromJson(Map<String, dynamic> json) {
    return DownloadTaskModel(
      id: json['id'],
      videoId: json['video_id'],
      title: json['title'],
      url: json['url'],
      sourceUrl: json['source_url'],
      thumbnail: json['thumbnail'],
      platform: json['platform'],
      quality: json['quality'],
      format: json['format'],
      savePath: json['save_path'],
      requestUrl: json['request_url'],
      requestBody: json['request_body'] is Map
          ? Map<String, dynamic>.from(json['request_body'] as Map)
          : null,
      totalBytes: json['total_bytes'] ?? 0,
      downloadedBytes: json['downloaded_bytes'] ?? 0,
      status: DownloadStatus.values.firstWhere(
        (e) => e.toString() == 'DownloadStatus.${json['status']}',
        orElse: () => DownloadStatus.pending,
      ),
      errorMessage: json['error_message'],
      createdAt: DateTime.parse(json['created_at']),
      updatedAt: json['updated_at'] != null
          ? DateTime.parse(json['updated_at'])
          : null,
      completedAt: json['completed_at'] != null
          ? DateTime.parse(json['completed_at'])
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'video_id': videoId,
      'title': title,
      'url': url,
      if (sourceUrl != null) 'source_url': sourceUrl,
      'thumbnail': thumbnail,
      'platform': platform,
      'quality': quality,
      'format': format,
      'save_path': savePath,
      if (requestUrl != null) 'request_url': requestUrl,
      if (requestBody != null) 'request_body': requestBody,
      'total_bytes': totalBytes,
      'downloaded_bytes': downloadedBytes,
      'status': status.toString().split('.').last,
      'error_message': errorMessage,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt?.toIso8601String(),
      'completed_at': completedAt?.toIso8601String(),
    };
  }

  DownloadTaskModel copyWith({
    String? id,
    String? videoId,
    String? title,
    String? url,
    String? thumbnail,
    String? platform,
    String? quality,
    String? format,
    String? savePath,
    String? requestUrl,
    Map<String, dynamic>? requestBody,
    int? totalBytes,
    int? downloadedBytes,
    DownloadStatus? status,
    String? errorMessage,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? completedAt,
  }) {
    return DownloadTaskModel(
      id: id ?? this.id,
      videoId: videoId ?? this.videoId,
      title: title ?? this.title,
      url: url ?? this.url,
      sourceUrl: sourceUrl,
      thumbnail: thumbnail ?? this.thumbnail,
      platform: platform ?? this.platform,
      quality: quality ?? this.quality,
      format: format ?? this.format,
      savePath: savePath ?? this.savePath,
      requestUrl: requestUrl ?? this.requestUrl,
      requestBody: requestBody ?? this.requestBody,
      totalBytes: totalBytes ?? this.totalBytes,
      downloadedBytes: downloadedBytes ?? this.downloadedBytes,
      status: status ?? this.status,
      errorMessage:
          errorMessage ??
          (status == null || status == DownloadStatus.failed
              ? this.errorMessage
              : null),
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      completedAt: completedAt ?? this.completedAt,
    );
  }

  double get progress {
    if (status == DownloadStatus.completed) return 1;
    if (totalBytes <= 0) return 0;
    return (downloadedBytes / totalBytes).clamp(0.0, 0.99);
  }

  String get progressText {
    if (totalBytes <= 0 && status != DownloadStatus.completed) return '';
    return '${(progress * 100).toStringAsFixed(1)}%';
  }

  String get formattedTotalBytes {
    if (totalBytes < 1024) {
      return '$totalBytes B';
    } else if (totalBytes < 1024 * 1024) {
      return '${(totalBytes / 1024).toStringAsFixed(2)} KB';
    } else if (totalBytes < 1024 * 1024 * 1024) {
      return '${(totalBytes / (1024 * 1024)).toStringAsFixed(2)} MB';
    } else {
      return '${(totalBytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
    }
  }

  String get formattedDownloadedBytes {
    if (downloadedBytes < 1024) {
      return '$downloadedBytes B';
    } else if (downloadedBytes < 1024 * 1024) {
      return '${(downloadedBytes / 1024).toStringAsFixed(2)} KB';
    } else if (downloadedBytes < 1024 * 1024 * 1024) {
      return '${(downloadedBytes / (1024 * 1024)).toStringAsFixed(2)} MB';
    } else {
      return '${(downloadedBytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
    }
  }

  String get statusText {
    switch (status) {
      case DownloadStatus.pending:
        return AppStrings.tr('status_pending');
      case DownloadStatus.downloading:
        return AppStrings.tr('status_downloading');
      case DownloadStatus.paused:
        return AppStrings.tr('status_paused');
      case DownloadStatus.completed:
        return AppStrings.tr('status_completed');
      case DownloadStatus.failed:
        return AppStrings.tr('download_failed');
      case DownloadStatus.canceled:
        return AppStrings.tr('status_canceled');
    }
  }
}
