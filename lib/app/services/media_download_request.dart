import '../data/models/video_model.dart';
import '../utils/constants.dart';

class MediaDownloadRequest {
  final String url;
  final Map<String, String> headers;
  final Map<String, dynamic>? body;

  /// The format actually selected for download (after audio-track
  /// resolution), or null when downloading a direct quality URL.
  final VideoFormat? selectedFormat;

  /// Extension of the file the server/source will actually deliver.
  /// YouTube audio-only downloads are transcoded to MP3 by the server,
  /// whatever container the source track used (m4a/webm/opus).
  final String outputExtension;

  /// Best-known output size in bytes (0 when unknown). For YouTube audio
  /// this is the MP3 size estimate (duration x 192kbps), not the source
  /// track size.
  final int estimatedBytes;

  String get method => body == null ? 'GET' : 'POST';
  bool get isAudioOnly => (selectedFormat?.vcodec ?? '').toLowerCase() == 'none';

  const MediaDownloadRequest(this.url, this.headers, this.body,
      {this.selectedFormat,
      this.outputExtension = 'mp4',
      this.estimatedBytes = 0});

  static bool _isYouTube(VideoModel video) {
    final lowerUrl = video.url.toLowerCase();
    final lowerPlatform = (video.platform ?? '').toLowerCase();
    return lowerPlatform == 'youtube' ||
        lowerUrl.contains('youtube.com/') ||
        lowerUrl.contains('youtu.be/');
  }

  /// Platforms whose CDN URLs are signed/referer-bound and commonly 403 or
  /// throttle when fetched directly from the app; route them through the
  /// server relay like the web client does.
  static bool _isRelayPlatform(VideoModel video) {
    final lowerUrl = video.url.toLowerCase();
    final lowerPlatform = (video.platform ?? '').toLowerCase();
    return _isYouTube(video) ||
        lowerPlatform.contains('xiaohongshu') ||
        lowerPlatform.contains('rednote') ||
        lowerPlatform.contains('bilibili') ||
        lowerPlatform.contains('kuaishou') ||
        lowerUrl.contains('xiaohongshu.com/') ||
        lowerUrl.contains('xhslink.com/') ||
        lowerUrl.contains('rednote.com/') ||
        lowerUrl.contains('bilibili.com/') ||
        lowerUrl.contains('b23.tv/') ||
        lowerUrl.contains('kuaishou.com/');
  }

  static bool _requiresServerRelay(VideoModel video, VideoFormat? selected) {
    if (selected == null || (selected.formatId ?? '').isEmpty) return false;
    if (_isRelayPlatform(video)) return true;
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

  static bool _isAudioFormat(VideoFormat format) =>
      (format.vcodec ?? '').toLowerCase() == 'none' &&
      (format.acodec ?? '').toLowerCase() != 'none';

  /// Highest-bitrate audio track, or null when the parse has none.
  static VideoFormat? bestAudioFormat(VideoModel video) {
    final audios = video.formats
        .where((entry) => entry.url.isNotEmpty && _isAudioFormat(entry))
        .toList()
      ..sort((a, b) => (b.tbr ?? 0).compareTo(a.tbr ?? 0));
    return audios.isEmpty ? null : audios.first;
  }

  static const _audioExtensions = {'mp3', 'm4a', 'webm', 'opus', 'aac', 'ogg'};

  /// 构建下载请求：常规直链走源站 GET；YouTube / 小红书 / B站 / 快手 / HLS / 纯视频流走服务端 /api/v1/videos/download 中转与音视频合并。
  /// 选择音频格式（mp3/m4a/webm 等）时选最高码率音轨，YouTube 音频由服务端转码为 MP3。
  factory MediaDownloadRequest.forVideo(VideoModel video, String? token,
      {String? quality, String? format, bool includeAudio = true}) {
    final normalizedFormat = format?.toLowerCase();
    final wantsAudio =
        normalizedFormat != null && _audioExtensions.contains(normalizedFormat);

    VideoFormat? selected;
    if (wantsAudio) {
      // Prefer the best audio track overall; the requested container is
      // only a hint because YouTube audio is transcoded to MP3 anyway.
      selected = bestAudioFormat(video);
    }
    if (selected == null) {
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
    }

    final isYouTubeAudio =
        _isYouTube(video) && selected != null && _isAudioFormat(selected);
    final outputExtension = isYouTubeAudio
        ? 'mp3'
        : (selected?.label.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '') ??
            '');
    final estimatedBytes = isYouTubeAudio && (video.duration ?? 0) > 0
        ? video.duration! * 192 * 1000 ~/ 8
        : (selected?.fileSize ?? 0);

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
        selectedFormat: selected,
        outputExtension: outputExtension.isEmpty ? 'mp4' : outputExtension,
        estimatedBytes: estimatedBytes,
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
        null,
        selectedFormat: selected,
        outputExtension: outputExtension.isEmpty ? 'mp4' : outputExtension,
        estimatedBytes: estimatedBytes);
  }
}
