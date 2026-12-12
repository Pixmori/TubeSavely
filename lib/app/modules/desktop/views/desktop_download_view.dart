import 'dart:convert';
import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import '../../../core/i18n/locale_provider.dart';
import '../../../core/providers/app_services_providers.dart';
import '../../../data/models/video_model.dart';
import '../../../data/providers/storage_provider.dart';
import '../../../data/repositories/video_repository.dart';
import '../../../services/media_download_request.dart';
import '../../../utils/logger.dart';
import '../../../utils/system_proxy.dart';
import '../../../utils/utils.dart';
import 'package:tubesavely/app/core/i18n/app_strings.dart';

class DesktopDownloadItem {
  final VideoModel video;
  String selectedQuality;
  String selectedFormat;
  double progress;
  String statusText;
  bool isDownloading;
  String? localPath;

  DesktopDownloadItem({
    required this.video,
    String? selectedQuality,
    String? selectedFormat,
    this.progress = 0.0,
    this.statusText = '',
    this.isDownloading = false,
    this.localPath,
  })  : selectedQuality = selectedQuality ??
            (video.qualities.isNotEmpty
                ? video.qualities.first.label
                : 'Original'),
        selectedFormat = selectedFormat ??
            (video.formats.isNotEmpty
                ? video.formats.first.label.toUpperCase()
                : 'MP4');

  List<String> get availableQualities {
    final labels = video.qualities
        .map((q) => q.label.trim())
        .where((l) => l.isNotEmpty)
        .toSet()
        .toList();
    return labels.isNotEmpty ? labels : const ['Original'];
  }

  List<String> get availableFormats {
    final labels = video.formats
        .map((f) => f.label.trim().toUpperCase())
        .where((l) => l.isNotEmpty)
        .toSet()
        .toList();
    return labels.isNotEmpty ? labels : const ['MP4'];
  }

  VideoFormat? get matchedFormat {
    if (video.formats.isEmpty) return null;
    final normFormat = selectedFormat.toLowerCase();
    var candidates = video.formats
        .where((f) => f.url.isNotEmpty && f.label.toLowerCase() == normFormat)
        .toList();
    if (candidates.isEmpty) {
      candidates = video.formats.where((f) => f.url.isNotEmpty).toList();
    }
    if (candidates.isEmpty) return null;
    final normQuality = selectedQuality.toLowerCase();
    for (final c in candidates) {
      final h = c.height ?? 0;
      final w = c.width ?? 0;
      final size = w > 0 && h > w ? w : h;
      if (normQuality == '${size}p') return c;
    }
    return candidates.first;
  }
}

/// 桌面端专属下载主页面（完全兼容原生桌面端布局）
class DesktopDownloadView extends ConsumerStatefulWidget {
  const DesktopDownloadView({super.key});

  @override
  ConsumerState<DesktopDownloadView> createState() =>
      _DesktopDownloadViewState();
}

class _DesktopDownloadViewState extends ConsumerState<DesktopDownloadView>
    with AutomaticKeepAliveClientMixin {
  late final StorageProvider _storage = ref.read(storageProvider);
  late final VideoRepository _videoRepository =
      ref.read(videoRepositoryProvider);

  final List<DesktopDownloadItem> _items = [];
  bool _isParsing = false;

  @override
  bool get wantKeepAlive => true;

  Future<void> _pasteAndParseLink() async {
    try {
      final clipboardData = await Clipboard.getData(Clipboard.kTextPlain);
      final text = clipboardData?.text?.trim() ?? '';

      if (text.isEmpty) {
        Utils.showSnackbar(AppStrings.tr('tips'), AppStrings.tr('toast_link_empty'));
        return;
      }

      String url = text;
      final urlReg = RegExp(r'https?://[^\s\u4e00-\u9fa5]+');
      final match = urlReg.firstMatch(text);
      if (match != null) {
        url = match.group(0)!;
      } else if (!text.startsWith('http://') && !text.startsWith('https://')) {
        Utils.showSnackbar(AppStrings.tr('tips'), AppStrings.tr('toast_link_invalid'));
        return;
      }

      if (_items.any((item) => item.video.url == url)) {
        Utils.showSnackbar(AppStrings.tr('tips'), AppStrings.tr('toast_link_exists'));
        return;
      }

      setState(() {
        _isParsing = true;
      });

      // 优先调用 VideoRepository 进行解析（本地解析器优先，后端 API 回退）
      final video = await _videoRepository.parseVideo(url).timeout(
            const Duration(seconds: 30),
            onTimeout: () => null,
          );

      if (video != null) {
        setState(() {
          _items.add(DesktopDownloadItem(
            video: video,
            selectedQuality:
                _storage.resolvePreferredQuality(video, fallback: 'Original'),
            selectedFormat: _storage
                .resolvePreferredFormat(video, fallback: 'MP4')
                .toUpperCase(),
            statusText: '0.0%',
          ));
        });
      } else {
        // 本地降级：直接以 URL 作为单任务加入列表
        final rawTitle = url.split('?').first.split('/').last.trim();
        final fallbackTitle = rawTitle.isNotEmpty
            ? rawTitle
            : 'Video_${DateTime.now().millisecondsSinceEpoch}';
        setState(() {
          _items.add(DesktopDownloadItem(
            video: VideoModel(
              id: DateTime.now().millisecondsSinceEpoch.toString(),
              title: fallbackTitle,
              url: url,
            ),
            statusText: '0.0%',
          ));
        });
      }
    } catch (e) {
      Logger.e('Error parsing link: $e');
      final msg = e is StateError ? e.message.toString() : AppStrings.tr('toast_link_invalid');
      Utils.showSnackbar(AppStrings.tr('error'), msg, isError: true);
    } finally {
      if (mounted) {
        setState(() {
          _isParsing = false;
        });
      }
    }
  }

  String _sanitizeFileName(String name) {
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
      final response = await client
          .send(request)
          .timeout(Duration(seconds: mediaRequest?.method == 'POST' ? 180 : 45));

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
        String message = '视频下载失败，请稍后重试。';
        try {
          final body = jsonDecode(await response.stream.bytesToString());
          if (body is Map) {
            message = (body['msg'] ?? body['detail'] ?? message).toString();
          }
        } catch (_) {}
        throw StateError(message);
      }
      if (contentType.contains('text/')) {
        throw StateError('视频链接返回了网页内容，请重新解析后重试');
      }

      final total = response.contentLength ?? 0;
      int received = 0;
      final file = File(targetPath);
      sink = file.openWrite();
      DateTime lastUpdate = DateTime.now();

      await for (final chunk in response.stream.timeout(
        const Duration(seconds: 60),
      )) {
        sink.add(chunk);
        received += chunk.length;
        final now = DateTime.now();
        if (now.difference(lastUpdate).inMilliseconds >= 250) {
          lastUpdate = now;
          if (mounted) {
            setState(() {
              if (total > 0) {
                item.progress = (received / total).clamp(0.0, 1.0);
                item.statusText = '${(item.progress * 100).toStringAsFixed(1)}%';
              } else {
                final mb = (received / (1024 * 1024)).toStringAsFixed(1);
                item.statusText = '$mb MB';
              }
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
          item.statusText = AppStrings.tr('status_complete');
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

    var saveDir = _storage.getDownloadPath().trim();
    if (saveDir.isEmpty) {
      final docs = await getApplicationDocumentsDirectory();
      saveDir = '${docs.path}${Platform.pathSeparator}downloads';
      await _storage.setDownloadPath(saveDir);
    }
    saveDir = saveDir.replaceAll(RegExp(r'[/\\]+$'), '');
    if (saveDir.endsWith(':')) {
      saveDir = '$saveDir${Platform.pathSeparator}';
    }
    final dir = Directory(saveDir);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }

    final cleanTitle = _sanitizeFileName(item.video.title);
    final ext = item.selectedFormat.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    final safeExt = ext.isNotEmpty ? ext : 'mp4';
    final qualityTag = _sanitizeFileName(item.selectedQuality);
    final separator = saveDir.endsWith(Platform.pathSeparator) ? '' : Platform.pathSeparator;
    final targetPath = '$saveDir$separator${cleanTitle}_$qualityTag.$safeExt';
    Logger.i('Desktop download targetPath: $targetPath');

    setState(() {
      item.isDownloading = true;
      item.progress = 0.0;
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

    try {
      String downloadUrl = mediaRequest.url;
      if ((downloadUrl.isEmpty || downloadUrl.contains('youtube.com/watch')) &&
          item.video.qualities.isNotEmpty &&
          item.video.qualities.first.url.startsWith('http') &&
          !item.video.qualities.first.url.contains('youtube.com/watch')) {
        downloadUrl = item.video.qualities.first.url;
      }

      if (downloadUrl.isEmpty || !downloadUrl.startsWith('http')) {
        throw StateError('未获取到有效的视频直链，请重新解析后重试');
      }

      if (mediaRequest.method == 'GET' &&
          downloadUrl.toLowerCase().contains('.m3u8')) {
        await SystemProxy.refresh();
        final ffmpegArgs = <String>[
          '-y',
          if (SystemProxy.httpProxyUrl != null) ...[
            '-http_proxy',
            SystemProxy.httpProxyUrl!,
          ],
          '-i',
          downloadUrl,
          '-c',
          'copy',
          targetPath,
        ];
        final session = await FFmpegKit.executeWithArguments(ffmpegArgs);
        final rc = await session.getReturnCode();
        if (!ReturnCode.isSuccess(rc) || !await File(targetPath).exists()) {
          throw StateError('HLS 流下载失败');
        }
        if (mounted) {
          setState(() {
            item.isDownloading = false;
            item.progress = 1.0;
            item.statusText = AppStrings.tr('status_complete');
            item.localPath = targetPath;
          });
        }
        return;
      }

      await _downloadViaHttp(downloadUrl, targetPath, item,
          mediaRequest: mediaRequest);

      if (_storage.getAutoRecode() &&
          const {'mp4', 'mkv', 'mov'}.contains(safeExt)) {
        await _autoRecodeIfNeeded(targetPath, safeExt, item);
      }
    } catch (e) {
      Logger.e('Error downloading video: $e');
      if (mounted) {
        setState(() {
          item.isDownloading = false;
          item.statusText = AppStrings.tr('status_failed');
        });
      }
      final msg = e is StateError ? e.message.toString() : '视频下载失败，请稍后重试。';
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
        item.statusText = '正在重编码...';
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
      if (mounted) {
        setState(() {
          item.isDownloading = false;
          item.statusText = AppStrings.tr('status_complete');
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

  void _openFileDirectory(String? filePath) async {
    if (filePath != null && await File(filePath).exists()) {
      if (Platform.isMacOS) {
        await Process.run('open', ['-R', filePath]);
        return;
      }
      if (Platform.isWindows) {
        await Process.run('explorer.exe', ['/select,$filePath']);
        return;
      }
    }
    final dir = filePath != null
        ? File(filePath).parent.path
        : _storage.getDownloadPath();
    if (dir.isEmpty) return;
    if (Platform.isMacOS) {
      await Process.run('open', [dir]);
    } else if (Platform.isWindows) {
      await Process.run('explorer.exe', [dir]);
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
                child: _isParsing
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
                  ? Center(
                      child: Text(
                        AppStrings.tr('download_tips'),
                        style: TextStyle(
                          fontSize: 13,
                          color: theme.colorScheme.onSurface.withOpacity(0.4),
                        ),
                      ),
                    )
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

  Widget _buildOptionDropdown({
    required String value,
    required List<String> options,
    required bool enabled,
    required ValueChanged<String> onChanged,
  }) {
    final theme = Theme.of(context);
    final primaryColor = theme.primaryColor;
    final current = options.contains(value) ? value : options.first;

    return Container(
      height: 24,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: primaryColor.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: primaryColor.withValues(alpha: 0.25),
          width: 0.8,
        ),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: current,
          isDense: true,
          icon: Icon(Icons.keyboard_arrow_down_rounded,
              size: 14, color: primaryColor),
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: theme.colorScheme.onSurface,
          ),
          items: options
              .map((opt) => DropdownMenuItem<String>(
                    value: opt,
                    child: Text(opt, style: const TextStyle(fontSize: 11)),
                  ))
              .toList(),
          onChanged: enabled
              ? (val) {
                  if (val != null) onChanged(val);
                }
              : null,
        ),
      ),
    );
  }

  Widget _buildDownloadItemCard(DesktopDownloadItem item, {Key? key}) {
    final theme = Theme.of(context);
    final primaryColor = theme.primaryColor;
    final matched = item.matchedFormat;
    final sizeText = matched?.formattedFileSize ?? '';

    return Container(
      key: key,
      margin: const EdgeInsets.only(bottom: 12),
      height: 102,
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
        children: [
          // 左侧 130x94 缩略图
          ClipRRect(
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(8),
              bottomLeft: Radius.circular(8),
            ),
            child: SizedBox(
              width: 130,
              height: 102,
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
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    item.video.title.isNotEmpty
                        ? item.video.title
                        : 'video.mp4',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: theme.colorScheme.onSurface,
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
                          });
                        },
                      ),
                      if (sizeText.isNotEmpty) ...[
                        const SizedBox(width: 10),
                        Flexible(
                          child: Text(
                            sizeText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: theme.colorScheme.onSurface
                                  .withValues(alpha: 0.55),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: (item.isDownloading && item.progress == 0.0)
                                ? null
                                : item.progress,
                            minHeight: 2.5,
                            backgroundColor: primaryColor.withOpacity(0.15),
                            valueColor:
                                AlwaysStoppedAnimation<Color>(primaryColor),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        item.statusText.isNotEmpty
                            ? item.statusText
                            : '${(item.progress * 100).toStringAsFixed(1)}%',
                        style: TextStyle(
                          fontSize: 11,
                          color: theme.colorScheme.onSurface.withOpacity(0.55),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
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
                tooltip: item.isDownloading ? AppStrings.tr('downloading') : AppStrings.tr('download'),
                icon: Icon(
                  item.isDownloading
                      ? Icons.hourglass_top
                      : Icons.file_download_outlined,
                  color: primaryColor,
                ),
                onPressed: () => _startDownload(item),
              ),
              IconButton(
                iconSize: 24,
                splashRadius: 22,
                tooltip: '打开所在目录',
                icon: Icon(
                  Icons.folder_open,
                  color: theme.colorScheme.onSurface.withOpacity(0.65),
                ),
                onPressed: () => _openFileDirectory(item.localPath),
              ),
              IconButton(
                iconSize: 24,
                splashRadius: 22,
                tooltip: 'delete',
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
