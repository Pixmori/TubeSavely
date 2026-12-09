import '../data/models/video_model.dart';

class MediaDownloadRequest {
  final String url;
  final Map<String, String> headers;
  final Map<String, String>? body;
  String get method => body == null ? 'GET' : 'POST';

  const MediaDownloadRequest(this.url, this.headers, this.body);

  /// 统一构建直链 GET 请求：解析可在服务端兜底，但下载全程由客户端直接从源站拉取，不经服务端中转。
  factory MediaDownloadRequest.forVideo(VideoModel video, String? token,
      {String? quality, String? format}) {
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
      for (final candidate in candidates) {
        final height = candidate.height ?? 0;
        final width = candidate.width ?? 0;
        final size = width > 0 && height > width ? width : height;
        if (quality == '${size}p') {
          selected = candidate;
          break;
        }
      }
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
