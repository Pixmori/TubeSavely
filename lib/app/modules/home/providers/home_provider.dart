import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/app_strings.dart';
import '../../../core/navigation/app_navigator.dart';
import '../../../core/providers/app_services_providers.dart';
import '../../../data/models/video_model.dart';
import '../../../data/providers/storage_provider.dart';
import '../../../data/repositories/download_repository.dart';
import '../../../data/repositories/video_repository.dart';
import '../../../routes/app_routes.dart';
import '../../../services/video_thumbnail_service.dart';
import '../../../utils/constants.dart';
import '../../../utils/logger.dart';
import '../../../utils/utils.dart';

@immutable
class HomeState {
  final String? clipboardUrl;
  final bool isLoading;
  final VideoModel? currentVideo;
  final String selectedQuality;
  final String selectedFormat;
  final List<Map<String, dynamic>> supportedPlatforms;
  final List<VideoModel> trendingVideos;

  const HomeState({
    this.clipboardUrl,
    this.isLoading = false,
    this.currentVideo,
    this.selectedQuality = '1080P',
    this.selectedFormat = 'MP4',
    this.supportedPlatforms = const [],
    this.trendingVideos = const [],
  });

  HomeState copyWith({
    String? Function()? clipboardUrl,
    bool? isLoading,
    VideoModel? Function()? currentVideo,
    String? selectedQuality,
    String? selectedFormat,
    List<Map<String, dynamic>>? supportedPlatforms,
    List<VideoModel>? trendingVideos,
  }) {
    return HomeState(
      clipboardUrl: clipboardUrl != null ? clipboardUrl() : this.clipboardUrl,
      isLoading: isLoading ?? this.isLoading,
      currentVideo: currentVideo != null ? currentVideo() : this.currentVideo,
      selectedQuality: selectedQuality ?? this.selectedQuality,
      selectedFormat: selectedFormat ?? this.selectedFormat,
      supportedPlatforms: supportedPlatforms ?? this.supportedPlatforms,
      trendingVideos: trendingVideos ?? this.trendingVideos,
    );
  }
}

class HomeNotifier extends Notifier<HomeState> {
  late final VideoRepository _videoRepository;
  late final DownloadRepository _downloadRepository;
  late final StorageProvider _storageProvider;

  @override
  HomeState build() {
    _videoRepository = ref.read(videoRepositoryProvider);
    _downloadRepository = ref.read(downloadRepositoryProvider);
    _storageProvider = ref.read(storageProvider);
    Future.microtask(() {
      _loadSupportedPlatforms();
      loadTrendingVideos();
      checkClipboard();
    });
    return const HomeState();
  }

  Future<void> checkClipboard({String currentInput = ''}) async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final text = data?.text?.trim() ?? '';
      if (text.isNotEmpty &&
          Utils.isValidUrl(text) &&
          text != currentInput.trim()) {
        state = state.copyWith(clipboardUrl: () => text);
      } else {
        state = state.copyWith(clipboardUrl: () => null);
      }
    } catch (_) {
      state = state.copyWith(clipboardUrl: () => null);
    }
  }

  void clearClipboardSuggestion() {
    state = state.copyWith(clipboardUrl: () => null);
  }

  void clearCurrentVideo() {
    state = state.copyWith(currentVideo: () => null);
  }

  Future<void> _loadSupportedPlatforms() async {
    try {
      Logger.d('Getting supported platforms');
      final remote = await _videoRepository.getSupportedPlatforms();
      final merged = <Map<String, dynamic>>[
        ...Constants.SUPPORTED_PLATFORMS,
      ];
      final existingNames = merged
          .map((e) => (e['name']?.toString() ?? '').toLowerCase())
          .toSet();
      for (final item in remote) {
        final name = item['name']?.toString() ?? '';
        if (name.isNotEmpty && !existingNames.contains(name.toLowerCase())) {
          merged.add(item);
          existingNames.add(name.toLowerCase());
        }
      }
      state = state.copyWith(supportedPlatforms: merged);
    } catch (e) {
      Logger.e('加载支持的平台时出错: $e');
      state = state.copyWith(supportedPlatforms: Constants.SUPPORTED_PLATFORMS);
    }
  }

  Future<void> _populateDirectThumbnail(VideoModel video) async {
    if ((video.thumbnail ?? '').isNotEmpty) return;
    if (!VideoThumbnailService.isDirectVideoUrl(video.url)) return;
    final thumbPath = await VideoThumbnailService.extractThumbnail(video.url);
    if (thumbPath == null) return;
    final current = state.currentVideo;
    if (current != null && current.url == video.url) {
      state = state.copyWith(
        currentVideo: () => current.copyWith(thumbnail: thumbPath),
      );
    }
  }

  Future<void> parseVideo(String rawUrl) async {
    final url = rawUrl.trim();

    if (url.isEmpty) {
      Utils.showSnackbar(
        AppStrings.tr('error'),
        AppStrings.tr('home_enter_video_url'),
        isError: true,
      );
      return;
    }

    if (!Utils.isValidUrl(url)) {
      Utils.showSnackbar(
        AppStrings.tr('error'),
        AppStrings.tr('home_enter_valid_url'),
        isError: true,
      );
      return;
    }

    try {
      state = state.copyWith(isLoading: true);

      final video = await _videoRepository.parseVideo(url);

      if (video != null) {
        final nextQuality = _storageProvider.resolvePreferredQuality(
          video,
          fallback: state.selectedQuality,
        );
        final nextFormat = _storageProvider.resolvePreferredFormat(
          video,
          fallback: state.selectedFormat,
        );

        state = state.copyWith(
          currentVideo: () => video,
          selectedQuality: nextQuality,
          selectedFormat: nextFormat,
        );
        unawaited(_populateDirectThumbnail(video));

        if (_storageProvider.getAutoDownload() &&
            (video.formats.isNotEmpty || video.qualities.isNotEmpty)) {
          try {
            final task = await _downloadRepository.addDownloadTask(
              video,
              quality: nextQuality,
              format: nextFormat,
            );
            if (task == null) {
              Utils.showSnackbar(AppStrings.tr('error'),
                  AppStrings.tr('home_create_task_failed'), isError: true);
            } else {
              await _videoRepository.addToDownloadHistory(video);
              Utils.showSnackbar(
                AppStrings.tr('success'),
                AppStrings.tr('home_parsed_auto_queued'),
              );
            }
          } on StateError catch (error) {
            Utils.showSnackbar(AppStrings.tr('error'), error.message, isError: true);
          }
        } else {
          Utils.showSnackbar(
            AppStrings.tr('success'),
            AppStrings.tr('home_parsed_success'),
          );
        }

        AppNavigator.toNamed(Routes.VIDEO_DETAIL, arguments: video);
      } else {
        Utils.showSnackbar(
          AppStrings.tr('error'),
          AppStrings.tr('home_parse_failed_url'),
          isError: true,
        );
      }
    } catch (e) {
      Logger.e('解析视频时出错: $e');
      Utils.showSnackbar(
        AppStrings.tr('error'),
        AppStrings.tr('home_parse_error_detail', params: {
          'error': e is StateError ? e.message : '$e',
        }),
        isError: true,
      );
    } finally {
      state = state.copyWith(isLoading: false);
    }
  }

  Future<bool> downloadVideo() async {
    final video = state.currentVideo;
    if (video == null) {
      Utils.showSnackbar(
        AppStrings.tr('error'),
        AppStrings.tr('home_parse_first'),
        isError: true,
      );
      return false;
    }

    try {
      state = state.copyWith(isLoading: true);

      final task = await _downloadRepository.addDownloadTask(
        video,
        quality: state.selectedQuality,
        format: state.selectedFormat,
      );

      if (task != null) {
        await _videoRepository.addToDownloadHistory(video);
        Utils.showSnackbar(
          AppStrings.tr('success'),
          AppStrings.tr('home_added_to_queue'),
        );
        state = state.copyWith(currentVideo: () => null);
        return true;
      } else {
        Utils.showSnackbar(
          AppStrings.tr('error'),
          AppStrings.tr('home_create_task_failed'),
          isError: true,
        );
        return false;
      }
    } catch (e) {
      Logger.e('下载视频时出错: $e');
      Utils.showSnackbar(
        AppStrings.tr('error'),
        e is StateError ? e.message : AppStrings.tr('home_download_error_detail', params: {'error': '$e'}),
        isError: true,
      );
      return false;
    } finally {
      state = state.copyWith(isLoading: false);
    }
  }

  void setQuality(String quality) {
    state = state.copyWith(selectedQuality: quality);
  }

  void setFormat(String format) {
    state = state.copyWith(selectedFormat: format);
  }

  Future<void> loadTrendingVideos() async {
    try {
      final videos = await _videoRepository.getTrendingVideos();
      state = state.copyWith(trendingVideos: videos);
    } catch (e) {
      Logger.e('加载热门视频时出错: $e');
    }
  }

  Future<void> refreshTrendingVideos() => loadTrendingVideos();

  void openVideoDetail(VideoModel video) {
    AppNavigator.toNamed(Routes.VIDEO_DETAIL, arguments: video);
  }
}

final homeProvider = NotifierProvider<HomeNotifier, HomeState>(
  HomeNotifier.new,
);
