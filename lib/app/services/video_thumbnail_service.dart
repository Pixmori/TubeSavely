import 'dart:io';

import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:path/path.dart' as p;

import '../utils/logger.dart';
import '../utils/system_proxy.dart';

/// 全端通用的视频直链/本地文件首帧封面抽取服务（支持 Android / iOS / Windows / macOS / Linux）
class VideoThumbnailService {
  static final Map<String, Future<String?>> _inFlight = {};

  static const Set<String> _directVideoExts = {
    'mp4',
    'mov',
    'm4v',
    'webm',
    'm3u8',
    'flv',
    'mkv',
    'avi',
    'ts',
  };

  /// 判断是否为可直接用 FFmpeg 抽帧的视频直链或本地视频路径
  static bool isDirectVideoUrl(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return false;
    final path = Uri.tryParse(trimmed)?.path.toLowerCase() ?? trimmed.toLowerCase();
    final dotIdx = path.lastIndexOf('.');
    if (dotIdx < 0 || dotIdx >= path.length - 1) return false;
    return _directVideoExts.contains(path.substring(dotIdx + 1));
  }

  /// 判断缩略图字符串是否为本地文件路径（非 http/https）
  static bool isLocalPath(String? path) {
    if (path == null || path.trim().isEmpty) return false;
    final lower = path.trim().toLowerCase();
    return !lower.startsWith('http://') && !lower.startsWith('https://');
  }

  /// 为视频直链（含 .mp4 / .m3u8 等）或本地视频文件抽取单帧缩略图并缓存到临时目录
  static Future<String?> extractThumbnail(
    String input, {
    int width = 320,
  }) async {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return null;

    final cacheKey = '${trimmed}_$width';
    final existingFuture = _inFlight[cacheKey];
    if (existingFuture != null) return existingFuture;

    final thumbPath = p.join(
      Directory.systemTemp.path,
      'tubesavely_thumb_v2_${cacheKey.hashCode.abs()}.jpg',
    );
    final cachedFile = File(thumbPath);
    if (await cachedFile.exists() && await cachedFile.length() > 0) {
      return thumbPath;
    }

    final future = _runExtract(trimmed, thumbPath, width: width);
    _inFlight[cacheKey] = future;
    try {
      return await future;
    } finally {
      _inFlight.remove(cacheKey);
    }
  }

  static Future<String?> _runExtract(
    String input,
    String thumbPath, {
    required int width,
  }) async {
    try {
      final isHttp =
          input.startsWith('http://') || input.startsWith('https://');
      final isHls = input.toLowerCase().contains('.m3u8');
      if (isHttp) {
        await SystemProxy.refresh();
      }
      final proxyArgs = <String>[
        if (isHttp && SystemProxy.httpProxyUrl != null) ...[
          '-http_proxy',
          SystemProxy.httpProxyUrl!,
        ],
      ];

      Future<bool> attempt({String? seekSeconds, bool useThumbnailFilter = false}) async {
        final vf = useThumbnailFilter
            ? 'thumbnail=n=5,scale=$width:-1'
            : 'scale=$width:-1';
        final args = <String>[
          '-y',
          ...proxyArgs,
          if (seekSeconds != null) ...['-ss', seekSeconds],
          '-i',
          input,
          '-vframes',
          '1',
          '-vf',
          vf,
          '-q:v',
          '4',
          thumbPath,
        ];
        final session = await FFmpegKit.executeWithArguments(args);
        final rc = await session.getReturnCode();
        final outFile = File(thumbPath);
        return ReturnCode.isSuccess(rc) &&
            await outFile.exists() &&
            await outFile.length() > 0;
      }

      // 优先跳过片头黑帧：非 HLS 先尝试 2 秒处并从连续 5 帧中挑选代表帧；
      // 若视频过短或为 HLS 流，依次回退到 0.5 秒处 / 开头多帧筛选 / 第 1 帧。
      var ok = false;
      if (!isHls) {
        ok = await attempt(seekSeconds: '00:00:02', useThumbnailFilter: true);
        if (!ok) {
          ok = await attempt(seekSeconds: '00:00:00.5', useThumbnailFilter: true);
        }
      } else {
        ok = await attempt(useThumbnailFilter: true);
      }
      if (!ok) {
        ok = await attempt();
      }

      if (ok) return thumbPath;

      try {
        final outFile = File(thumbPath);
        if (await outFile.exists()) await outFile.delete();
      } catch (_) {}
      return null;
    } catch (e) {
      Logger.w('Failed to extract thumbnail for $input: $e');
      return null;
    }
  }
}
