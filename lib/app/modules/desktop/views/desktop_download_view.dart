import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import '../../../core/i18n/locale_provider.dart';
import '../../../core/providers/app_services_providers.dart';
import '../../../data/models/activity_record_model.dart';
import '../../../data/models/video_model.dart';
import '../../../data/providers/storage_provider.dart';
import '../../../data/repositories/video_repository.dart';
import '../../../services/media_download_request.dart';
import '../../../services/record_service.dart';
import '../../../services/video_thumbnail_service.dart';
import '../../../utils/logger.dart';
import '../../../utils/system_proxy.dart';
import '../../../utils/utils.dart';
import '../widgets/desktop_dropdown.dart';
import 'package:tubesavely/app/core/i18n/app_strings.dart';

class DesktopDownloadItem {
  final VideoModel video;
  String selectedQuality;
  String selectedFormat;
  double progress;
  String statusText;
  bool isDownloading;
  bool isFailed;
  String? localPath;
  String? localThumbnailPath;
  int totalBytes;
  int downloadedBytes;
  bool isExactTotal;

  DesktopDownloadItem({
    required this.video,
    String? selectedQuality,
    String? selectedFormat,
    this.progress = 0.0,
    this.statusText = '',
    this.isDownloading = false,
    this.isFailed = false,
    this.localPath,
    this.localThumbnailPath,
    this.totalBytes = 0,
    this.downloadedBytes = 0,
    this.isExactTotal = false,
  })  : selectedQuality = selectedQuality ??
            (video.qualities.isNotEmpty
                ? video.qualities.first.label
                : 'Original'),
        selectedFormat = selectedFormat ??
            (video.formats.isNotEmpty
                ? video.formats.first.label.toUpperCase()
                : 'MP4');

  String get downloadFileName {
    final title = video.title.trim().replaceFirst(
      RegExp(r'\.(mp4|m4v|mov|mkv|webm|avi|flv|m3u8|mp3|m4a|aac|wav|flac|ogg|ts)$',
          caseSensitive: false),
      '',
    );
    final ext = selectedFormat.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    final safeExt = ext.isEmpty ? 'mp4' : ext;
    return '${_sanitizeFileName(title)}_${_sanitizeFileName(selectedQuality)}.$safeExt';
  }

  static String _sanitizeFileName(String name) {
    String clean = name
        .replaceAll(RegExp(r'[\\/:*?"<>|\r\n\t]+'), '_')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (clean.length > 80) {
      clean = clean.substring(0, 80).trim();
    }
    return clean.isEmpty
        ? 'Video_${DateTime.now().millisecondsSinceEpoch}'
        : clean;
  }

  List<String> get availableQualities {
    final labels = video.qualities
        .map((q) => q.label.trim())
        .where((l) => l.isNotEmpty)
        .toSet()
        .toList();
    return labels.isNotEmpty ? labels : const ['Original'];
  }

  bool get _isYouTube {
    final lowerUrl = video.url.toLowerCase();
    return (video.platform ?? '').toLowerCase() == 'youtube' ||
        lowerUrl.contains('youtube.com/') ||
        lowerUrl.contains('youtu.be/');
  }

  List<String> get availableFormats {
    final labels = video.formats
        .map((f) {
          // YouTube audio tracks are delivered as MP3 by the server.
          if (_isYouTube && (f.vcodec ?? '').toLowerCase() == 'none') {
            return 'MP3';
          }
          return f.label.trim().toUpperCase();
        })
        .where((l) => l.isNotEmpty)
        .toSet()
        .toList();
    return labels.isNotEmpty ? labels : const ['MP4'];
  }

  static String _normalizeQualityLabel(String quality) {
    final normalized = quality.trim().toLowerCase();
    if (normalized == '8k') return '4320p';
    if (normalized == '4k') return '2160p';
    if (normalized == '2k') return '1440p';
    return normalized;
  }

  static int _formatEstimatedBytes(VideoFormat format, int? duration) {
    if (format.fileSize != null && format.fileSize! > 0) {
      return format.fileSize!;
    }
    if ((format.tbr ?? 0) > 0 && (duration ?? 0) > 0) {
      return (duration! * format.tbr! * 1000 / 8).round();
    }
    return 0;
  }

  VideoFormat? get matchedFormat {
    if (video.formats.isEmpty) return null;
    final normFormat = selectedFormat.toLowerCase();
    if (const {'mp3', 'm4a', 'opus', 'aac', 'ogg'}.contains(normFormat)) {
      return MediaDownloadRequest.bestAudioFormat(video);
    }
    var candidates = video.formats
        .where((f) =>
            f.url.isNotEmpty &&
            f.label.toLowerCase() == normFormat &&
            (f.vcodec ?? '').toLowerCase() != 'none')
        .toList();
    if (candidates.isEmpty) {
      candidates = video.formats
          .where((f) => f.url.isNotEmpty && f.label.toLowerCase() == normFormat)
          .toList();
    }
    if (candidates.isEmpty) {
      candidates = video.formats
          .where((f) => f.url.isNotEmpty && (f.vcodec ?? '').toLowerCase() != 'none')
          .toList();
    }
    if (candidates.isEmpty) {
      candidates = video.formats.where((f) => f.url.isNotEmpty).toList();
    }
    if (candidates.isEmpty) return null;
    final normQuality = _normalizeQualityLabel(selectedQuality);
    final exactMatches = <VideoFormat>[];
    for (final c in candidates) {
      final h = c.height ?? 0;
      final w = c.width ?? 0;
      final size = w > 0 && h > w ? w : h;
      if (size > 0 && normQuality == '${size}p') {
        exactMatches.add(c);
      }
    }
    if (exactMatches.isNotEmpty) {
      exactMatches.sort((a, b) =>
          _formatEstimatedBytes(b, video.duration)
              .compareTo(_formatEstimatedBytes(a, video.duration)));
      return exactMatches.first;
    }
    return candidates.first;
  }

  /// 计算当前所选分辨率/格式的预估字节数（用于卡片展示并随下拉切换实时更新）
  int estimatedBytes({bool includeAudio = true}) {
    final matched = matchedFormat;
    final isYouTubeAudio =
        _isYouTube && (matched?.vcodec ?? '').toLowerCase() == 'none';
    if (isYouTubeAudio && (video.duration ?? 0) > 0) {
      return video.duration! * 192 * 1000 ~/ 8;
    }
    if (matched != null) {
      var bytes = _formatEstimatedBytes(matched, video.duration);
      final isVideoOnly = (matched.vcodec ?? '').toLowerCase() != 'none' &&
          (matched.acodec ?? '').toLowerCase() == 'none';
      if (bytes > 0 && includeAudio && isVideoOnly) {
        final audio = MediaDownloadRequest.bestAudioFormat(video);
        if (audio != null) {
          bytes += _formatEstimatedBytes(audio, video.duration);
        }
      }
      if (bytes > 0) return bytes;
    }
    if ((video.duration ?? 0) > 0 && video.qualities.isNotEmpty) {
      final normQuality = _normalizeQualityLabel(selectedQuality);
      for (final q in video.qualities) {
        if (_normalizeQualityLabel(q.label) == normQuality && q.bitrate > 0) {
          return (video.duration! * q.bitrate / 8).round();
        }
      }
    }
    return 0;
  }

  /// 当前应展示的文件大小字节数（下载中或已完成优先采用真实/响应头总大小）
  int displayBytes({bool includeAudio = true}) {
    if ((isDownloading || (!isFailed && progress >= 1.0)) && totalBytes > 0) {
      return totalBytes;
    }
    return estimatedBytes(includeAudio: includeAudio);
  }
}

/// 用于外部（如记录弹窗）触发桌面端下载页解析链接的轻量控制器
class DesktopDownloadController {
  Future<bool> Function(String url)? _onParseUrl;

  Future<bool> parseUrl(String url) async {
    final handler = _onParseUrl;
    if (handler == null) return false;
    return handler(url);
  }
}

/// 桌面端专属下载主页面（完全兼容原生桌面端布局）
class DesktopDownloadView extends ConsumerStatefulWidget {
  const DesktopDownloadView({super.key, this.controller});

  final DesktopDownloadController? controller;

  @override
  ConsumerState<DesktopDownloadView> createState() =>
      _DesktopDownloadViewState();
}

class _DesktopDownloadViewState extends ConsumerState<DesktopDownloadView>
    with AutomaticKeepAliveClientMixin {
  late final StorageProvider _storage = ref.read(storageProvider);
  late final VideoRepository _videoRepository =
      ref.read(videoRepositoryProvider);
  late final RecordService _recordService = ref.read(recordServiceProvider);

  final List<DesktopDownloadItem> _items = [];
  final Set<DesktopDownloadItem> _extractingThumbs = {};
  final TextEditingController _urlController = TextEditingController();
  bool _isParsing = false;
  bool _isStartingDownload = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    widget.controller?._onParseUrl = _handleExternalParseUrl;
  }

  @override
  void didUpdateWidget(covariant DesktopDownloadView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      if (oldWidget.controller?._onParseUrl == _handleExternalParseUrl) {
        oldWidget.controller?._onParseUrl = null;
      }
      widget.controller?._onParseUrl = _handleExternalParseUrl;
    }
  }

  Future<bool> _handleExternalParseUrl(String url) async {
    if (_isParsing) return false;
    return _parseAndAddUrl(url);
  }

  @override
  void dispose() {
    if (widget.controller?._onParseUrl == _handleExternalParseUrl) {
      widget.controller?._onParseUrl = null;
    }
    _urlController.dispose();
    super.dispose();
  }

  Future<void> _pasteAndParseLink() async {
    final clipboardData = await Clipboard.getData(Clipboard.kTextPlain);
    final text = clipboardData?.text?.trim() ?? '';
    await _parseAndAddUrl(text);
  }

  Future<void> _submitInputUrl() async {
    final text = _urlController.text.trim();
    if (text.isEmpty || _isParsing) return;
    final added = await _parseAndAddUrl(text, autoStart: true);
    if (added && mounted) {
      _urlController.clear();
    }
  }

  Future<bool> _parseAndAddUrl(String rawText, {bool autoStart = false}) async {
    try {
      final text = rawText.trim();

      if (text.isEmpty) {
        Utils.showSnackbar(AppStrings.tr('tips'), AppStrings.tr('toast_link_empty'));
        return false;
      }

      String url = text;
      final urlReg = RegExp(r'https?://[^\s\u4e00-\u9fa5]+');
      final match = urlReg.firstMatch(text);
      if (match != null) {
        url = match.group(0)!;
      } else if (!text.startsWith('http://') && !text.startsWith('https://')) {
        Utils.showSnackbar(AppStrings.tr('tips'), AppStrings.tr('toast_link_invalid'));
        return false;
      }

      if (_items.any((item) => item.video.url == url)) {
        Utils.showSnackbar(AppStrings.tr('tips'), AppStrings.tr('toast_link_exists'));
        return false;
      }

      setState(() {
        _isParsing = true;
        _isStartingDownload = autoStart;
      });

      // 优先调用 VideoRepository 进行解析（本地解析器优先，后端 API 回退）
      final video = await _videoRepository.parseVideo(url);

      late final DesktopDownloadItem addedItem;
      if (video != null) {
        addedItem = DesktopDownloadItem(
          video: video,
          selectedQuality:
              _storage.resolvePreferredQuality(video, fallback: 'Original'),
          selectedFormat: _storage
              .resolvePreferredFormat(video, fallback: 'MP4')
              .toUpperCase(),
          statusText: '0%',
        );
      } else {
        // 本地降级：直接以 URL 作为单任务加入列表
        final rawTitle = url.split('?').first.split('/').last.trim();
        final fallbackTitle = rawTitle.isNotEmpty
            ? rawTitle
            : 'Video_${DateTime.now().millisecondsSinceEpoch}';
        addedItem = DesktopDownloadItem(
          video: VideoModel(
            id: DateTime.now().millisecondsSinceEpoch.toString(),
            title: fallbackTitle,
            url: url,
          ),
          statusText: '0%',
        );
      }
      if (mounted) {
        setState(() {
          _items.add(addedItem);
        });
        unawaited(_extractThumbnailIfNeeded(addedItem));
        if (autoStart) {
          unawaited(_startDownload(addedItem));
        }
      }
      return true;
    } catch (e) {
      Logger.e('Error parsing link: $e');
      final msg = e is StateError ? e.message.toString() : AppStrings.tr('toast_link_invalid');
      Utils.showSnackbar(AppStrings.tr('error'), msg, isError: true);
      return false;
    } finally {
      if (mounted) {
        setState(() {
          _isParsing = false;
          _isStartingDownload = false;
        });
      }
    }
  }

  /// 为无封面的直链视频（含 .mp4 / .m3u8 等）通过 FFmpeg 异步抽取首帧作为缩略图
  Future<void> _extractThumbnailIfNeeded(
    DesktopDownloadItem item, {
    String? sourcePath,
  }) async {
    if ((item.video.thumbnail ?? '').isNotEmpty) return;
    if ((item.localThumbnailPath ?? '').isNotEmpty) return;
    if (_extractingThumbs.contains(item)) return;

    final hasLocalSource =
        sourcePath != null && sourcePath.isNotEmpty && await File(sourcePath).exists();
    final input = hasLocalSource ? sourcePath : item.video.url.trim();
    if (input.isEmpty || !VideoThumbnailService.isDirectVideoUrl(input)) {
      return;
    }

    _extractingThumbs.add(item);
    try {
      final thumbPath = await VideoThumbnailService.extractThumbnail(input);
      if (thumbPath != null && mounted) {
        setState(() {
          item.localThumbnailPath = thumbPath;
        });
      }
    } finally {
      _extractingThumbs.remove(item);
    }
  }

  String _formatSpeed(double bytesPerSec) {
    if (bytesPerSec >= 1024 * 1024) {
      return '${(bytesPerSec / (1024 * 1024)).toStringAsFixed(1)} MB/s';
    }
    if (bytesPerSec >= 1024) {
      return '${(bytesPerSec / 1024).toStringAsFixed(0)} KB/s';
    }
    return '${bytesPerSec.toStringAsFixed(0)} B/s';
  }

  String _formatFileSize(int bytes) {
    if (bytes <= 0) return '';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  Future<void> _downloadViaHttp(
      String downloadUrl, String targetPath, DesktopDownloadItem item,
      {MediaDownloadRequest? mediaRequest}) async {
    final client = http.Client();
    IOSink? sink;
    try {
      final resolvedUrl =
          downloadUrl.isNotEmpty ? downloadUrl : (mediaRequest?.url ?? '');
      final request =
          http.Request(mediaRequest?.method ?? 'GET', Uri.parse(resolvedUrl));
      request.headers['User-Agent'] =
          'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36';
      if (mediaRequest != null) {
        request.headers.addAll(mediaRequest.headers);
        if (mediaRequest.body != null)
          request.body = jsonEncode(mediaRequest.body);
      }
      var response = await client
          .send(request)
          .timeout(Duration(seconds: mediaRequest?.method == 'POST' ? 180 : 45));

      if (response.statusCode == 403 && (mediaRequest?.method ?? 'GET') == 'GET') {
        try {
          await response.stream.drain<void>();
        } catch (_) {}
        final cleanRequest = http.Request('GET', Uri.parse(resolvedUrl));
        cleanRequest.headers['User-Agent'] = 'TubeSavely/1.2.0';
        response = await client
            .send(cleanRequest)
            .timeout(const Duration(seconds: 45));
      }

      if (response.statusCode >= 400) {
        var message = 'HTTP ${response.statusCode}';
        try {
          final body = jsonDecode(await response.stream.bytesToString());
          if (body is Map)
            message = (body['msg'] ?? body['detail'] ?? message).toString();
        } catch (_) {}
        throw StateError(message);
      }

      final contentType = response.headers['content-type'] ?? '';
      if (contentType.contains('json')) {
        String message = AppStrings.tr('dl_failed_retry');
        try {
          final body = jsonDecode(await response.stream.bytesToString());
          if (body is Map) {
            message = (body['msg'] ?? body['detail'] ?? message).toString();
          }
        } catch (_) {}
        throw StateError(message);
      }
      if (contentType.contains('text/')) {
        throw StateError(AppStrings.tr('dl_html_content_error'));
      }

      final exactContentLength = response.contentLength ?? 0;
      final isExactTotal = exactContentLength > 0;
      var total = exactContentLength;
      if (!isExactTotal) {
        final serverEstimated = int.tryParse(
                response.headers['x-estimated-content-length'] ?? '') ??
            0;
        final localEstimated = mediaRequest?.estimatedBytes ?? 0;
        total = serverEstimated > localEstimated
            ? serverEstimated
            : localEstimated;
      }
      item.isExactTotal = isExactTotal;
      if (total > 0 && mounted && item.totalBytes != total) {
        setState(() {
          item.totalBytes = total;
        });
      }
      int received = 0;
      int lastReceived = 0;
      final file = File(targetPath);
      sink = file.openWrite();
      DateTime lastUpdate = DateTime.now();

      await for (final chunk in response.stream.timeout(
        const Duration(seconds: 60),
      )) {
        sink.add(chunk);
        received += chunk.length;
        final now = DateTime.now();
        final elapsedMs = now.difference(lastUpdate).inMilliseconds;
        if (elapsedMs >= 400) {
          final deltaBytes = received - lastReceived;
          final bytesPerSec =
              elapsedMs > 0 ? (deltaBytes * 1000 / elapsedMs) : 0.0;
          lastUpdate = now;
          lastReceived = received;
          final speedText = _formatSpeed(bytesPerSec);
          if (mounted) {
            setState(() {
              item.downloadedBytes = received;
              if (total > 0) {
                if (received > total) {
                  total = received;
                  item.totalBytes = received;
                }
                item.progress = (received / total).clamp(0.0, 0.99);
              }
              item.statusText = speedText;
            });
          }
        }
      }

      await sink.flush();
      await sink.close();
      sink = null;
      if (received == 0) throw StateError('The downloaded media file is empty');

      if (mounted) {
        setState(() {
          item.isDownloading = false;
          item.progress = 1.0;
          item.downloadedBytes = received;
          item.totalBytes = received;
          item.isExactTotal = true;
          item.statusText = _formatFileSize(received);
          item.localPath = targetPath;
        });
      }
    } catch (e) {
      // 先释放文件句柄再删除半成品（Windows 下未关闭句柄会导致删除失败）
      try {
        await sink?.close();
      } catch (_) {}
      sink = null;
      try {
        final f = File(targetPath);
        if (await f.exists()) await f.delete();
      } catch (_) {}
      rethrow;
    } finally {
      try {
        await sink?.close();
      } catch (_) {}
      client.close();
    }
  }

  Future<void> _startDownload(DesktopDownloadItem item) async {
    if (item.isDownloading) return;

    if (_storage.getDownloadPath().trim().isEmpty) {
      final base = await _storage.resolveBaseOutputDir();
      await _storage.setDownloadPath(base);
    }
    final saveDir = await _storage.resolveDownloadsDir();

    var fileName = item.downloadFileName;
    var safeExt = fileName.split('.').last;
    var targetPath = p.join(saveDir, fileName);
    Logger.i('Desktop download targetPath: $targetPath');

    setState(() {
      item.isDownloading = true;
      item.isFailed = false;
      item.progress = 0.0;
      item.totalBytes = 0;
      item.downloadedBytes = 0;
      item.isExactTotal = false;
      item.statusText = AppStrings.tr('downloading');
      item.localPath = targetPath;
    });

    final token = await _storage.getUserToken();
    final mediaRequest = MediaDownloadRequest.forVideo(
      item.video,
      token,
      quality: item.selectedQuality,
      format: item.selectedFormat,
      includeAudio: _storage.getMergeAudio(),
    );
    // Filename extension must match what is actually delivered
    // (YouTube audio arrives as MP3 whatever track was selected).
    if (mediaRequest.outputExtension != safeExt) {
      safeExt = mediaRequest.outputExtension;
      fileName = '${fileName.substring(0, fileName.length - fileName.split('.').last.length)}$safeExt';
      targetPath = p.join(saveDir, fileName);
    }

    final stopwatch = Stopwatch()..start();
    var didRecode = false;

    try {
      String downloadUrl = mediaRequest.url;
      if ((downloadUrl.isEmpty || downloadUrl.contains('youtube.com/watch')) &&
          item.video.qualities.isNotEmpty &&
          item.video.qualities.first.url.startsWith('http') &&
          !item.video.qualities.first.url.contains('youtube.com/watch')) {
        downloadUrl = item.video.qualities.first.url;
      }

      if (downloadUrl.isEmpty || !downloadUrl.startsWith('http')) {
        throw StateError(AppStrings.tr('dl_no_valid_url'));
      }

      if (mediaRequest.method == 'GET' &&
          downloadUrl.toLowerCase().contains('.m3u8')) {
        await SystemProxy.refresh();
        final proxyArgs = <String>[
          if (SystemProxy.httpProxyUrl != null) ...[
            '-http_proxy',
            SystemProxy.httpProxyUrl!,
          ],
        ];
        final shouldTranscode = _storage.getAutoRecode();
        var hlsSuccess = false;

        if (!shouldTranscode) {
          final copyArgs = <String>[
            '-y',
            ...proxyArgs,
            '-i',
            downloadUrl,
            '-c',
            'copy',
            if (safeExt == 'mp4') ...['-bsf:a', 'aac_adtstoasc', '-movflags', '+faststart'],
            targetPath,
          ];
          final session = await FFmpegKit.executeWithArguments(copyArgs);
          final rc = await session.getReturnCode();
          hlsSuccess = ReturnCode.isSuccess(rc) &&
              await File(targetPath).exists() &&
              await File(targetPath).length() > 0;
        }

        // 若直接封装失败（如非 H.264/AAC 编码）或开启了自动转码兼容，则转码为标准 MP4 (H.264 + AAC)
        if (!hlsSuccess) {
          didRecode = true;
          final transcodeArgs = <String>[
            '-y',
            ...proxyArgs,
            '-i',
            downloadUrl,
            '-c:v',
            'libx264',
            '-preset',
            'fast',
            '-c:a',
            'aac',
            if (safeExt == 'mp4') ...['-movflags', '+faststart'],
            targetPath,
          ];
          final session = await FFmpegKit.executeWithArguments(transcodeArgs);
          final rc = await session.getReturnCode();
          hlsSuccess = ReturnCode.isSuccess(rc) &&
              await File(targetPath).exists() &&
              await File(targetPath).length() > 0;
        }

        if (!hlsSuccess) {
          throw StateError(AppStrings.tr('dl_hls_failed'));
        }
        final savedBytes = await File(targetPath).length();
        if (mounted) {
          setState(() {
            item.isDownloading = false;
            item.progress = 1.0;
            item.totalBytes = savedBytes;
            item.downloadedBytes = savedBytes;
            item.isExactTotal = true;
            item.statusText = _formatFileSize(savedBytes);
            item.localPath = targetPath;
          });
          unawaited(_extractThumbnailIfNeeded(item, sourcePath: targetPath));
        }
        stopwatch.stop();
        unawaited(
          _recordService
              .recordDownload(
                title: item.video.title,
                sourceUrl: item.video.url,
                outputPath: targetPath,
                thumbnail: item.video.thumbnail,
                platform: item.video.platform,
                quality: item.selectedQuality,
                format: safeExt.toUpperCase(),
                fileSizeBytes: savedBytes,
                status: RecordStatus.success,
                videoId: item.video.id,
                durationMs: stopwatch.elapsedMilliseconds,
              )
              .then<void>((_) {}, onError: (Object err, StackTrace _) {
                Logger.w('Failed to record desktop HLS download: $err');
              }),
        );
        return;
      }

      await _downloadViaHttp(downloadUrl, targetPath, item,
          mediaRequest: mediaRequest);
      unawaited(_extractThumbnailIfNeeded(item, sourcePath: targetPath));

      if (_storage.getAutoRecode() &&
          const {'mp4', 'mkv', 'mov'}.contains(safeExt)) {
        didRecode = true;
        await _autoRecodeIfNeeded(targetPath, safeExt, item);
      }

      int finalBytes = item.totalBytes;
      try {
        final f = File(targetPath);
        if (await f.exists()) {
          finalBytes = await f.length();
        }
      } catch (_) {}
      stopwatch.stop();
      unawaited(
        _recordService
            .recordDownload(
              title: item.video.title,
              sourceUrl: item.video.url,
              outputPath: targetPath,
              thumbnail: item.video.thumbnail,
              platform: item.video.platform,
              quality: item.selectedQuality,
              format: safeExt.toUpperCase(),
              fileSizeBytes: finalBytes,
              status: RecordStatus.success,
              videoId: item.video.id,
              durationMs: stopwatch.elapsedMilliseconds,
              recoded: didRecode,
            )
            .then<void>((_) {}, onError: (Object err, StackTrace _) {
              Logger.w('Failed to record desktop download: $err');
            }),
      );
    } catch (e) {
      Logger.e('Error downloading video: $e');
      stopwatch.stop();
      if (mounted) {
        setState(() {
          item.isDownloading = false;
          item.isFailed = true;
          item.statusText = AppStrings.tr('status_failed');
        });
      }
      final msg = e is StateError ? e.message.toString() : AppStrings.tr('dl_failed_retry');
      unawaited(
        _recordService
            .recordDownload(
              title: item.video.title,
              sourceUrl: item.video.url,
              outputPath: targetPath,
              thumbnail: item.video.thumbnail,
              platform: item.video.platform,
              quality: item.selectedQuality,
              format: safeExt.toUpperCase(),
              status: RecordStatus.failed,
              errorMessage: msg,
              videoId: item.video.id,
              durationMs: stopwatch.elapsedMilliseconds,
            )
            .then<void>((_) {}, onError: (Object err, StackTrace _) {
              Logger.w('Failed to record desktop download failure: $err');
            }),
      );
      Utils.showSnackbar(AppStrings.tr('error'), msg, isError: true);
    }
  }

  Future<void> _autoRecodeIfNeeded(
      String targetPath, String ext, DesktopDownloadItem item) async {
    final file = File(targetPath);
    if (!await file.exists()) return;
    if (mounted) {
      setState(() {
        item.isDownloading = true;
        item.statusText = AppStrings.tr('dl_recoding');
      });
    }
    final tmpPath = '${targetPath}_recode.$ext';
    try {
      final session = await FFmpegKit.executeWithArguments([
        '-y',
        '-i',
        targetPath,
        '-c:v',
        'libx264',
        '-preset',
        'fast',
        '-c:a',
        'aac',
        tmpPath,
      ]);
      final rc = await session.getReturnCode();
      final tmpFile = File(tmpPath);
      if (ReturnCode.isSuccess(rc) &&
          await tmpFile.exists() &&
          await tmpFile.length() > 0) {
        await file.delete();
        await tmpFile.rename(targetPath);
      } else if (await tmpFile.exists()) {
        await tmpFile.delete();
      }
    } catch (e) {
      Logger.w('Auto recode skipped due to error: $e');
      try {
        final tmpFile = File(tmpPath);
        if (await tmpFile.exists()) await tmpFile.delete();
      } catch (_) {}
    } finally {
      int savedBytes = 0;
      try {
        if (await file.exists()) savedBytes = await file.length();
      } catch (_) {}
      if (mounted) {
        setState(() {
          item.isDownloading = false;
          if (savedBytes > 0) {
            item.totalBytes = savedBytes;
            item.downloadedBytes = savedBytes;
            item.isExactTotal = true;
          }
          item.statusText = _formatFileSize(savedBytes);
        });
      }
    }
  }

  void _downloadAll() {
    for (final item in _items) {
      if (!item.isDownloading && item.progress < 1.0) {
        _startDownload(item);
      }
    }
  }

  Future<void> _openFileDirectory(String? filePath) async {
    final trimmedFile = filePath?.trim() ?? '';
    if (trimmedFile.isNotEmpty && await File(trimmedFile).exists()) {
      if (Platform.isMacOS) {
        await Process.run('open', ['-R', trimmedFile]);
        return;
      }
      if (Platform.isWindows) {
        final winPath = trimmedFile.replaceAll('/', '\\');
        await Process.run('explorer.exe', ['/select,', winPath]);
        return;
      }
    }
    final dir = await _storage.resolveDownloadsDir();
    if (Platform.isMacOS) {
      await Process.run('open', [dir]);
    } else if (Platform.isWindows) {
      await Process.run('explorer.exe', [dir.replaceAll('/', '\\')]);
    } else if (Platform.isLinux) {
      await Process.run('xdg-open', [dir]);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    ref.watch(localeProvider);
    final theme = Theme.of(context);
    final primaryColor = theme.primaryColor;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        children: [
          // 顶部操作栏（粘贴链接 / 立即下载）
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  side: BorderSide(color: primaryColor, width: 0.8),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(50)),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                ),
                onPressed: _isParsing ? null : _pasteAndParseLink,
                child: (_isParsing && !_isStartingDownload)
                    ? SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: primaryColor),
                      )
                    : Text(
                        AppStrings.tr('parse_link'),
                        style: TextStyle(
                            color: primaryColor,
                            fontSize: 13,
                            fontWeight: FontWeight.w500),
                      ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_items.any((item) =>
                      !item.isDownloading &&
                      (item.progress >= 1.0 || item.isFailed)))
                    Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: TextButton.icon(
                        onPressed: () {
                          setState(() {
                            _items.removeWhere((item) =>
                                !item.isDownloading &&
                                (item.progress >= 1.0 || item.isFailed));
                          });
                        },
                        icon: Icon(
                          Icons.clear_all,
                          size: 16,
                          color: theme.colorScheme.onSurface.withOpacity(0.55),
                        ),
                        label: Text(
                          AppStrings.tr('clear_completed'),
                          style: TextStyle(
                            fontSize: 12,
                            color: theme.colorScheme.onSurface.withOpacity(0.65),
                          ),
                        ),
                      ),
                    ),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: primaryColor, width: 0.8),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(50)),
                      padding:
                          const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                    ),
                    onPressed: _downloadAll,
                    child: Text(
                      AppStrings.tr('download_now'),
                      style: TextStyle(
                          color: primaryColor,
                          fontSize: 13,
                          fontWeight: FontWeight.w500),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),

          // 主内容展示大框（细灰边框，圆角 8）
          Expanded(
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                    color: theme.dividerColor.withOpacity(0.4), width: 0.8),
              ),
              child: _items.isEmpty
                  ? _buildEmptyState(theme, primaryColor)
                  : ListView.builder(
                      padding: const EdgeInsets.all(12),
                      itemCount: _items.length,
                      itemBuilder: (context, index) {
                        final item = _items[index];
                        return _buildDownloadItemCard(item,
                            key:
                                ValueKey('${item.video.url}_${item.video.id}'));
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(ThemeData theme, Color primaryColor) {
    const platforms = [
      'YouTube',
      'TikTok',
      'Bilibili',
      'Instagram',
      'X (Twitter)',
      'Facebook',
      'Vimeo',
    ];
    final isDark = theme.brightness == Brightness.dark;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: 44,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: ValueListenableBuilder<TextEditingValue>(
                        valueListenable: _urlController,
                        builder: (context, value, _) {
                          return TextField(
                            controller: _urlController,
                            enabled: !_isParsing,
                            textInputAction: TextInputAction.done,
                            textAlignVertical: TextAlignVertical.center,
                            onSubmitted: (_) => _submitInputUrl(),
                            style: TextStyle(
                              fontSize: 13.5,
                              color: theme.colorScheme.onSurface,
                            ),
                            decoration: InputDecoration(
                              isDense: true,
                              constraints: const BoxConstraints(
                                  minHeight: 44, maxHeight: 44),
                              hintText: AppStrings.tr('ws_enter_or_paste_url'),
                              hintStyle: TextStyle(
                                fontSize: 13,
                                color: theme.colorScheme.onSurface
                                    .withValues(alpha: 0.42),
                              ),
                              prefixIcon: Icon(
                                Icons.link_rounded,
                                size: 18,
                                color: theme.colorScheme.onSurface
                                    .withValues(alpha: 0.45),
                              ),
                              prefixIconConstraints: const BoxConstraints(
                                  minWidth: 42, minHeight: 44),
                              suffixIcon: value.text.isNotEmpty && !_isParsing
                                  ? IconButton(
                                      padding: EdgeInsets.zero,
                                      icon: Icon(
                                        Icons.close_rounded,
                                        size: 16,
                                        color: theme.colorScheme.onSurface
                                            .withValues(alpha: 0.45),
                                      ),
                                      onPressed: _urlController.clear,
                                    )
                                  : null,
                              suffixIconConstraints: const BoxConstraints(
                                  minWidth: 38, minHeight: 44),
                              filled: true,
                              fillColor: isDark
                                  ? theme.cardColor
                                  : theme.colorScheme.surfaceContainerLowest,
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 16, vertical: 11),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(50),
                                borderSide: BorderSide(
                                  color:
                                      theme.dividerColor.withValues(alpha: 0.5),
                                ),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(50),
                                borderSide: BorderSide(
                                  color:
                                      theme.dividerColor.withValues(alpha: 0.5),
                                ),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(50),
                                borderSide: BorderSide(
                                  color: primaryColor,
                                  width: 1.2,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    ValueListenableBuilder<TextEditingValue>(
                      valueListenable: _urlController,
                      builder: (context, value, _) {
                        final canStart =
                            value.text.trim().isNotEmpty && !_isParsing;
                        return ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: primaryColor,
                            foregroundColor: Colors.white,
                            disabledBackgroundColor:
                                primaryColor.withValues(alpha: 0.28),
                            disabledForegroundColor:
                                Colors.white.withValues(alpha: 0.72),
                            elevation: 0,
                            minimumSize: const Size(0, 44),
                            maximumSize: const Size(double.infinity, 44),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(50)),
                            padding:
                                const EdgeInsets.symmetric(horizontal: 22),
                          ),
                          onPressed: canStart ? _submitInputUrl : null,
                          icon: _isStartingDownload
                              ? const SizedBox(
                                  width: 15,
                                  height: 15,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.download_rounded, size: 17),
                          label: Text(
                            AppStrings.tr('start_download'),
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: platforms
                    .map(
                      (p) => Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.onSurface
                              .withValues(alpha: isDark ? 0.07 : 0.045),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: theme.dividerColor.withValues(alpha: 0.35),
                            width: 0.7,
                          ),
                        ),
                        child: Text(
                          p,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: theme.colorScheme.onSurface
                                .withValues(alpha: 0.65),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 10),
              Text(
                AppStrings.tr('dl_supported_platforms_desc'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.45),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOptionDropdown({
    required String value,
    required List<String> options,
    required bool enabled,
    required ValueChanged<String> onChanged,
  }) {
    final theme = Theme.of(context);
    final current = options.contains(value) ? value : options.first;

    return DesktopDropdown<String>(
      value: current,
      compact: true,
      enabled: enabled,
      accentColor: theme.primaryColor,
      minMenuWidth: 100,
      items: options
          .map((opt) => DesktopDropdownItem<String>(value: opt, label: opt))
          .toList(),
      onChanged: onChanged,
    );
  }

  Widget _buildDownloadItemCard(DesktopDownloadItem item, {Key? key}) {
    final theme = Theme.of(context);
    final primaryColor = theme.primaryColor;
    final String sizeText;
    if (item.isDownloading) {
      if (item.totalBytes > 0) {
        final dl = _formatFileSize(item.downloadedBytes);
        final tot = _formatFileSize(item.totalBytes);
        sizeText = dl.isNotEmpty ? '$dl / $tot' : tot;
      } else if (item.downloadedBytes > 0) {
        sizeText = _formatFileSize(item.downloadedBytes);
      } else {
        final est = item.displayBytes(includeAudio: _storage.getMergeAudio());
        sizeText = est > 0 ? _formatFileSize(est) : '';
      }
    } else {
      final bytes = item.displayBytes(includeAudio: _storage.getMergeAudio());
      sizeText = bytes > 0 ? _formatFileSize(bytes) : '';
    }

    return Container(
      key: key,
      margin: const EdgeInsets.only(bottom: 12),
      height: 104,
      padding: const EdgeInsets.fromLTRB(10, 10, 4, 10),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(8),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 左侧缩略图（与右侧标题、进度条上下对齐）
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(
              width: 134,
              height: 84,
              child: item.video.thumbnail != null &&
                      item.video.thumbnail!.isNotEmpty
                  ? CachedNetworkImage(
                      imageUrl: item.video.thumbnail!,
                      fit: BoxFit.cover,
                      placeholder: (context, url) => Container(
                        color: theme.dividerColor.withOpacity(0.1),
                        child: Center(
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: primaryColor),
                        ),
                      ),
                      errorWidget: (context, url, err) => Image.asset(
                        'assets/images/ic_logo.png',
                        fit: BoxFit.contain,
                      ),
                    )
                  : item.localThumbnailPath != null &&
                          item.localThumbnailPath!.isNotEmpty
                      ? Image.file(
                          File(item.localThumbnailPath!),
                          fit: BoxFit.cover,
                          errorBuilder: (context, err, stack) => Container(
                            color: primaryColor.withOpacity(0.08),
                            child: Center(
                              child: Image.asset(
                                'assets/images/ic_logo.png',
                                width: 48,
                                height: 48,
                              ),
                            ),
                          ),
                        )
                      : Container(
                          color: primaryColor.withOpacity(0.08),
                          child: Center(
                            child: Image.asset(
                              'assets/images/ic_logo.png',
                              width: 48,
                              height: 48,
                            ),
                          ),
                        ),
            ),
          ),
          const SizedBox(width: 14),

          // 中间信息与进度条
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                  SizedBox(
                    height: 36,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        item.video.title.isNotEmpty
                            ? item.video.title
                            : 'video.mp4',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.25,
                          fontWeight: FontWeight.bold,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      _buildOptionDropdown(
                        value: item.selectedQuality,
                        options: item.availableQualities,
                        enabled: !item.isDownloading,
                        onChanged: (val) {
                          setState(() {
                            item.selectedQuality = val;
                            item.totalBytes = 0;
                            item.downloadedBytes = 0;
                            item.isExactTotal = false;
                            if (item.progress >= 1.0 || item.isFailed) {
                              item.progress = 0.0;
                              item.isFailed = false;
                              item.statusText = '';
                            }
                          });
                        },
                      ),
                      const SizedBox(width: 8),
                      _buildOptionDropdown(
                        value: item.selectedFormat,
                        options: item.availableFormats,
                        enabled: !item.isDownloading,
                        onChanged: (val) {
                          setState(() {
                            item.selectedFormat = val;
                            item.totalBytes = 0;
                            item.downloadedBytes = 0;
                            item.isExactTotal = false;
                            if (item.progress >= 1.0 || item.isFailed) {
                              item.progress = 0.0;
                              item.isFailed = false;
                              item.statusText = '';
                            }
                          });
                        },
                      ),
                      if (!item.isDownloading &&
                          !item.isFailed &&
                          item.progress >= 1.0) ...[
                        if (sizeText.isNotEmpty || item.statusText.isNotEmpty) ...[
                          const SizedBox(width: 10),
                          Flexible(
                            child: Text(
                              sizeText.isNotEmpty ? sizeText : item.statusText,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Colors.green.shade600,
                              ),
                            ),
                          ),
                        ],
                      ] else ...[
                        if (sizeText.isNotEmpty) ...[
                          const SizedBox(width: 10),
                          Text(
                            sizeText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: theme.colorScheme.onSurface
                                  .withValues(alpha: 0.68),
                            ),
                          ),
                        ],
                        if ((item.isDownloading || item.isFailed) &&
                            item.statusText.isNotEmpty) ...[
                          const SizedBox(width: 10),
                          Flexible(
                            child: Text(
                              item.statusText,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: item.isFailed
                                    ? Colors.red.shade600
                                    : primaryColor,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ],
                  ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: (!item.isDownloading &&
                                    !item.isFailed &&
                                    item.progress >= 1.0)
                                ? 1.0
                                : ((item.isDownloading && item.progress == 0.0)
                                    ? null
                                    : item.progress),
                            minHeight: 2.5,
                            backgroundColor: primaryColor.withOpacity(0.15),
                            valueColor: AlwaysStoppedAnimation<Color>(
                              item.isFailed
                                  ? Colors.red
                                  : ((!item.isDownloading &&
                                          item.progress >= 1.0)
                                      ? Colors.green
                                      : primaryColor),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 2),
                        child: Text(
                          (!item.isDownloading &&
                                  !item.isFailed &&
                                  item.progress >= 1.0)
                              ? '100%'
                              : '${(item.progress * 100).floor().clamp(0, 99)}%',
                          textHeightBehavior: const TextHeightBehavior(
                            applyHeightToFirstAscent: false,
                            applyHeightToLastDescent: false,
                          ),
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.0,
                            fontFeatures: const [FontFeature.tabularFigures()],
                            color: theme.colorScheme.onSurface.withOpacity(0.6),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
          ),
          const SizedBox(width: 8),

          // 右侧操作按钮组
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                iconSize: 24,
                splashRadius: 22,
                tooltip: item.isDownloading
                    ? AppStrings.tr('downloading')
                    : (item.isFailed
                        ? AppStrings.tr('retry')
                        : (item.progress >= 1.0
                            ? AppStrings.tr('completed')
                            : AppStrings.tr('download'))),
                icon: item.isDownloading
                    ? SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: primaryColor,
                        ),
                      )
                    : Icon(
                        (!item.isFailed && item.progress >= 1.0)
                            ? Icons.check_circle_outline
                            : (item.isFailed
                                ? Icons.replay
                                : Icons.file_download_outlined),
                        color: (!item.isFailed && item.progress >= 1.0)
                            ? Colors.green.shade600
                            : (item.isFailed
                                ? Colors.red.shade600
                                : primaryColor),
                      ),
                onPressed: () => _startDownload(item),
              ),
              IconButton(
                iconSize: 24,
                splashRadius: 22,
                tooltip: AppStrings.tr('open_folder_tooltip'),
                icon: Icon(
                  Icons.folder_open,
                  color: theme.colorScheme.onSurface.withOpacity(0.65),
                ),
                onPressed: () => _openFileDirectory(item.localPath),
              ),
              IconButton(
                iconSize: 24,
                splashRadius: 22,
                tooltip: AppStrings.tr('delete'),
                icon: Icon(
                  Icons.delete_outline,
                  color: theme.colorScheme.onSurface.withOpacity(0.65),
                ),
                onPressed: () {
                  setState(() {
                    _items.remove(item);
                  });
                },
              ),
              const SizedBox(width: 8),
            ],
          ),
        ],
      ),
    );
  }
}
