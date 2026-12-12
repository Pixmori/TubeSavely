import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/navigation/app_navigator.dart';
import '../../../core/providers/app_services_providers.dart' as providers;
import '../../../data/models/video_model.dart';
import '../../../data/providers/storage_provider.dart';
import '../../../routes/app_routes.dart';
import '../../../utils/utils.dart';

class FavoritesNotifier extends Notifier<List<VideoModel>> {
  StorageProvider get _storageProvider =>
      ref.read(providers.storageProvider);

  @override
  List<VideoModel> build() {
    return _storageProvider.getFavoriteVideos();
  }

  void loadFavorites() {
    state = _storageProvider.getFavoriteVideos();
  }

  Future<void> removeFavorite(VideoModel video) async {
    await _storageProvider.toggleFavoriteVideo(video);
    loadFavorites();
    Utils.showSnackbar('成功', '已取消收藏');
  }

  Future<void> openVideoDetail(VideoModel video) async {
    await AppNavigator.toNamed(Routes.VIDEO_DETAIL, arguments: video);
    loadFavorites();
  }
}

final favoritesProvider =
    NotifierProvider.autoDispose<FavoritesNotifier, List<VideoModel>>(
  FavoritesNotifier.new,
);
