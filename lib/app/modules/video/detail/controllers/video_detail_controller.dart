import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../../../../core/i18n/app_strings.dart';
import '../../../../core/navigation/app_navigator.dart';
import '../../../../core/providers/app_provider_container.dart';
import '../../../../core/providers/app_services_providers.dart' as providers;
import '../../../../data/models/video_model.dart';
import '../../../../data/providers/storage_provider.dart';
import '../../../../data/repositories/download_repository.dart';
import '../../../../data/repositories/video_player_repository.dart';
import '../../../../data/repositories/video_repository.dart';
import '../../../../services/media_download_request.dart';
import '../../../../services/video_parser_service.dart';
import '../../../../services/video_player_service.dart';
import '../../../../services/video_thumbnail_service.dart';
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
  bool get canSeek => _videoPlayerRepository.canSeek;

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
    unawaited(_populateDirectThumbnail(v));
  }

  Future<void> _populateDirectThumbnail(VideoModel v) async {
    if ((v.thumbnail ?? '').isNotEmpty) return;
    if (!VideoThumbnailService.isDirectVideoUrl(v.url)) return;
    final thumbPath = await VideoThumbnailService.extractThumbnail(
      v.url,
      width: 640,
    );
    if (thumbPath == null || _disposed) return;
    if (video != null && video!.url == v.url) {
      video = video!.copyWith(thumbnail: thumbPath);
      _notify();
    }
  }

  void _onPlayerServiceChanged() {
    final status = _videoPlayerRepository.status;
    playerStatus = status;
    if (status == PlayerStatus.error && _hasRequestedPlayback) {
      _hasRequestedPlayback = false;
      isPlaying = false;
      final rawError = _videoPlayerRepository.errorMessage;
      Utils.showSnackbar(
        AppStrings.tr('detail_play_failed'),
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
    if (isPlaying ||
        playerStatus == PlayerStatus.loading ||
        playerStatus == PlayerStatus.paused) {
      _videoPlayerRepository.stopVideo();
    }
    super.dispose();
  }

  String _formatPlayerError(String rawError) {
    final lower = rawError.toLowerCase();
    if (lower.contains('403') || lower.contains('forbidden')) {
      return AppStrings.tr('detail_stream_restricted');
    }
    if (lower.contains('timed out') ||
        lower.contains('0xffffff92') ||
        lower.contains('connection') ||
        lower.contains('network')) {
      return AppStrings.tr('detail_stream_timeout');
    }
    if (rawError.trim().isNotEmpty) {
      return AppStrings.tr('detail_stream_load_failed');
    }
    return AppStrings.tr('detail_stream_play_failed');
  }

  void setQuality(String quality) {
    selectedQuality = quality;
    _notify();
  }

  void setFormat(String format) {
    selectedFormat = format;
    final current = video;
    if (current != null && !MediaDownloadRequest.qualitiesFor(current, format)
        .any((q) => q.label == selectedQuality)) {
      selectedQuality = _storageProvider.resolvePreferredQuality(current, format: format);
    }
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
          AppStrings.tr('detail_parse_notice'),
          AppStrings.tr('detail_no_streams_retry'),
          isError: true,
        );
      }
      return ok;
    }

    final future = () async {
      try {
        isParsing = true;
        _notify();
        final parsed = await _videoRepository.parseVideo(
          current.url,
          recordHistory: !silent,
        );
        if (parsed != null &&
            (parsed.formats.isNotEmpty || parsed.qualities.isNotEmpty)) {
          setVideo(parsed);
          return true;
        }
        if (!silent) {
          Utils.showSnackbar(
            AppStrings.tr('detail_parse_notice'),
            AppStrings.tr('detail_no_streams_retry'),
            isError: true,
          );
        }
        return false;
      } catch (e) {
        Logger.e('自动解析视频失败: $e');
        if (!silent) {
          Utils.showSnackbar(
            AppStrings.tr('error'),
            AppStrings.tr('detail_parse_failed_detail', params: {
              'error': e is StateError ? e.message : '$e',
            }),
            isError: true,
          );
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
      Utils.showSnackbar(
        AppStrings.tr('error'),
        AppStrings.tr('detail_incomplete_info'),
        isError: true,
      );
      return;
    }

    try {
      isDownloading = true;
      _notify();

      final parsedOk = await ensureParsed();
      if (!parsedOk) return;

      final task = await _downloadRepository.addDownloadTask(
        video!,
        quality: selectedQuality,
        format: selectedFormat,
      );

      if (task != null) {
        await _videoRepository.addToDownloadHistory(video!);
        AppNavigator.pop();
        Utils.showSnackbar(
          AppStrings.tr('success'),
          AppStrings.tr('home_added_to_queue'),
        );
      } else {
        Utils.showSnackbar(
          AppStrings.tr('error'),
          AppStrings.tr('home_create_task_failed'),
          isError: true,
        );
      }
    } catch (e) {
      Logger.e('下载视频时出错: $e');
      Utils.showSnackbar(
        AppStrings.tr('error'),
        e is StateError ? e.message : AppStrings.tr('home_download_error_detail', params: {'error': '$e'}),
        isError: true,
      );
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
      AppStrings.tr('success'),
      nowFavorited
          ? AppStrings.tr('detail_favorite_added')
          : AppStrings.tr('detail_favorite_removed'),
    );
  }

  bool _startingPlayback = false;

  Future<void> playVideo() async {
    if (_startingPlayback) return;
    if (video == null) {
      Logger.e('无法播放视频：视频信息为空');
      return;
    }

    _startingPlayback = true;
    try {
      Logger.d('开始播放视频: ${video!.title}');

      if (video!.formats.isEmpty &&
          video!.qualities.isEmpty &&
          !_isDirectMediaUrl(video!.url)) {
        Utils.showSnackbar(
          AppStrings.tr('tips'),
          AppStrings.tr('detail_parsing_playback'),
        );
        final ok = await ensureParsed();
        if (!ok) return;
      }

      String videoUrl = '';
      var usesRelay = false;

      if (video!.formats.isNotEmpty || video!.qualities.isNotEmpty) {
        final token = await _storageProvider.getUserToken();
        // 在线预览优先选用 360p/480p 渐进式 MP4（体积小、moov 前置、免服务端长时间合流）
        final availableQualities =
            video!.qualities.map((q) => q.label.toLowerCase()).toSet();
        String previewQuality = selectedQuality;
        if (availableQualities.contains('360p')) {
          previewQuality = '360p';
        } else if (availableQualities.contains('480p')) {
          previewQuality = '480p';
        }
        MediaDownloadRequest mediaRequest;
        try {
          mediaRequest = MediaDownloadRequest.forVideo(video!, token,
              quality: previewQuality, format: 'mp4');
        } on StateError {
          mediaRequest = MediaDownloadRequest.forVideo(video!, token);
        }
        if (mediaRequest.body != null) {
          usesRelay = true;
          playerStatus = PlayerStatus.loading;
          _notify();
          videoUrl = await _videoPlayerService.registerRelayRequest(mediaRequest);
          if (_disposed) {
            await _videoPlayerRepository.stopVideo();
            return;
          }
        } else if (mediaRequest.url.isNotEmpty) {
          videoUrl = mediaRequest.url;
        }
      } else {
        videoUrl = video!.url;
      }

      if (videoUrl.isNotEmpty) {
        if (!usesRelay) {
          await _videoPlayerRepository.stopVideo();
          await Future.delayed(const Duration(milliseconds: 500));
        }
        if (_disposed) return;

        if (videoUrl.contains('youtube.com/watch') ||
            videoUrl.contains('youtu.be')) {
          try {
            Utils.showSnackbar(
              AppStrings.tr('tips'),
              AppStrings.tr('detail_parsing_wait'),
            );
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
                Utils.showSnackbar(
                  AppStrings.tr('error'),
                  AppStrings.tr('detail_youtube_stream_failed'),
                  isError: true,
                );
                return;
              }
            } else {
              Utils.showSnackbar(
                AppStrings.tr('error'),
                AppStrings.tr('detail_parse_empty_result'),
                isError: true,
              );
              return;
            }
          } catch (e) {
            Logger.e('解析YouTube视频流时出错: $e');
            Utils.showSnackbar(
              AppStrings.tr('error'),
              AppStrings.tr('detail_youtube_stream_error'),
              isError: true,
            );
            return;
          }
        }

        if (_disposed) return;
        _hasRequestedPlayback = true;
        await _videoPlayerRepository.playVideo(url: videoUrl, video: video);
        isPlaying = true;
        _notify();
      } else {
        Utils.showSnackbar(
          AppStrings.tr('error'),
          AppStrings.tr('detail_no_playable_url'),
          isError: true,
        );
      }
    } catch (e) {
      if (_disposed) return;
      Logger.e('播放视频时出错: $e');
      Utils.showSnackbar(
        AppStrings.tr('error'),
        AppStrings.tr('detail_play_error_detail', params: {'error': '$e'}),
        isError: true,
      );
      isPlaying = false;
      playerStatus = PlayerStatus.error;
      _videoPlayerService.status.value = PlayerStatus.error;
      _notify();
    } finally {
      _startingPlayback = false;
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
