import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/navigation/app_navigator.dart';
import '../../../core/providers/app_services_providers.dart';
import '../../../data/models/video_model.dart';
import '../../../routes/app_routes.dart';
import '../../../services/video_thumbnail_service.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_spacing.dart';
import '../../../theme/app_text_styles.dart';
import '../../../utils/utils.dart';
import '../../../widgets/adaptive/adaptive_scaffold.dart';
import '../../../widgets/adaptive/responsive_layout.dart';
import '../../../widgets/skeleton/skeleton_loading.dart';
import '../../../widgets/studio_widgets.dart';
import '../providers/home_provider.dart';
import 'package:tubesavely/app/core/i18n/app_strings.dart';
import 'package:tubesavely/app/core/i18n/locale_provider.dart';

/// 首页视图 (Studio Obsidian & Alabaster 极简媒体工作室风)
class HomeView extends ConsumerStatefulWidget {
  const HomeView({super.key});

  @override
  ConsumerState<HomeView> createState() => _HomeViewState();
}

class _HomeViewState extends ConsumerState<HomeView> {
  final TextEditingController _urlController = TextEditingController();
  bool _hasUrlText = false;

  @override
  void initState() {
    super.initState();
    _urlController.addListener(() {
      final nonEmpty = _urlController.text.trim().isNotEmpty;
      if (nonEmpty != _hasUrlText && mounted) {
        setState(() => _hasUrlText = nonEmpty);
      }
    });
  }

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  Future<void> _pasteAndParse() async {
    final notifier = ref.read(homeProvider.notifier);
    final clip = ref.read(homeProvider).clipboardUrl;
    if (clip != null && clip.isNotEmpty) {
      _urlController.text = clip;
      notifier.clearClipboardSuggestion();
      await notifier.parseVideo(clip);
      return;
    }
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (text.isNotEmpty) {
      _urlController.text = text;
      notifier.clearClipboardSuggestion();
      await notifier.parseVideo(text);
    } else {
      Utils.showSnackbar(
        AppStrings.tr('tips'),
        AppStrings.tr('home_clipboard_no_valid_url'),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(localeProvider);
    ref.watch(homeProvider);
    final homeNotifier = ref.read(homeProvider.notifier);

    return AdaptiveScaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () =>
              homeNotifier.checkClipboard(currentInput: _urlController.text),
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.pagePaddingHorizontal,
              vertical: AppSpacing.md,
            ),
            child: ResponsiveBuilder(
              builder: (context, screenType) {
                final isCompact = screenType == AppScreenType.compact;
                return ResponsiveContainer(
                  maxWidth: 1080,
                  child: isCompact
                      ? _buildMobileLayout(context)
                      : _buildDesktopLayout(context),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  // ==================== 移动端极简流式工作台 ====================
  Widget _buildMobileLayout(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildTopHeader(context),
        const SizedBox(height: AppSpacing.lg),
        _buildHeroParseCard(context),
        const SizedBox(height: AppSpacing.lg),
        _buildParsedQuickResult(context),
        _buildToolsSection(context),
        const SizedBox(height: AppSpacing.xl),
        _buildTrendingSection(context),
        _buildPlatformsSection(context),
        const SizedBox(height: AppSpacing.xl),
      ],
    );
  }

  // ==================== 桌面端多列分栏布局 ====================
  Widget _buildDesktopLayout(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildTopHeader(context),
        const SizedBox(height: AppSpacing.lg),
        _buildHeroParseCard(context),
        const SizedBox(height: AppSpacing.lg),
        _buildParsedQuickResult(context),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildTrendingSection(context),
                  _buildPlatformsSection(context),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.xl),
            Expanded(
              flex: 2,
              child: _buildToolsSection(context),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xl),
      ],
    );
  }

  // ==================== 1. 顶部极简品牌栏 ====================
  Widget _buildTopHeader(BuildContext context) {
    final userService = ref.read(userServiceProvider);

    return Row(
      children: [
        SizedBox(
          width: 36,
          height: 36,
          child: Image.asset(
            'assets/images/ic_logo.png',
            fit: BoxFit.contain,
          ),
        ),
        const SizedBox(width: 10),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'TubeSavely',
              style: AppTextStyles.titleMedium.copyWith(
                color: context.appTextPrimary,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.3,
              ),
            ),
            Text(
              AppStrings.tr('home_subtitle'),
              style: AppTextStyles.labelSmall.copyWith(
                color: context.appTextSecondary,
              ),
            ),
          ],
        ),
        const Spacer(),
        ListenableBuilder(
          listenable: userService,
          builder: (context, _) {
            final isLoggedIn = userService.isLoggedIn.value;
            final user = userService.currentUser.value;
            return InkWell(
              onTap: () {
                if (!isLoggedIn) {
                  AppNavigator.toNamed(Routes.LOGIN);
                }
              },
            borderRadius: BorderRadius.circular(AppSpacing.radiusRound),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainer,
                borderRadius: BorderRadius.circular(AppSpacing.radiusRound),
                border: Border.all(color: context.appBorder, width: 1),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: isLoggedIn
                          ? AppColors.success
                          : AppColors.warning,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    isLoggedIn ? (user?.username ?? AppStrings.tr('user')) : AppStrings.tr('home_not_logged_in'),
                    style: AppTextStyles.labelSmall.copyWith(
                      color: context.appTextPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }

  // ==================== 2. Hero 解析工作舱 ====================
  Widget _buildHeroParseCard(BuildContext context) {

    return StudioCard(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                AppStrings.tr('home_paste_title'),
                style: AppTextStyles.titleSmall.copyWith(
                  color: context.appTextPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: _pasteAndParse,
                icon: const Icon(Icons.content_paste_go_rounded, size: 15),
                label: Text(AppStrings.tr('home_paste_btn'), style: const TextStyle(fontSize: 12)),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),

          // 极简输入容器
          Container(
            decoration: BoxDecoration(
              color: context.appInputFill,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: context.appBorder, width: 1),
            ),
            child: Row(
              children: [
                const SizedBox(width: 12),
                Icon(
                  Icons.link_rounded,
                  color: context.appTextSecondary,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _urlController,
                    maxLines: 1,
                    textInputAction: TextInputAction.go,
                    onSubmitted: (_) => ref
                        .read(homeProvider.notifier)
                        .parseVideo(_urlController.text),
                    style: AppTextStyles.bodyMedium.copyWith(
                      color: context.appTextPrimary,
                    ),
                    decoration: InputDecoration(
                      hintText: AppStrings.tr('home_input_hint'),
                      hintStyle: AppTextStyles.bodySmall.copyWith(
                        color: context.appTextSecondary,
                      ),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      filled: false,
                      contentPadding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
                if (!_hasUrlText)
                  const SizedBox(width: 8)
                else
                  IconButton(
                    icon: Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: context.appTextSecondary,
                    ),
                    tooltip: AppStrings.tr('clear'),
                    onPressed: () {
                      _urlController.clear();
                      ref.read(homeProvider.notifier).clearCurrentVideo();
                    },
                  ),
              ],
            ),
          ),

          // 剪贴板智能嗅探胶囊
          Builder(builder: (context) {
            final clip = ref.watch(homeProvider).clipboardUrl;
            if (clip == null) return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.only(top: AppSpacing.sm),
              child: InkWell(
                onTap: _pasteAndParse,
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: AppColors.primary.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.auto_awesome_rounded,
                        size: 15,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          AppStrings.tr('home_detected_link', params: {'url': clip}),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.labelSmall.copyWith(
                            color: AppColors.primary,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        AppStrings.tr('home_parse_now'),
                        style: AppTextStyles.labelSmall.copyWith(
                          color: AppColors.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),

          const SizedBox(height: AppSpacing.md),

          // 渐变主解析按钮
          Builder(builder: (context) {
            final isLoading = ref.watch(homeProvider).isLoading;
            return SizedBox(
              width: double.infinity,
              child: StudioPrimaryButton(
                label: isLoading ? AppStrings.tr('home_parsing') : AppStrings.tr('home_parse_video'),
                icon: Icons.bolt_rounded,
                isLoading: isLoading,
                onPressed: () => ref
                    .read(homeProvider.notifier)
                    .parseVideo(_urlController.text),
              ),
            );
          }),
        ],
      ),
    );
  }

  // ==================== 3. 即席解析结果卡 ====================
  Widget _buildParsedQuickResult(BuildContext context) {
    return Builder(builder: (context) {
      final homeState = ref.watch(homeProvider);
      final isLoading = homeState.isLoading;
      final video = homeState.currentVideo;

      if (isLoading && video == null) {
        return const Padding(
          padding: EdgeInsets.only(bottom: AppSpacing.xl),
          child: VideoParseSkeletonCard(),
        );
      }

      if (video == null) return const SizedBox.shrink();

      return Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.xl),
        child: StudioCard(
          borderColor: AppColors.primary.withValues(alpha: 0.35),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  StudioStatusBadge(
                    label: AppStrings.tr('home_parse_ready'),
                    color: AppColors.success,
                    icon: Icons.check_circle_rounded,
                  ),
                  const Spacer(),
                  if (video.platform != null && video.platform!.isNotEmpty)
                    StudioStatusBadge(
                      label: video.platform!,
                      color: AppColors.info,
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: SizedBox(
                      width: 112,
                      height: 64,
                      child: VideoThumbnailService.isLocalPath(video.thumbnail)
                          ? Image.file(
                              File(video.thumbnail!),
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Container(
                                color: Theme.of(context)
                                    .colorScheme
                                    .surfaceContainer,
                                child: Icon(
                                  Icons.movie_outlined,
                                  color: context.appTextSecondary,
                                ),
                              ),
                            )
                          : CachedNetworkImage(
                              imageUrl: video.thumbnail ?? '',
                              fit: BoxFit.cover,
                              errorWidget: (_, __, ___) => Container(
                                color: Theme.of(context)
                                    .colorScheme
                                    .surfaceContainer,
                                child: Icon(
                                  Icons.movie_outlined,
                                  color: context.appTextSecondary,
                                ),
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          video.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.titleSmall.copyWith(
                            color: context.appTextPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          (video.duration ?? 0) > 0
                              ? '${video.author ?? AppStrings.tr('unknown_author')} · ${Utils.formatDuration(Duration(seconds: video.duration!))}'
                              : (video.author ?? AppStrings.tr('unknown_author')),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.dataSmall.copyWith(
                            color: context.appTextSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () =>
                          ref.read(homeProvider.notifier).openVideoDetail(video),
                      icon: const Icon(Icons.tune_rounded, size: 16),
                      label: Text(AppStrings.tr('home_select_quality_format')),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: StudioPrimaryButton(
                      height: 42,
                      label: AppStrings.tr('home_direct_download'),
                      icon: Icons.download_rounded,
                      onPressed: () async {
                        final ok = await ref
                            .read(homeProvider.notifier)
                            .downloadVideo();
                        if (ok && mounted) {
                          _urlController.clear();
                        }
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    });
  }

  // ==================== 4. 媒体工具快捷入口 ====================
  Widget _buildToolsSection(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          AppStrings.tr('home_media_tools'),
          style: AppTextStyles.titleSmall.copyWith(
            color: context.appTextPrimary,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            Expanded(
              child: _buildToolCard(
                context: context,
                icon: Icons.swap_horiz_rounded,
                title: AppStrings.tr('home_format_convert'),
                subtitle: 'MP4 · MKV · MP3',
                color: AppColors.info,
                onTap: () => AppNavigator.toNamed(Routes.CONVERT),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: _buildToolCard(
                context: context,
                icon: Icons.compress_rounded,
                title: AppStrings.tr('home_video_compress'),
                subtitle: AppStrings.tr('home_video_compress_sub'),
                color: AppColors.success,
                onTap: () => AppNavigator.toNamed(Routes.COMPRESS),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildToolCard({
    required BuildContext context,
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    required VoidCallback onTap,
  }) {
    return StudioCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTextStyles.titleSmall.copyWith(
                    color: context.appTextPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.labelSmall.copyWith(
                    color: context.appTextSecondary,
                    fontSize: 10,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ==================== 5. 热门视频推荐 ====================
  Widget _buildTrendingSection(BuildContext context) {
    final videos = ref.watch(homeProvider).trendingVideos;
    if (videos.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                AppStrings.tr('home_hot_examples'),
                style: AppTextStyles.titleSmall.copyWith(
                  color: context.appTextPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              Text(
                AppStrings.tr('home_tap_to_view'),
                style: AppTextStyles.labelSmall.copyWith(
                  color: context.appTextSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          SizedBox(
            height: 186,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: videos.length,
              separatorBuilder: (_, __) =>
                  const SizedBox(width: AppSpacing.md),
              itemBuilder: (context, index) =>
                  _buildTrendingCard(context, videos[index]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTrendingCard(BuildContext context, VideoModel video) {
    return SizedBox(
      width: 176,
      child: StudioCard(
        onTap: () => ref.read(homeProvider.notifier).openVideoDetail(video),
        padding: EdgeInsets.zero,
        borderRadius: 14,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(14),
              ),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: VideoThumbnailService.isLocalPath(video.thumbnail)
                    ? Image.file(
                        File(video.thumbnail!),
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Container(
                          color: Theme.of(context).colorScheme.surfaceContainer,
                          child: Icon(
                            Icons.movie_creation_outlined,
                            color: context.appTextSecondary,
                          ),
                        ),
                      )
                    : CachedNetworkImage(
                        imageUrl: video.thumbnail ?? '',
                        fit: BoxFit.cover,
                        errorWidget: (_, __, ___) => Container(
                          color: Theme.of(context).colorScheme.surfaceContainer,
                          child: Icon(
                            Icons.movie_creation_outlined,
                            color: context.appTextSecondary,
                          ),
                        ),
                      ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Text(
                        video.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.labelMedium.copyWith(
                          color: context.appTextPrimary,
                          fontWeight: FontWeight.w600,
                          height: 1.25,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      video.author ?? AppStrings.tr('creator'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.labelSmall.copyWith(
                        color: context.appTextSecondary,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ==================== 6. 支持平台标签 ====================
  Widget _buildPlatformsSection(BuildContext context) {
    return Builder(builder: (context) {
      final platforms = ref.watch(homeProvider).supportedPlatforms;
      if (platforms.isEmpty) return const SizedBox.shrink();
      final preview = platforms.take(12).toList();

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                AppStrings.tr('home_supported_platforms'),
                style: AppTextStyles.titleSmall.copyWith(
                  color: context.appTextPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              InkWell(
                onTap: () => _showAllPlatformsSheet(context, platforms),
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        AppStrings.tr('home_view_all_count', params: {'count': '${platforms.length}'}),
                        style: AppTextStyles.bodySmall.copyWith(
                          color: AppColors.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 2),
                      const Icon(
                        Icons.chevron_right_rounded,
                        size: 16,
                        color: AppColors.primary,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: preview
                .map((platform) => _buildPlatformChip(context, platform))
                .toList(),
          ),
        ],
      );
    });
  }

  Widget _buildPlatformChip(
      BuildContext context, Map<String, dynamic> platform) {
    final name = platform['name']?.toString() ?? 'Unknown';
    final key = (platform['key']?.toString() ?? name).toLowerCase();
    final rawColor = platform['color'];
    final color = rawColor is int ? Color(rawColor) : _platformColor(key);
    final icon = _platformIcon(key);

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: 7,
      ),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusRound),
        border: Border.all(color: context.appBorder, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 12, color: color),
          ),
          const SizedBox(width: 6),
          Text(
            name,
            style: AppTextStyles.labelSmall.copyWith(
              color: context.appTextPrimary,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  void _showAllPlatformsSheet(
      BuildContext context, List<Map<String, dynamic>> platforms) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.65,
        minChildSize: 0.4,
        maxChildSize: 0.88,
        builder: (_, scrollController) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: context.appBorder,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    AppStrings.tr('home_supported_platforms_count', params: {'count': '${platforms.length}'}),
                    style: AppTextStyles.titleMedium.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 20),
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Expanded(
                child: SingleChildScrollView(
                  controller: scrollController,
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: platforms
                        .map((p) => _buildPlatformChip(ctx, p))
                        .toList(),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  IconData _platformIcon(String key) {
    switch (key) {
      case 'youtube':
        return Icons.play_circle_filled_rounded;
      case 'bilibili':
        return Icons.live_tv_rounded;
      case 'tiktok':
        return Icons.music_note_rounded;
      case 'douyin':
      case '抖音':
        return Icons.music_video_rounded;
      case 'instagram':
        return Icons.camera_alt_rounded;
      case 'twitter':
      case 'x / twitter':
        return Icons.alternate_email_rounded;
      case 'xiaohongshu':
      case '小红书':
        return Icons.auto_stories_rounded;
      case 'kuaishou':
      case '快手':
        return Icons.bolt_rounded;
      case 'facebook':
        return Icons.public_rounded;
      case 'vimeo':
      case 'dailymotion':
      case 'niconico':
      case 'rutube':
      case 'youku':
      case 'iqiyi':
        return Icons.videocam_rounded;
      case 'twitch':
      case 'huya':
      case 'douyu':
        return Icons.sensors_rounded;
      case 'soundcloud':
      case 'spotify':
      case 'bandcamp':
      case 'qqmusic':
      case 'netease':
      case 'vevo':
        return Icons.headphones_rounded;
      case 'reddit':
      case 'linkedin':
      case 'pinterest':
      case 'tumblr':
      case 'vk':
      case 'weibo':
      case 'zhihu':
      case 'wechat':
        return Icons.forum_rounded;
      default:
        return Icons.link_rounded;
    }
  }

  Color _platformColor(String key) {
    switch (key) {
      case 'youtube':
        return const Color(0xFFFF0000);
      case 'bilibili':
        return const Color(0xFFFB7299);
      case 'tiktok':
        return const Color(0xFF00C2B8);
      case 'douyin':
      case '抖音':
        return const Color(0xFFFE2C55);
      case 'instagram':
        return const Color(0xFFE1306C);
      case 'twitter':
      case 'x / twitter':
        return const Color(0xFF1DA1F2);
      case 'xiaohongshu':
      case '小红书':
        return const Color(0xFFFF2442);
      case 'kuaishou':
      case '快手':
        return const Color(0xFFFF4906);
      case 'facebook':
        return const Color(0xFF1877F2);
      case 'vimeo':
        return const Color(0xFF1AB7EA);
      case 'twitch':
        return const Color(0xFF9146FF);
      default:
        return AppColors.primary;
    }
  }
}
