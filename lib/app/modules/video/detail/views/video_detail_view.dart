import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../../../../core/i18n/app_strings.dart';
import '../../../../core/navigation/app_navigator.dart';
import '../../../../data/models/video_model.dart';
import '../../../../routes/app_routes.dart';
import '../../../../services/media_download_request.dart';
import '../../../../services/video_player_service.dart';
import '../../../../services/video_thumbnail_service.dart';
import '../../../../theme/app_colors.dart';
import '../../../../theme/app_spacing.dart';
import '../../../../theme/app_text_styles.dart';
import '../../../../utils/utils.dart';
import '../../../../widgets/studio_widgets.dart';
import '../controllers/video_detail_controller.dart';

/// 视频详情与下载规格选择页 (Studio Obsidian & Alabaster)
class VideoDetailView extends StatefulWidget {
  final VideoModel? initialVideo;

  const VideoDetailView({super.key, this.initialVideo});

  @override
  State<VideoDetailView> createState() => _VideoDetailViewState();
}

class _VideoDetailViewState extends State<VideoDetailView> {
  late final VideoDetailController controller;
  bool _argsChecked = false;

  @override
  void initState() {
    super.initState();
    controller = VideoDetailController(initialVideo: widget.initialVideo);
    controller.addListener(_onControllerChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_argsChecked && controller.video == null) {
      _argsChecked = true;
      final routeArgs = ModalRoute.of(context)?.settings.arguments;
      if (routeArgs is VideoModel) {
        controller.setVideo(routeArgs);
        if (routeArgs.formats.isEmpty && routeArgs.qualities.isEmpty) {
          controller.ensureParsed(silent: true);
        }
      }
    }
  }

  void _onControllerChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    controller.removeListener(_onControllerChanged);
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final favored = controller.isFavorite;
    final video = controller.video;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(AppStrings.tr('detail_title')),
        actions: [
          IconButton(
            tooltip: AppStrings.tr('share'),
            icon: const Icon(Icons.ios_share_rounded, size: 20),
            onPressed: controller.shareVideo,
          ),
          IconButton(
            tooltip: favored ? AppStrings.tr('favorite_remove') : AppStrings.tr('favorite_add'),
            icon: Icon(
              favored
                  ? Icons.bookmark_rounded
                  : Icons.bookmark_border_rounded,
              size: 21,
              color: favored ? AppColors.primary : null,
            ),
            onPressed: controller.favoriteVideo,
          ),
        ],
      ),
      body: video == null
          ? Center(
              child: Text(
                AppStrings.tr('detail_no_video_info'),
                style: AppTextStyles.bodyMedium.copyWith(
                  color: context.appTextSecondary,
                ),
              ),
            )
          : Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(AppSpacing.pagePaddingHorizontal),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildMediaPreview(context),
                    const SizedBox(height: AppSpacing.lg),
                    _buildVideoMetaCard(context),
                    const SizedBox(height: AppSpacing.lg),
                    _buildOptionsCard(context),
                    const SizedBox(height: AppSpacing.lg),
                  ],
                ),
              ),
            ),
            _buildStickyBottomBar(context),
          ],
        ),
    );
  }

  // ==================== 1. 16:9 媒体预览 / 播放器 ====================
  Widget _buildMediaPreview(BuildContext context) {
    final video = controller.video!;

    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: Container(
          color: Colors.black,
          child: Builder(builder: (context) {
            if (controller.isPlaying ||
                controller.playerStatus == PlayerStatus.loading ||
                controller.playerStatus == PlayerStatus.paused) {
              return Stack(
                children: [
                  Positioned.fill(
                    child: Video(
                      controller: controller.videoController,
                      controls: controller.canSeek
                          ? AdaptiveVideoControls
                          : (_) => const SizedBox.shrink(),
                    ),
                  ),
                  if (controller.playerStatus == PlayerStatus.loading)
                    const Positioned.fill(
                      child: Center(
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2.5,
                        ),
                      ),
                    ),
                  Positioned.fill(
                    child: GestureDetector(
                      onTap: controller.toggleControls,
                      onDoubleTap: controller.togglePlayPause,
                      behavior: HitTestBehavior.opaque,
                      child: const SizedBox.expand(),
                    ),
                  ),
                  if (controller.showControls)
                    Positioned(
                      left: 8,
                      right: 8,
                      bottom: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            IconButton(
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                              icon: Icon(
                                controller.isPlaying
                                    ? Icons.pause_rounded
                                    : Icons.play_arrow_rounded,
                                color: Colors.white,
                                size: 22,
                              ),
                              onPressed: controller.togglePlayPause,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              controller.getFormattedPosition(),
                              style: AppTextStyles.dataSmall.copyWith(
                                color: Colors.white,
                                fontSize: 11,
                              ),
                            ),
                            Expanded(
                              child: SliderTheme(
                                data: SliderTheme.of(context).copyWith(
                                  trackHeight: 2.5,
                                  thumbShape: const RoundSliderThumbShape(
                                    enabledThumbRadius: 5,
                                  ),
                                ),
                                child: Slider(
                                  value: controller.duration > 0
                                      ? (controller.position /
                                              controller.duration)
                                          .clamp(0.0, 1.0)
                                      : 0.0,
                                  activeColor: AppColors.primary,
                                  inactiveColor: Colors.white24,
                                  onChanged: controller.canSeek
                                      ? (v) => controller.seekTo(
                                            v * controller.duration,
                                          )
                                      : null,
                                ),
                              ),
                            ),
                            Text(
                              controller.getFormattedDuration(),
                              style: AppTextStyles.dataSmall.copyWith(
                                color: Colors.white70,
                                fontSize: 11,
                              ),
                            ),
                            const SizedBox(width: 6),
                            IconButton(
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                              icon: Icon(
                                controller.isMuted
                                    ? Icons.volume_off_rounded
                                    : Icons.volume_up_rounded,
                                color: Colors.white,
                                size: 18,
                              ),
                              onPressed: controller.toggleMute,
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              );
            }

            return Stack(
              fit: StackFit.expand,
              children: [
                VideoThumbnailService.isLocalPath(video.thumbnail)
                    ? Image.file(
                        File(video.thumbnail!),
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Container(
                          color: AppColorTokens.dark.surface,
                          child: const Icon(
                            Icons.movie_outlined,
                            color: Colors.white54,
                            size: 40,
                          ),
                        ),
                      )
                    : CachedNetworkImage(
                        imageUrl: video.thumbnail ?? '',
                        fit: BoxFit.cover,
                        errorWidget: (_, __, ___) => Container(
                          color: AppColorTokens.dark.surface,
                          child: const Icon(
                            Icons.movie_outlined,
                            color: Colors.white54,
                            size: 40,
                          ),
                        ),
                      ),
                Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.transparent,
                        Colors.black.withValues(alpha: 0.55),
                      ],
                    ),
                  ),
                ),
                Center(
                  child: Material(
                    color: Colors.black.withValues(alpha: 0.55),
                    shape: const CircleBorder(),
                    child: InkWell(
                      onTap: controller.playVideo,
                      customBorder: const CircleBorder(),
                      child: Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.35),
                            width: 1.5,
                          ),
                        ),
                        child: const Icon(
                          Icons.play_arrow_rounded,
                          color: Colors.white,
                          size: 32,
                        ),
                      ),
                    ),
                  ),
                ),
                if ((video.duration ?? 0) > 0)
                  Positioned(
                    right: 10,
                    bottom: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.72),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        Utils.formatDuration(
                          Duration(seconds: video.duration!),
                        ),
                        style: AppTextStyles.dataSmall.copyWith(
                          color: Colors.white,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ),
              ],
            );
          }),
        ),
      ),
    );
  }

  // ==================== 2. 视频信息卡 ====================
  Widget _buildVideoMetaCard(BuildContext context) {
    final video = controller.video!;

    return SizedBox(
      width: double.infinity,
      child: StudioCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
          Row(
            children: [
              if (video.platform != null && video.platform!.isNotEmpty) ...[
                StudioStatusBadge(
                  label: video.platform!,
                  color: AppColors.primary,
                ),
                const SizedBox(width: 8),
              ],
              if (video.author != null && video.author!.isNotEmpty)
                Expanded(
                  child: Text(
                    video.author!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.labelMedium.copyWith(
                      color: context.appTextSecondary,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            video.title,
            style: AppTextStyles.titleMedium.copyWith(
              color: context.appTextPrimary,
              fontWeight: FontWeight.w700,
              height: 1.35,
            ),
          ),
        ],
      ),
    ),
    );
  }

  // ==================== 3. 清晰度与格式选择 ====================
  Widget _buildOptionsCard(BuildContext context) {
    final video = controller.video!;
    final qualityLabels = video.qualities.isNotEmpty
        ? video.qualities.map((q) => q.label).toSet().toList()
        : const ['1080P', '720P', '480P'];
    final isYouTube = (video.platform ?? '').toLowerCase() == 'youtube' ||
        video.url.toLowerCase().contains('youtube.com/') ||
        video.url.toLowerCase().contains('youtu.be/');
    final formatLabels = video.formats.isNotEmpty
        ? video.formats
            .map((f) => isYouTube && (f.vcodec ?? '').toLowerCase() == 'none'
                ? 'MP3'
                : f.label)
            .toSet()
            .toList()
        : const ['MP4', 'MKV', 'MP3'];

    return SizedBox(
      width: double.infinity,
      child: StudioCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
          if (controller.isParsing)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: Row(
                children: [
                  const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    AppStrings.tr('detail_parsing_streams'),
                    style: AppTextStyles.labelSmall.copyWith(
                      color: AppColors.primary,
                    ),
                  ),
                ],
              ),
            ),
          Text(
            AppStrings.tr('detail_resolution'),
            style: AppTextStyles.titleSmall.copyWith(
              color: context.appTextPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: qualityLabels.map((label) {
              final selected = controller.selectedQuality == label;
              return _buildOptionChip(
                context: context,
                label: label,
                isSelected: selected,
                onTap: () => controller.setQuality(label),
              );
            }).toList(),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            AppStrings.tr('ws_meta_format'),
            style: AppTextStyles.titleSmall.copyWith(
              color: context.appTextPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: formatLabels.map((label) {
              final selected = controller.selectedFormat == label;
              return _buildOptionChip(
                context: context,
                label: label,
                isSelected: selected,
                onTap: () => controller.setFormat(label),
              );
            }).toList(),
          ),
        ],
      ),
    ),
    );
  }

  Widget _buildOptionChip({
    required BuildContext context,
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: AnimatedContainer(
        duration: AppSpacing.durationFast,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.primary.withValues(alpha: 0.14)
              : context.appInputFill,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected ? AppColors.primary : context.appBorder,
            width: isSelected ? 1.4 : 1,
          ),
        ),
        child: Text(
          label,
          style: AppTextStyles.dataSmall.copyWith(
            color: isSelected ? AppColors.primary : context.appTextPrimary,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }

  // ==================== 4. 吸底下载操作栏 ====================
  Widget _buildStickyBottomBar(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.pagePaddingHorizontal,
        AppSpacing.md,
        AppSpacing.pagePaddingHorizontal,
        AppSpacing.md,
      ),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(
          top: BorderSide(color: context.appBorder, width: 1),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            IconButton.outlined(
              tooltip: AppStrings.tr('detail_format_convert'),
              onPressed: () => AppNavigator.toNamed(Routes.CONVERT),
              icon: const Icon(Icons.swap_horiz_rounded, size: 20),
              style: IconButton.styleFrom(
                side: BorderSide(color: context.appBorder),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                minimumSize: const Size(46, 46),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Builder(builder: (context) {
                final q = controller.selectedQuality;
                final f = controller.selectedFormat;
                final video = controller.video;
                final estimatedBytes = video != null
                    ? MediaDownloadRequest.estimateBytes(
                        video,
                        quality: q,
                        format: f,
                      )
                    : 0;
                final sizeText = estimatedBytes > 0
                    ? Utils.formatFileSize(estimatedBytes)
                    : '';
                final baseLabel = AppStrings.tr(
                  'detail_download_btn',
                  params: {'format': f, 'quality': q},
                );
                return StudioPrimaryButton(
                  height: 46,
                  label: controller.isDownloading
                      ? AppStrings.tr('detail_adding_queue')
                      : (sizeText.isNotEmpty
                          ? '$baseLabel · $sizeText'
                          : baseLabel),
                  icon: Icons.download_rounded,
                  isLoading: controller.isDownloading,
                  onPressed: controller.downloadVideo,
                );
              }),
            ),
          ],
        ),
      ),
    );
  }
}
