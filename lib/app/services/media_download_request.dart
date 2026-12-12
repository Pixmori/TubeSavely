import '../data/models/video_model.dart';
import '../utils/constants.dart';

class MediaDownloadRequest {
  final String url;
  final Map<String, String> headers;
  final Map<String, dynamic>? body;
  String get method => body == null ? 'GET' : 'POST';

  const MediaDownloadRequest(this.url, this.headers, this.body);

  static bool _isYouTube(VideoModel video) {
    final lowerUrl = video.url.toLowerCase();
    final lowerPlatform = (video.platform ?? '').toLowerCase();
    return lowerPlatform == 'youtube' ||
        lowerUrl.contains('youtube.com/') ||
        lowerUrl.contains('youtu.be/');
  }

  static bool _requiresServerRelay(VideoModel video, VideoFormat? selected) {
    if (selected == null || (selected.formatId ?? '').isEmpty) return false;
    if (_isYouTube(video)) return true;
    final lowerMediaUrl = selected.url.toLowerCase();
    if (lowerMediaUrl.contains('.m3u8') ||
        lowerMediaUrl.contains('.mpd') ||
        lowerMediaUrl.contains('hls_playlist')) {
      return true;
    }
    if ((selected.acodec ?? '').toLowerCase() == 'none') {
      return true;
    }
    return false;
  }

  static String? _normalizeQuality(String? quality) {
    final normalized = quality?.trim().toLowerCase();
    if (normalized == null || normalized.isEmpty) return null;
    if (normalized == '8k') return '4320p';
    if (normalized == '4k') return '2160p';
    if (normalized == '2k') return '1440p';
    return normalized;
  }

  /// 构建下载请求：常规直链走源站 GET；YouTube / HLS / 纯视频流走服务端 /api/v1/videos/download 中转与音视频合并。
  factory MediaDownloadRequest.forVideo(VideoModel video, String? token,
      {String? quality, String? format, bool includeAudio = true}) {
    final normalizedFormat = format?.toLowerCase();
    var candidates = video.formats
        .where((entry) =>
            entry.url.isNotEmpty &&
            (normalizedFormat == null ||
                entry.label.toLowerCase() == normalizedFormat))
        .toList();
    if (candidates.isEmpty && normalizedFormat != null) {
      candidates =
          video.formats.where((entry) => entry.url.isNotEmpty).toList();
    }
    VideoFormat? selected;
    if (candidates.isNotEmpty) {
      selected = candidates.first;
      final normalizedQuality = _normalizeQuality(quality);
      for (final candidate in candidates) {
        final height = candidate.height ?? 0;
        final width = candidate.width ?? 0;
        final size = width > 0 && height > width ? width : height;
        if (normalizedQuality != null && normalizedQuality == '${size}p') {
          selected = candidate;
          break;
        }
      }
    }

    if (_requiresServerRelay(video, selected)) {
      return MediaDownloadRequest(
        '${Constants.API_BASE_URL}/api/v1/videos/download',
        {
          'Content-Type': 'application/json',
          'Accept': '*/*',
          if (token != null && token.isNotEmpty)
            'Authorization': 'Bearer $token',
        },
        {
          'url': video.url,
          'format_id': selected!.formatId!,
          'include_audio': includeAudio,
        },
      );
    }

    final direct = selected?.url ??
        (video.qualities.isNotEmpty ? video.qualities.first.url : video.url);
    final source = Uri.tryParse(video.url);
    return MediaDownloadRequest(
        direct,
        {
          'User-Agent':
              'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36',
          if (source != null && source.host.isNotEmpty)
            'Referer': '${source.scheme}://${source.host}/',
        },
        null);
  }
}
