import 'package:get/get.dart';

import '../../../data/models/video_model.dart';
import '../../../data/providers/storage_provider.dart';
import '../../../routes/app_pages.dart';
import '../../../utils/utils.dart';

class FavoritesController extends GetxController {
  final StorageProvider _storageProvider = Get.find<StorageProvider>();

  final RxList<VideoModel> favorites = <VideoModel>[].obs;

  @override
  void onInit() {
    super.onInit();
    loadFavorites();
  }

  void loadFavorites() {
    favorites.assignAll(_storageProvider.getFavoriteVideos());
  }

  Future<void> removeFavorite(VideoModel video) async {
    await _storageProvider.toggleFavoriteVideo(video);
    loadFavorites();
    Utils.showSnackbar('成功', '已取消收藏');
  }

  Future<void> openVideoDetail(VideoModel video) async {
    await Get.toNamed(Routes.VIDEO_DETAIL, arguments: video);
    loadFavorites();
  }
}
