import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/models/video_model.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_spacing.dart';
import '../../../theme/app_text_styles.dart';
import '../../../widgets/empty_state.dart';
import '../../../widgets/studio_widgets.dart';
import '../providers/favorites_provider.dart';
import 'package:tubesavely/app/core/i18n/app_strings.dart';
import 'package:tubesavely/app/core/i18n/locale_provider.dart';

class FavoritesView extends ConsumerWidget {
  const FavoritesView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(localeProvider);
    final favorites = ref.watch(favoritesProvider);
    final notifier = ref.read(favoritesProvider.notifier);

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(title: Text(AppStrings.tr('profile_favorites'))),
      body: SafeArea(
        top: false,
        child: favorites.isEmpty
            ? EmptyState(
                icon: Icons.bookmark_border_rounded,
                title: AppStrings.tr('favorites_empty_title'),
                subtitle: AppStrings.tr('favorites_empty_msg'),
              )
            : ListView.separated(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.pagePaddingHorizontal,
                  vertical: AppSpacing.md,
                ),
                itemCount: favorites.length,
                separatorBuilder: (_, __) =>
                    const SizedBox(height: AppSpacing.sm),
                itemBuilder: (context, index) =>
                    _buildFavoriteCard(context, favorites[index], notifier),
              ),
      ),
    );
  }

  Widget _buildFavoriteCard(
    BuildContext context,
    VideoModel video,
    FavoritesNotifier notifier,
  ) {
    return StudioCard(
      onTap: () => notifier.openVideoDetail(video),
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
            tooltip: AppStrings.tr('favorite_remove'),
            icon: const Icon(
              Icons.bookmark_remove_outlined,
              size: 20,
              color: AppColors.error,
            ),
            onPressed: () => notifier.removeFavorite(video),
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
