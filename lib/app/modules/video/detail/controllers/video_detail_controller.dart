import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../../../../core/navigation/app_navigator.dart';
import '../../../../core/providers/app_provider_container.dart';
import '../../../../core/providers/app_services_providers.dart' as providers;
import '../../../../data/models/video_model.dart';
import '../../../../data/providers/storage_provider.dart';
import '../../../../data/repositories/download_repository.dart';
import '../../../../data/repositories/video_player_repository.dart';
import '../../../../data/repositories/video_repository.dart';
import '../../../../services/video_parser_service.dart';
import '../../../../services/video_player_service.dart';
import '../../../../utils/logger.dart';
import '../../../../utils/utils.dart';

class VideoDetailController with ChangeNotifier {
  final VideoRepository _videoRepository;
  final DownloadRepository _downloadRepository;
  final VideoPlayerRepository _videoPlayerRepository;
  final VideoPlayerService _videoPlayerService;
  final VideoParserService _videoParserService;
  final StorageProvider _storageProvider;

  VideoModel? video;
  bool isFavorite = false;
  String selectedQuality = '1080P';
  String selectedFormat = 'MP4';
  bool isParsing = false;
  bool isDownloading = false;
  bool isPlaying = false;
  late final VideoController videoController;
  PlayerStatus playerStatus = PlayerStatus.idle;
  bool showControls = true;

  Timer? _hideControlsTimer;
  Timer? _playerSyncTimer;
  bool _hasRequestedPlayback = false;
  Future<bool>? _activeParseFuture;

  double position = 0.0;
  double duration = 0.0;
  bool isDraggingProgress = false;
  double dragProgress = 0.0;
  double volume = 1.0;
  bool isMuted = false;
  bool isFullscreen = false;
  bool _disposed = false;

  VideoDetailController({
    VideoModel? initialVideo,
    VideoRepository? videoRepository,
    DownloadRepository? downloadRepository,
    VideoPlayerRepository? videoPlayerRepository,
    VideoPlayerService? videoPlayerService,
    VideoParserService? videoParserService,
    StorageProvider? storageProvider,
  })  : _videoRepository = videoRepository ??
            appProviderContainer.read(providers.videoRepositoryProvider),
        _downloadRepository = downloadRepository ??
            appProviderContainer.read(providers.downloadRepositoryProvider),
        _videoPlayerRepository = videoPlayerRepository ??
            appProviderContainer.read(providers.videoPlayerRepositoryProvider),
        _videoPlayerService = videoPlayerService ??
            appProviderContainer.read(providers.videoPlayerServiceProvider),
        _videoParserService = videoParserService ??
            appProviderContainer.read(providers.videoParserServiceProvider),
        _storageProvider = storageProvider ??
            appProviderContainer.read(providers.storageProvider) {
    _init(initialVideo);
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  void _init(VideoModel? initialVideo) {
    Logger.d('VideoDetailController initialized');
    videoController = _videoPlayerRepository.createVideoController();

    if (initialVideo != null) {
      setVideo(initialVideo);
      if (initialVideo.formats.isEmpty && initialVideo.qualities.isEmpty) {
        ensureParsed(silent: true);
      }
    }

    _videoPlayerService.addListener(_onPlayerServiceChanged);

    _playerSyncTimer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      playerStatus = _videoPlayerRepository.status;
      isPlaying = _videoPlayerRepository.status == PlayerStatus.playing;
      position = _videoPlayerRepository.position;
      duration = _videoPlayerRepository.duration;
      volume = _videoPlayerRepository.volume;
      isMuted = _videoPlayerRepository.isMuted;
      _notify();
    });
  }

  void setVideo(VideoModel v) {
    video = v;
    isFavorite = _storageProvider.isVideoFavorited(v.url);
    selectedQuality = _storageProvider.resolvePreferredQuality(
      v,
      fallback: selectedQuality,
    );
    selectedFormat = _storageProvider.resolvePreferredFormat(
      v,
      fallback: selectedFormat,
    );
    _notify();
  }

  void _onPlayerServiceChanged() {
    final status = _videoPlayerRepository.status;
    playerStatus = status;
    if (status == PlayerStatus.error && _hasRequestedPlayback) {
      _hasRequestedPlayback = false;
      isPlaying = false;
      final rawError = _videoPlayerRepository.errorMessage;
      Utils.showSnackbar(
        '播放失败',
        _formatPlayerError(rawError),
        isError: true,
      );
    }
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    _playerSyncTimer?.cancel();
    _hideControlsTimer?.cancel();
    _videoPlayerService.removeListener(_onPlayerServiceChanged);
    if (isPlaying) {
      _videoPlayerRepository.stopVideo();
    }
    super.dispose();
  }

  String _formatPlayerError(String rawError) {
    final lower = rawError.toLowerCase();
    if (lower.contains('403') || lower.contains('forbidden')) {
      return '该平台播放流受源站限制，建议直接点击下方下载按钮';
    }
    if (lower.contains('timed out') ||
        lower.contains('0xffffff92') ||
        lower.contains('connection') ||
        lower.contains('network')) {
      return '无法连接到视频源（连接超时），请检查网络或代理设置后重试';
    }
    if (rawError.trim().isNotEmpty) {
      return '视频流加载失败，请稍后重试';
    }
    return '视频播放失败，请稍后重试';
  }

  void setQuality(String quality) {
    selectedQuality = quality;
    _notify();
  }

  void setFormat(String format) {
    selectedFormat = format;
    _notify();
  }

  bool _isDirectMediaUrl(String url) {
    final lower = url.toLowerCase();
    return lower.contains('.mp4') ||
        lower.contains('.m3u8') ||
        lower.contains('.webm') ||
        lower.contains('.mp3') ||
        lower.contains('.m4a');
  }

  Future<bool> ensureParsed({bool silent = false}) async {
    final current = video;
    if (current == null) return false;

    if (current.formats.isNotEmpty ||
        current.qualities.isNotEmpty ||
        _isDirectMediaUrl(current.url)) {
      return true;
    }

    if (_activeParseFuture != null) {
      final ok = await _activeParseFuture!;
      if (!ok && !silent) {
        Utils.showSnackbar(
          '解析提示',
          '暂未获取到可用视频流，请稍后重试',
          isError: true,
        );
      }
      return ok;
    }

    final future = () async {
      try {
        isParsing = true;
        _notify();
        final parsed = await _videoRepository.parseVideo(current.url);
        if (parsed != null &&
            (parsed.formats.isNotEmpty || parsed.qualities.isNotEmpty)) {
          setVideo(parsed);
          return true;
        }
        if (!silent) {
          Utils.showSnackbar(
            '解析提示',
            '暂未获取到可用视频流，请稍后重试',
            isError: true,
          );
        }
        return false;
      } catch (e) {
        Logger.e('自动解析视频失败: $e');
        if (!silent) {
          Utils.showSnackbar('错误', '解析视频失败: $e', isError: true);
        }
        return false;
      } finally {
        isParsing = false;
        _activeParseFuture = null;
        _notify();
      }
    }();
    _activeParseFuture = future;
    return future;
  }

  Future<void> downloadVideo() async {
    Logger.d('downloadVideo tapped: ${video?.title}');
    if (video == null) {
      Utils.showSnackbar('错误', '视频信息不完整', isError: true);
      return;
    }

    try {
      isDownloading = true;
      _notify();

      final parsedOk = await ensureParsed();
      if (!parsedOk) return;

      final customPath = _storageProvider.getDownloadPath().trim();
      final task = await _downloadRepository.addDownloadTask(
        video!,
        quality: selectedQuality,
        format: selectedFormat,
        savePath: customPath.isNotEmpty ? customPath : null,
      );

      if (task != null) {
        await _videoRepository.addToDownloadHistory(video!);
        AppNavigator.pop();
        Utils.showSnackbar('成功', '已添加到下载队列');
      } else {
        Utils.showSnackbar('错误', '创建下载任务失败', isError: true);
      }
    } catch (e) {
      Logger.e('下载视频时出错: $e');
      Utils.showSnackbar('错误', '下载视频时出错: $e', isError: true);
    } finally {
      isDownloading = false;
      _notify();
    }
  }

  Future<void> shareVideo() async {
    final current = video;
    if (current == null) return;
    await Utils.shareText('${current.title}\n${current.url}');
  }

  Future<void> favoriteVideo() async {
    final current = video;
    if (current == null) return;

    final nowFavorited = await _storageProvider.toggleFavoriteVideo(current);
    isFavorite = nowFavorited;
    _notify();
    Utils.showSnackbar(
      '成功',
      nowFavorited ? '已添加到收藏' : '已取消收藏',
    );
  }

  Future<void> playVideo() async {
    if (video == null) {
      Logger.e('无法播放视频：视频信息为空');
      return;
    }

    try {
      Logger.d('开始播放视频: ${video!.title}');

      if (video!.formats.isEmpty &&
          video!.qualities.isEmpty &&
          !_isDirectMediaUrl(video!.url)) {
        Utils.showSnackbar('提示', '正在解析视频播放流...');
        final ok = await ensureParsed();
        if (!ok) return;
      }

      String videoUrl = '';

      if (video!.formats.isNotEmpty) {
        final candidates = video!.formats
            .where((f) =>
                f.url.isNotEmpty &&
                !f.url.contains('youtube.com/watch') &&
                (f.vcodec ?? '').toLowerCase() != 'none')
            .toList();

        int scoreFormat(VideoFormat f) {
          int score = 0;
          final vc = (f.vcodec ?? '').toLowerCase();
          final ac = (f.acodec ?? '').toLowerCase();
          final lbl = f.label.toLowerCase();
          if (lbl == 'mp4') score += 20;
          if (vc.contains('avc') || vc.contains('h264')) score += 30;
          if (vc.contains('vp9') ||
              vc.contains('av01') ||
              vc.contains('h265') ||
              vc.contains('hev')) {
            score -= 10;
          }
          if (ac.isNotEmpty && ac != 'none') score += 25;
          if (!f.url.toLowerCase().contains('.m3u8')) score += 10;
          return score;
        }

        if (candidates.isNotEmpty) {
          candidates.sort((a, b) => scoreFormat(b).compareTo(scoreFormat(a)));
          videoUrl = candidates.first.url;
        } else {
          videoUrl = video!.formats.first.url;
        }
      } else if (video!.qualities.isNotEmpty) {
        for (var quality in video!.qualities) {
          if (quality.url.contains('.mp4') ||
              quality.url.contains('.m3u8') ||
              quality.url.contains('.webm') ||
              !quality.url.contains('youtube.com/watch')) {
            videoUrl = quality.url;
            break;
          }
        }
        if (videoUrl.isEmpty && video!.qualities.isNotEmpty) {
          videoUrl = video!.qualities.first.url;
        }
      } else {
        videoUrl = video!.url;
      }

      if (videoUrl.isNotEmpty) {
        await _videoPlayerRepository.stopVideo();
        await Future.delayed(const Duration(milliseconds: 500));

        if (videoUrl.contains('youtube.com/watch') ||
            videoUrl.contains('youtu.be')) {
          try {
            Utils.showSnackbar('提示', '正在解析视频流，请稍候...');
            final parsedVideo = await _videoParserService.parseVideo(videoUrl);

            if (parsedVideo != null) {
              String? directStreamUrl;

              if (parsedVideo.formats.isNotEmpty) {
                for (var format in parsedVideo.formats) {
                  if ((format.url.contains('.mp4') ||
                          format.url.contains('.m3u8') ||
                          format.url.contains('.webm')) &&
                      !format.url.contains('youtube.com/watch')) {
                    directStreamUrl = format.url;
                    break;
                  }
                }
                if (directStreamUrl == null &&
                    parsedVideo.formats.isNotEmpty &&
                    !parsedVideo.formats.first.url
                        .contains('youtube.com/watch')) {
                  directStreamUrl = parsedVideo.formats.first.url;
                }
              }

              if (directStreamUrl == null && parsedVideo.qualities.isNotEmpty) {
                for (var quality in parsedVideo.qualities) {
                  if ((quality.url.contains('.mp4') ||
                          quality.url.contains('.m3u8') ||
                          quality.url.contains('.webm')) &&
                      !quality.url.contains('youtube.com/watch')) {
                    directStreamUrl = quality.url;
                    break;
                  }
                }
                if (directStreamUrl == null &&
                    parsedVideo.qualities.isNotEmpty &&
                    !parsedVideo.qualities.first.url
                        .contains('youtube.com/watch')) {
                  directStreamUrl = parsedVideo.qualities.first.url;
                }
              }

              if (directStreamUrl != null) {
                videoUrl = directStreamUrl;
              } else {
                Utils.showSnackbar('错误', '无法解析YouTube视频的实际流URL', isError: true);
                return;
              }
            } else {
              Utils.showSnackbar('错误', '解析视频失败，返回结果为空', isError: true);
              return;
            }
          } catch (e) {
            Logger.e('解析YouTube视频流时出错: $e');
            Utils.showSnackbar('错误', '解析YouTube视频流时出错', isError: true);
            return;
          }
        }

        _hasRequestedPlayback = true;
        await _videoPlayerRepository.playVideo(url: videoUrl, video: video);
        isPlaying = true;
        _notify();

        try {
          await _videoRepository.addToDownloadHistory(video!);
        } catch (historyError) {
          Logger.e('添加到历史记录时出错: $historyError');
        }
      } else {
        Utils.showSnackbar('错误', '无法播放视频，未找到有效的视频链接', isError: true);
      }
    } catch (e) {
      Logger.e('播放视频时出错: $e');
      Utils.showSnackbar('错误', '播放视频时出错: $e', isError: true);
      isPlaying = false;
      _notify();
    }
  }

  void togglePlayPause() {
    if (isPlaying) {
      _videoPlayerRepository.pauseVideo();
    } else {
      _videoPlayerRepository.resumeVideo();
    }
    _resetControlsTimer();
  }

  void toggleControls() {
    showControls = !showControls;
    _notify();
    if (showControls) {
      _resetControlsTimer();
    } else if (_hideControlsTimer != null) {
      _hideControlsTimer!.cancel();
      _hideControlsTimer = null;
    }
  }

  void _resetControlsTimer() {
    _hideControlsTimer?.cancel();
    showControls = true;
    _notify();
    _hideControlsTimer = Timer(const Duration(seconds: 3), () {
      if (isPlaying) {
        showControls = false;
        _notify();
      }
    });
  }

  Future<void> seekTo(double seconds) async {
    await _videoPlayerRepository.seekTo(seconds);
    _resetControlsTimer();
  }

  Future<void> rewind10Seconds() async {
    final newPosition = (position - 10).clamp(0.0, duration);
    await seekTo(newPosition.toDouble());
  }

  Future<void> forward10Seconds() async {
    final newPosition = (position + 10).clamp(0.0, duration);
    await seekTo(newPosition.toDouble());
  }

  void startDraggingProgress(double value) {
    isDraggingProgress = true;
    dragProgress = value;
    _notify();
  }

  void updateDragProgress(double value) {
    dragProgress = value;
    _notify();
  }

  Future<void> endDraggingProgress() async {
    if (duration > 0) {
      final seconds = dragProgress * duration;
      await seekTo(seconds);
    }
    isDraggingProgress = false;
    _notify();
  }

  Future<void> toggleMute() async {
    await _videoPlayerRepository.toggleMute();
    _resetControlsTimer();
  }

  void toggleFullscreen() {
    isFullscreen = !isFullscreen;
    _videoPlayerRepository.toggleFullscreen();
    _resetControlsTimer();
  }

  String getFormattedPosition() {
    return _videoPlayerRepository.getFormattedPosition();
  }

  String getFormattedDuration() {
    return _videoPlayerRepository.getFormattedDuration();
  }
}
