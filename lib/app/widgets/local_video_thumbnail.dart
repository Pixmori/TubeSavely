import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// 本地视频缩略图组件（通过 FFmpeg 截取首帧并缓存，失败或音频文件自动回退 Logo）
class LocalVideoThumbnail extends StatefulWidget {
  final String filePath;
  final double width;
  final double height;
  final BorderRadius? borderRadius;
  final Color? placeholderBgColor;

  const LocalVideoThumbnail({
    super.key,
    required this.filePath,
    this.width = 130,
    this.height = 94,
    this.borderRadius,
    this.placeholderBgColor,
  });

  @override
  State<LocalVideoThumbnail> createState() => _LocalVideoThumbnailState();
}

class _LocalVideoThumbnailState extends State<LocalVideoThumbnail> {
  static const int _maxCacheEntries = 200;
  static const int _maxConcurrentJobs = 2;

  static final LinkedHashMap<String, Future<String?>> _cacheFutures =
      LinkedHashMap<String, Future<String?>>();
  static final Queue<Completer<void>> _waitQueue = Queue<Completer<void>>();
  static int _activeJobs = 0;

  late Future<String?> _thumbFuture;

  @override
  void initState() {
    super.initState();
    _thumbFuture = _getOrGenerateThumbnail(widget.filePath);
  }

  @override
  void didUpdateWidget(covariant LocalVideoThumbnail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.filePath != widget.filePath) {
      _thumbFuture = _getOrGenerateThumbnail(widget.filePath);
    }
  }

  static Future<T> _withConcurrencyLimit<T>(Future<T> Function() action) async {
    if (_activeJobs >= _maxConcurrentJobs) {
      final completer = Completer<void>();
      _waitQueue.add(completer);
      await completer.future;
    }
    _activeJobs++;
    try {
      return await action();
    } finally {
      _activeJobs--;
      if (_waitQueue.isNotEmpty) {
        _waitQueue.removeFirst().complete();
      }
    }
  }

  static Future<String?> _getOrGenerateThumbnail(String sourcePath) async {
    final ext = p.extension(sourcePath).toLowerCase();
    const audioExts = {'.mp3', '.aac', '.wav', '.flac', '.m4a', '.ogg', '.opus'};
    if (audioExts.contains(ext)) return null;

    final srcFile = File(sourcePath);
    final stat = await srcFile.stat();
    if (stat.type != FileSystemEntityType.file) return null;

    final cacheKey =
        '$sourcePath|${stat.size}|${stat.modified.millisecondsSinceEpoch}';
    final existing = _cacheFutures[cacheKey];
    if (existing != null) {
      return existing;
    }

    if (_cacheFutures.length >= _maxCacheEntries) {
      _cacheFutures.remove(_cacheFutures.keys.first);
    }

    final future = _generateThumbnail(sourcePath, cacheKey);
    _cacheFutures[cacheKey] = future;

    final result = await future;
    if (result == null) {
      _cacheFutures.remove(cacheKey);
    }
    return result;
  }

  static Future<String?> _generateThumbnail(
    String sourcePath,
    String cacheKey,
  ) async {
    try {
      final tempDir = await getTemporaryDirectory();
      final thumbsDir = Directory(p.join(tempDir.path, 'tubesavely_thumbs'));
      if (!await thumbsDir.exists()) {
        await thumbsDir.create(recursive: true);
      }

      final hash = md5.convert(utf8.encode(cacheKey)).toString();
      final thumbPath = p.join(thumbsDir.path, '$hash.jpg');
      final thumbFile = File(thumbPath);
      if (await thumbFile.exists() && await thumbFile.length() > 0) {
        return thumbPath;
      }

      return await _withConcurrencyLimit(() async {
        if (await thumbFile.exists() && await thumbFile.length() > 0) {
          return thumbPath;
        }
        await FFmpegKit.executeWithArguments([
          '-y',
          '-ss',
          '1',
          '-i',
          sourcePath,
          '-vframes',
          '1',
          '-vf',
          'scale=320:-1',
          thumbPath,
        ]);
        if (!await thumbFile.exists() || await thumbFile.length() == 0) {
          await FFmpegKit.executeWithArguments([
            '-y',
            '-ss',
            '0',
            '-i',
            sourcePath,
            '-vframes',
            '1',
            '-vf',
            'scale=320:-1',
            thumbPath,
          ]);
        }

        if (await thumbFile.exists() && await thumbFile.length() > 0) {
          return thumbPath;
        }
        return null;
      });
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final bg = widget.placeholderBgColor ??
        Theme.of(context).primaryColor.withValues(alpha: 0.08);

    Widget content = FutureBuilder<String?>(
      future: _thumbFuture,
      builder: (context, snapshot) {
        final path = snapshot.data;
        if (path != null) {
          return Image.file(
            File(path),
            width: widget.width,
            height: widget.height,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => _fallback(bg),
          );
        }
        return _fallback(bg);
      },
    );

    if (widget.borderRadius != null) {
      content = ClipRRect(borderRadius: widget.borderRadius!, child: content);
    }
    return content;
  }

  Widget _fallback(Color bg) {
    return Container(
      width: widget.width,
      height: widget.height,
      color: bg,
      child: Center(
        child: Image.asset(
          'assets/images/ic_logo.png',
          width: 48,
          height: 48,
          fit: BoxFit.contain,
        ),
      ),
    );
  }
}
