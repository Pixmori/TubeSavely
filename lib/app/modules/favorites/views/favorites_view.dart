import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../data/models/video_model.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_spacing.dart';
import '../../../theme/app_text_styles.dart';
import '../../../widgets/empty_state.dart';
import '../../../widgets/studio_widgets.dart';
import '../controllers/favorites_controller.dart';
import 'package:tubesavely/app/core/i18n/app_strings.dart';

class FavoritesView extends GetView<FavoritesController> {
  const FavoritesView({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(title: Text(AppStrings.tr('profile_favorites'))),
      body: SafeArea(
        top: false,
        child: Obx(() {
          if (controller.favorites.isEmpty) {
            return EmptyState(
              icon: Icons.bookmark_border_rounded,
              title: AppStrings.tr('favorites_empty_title'),
              subtitle: AppStrings.tr('favorites_empty_msg'),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.pagePaddingHorizontal,
              vertical: AppSpacing.md,
            ),
            itemCount: controller.favorites.length,
            separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.sm),
            itemBuilder: (context, index) =>
                _buildFavoriteCard(context, controller.favorites[index]),
          );
        }),
      ),
    );
  }

  Widget _buildFavoriteCard(BuildContext context, VideoModel video) {
    return StudioCard(
      onTap: () => controller.openVideoDetail(video),
      padding: const EdgeInsets.all(10),
      borderRadius: 14,
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              width: 100,
              height: 60,
              child: video.thumbnail != null && video.thumbnail!.isNotEmpty
                  ? CachedNetworkImage(
                      imageUrl: video.thumbnail!,
                      fit: BoxFit.cover,
                      errorWidget: (_, __, ___) => _thumbFallback(context),
                    )
                  : _thumbFallback(context),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  video.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: context.appTextPrimary,
                    fontWeight: FontWeight.w600,
                    height: 1.25,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    StudioStatusBadge(
                      label: (video.platform ?? 'media').toUpperCase(),
                      color: AppColors.primary,
                    ),
                    if (video.author != null && video.author!.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          video.author!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.labelSmall.copyWith(
                            color: context.appTextSecondary,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: '取消收藏',
            icon: const Icon(
              Icons.bookmark_remove_outlined,
              size: 20,
              color: AppColors.error,
            ),
            onPressed: () => controller.removeFavorite(video),
          ),
        ],
      ),
    );
  }

  Widget _thumbFallback(BuildContext context) {
    return Container(
      color: Theme.of(context).colorScheme.surfaceContainer,
      child: Icon(
        Icons.movie_outlined,
        size: 24,
        color: context.appTextSecondary,
      ),
    );
  }
}
