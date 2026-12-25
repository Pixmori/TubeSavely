import '../core/i18n/app_strings.dart';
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
  bool get isDirectHls => body == null && isHlsUrl(url);
  bool get isAudioOnly =>
      (selectedFormat?.vcodec ?? '').toLowerCase() == 'none';

  static bool isHlsUrl(String url) =>
      Uri.tryParse(url)?.path.toLowerCase().endsWith('.m3u8') ?? false;

  const MediaDownloadRequest(
    this.url,
    this.headers,
    this.body, {
    this.selectedFormat,
    this.outputExtension = 'mp4',
    this.estimatedBytes = 0,
  });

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
  static VideoFormat? bestAudioFormat(VideoModel video, {String? format}) {
    final audios =
        video.formats
            .where(
              (entry) =>
                  entry.url.isNotEmpty &&
                  _isAudioFormat(entry) &&
                  (format == null || entry.label.toLowerCase() == format),
            )
            .toList()
          ..sort((a, b) => (b.tbr ?? 0).compareTo(a.tbr ?? 0));
    return audios.isEmpty ? null : audios.first;
  }

  static const _audioExtensions = {
    'mp3',
    'm4a',
    'opus',
    'aac',
    'ogg',
    'wav',
    'flac',
    'wma',
  };

  static int _formatEstimatedBytes(VideoFormat format, int? duration) {
    if (format.fileSize != null && format.fileSize! > 0) {
      return format.fileSize!;
    }
    if ((format.tbr ?? 0) > 0 && (duration ?? 0) > 0) {
      return (duration! * format.tbr! * 1000 / 8).round();
    }
    return 0;
  }

  static String directOutputFormat(String url) {
    if (isHlsUrl(url)) return 'mp4';
    final extension = Uri.tryParse(url)?.path.split('.').last.toLowerCase();
    if (_audioExtensions.contains(extension) ||
        const {
          'mp4',
          'mov',
          'webm',
          'mkv',
          'm4v',
          'avi',
          'flv',
          'ts',
        }.contains(extension)) {
      return extension!;
    }
    return 'mp4';
  }

  static List<String> availableFormats(VideoModel video) {
    final formats = video.formats
        .where((item) => item.url.isNotEmpty)
        .map((item) => outputFormatFor(video, item))
        .where((format) => format.isNotEmpty)
        .toSet();
    if (formats.isNotEmpty) return formats.toList();
    final urls = video.qualities
        .map((quality) => quality.url)
        .where((url) => url.isNotEmpty);
    return (urls.isEmpty ? [video.url] : urls)
        .map(directOutputFormat)
        .toSet()
        .toList();
  }

  static String outputFormatFor(VideoModel video, VideoFormat format) {
    if (_isYouTube(video) &&
        _isAudioFormat(format) &&
        _requiresServerRelay(video, format)) {
      return 'mp3';
    }
    return isHlsUrl(format.url) && !_requiresServerRelay(video, format)
        ? 'mp4'
        : format.label.trim().toLowerCase();
  }

  static List<VideoQuality> qualitiesFor(VideoModel video, String format) {
    final container = format.toLowerCase();
    if (!video.formats.any((entry) => entry.url.isNotEmpty)) {
      return video.qualities
          .where(
            (q) => q.url.isNotEmpty && directOutputFormat(q.url) == container,
          )
          .toList();
    }
    final streams = video.formats
        .where(
          (entry) =>
              entry.url.isNotEmpty &&
              outputFormatFor(video, entry) == container,
        )
        .toList();
    final labels = streams
        .map((entry) => _qualityLabel(video, entry))
        .nonNulls
        .toSet();
    if (labels.isEmpty) return video.qualities;
    final choices = video.qualities
        .where((q) => labels.contains(_normalizeQuality(q.label)))
        .toList();
    if (choices.isNotEmpty) return choices;
    return [
      for (final entry in streams)
        if ((entry.height ?? 0) > 0)
          VideoQuality(
            label: _qualityLabel(video, entry)!,
            height: entry.height!,
            width: entry.width ?? 0,
            bitrate: ((entry.tbr ?? 0) * 1000).round(),
            url: entry.url,
          ),
    ];
  }

  static String? _qualityLabel(VideoModel video, VideoFormat candidate) {
    final height = candidate.height ?? 0;
    final width = candidate.width ?? 0;
    final size = width > 0 && height > width ? width : height;
    if (size > 0) return '${size}p';
    return _normalizeQuality(
      video.qualities
          .where((entry) => entry.url == candidate.url)
          .firstOrNull
          ?.label,
    );
  }

  static VideoFormat? _selectFormat(
    VideoModel video, {
    String? quality,
    String? format,
  }) {
    final normalizedFormat = format?.toLowerCase();
    final wantsAudio =
        normalizedFormat != null && _audioExtensions.contains(normalizedFormat);

    final candidates = video.formats.where((entry) {
      if (entry.url.isEmpty) return false;
      final label = outputFormatFor(video, entry);
      final audio =
          _isAudioFormat(entry) ||
          ((entry.vcodec ?? '').isEmpty && _audioExtensions.contains(label));
      if (wantsAudio) {
        return audio && label == normalizedFormat;
      }
      return !audio && (normalizedFormat == null || label == normalizedFormat);
    }).toList();
    if (candidates.isEmpty) {
      return normalizedFormat == null && quality == null
          ? bestAudioFormat(video)
          : null;
    }
    if (wantsAudio) {
      candidates.sort((a, b) => (b.tbr ?? 0).compareTo(a.tbr ?? 0));
      return candidates.first;
    }

    final normalizedQuality = _normalizeQuality(quality);
    if (normalizedQuality != null && normalizedQuality.endsWith('p')) {
      var hasKnownResolution = false;
      final exactMatches = <VideoFormat>[];
      for (final candidate in candidates) {
        final declaredQuality = _qualityLabel(video, candidate);
        if (declaredQuality != null) hasKnownResolution = true;
        if (normalizedQuality == declaredQuality) {
          exactMatches.add(candidate);
        }
      }
      if (exactMatches.isNotEmpty) {
        exactMatches.sort(
          (a, b) => _formatEstimatedBytes(
            b,
            video.duration,
          ).compareTo(_formatEstimatedBytes(a, video.duration)),
        );
        return exactMatches.first;
      }
      if (hasKnownResolution) return null;
    }
    return candidates.first;
  }

  static int _estimateBytesForSelection(
    VideoModel video,
    VideoFormat? selected, {
    String? quality,
    bool includeAudio = true,
  }) {
    final isYouTubeAudio =
        _isYouTube(video) &&
        selected != null &&
        _isAudioFormat(selected) &&
        _requiresServerRelay(video, selected);
    if (isYouTubeAudio && (video.duration ?? 0) > 0) {
      return video.duration! * 192 * 1000 ~/ 8;
    }
    if (selected != null) {
      var bytes = _formatEstimatedBytes(selected, video.duration);
      final isVideoOnly =
          (selected.vcodec ?? '').toLowerCase() != 'none' &&
          (selected.acodec ?? '').toLowerCase() == 'none';
      if (bytes > 0 && includeAudio && isVideoOnly) {
        final audio = bestAudioFormat(video);
        if (audio != null) {
          bytes += _formatEstimatedBytes(audio, video.duration);
        }
      }
      if (bytes > 0) return bytes;
    }
    if ((video.duration ?? 0) > 0 && video.qualities.isNotEmpty) {
      final normalizedQuality = _normalizeQuality(quality);
      for (final q in video.qualities) {
        if (normalizedQuality != null &&
            _normalizeQuality(q.label) == normalizedQuality &&
            q.bitrate > 0) {
          return (video.duration! * q.bitrate / 8).round();
        }
      }
    }
    return 0;
  }

  /// 预估所选清晰度/格式的下载文件大小（字节，未知时返回 0）。
  static int estimateBytes(
    VideoModel video, {
    String? quality,
    String? format,
    bool includeAudio = true,
  }) {
    final selected = _selectFormat(video, quality: quality, format: format);
    if (selected == null && video.formats.any((entry) => entry.url.isNotEmpty))
      return 0;
    return _estimateBytesForSelection(
      video,
      selected,
      quality: quality,
      includeAudio: includeAudio,
    );
  }

  /// 构建下载请求：常规直链走源站 GET；YouTube / 小红书 / B站 / 快手 / HLS / 纯视频流走服务端 /api/v1/videos/download 中转与音视频合并。
  /// 选择音频格式（mp3/m4a/opus 等）时选最高码率音轨，YouTube 音频由服务端转码为 MP3。
  factory MediaDownloadRequest.forVideo(
    VideoModel video,
    String? token, {
    String? quality,
    String? format,
    bool includeAudio = true,
  }) {
    final selected = _selectFormat(video, quality: quality, format: format);
    if (selected == null &&
        video.formats.any((entry) => entry.url.isNotEmpty)) {
      throw StateError(AppStrings.tr('dl_unavailable_selection'));
    }
    final outputExtension = selected == null
        ? ''
        : outputFormatFor(video, selected).replaceAll(RegExp(r'[^a-z0-9]'), '');
    final estimatedBytes = _estimateBytesForSelection(
      video,
      selected,
      quality: quality,
      includeAudio: includeAudio,
    );

    if (_requiresServerRelay(video, selected)) {
      final normalizedQuality = _normalizeQuality(quality);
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
          if (normalizedQuality != null && normalizedQuality.isNotEmpty)
            'quality': normalizedQuality,
        },
        selectedFormat: selected,
        outputExtension: outputExtension.isEmpty ? 'mp4' : outputExtension,
        estimatedBytes: estimatedBytes,
      );
    }

    final choices = video.qualities.where(
      (entry) =>
          entry.url.isNotEmpty &&
          (format == null ||
              directOutputFormat(entry.url) == format.toLowerCase()),
    );
    final normalizedQuality = _normalizeQuality(quality);
    final exact = choices
        .where((entry) => _normalizeQuality(entry.label) == normalizedQuality)
        .firstOrNull;
    if (selected == null &&
        video.qualities.any(
          (entry) => _normalizeQuality(entry.label)?.endsWith('p') == true,
        ) &&
        exact == null &&
        normalizedQuality != null &&
        normalizedQuality.endsWith('p')) {
      throw StateError(AppStrings.tr('dl_unavailable_selection'));
    }
    final direct =
        selected?.url ?? exact?.url ?? choices.firstOrNull?.url ?? video.url;
    final extension = outputExtension.isEmpty
        ? directOutputFormat(direct)
        : outputExtension;
    if (format != null && format.toLowerCase() != extension) {
      throw StateError(AppStrings.tr('dl_unavailable_selection'));
    }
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
      outputExtension: extension,
      estimatedBytes: estimatedBytes,
    );
  }
}
