import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import '../../../data/models/video_model.dart';
import '../../../data/providers/storage_provider.dart';
import '../../../data/repositories/video_repository.dart';
import '../../../data/repositories/download_repository.dart';
import '../../../routes/app_pages.dart';
import '../../../services/user_service.dart';
import '../../../utils/constants.dart';
import '../../../utils/utils.dart';
import '../../../utils/logger.dart';

class HomeController extends GetxController {
  final VideoRepository _videoRepository = Get.find<VideoRepository>();
  final DownloadRepository _downloadRepository = Get.find<DownloadRepository>();
  final StorageProvider _storageProvider = Get.find<StorageProvider>();

  // 视频链接输入控制器
  final TextEditingController urlController = TextEditingController();

  // 剪贴板检测到的候选链接
  final RxnString clipboardUrl = RxnString();

  // 输入框文本是否非空
  final RxBool hasUrlText = false.obs;

  // 解析状态
  final RxBool isLoading = false.obs;

  // 当前视频
  final Rx<VideoModel?> currentVideo = Rx<VideoModel?>(null);

  // 选中的清晰度和格式
  final RxString selectedQuality = '1080P'.obs;
  final RxString selectedFormat = 'MP4'.obs;

  // 支持的平台
  final RxList<Map<String, dynamic>> supportedPlatforms =
      <Map<String, dynamic>>[].obs;

  // 热门视频
  final RxList<VideoModel> trendingVideos = <VideoModel>[].obs;

  @override
  void onInit() {
    super.onInit();
    Logger.d('HomeController initialized');
    urlController.addListener(() {
      hasUrlText.value = urlController.text.trim().isNotEmpty;
    });
    _loadSupportedPlatforms();
    _loadTrendingVideos();
    checkClipboard();
  }

  /// 检测剪贴板中的有效视频链接
  Future<void> checkClipboard() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final text = data?.text?.trim() ?? '';
      if (text.isNotEmpty &&
          Utils.isValidUrl(text) &&
          text != urlController.text.trim()) {
        clipboardUrl.value = text;
      } else {
        clipboardUrl.value = null;
      }
    } catch (_) {
      clipboardUrl.value = null;
    }
  }

  /// 一键粘贴并解析
  Future<void> pasteAndParse() async {
    if (clipboardUrl.value != null && clipboardUrl.value!.isNotEmpty) {
      urlController.text = clipboardUrl.value!;
      clipboardUrl.value = null;
      await parseVideo();
      return;
    }
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (text.isNotEmpty) {
      urlController.text = text;
      clipboardUrl.value = null;
      await parseVideo();
    } else {
      Utils.showSnackbar('提示', '剪切板中暂无有效链接');
    }
  }

  /// 清空输入框
  void clearUrl() {
    urlController.clear();
    currentVideo.value = null;
  }

  @override
  void onClose() {
    urlController.dispose();
    super.onClose();
  }

  // 加载支持的平台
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
      supportedPlatforms.value = merged;
    } catch (e) {
      Logger.e('加载支持的平台时出错: $e');
      supportedPlatforms.value = Constants.SUPPORTED_PLATFORMS;
    }
  }

  // 解析视频链接（登录可选，未登录直接使用本地解析）
  Future<void> parseVideo() async {
    final url = urlController.text.trim();

    if (url.isEmpty) {
      Utils.showSnackbar('错误', '请输入视频链接', isError: true);
      return;
    }

    if (!Utils.isValidUrl(url)) {
      Utils.showSnackbar('错误', '请输入有效的URL', isError: true);
      return;
    }

    try {
      isLoading.value = true;

      final video = await _videoRepository.parseVideo(url);

      if (video != null) {
        currentVideo.value = video;

        // 设置默认清晰度和格式（优先匹配用户设置）
        selectedQuality.value = _storageProvider.resolvePreferredQuality(
          video,
          fallback: selectedQuality.value,
        );
        selectedFormat.value = _storageProvider.resolvePreferredFormat(
          video,
          fallback: selectedFormat.value,
        );

        // 若开启了“自动开始下载”且已解析出可用流，自动加入下载队列
        if (_storageProvider.getAutoDownload() &&
            (video.formats.isNotEmpty || video.qualities.isNotEmpty)) {
          final customPath = _storageProvider.getDownloadPath().trim();
          await _downloadRepository.addDownloadTask(
            video,
            quality: selectedQuality.value,
            format: selectedFormat.value,
            savePath: customPath.isNotEmpty ? customPath : null,
          );
          await _videoRepository.addToDownloadHistory(video);
          Utils.showSnackbar('成功', '解析完成，已自动加入下载队列');
        } else {
          Utils.showSnackbar('成功', '视频解析成功');
        }

        // 导航到视频详情页
        Get.toNamed(Routes.VIDEO_DETAIL, arguments: video);
      } else {
        Utils.showSnackbar('错误', '无法解析此视频链接', isError: true);
      }
    } catch (e) {
      Logger.e('解析视频时出错: $e');
      Utils.showSnackbar('错误', '解析视频时出错: $e', isError: true);
    } finally {
      isLoading.value = false;
    }
  }

  // 下载视频（登录可选）
  Future<void> downloadVideo() async {
    if (currentVideo.value == null) {
      Utils.showSnackbar('错误', '请先解析视频链接', isError: true);
      return;
    }

    try {
      isLoading.value = true;

      final customPath = _storageProvider.getDownloadPath().trim();
      final task = await _downloadRepository.addDownloadTask(
        currentVideo.value!,
        quality: selectedQuality.value,
        format: selectedFormat.value,
        savePath: customPath.isNotEmpty ? customPath : null,
      );

      if (task != null) {
        // 添加到下载历史
        await _videoRepository.addToDownloadHistory(currentVideo.value!);

        Utils.showSnackbar('成功', '已添加到下载队列');

        // 清空当前视频和输入框
        currentVideo.value = null;
        urlController.clear();
      } else {
        Utils.showSnackbar('错误', '创建下载任务失败', isError: true);
      }
    } catch (e) {
      Logger.e('下载视频时出错: $e');
      Utils.showSnackbar('错误', '下载视频时出错: $e', isError: true);
    } finally {
      isLoading.value = false;
    }
  }

  // 设置清晰度
  void setQuality(String quality) {
    selectedQuality.value = quality;
  }

  // 设置格式
  void setFormat(String format) {
    selectedFormat.value = format;
  }

  // 加载热门视频
  Future<void> loadTrendingVideos() async {
    try {
      final videos = await _videoRepository.getTrendingVideos();
      trendingVideos.value = videos;
    } catch (e) {
      Logger.e('加载热门视频时出错: $e');
    }
  }

  Future<void> refreshTrendingVideos() => loadTrendingVideos();

  Future<void> _loadTrendingVideos() => loadTrendingVideos();

  // 打开视频详情
  void openVideoDetail(VideoModel video) {
    Get.toNamed(Routes.VIDEO_DETAIL, arguments: video);
  }
}
