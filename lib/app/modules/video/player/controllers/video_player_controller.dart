import 'dart:async';

import 'package:flutter/material.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:tubesavely/app/core/navigation/app_navigator.dart';
import 'package:tubesavely/app/core/providers/app_provider_container.dart';
import 'package:tubesavely/app/core/providers/app_services_providers.dart'
    as providers;
import 'package:tubesavely/app/data/models/video_model.dart';
import 'package:tubesavely/app/data/repositories/video_player_repository.dart';
import 'package:tubesavely/app/routes/app_routes.dart';
import 'package:tubesavely/app/services/video_player_service.dart';
import 'package:tubesavely/app/utils/logger.dart';
import 'package:tubesavely/app/utils/utils.dart';

/// 字幕轨道
class SubtitleTrack {
  final String id;
  final String language;
  final String? title;

  SubtitleTrack({
    required this.id,
    required this.language,
    this.title,
  });
}

/// 视频播放控制器
class VideoPlayerController with ChangeNotifier {
  final VideoPlayerRepository _videoPlayerRepository;

  late final VideoController videoController;

  bool showControls = true;
  Timer? _hideControlsTimer;
  Timer? _syncTimer;
  bool _disposed = false;

  bool isDraggingProgress = false;
  double dragProgress = 0.0;
  VideoModel? currentVideo;
  PlayerStatus status = PlayerStatus.idle;
  double position = 0.0;
  double duration = 0.0;
  double volume = 1.0;
  bool isMuted = false;
  bool isFullscreen = false;
  double playbackSpeed = 1.0;
  SubtitleTrack? currentSubtitle;
  List<SubtitleTrack> availableSubtitles = const [];

  VideoPlayerController({
    Object? initialArguments,
    VideoPlayerRepository? videoPlayerRepository,
  }) : _videoPlayerRepository = videoPlayerRepository ??
            appProviderContainer.read(providers.videoPlayerRepositoryProvider) {
    _init(initialArguments);
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  void _init(Object? initialArguments) {
    Logger.d('VideoPlayerController initialized');
    videoController = _videoPlayerRepository.createVideoController();
    handleArguments(initialArguments);

    _syncTimer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      status = _videoPlayerRepository.status;
      if (!isDraggingProgress) {
        position = _videoPlayerRepository.position;
      }
      duration = _videoPlayerRepository.duration;
      volume = _videoPlayerRepository.volume;
      isMuted = _videoPlayerRepository.isMuted;
      isFullscreen = _videoPlayerRepository.isFullscreen;
      _notify();
    });
  }

  void handleArguments(Object? args) {
    if (args == null) return;
    if (args is VideoModel) {
      currentVideo = args;
      String videoUrl = '';
      if (args.qualities.isNotEmpty) {
        videoUrl = args.qualities.first.url;
      } else if (args.formats.isNotEmpty) {
        videoUrl = args.formats.first.url;
      } else {
        videoUrl = args.url;
      }
      if (videoUrl.isNotEmpty) {
        playVideo(url: videoUrl, video: args);
      }
    } else if (args is String) {
      if (args.startsWith('http')) {
        playVideo(url: args);
      } else {
        playLocalFile(args);
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _hideControlsTimer?.cancel();
    _syncTimer?.cancel();
    super.dispose();
  }

  Future<void> playVideo({required String url, VideoModel? video}) async {
    try {
      await _videoPlayerRepository.playVideo(url: url, video: video);
      if (video != null) {
        currentVideo = video;
        _notify();
      }
      _resetControlsTimer();
    } catch (e) {
      Logger.e('Error playing video: $e');
      Utils.showSnackbar('错误', '播放视频时出错: $e', isError: true);
    }
  }

  Future<void> playLocalFile(String filePath) async {
    try {
      await _videoPlayerRepository.playLocalFile(filePath);
      currentVideo = null;
      _notify();
      _resetControlsTimer();
    } catch (e) {
      Logger.e('Error playing local file: $e');
      Utils.showSnackbar('错误', '播放本地视频时出错: $e', isError: true);
    }
  }

  void togglePlayPause() {
    if (status == PlayerStatus.playing) {
      _videoPlayerRepository.pauseVideo();
    } else if (status == PlayerStatus.paused ||
        status == PlayerStatus.completed) {
      _videoPlayerRepository.resumeVideo();
    }
    _resetControlsTimer();
  }

  void stopVideo() {
    _videoPlayerRepository.stopVideo();
    showControls = true;
    _hideControlsTimer?.cancel();
    _hideControlsTimer = null;
    _notify();
  }

  Future<void> seekTo(double seconds) async {
    await _videoPlayerRepository.seekTo(seconds);
    _resetControlsTimer();
  }

  Future<void> setVolume(double value) async {
    await _videoPlayerRepository.setVolume(value);
    _resetControlsTimer();
  }

  Future<void> toggleMute() async {
    await _videoPlayerRepository.toggleMute();
    _resetControlsTimer();
  }

  void toggleFullscreen() {
    _videoPlayerRepository.toggleFullscreen();
    _resetControlsTimer();
  }

  void toggleControls() {
    showControls = !showControls;
    _notify();
    _resetControlsTimer();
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
    isDraggingProgress = false;
    await seekTo(dragProgress * duration);
  }

  String getFormattedPosition() {
    return _videoPlayerRepository.getFormattedPosition();
  }

  String getFormattedDuration() {
    return _videoPlayerRepository.getFormattedDuration();
  }

  void _resetControlsTimer() {
    _hideControlsTimer?.cancel();

    if (status == PlayerStatus.playing) {
      _hideControlsTimer = Timer(const Duration(seconds: 3), () {
        if (status == PlayerStatus.playing && !isDraggingProgress) {
          showControls = false;
          _notify();
        }
      });
    } else {
      showControls = true;
      _notify();
    }
  }

  void hideControlsDelayed() {
    _hideControlsTimer?.cancel();
    _hideControlsTimer = Timer(const Duration(seconds: 1), () {
      showControls = false;
      _notify();
    });
  }

  Future<void> setPlaybackSpeed(double speed) async {
    try {
      await _videoPlayerRepository.setPlaybackSpeed(speed);
      playbackSpeed = speed;
      _notify();
      _resetControlsTimer();
    } catch (e) {
      Logger.e('Error setting playback speed: $e');
      Utils.showSnackbar('错误', '设置播放速度时出错: $e', isError: true);
    }
  }

  Future<void> setSubtitle(SubtitleTrack? subtitle) async {
    try {
      if (subtitle == null) {
        await _videoPlayerRepository.disableSubtitles();
      } else {
        await _videoPlayerRepository.setSubtitle(subtitle.id);
      }
      currentSubtitle = subtitle;
      _notify();
      _resetControlsTimer();
    } catch (e) {
      Logger.e('Error setting subtitle: $e');
      Utils.showSnackbar('错误', '设置字幕时出错: $e', isError: true);
    }
  }

  void shareVideo() {
    try {
      if (currentVideo != null) {
        final video = currentVideo!;
        Utils.shareText('${video.title}\n${video.url}');
      }
    } catch (e) {
      Logger.e('Error sharing video: $e');
      Utils.showSnackbar('错误', '分享视频时出错: $e', isError: true);
    }
  }

  void downloadVideo() {
    try {
      if (currentVideo != null) {
        AppNavigator.toNamed(Routes.VIDEO_DETAIL, arguments: currentVideo);
      }
    } catch (e) {
      Logger.e('Error downloading video: $e');
      Utils.showSnackbar('错误', '下载视频时出错: $e', isError: true);
    }
  }

  void showVideoInfo() {
    try {
      if (currentVideo != null) {
        final video = currentVideo!;

        AppNavigator.showAppDialog<void>(
          builder: (dialogContext) => AlertDialog(
            title: const Text('视频信息'),
            content: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('标题: ${video.title}'),
                  const SizedBox(height: 8),
                  Text('来源: ${video.platform}'),
                  if (video.author != null) ...[
                    const SizedBox(height: 8),
                    Text('作者: ${video.author}'),
                  ],
                  if (video.duration != null) ...[
                    const SizedBox(height: 8),
                    Text('时长: ${_formatDuration(video.duration!)}'),
                  ],
                  const SizedBox(height: 8),
                  Text('URL: ${video.url}'),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('关闭'),
              ),
            ],
          ),
        );
      }
    } catch (e) {
      Logger.e('Error showing video info: $e');
      Utils.showSnackbar('错误', '显示视频信息时出错: $e', isError: true);
    }
  }

  String _formatDuration(int seconds) {
    final Duration duration = Duration(seconds: seconds);
    String twoDigits(int n) => n.toString().padLeft(2, '0');
    String twoDigitMinutes = twoDigits(duration.inMinutes.remainder(60));
    String twoDigitSeconds = twoDigits(duration.inSeconds.remainder(60));
    if (duration.inHours > 0) {
      return '${twoDigits(duration.inHours)}:$twoDigitMinutes:$twoDigitSeconds';
    } else {
      return '$twoDigitMinutes:$twoDigitSeconds';
    }
  }
}
