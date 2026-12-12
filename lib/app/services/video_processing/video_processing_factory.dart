import 'dart:io';
import 'package:flutter/foundation.dart';
import '../../core/i18n/app_strings.dart';
import 'video_processing_service.dart';
import 'ffmpeg_video_processing_service.dart';

/// 视频处理服务工厂实现
///
/// 根据当前运行平台返回高效、适配的视频处理服务实例
class VideoProcessingFactory {
  /// 获取适合当前平台的视频处理服务实例
  static VideoProcessingService getService() {
    if (kIsWeb) {
      throw UnsupportedError(AppStrings.tr('video_proc_web_unsupported'));
    } else if (Platform.isMacOS ||
        Platform.isWindows ||
        Platform.isLinux ||
        Platform.isAndroid ||
        Platform.isIOS) {
      // 全端统一使用内置的 ffmpeg_kit_flutter_new，无需依赖外部 ffmpeg 可执行文件
      return FFmpegVideoProcessingService();
    } else {
      throw UnsupportedError(AppStrings.tr('video_proc_platform_unsupported'));
    }
  }
}
