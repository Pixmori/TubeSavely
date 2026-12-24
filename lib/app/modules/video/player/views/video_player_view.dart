import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:tubesavely/app/core/i18n/app_strings.dart';
import 'package:tubesavely/app/core/navigation/app_navigator.dart';
import 'package:tubesavely/app/services/video_player_service.dart';
import 'package:tubesavely/app/theme/app_colors.dart';
import 'package:tubesavely/app/theme/app_text_styles.dart';
import 'package:tubesavely/app/widgets/adaptive/adaptive_scaffold.dart';

import '../controllers/video_player_controller.dart';

/// 视频播放页面
class VideoPlayerView extends StatefulWidget {
  final Object? initialArguments;

  const VideoPlayerView({super.key, this.initialArguments});

  @override
  State<VideoPlayerView> createState() => _VideoPlayerViewState();
}

class _VideoPlayerViewState extends State<VideoPlayerView> {
  late final VideoPlayerController controller;
  bool _argsChecked = false;

  @override
  void initState() {
    super.initState();
    controller = VideoPlayerController(
      initialArguments: widget.initialArguments,
    );
    controller.addListener(_onChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_argsChecked && widget.initialArguments == null) {
      _argsChecked = true;
      final args = ModalRoute.of(context)?.settings.arguments;
      if (args != null) {
        controller.handleArguments(args);
      }
    }
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    controller.removeListener(_onChanged);
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 如果是全屏模式，则设置为横屏
    if (controller.isFullscreen) {
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } else {
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
      ]);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }

    return AdaptiveScaffold(
      backgroundColor: Colors.black,
      appBar: null, // 移除顶部AppBar，只使用视频控制器中的顶部控制栏
      body: _buildBody(),
    );
  }

  /// 构建页面主体
  Widget _buildBody() {
    return Stack(
      children: [
        // 视频播放器
        Center(
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: Video(
              controller: controller.videoController,
              controls: controller.canSeek
                  ? AdaptiveVideoControls
                  : (_) => const SizedBox.shrink(),
            ),
          ),
        ),

        // 点击区域，用于显示/隐藏控制器
        Positioned.fill(
          child: GestureDetector(
            onTap: controller.toggleControls,
            behavior: HitTestBehavior.translucent,
            child: Container(color: Colors.transparent),
          ),
        ),

        // 控制器
        if (controller.showControls) _buildControls(),

        // 加载指示器
        if (controller.status == PlayerStatus.loading)
          const Center(
            child: CircularProgressIndicator(
              color: AppColors.accent,
            ),
          ),

        // 错误提示
        if (controller.status == PlayerStatus.error)
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.error_outline,
                  color: Colors.red,
                  size: 48,
                ),
                const SizedBox(height: 16),
                Text(
                  AppStrings.tr('player_play_error'),
                  style: AppTextStyles.bodyLarge.copyWith(color: Colors.white),
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.accent,
                  ),
                  child: Text(AppStrings.tr('back')),
                ),
              ],
            ),
          ),
      ],
    );
  }

  /// 构建控制器
  Widget _buildControls() {
    return Positioned.fill(
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.black.withAlpha(179), // 0.7 透明度
              Colors.transparent,
              Colors.transparent,
              Colors.black.withAlpha(179), // 0.7 透明度
            ],
            stops: const [0.0, 0.2, 0.8, 1.0],
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            // 顶部控制栏
            _buildTopControls(),

            // 中间控制按钮
            _buildCenterControls(),

            // 底部控制栏
            _buildBottomControls(),
          ],
        ),
      ),
    );
  }

  /// 构建顶部控制栏
  Widget _buildTopControls() {
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // 返回按钮
          IconButton(
            icon: const Icon(Icons.arrow_back, color: Colors.white),
            onPressed: () {
              if (controller.isFullscreen) {
                controller.toggleFullscreen();
              } else {
                Navigator.of(context).pop();
              }
            },
          ),

          // 视频标题
          Expanded(
            child: Text(
              controller.currentVideo?.title ?? AppStrings.tr('player_title_default'),
              style: AppTextStyles.titleMedium.copyWith(color: Colors.white),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
            ),
          ),

          // 更多按钮
          IconButton(
            icon: const Icon(Icons.more_vert, color: Colors.white),
            onPressed: () {
              // 显示更多选项菜单
              AppNavigator.showAppBottomSheet<void>(
                builder: (sheetContext) => Container(
                  padding: const EdgeInsets.symmetric(vertical: 16.0),
                  decoration: BoxDecoration(
                    color: Theme.of(sheetContext).colorScheme.surface,
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(16),
                      topRight: Radius.circular(16),
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // 标题
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16.0),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              AppStrings.tr('more_options'),
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.close),
                              onPressed: () => Navigator.of(sheetContext).pop(),
                            ),
                          ],
                        ),
                      ),

                      const Divider(),

                      // 选项列表
                      ListTile(
                        leading: const Icon(Icons.info_outline),
                        title: Text(AppStrings.tr('player_video_info')),
                        onTap: () {
                          Navigator.of(sheetContext).pop();
                          if (controller.currentVideo != null) {
                            final video = controller.currentVideo!;

                            AppNavigator.showAppDialog<void>(
                              builder: (dialogContext) => AlertDialog(
                                title: Text(AppStrings.tr('player_video_info')),
                                content: SingleChildScrollView(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(AppStrings.tr('player_meta_title', params: {'title': video.title})),
                                      const SizedBox(height: 8),
                                      Text(AppStrings.tr('player_meta_source', params: {'source': video.platform ?? ''})),
                                      if (video.author != null) ...[
                                        const SizedBox(height: 8),
                                        Text(AppStrings.tr('player_meta_author', params: {'author': video.author!})),
                                      ],
                                      if (video.duration != null) ...[
                                        const SizedBox(height: 8),
                                        Text(
                                            AppStrings.tr('player_meta_duration', params: {'duration': '${video.duration! ~/ 60}:${(video.duration! % 60).toString().padLeft(2, '0')}'})),
                                      ],
                                      const SizedBox(height: 8),
                                      Text('URL: ${video.url}'),
                                    ],
                                  ),
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.of(dialogContext).pop(),
                                    child: Text(AppStrings.tr('common_close')),
                                  ),
                                ],
                              ),
                            );
                          }
                        },
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  /// 构建中间控制按钮
  Widget _buildCenterControls() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        // 快退按钮
        IconButton(
          icon: const Icon(Icons.replay_10, color: Colors.white, size: 36),
          onPressed: controller.canSeek
              ? () => controller.seekTo(controller.position - 10)
              : null,
        ),

        const SizedBox(width: 16),

        // 播放/暂停按钮
        IconButton(
          icon: Icon(
            controller.status == PlayerStatus.playing
                ? Icons.pause
                : Icons.play_arrow,
            color: Colors.white,
            size: 48,
          ),
          onPressed: controller.togglePlayPause,
        ),

        const SizedBox(width: 16),

        // 快进按钮
        IconButton(
          icon: const Icon(Icons.forward_10, color: Colors.white, size: 36),
          onPressed: controller.canSeek
              ? () => controller.seekTo(controller.position + 10)
              : null,
        ),
      ],
    );
  }

  /// 构建底部控制栏
  Widget _buildBottomControls() {
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        children: [
          // 进度条
          _buildProgressBar(),

          const SizedBox(height: 8),

          // 底部按钮栏
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // 播放时间
              Text(
                '${controller.getFormattedPosition()} / ${controller.getFormattedDuration()}',
                style: AppTextStyles.bodyMedium.copyWith(color: Colors.white),
              ),

              // 右侧按钮组
              Row(
                children: [
                  // 静音按钮
                  IconButton(
                    icon: Icon(
                      controller.isMuted ? Icons.volume_off : Icons.volume_up,
                      color: Colors.white,
                    ),
                    onPressed: controller.toggleMute,
                  ),

                  // 全屏按钮
                  IconButton(
                    icon: Icon(
                      controller.isFullscreen
                          ? Icons.fullscreen_exit
                          : Icons.fullscreen,
                      color: Colors.white,
                    ),
                    onPressed: controller.toggleFullscreen,
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// 构建进度条
  Widget _buildProgressBar() {
    final canSeek = controller.canSeek && controller.duration > 0;
    final double value = controller.isDraggingProgress
        ? controller.dragProgress
        : (controller.duration > 0
            ? controller.position / controller.duration
            : 0.0);

    return SliderTheme(
      data: SliderThemeData(
        trackHeight: 4,
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
        activeTrackColor: AppColors.accent,
        inactiveTrackColor: Colors.white.withAlpha(77), // 0.3 透明度
        thumbColor: AppColors.accent,
        overlayColor: AppColors.accent.withAlpha(77), // 0.3 透明度
      ),
      child: Slider(
        value: value.clamp(0.0, 1.0),
        onChanged: canSeek ? controller.updateDragProgress : null,
        onChangeStart: canSeek ? controller.startDraggingProgress : null,
        onChangeEnd: canSeek ? (_) => controller.endDraggingProgress() : null,
      ),
    );
  }

  // 移除未使用的方法
}
