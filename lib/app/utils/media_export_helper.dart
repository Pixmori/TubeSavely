import 'dart:io';

import 'package:background_downloader/background_downloader.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/i18n/app_strings.dart';
import 'logger.dart';
import 'utils.dart';

/// 将应用内下载或转换产物导出到系统相册/媒体库或公共下载目录
class MediaExportHelper {
  MediaExportHelper._();

  static SharedStorage _resolveSharedStorage(String fileName) {
    final ext = fileName.contains('.')
        ? fileName.split('.').last.toLowerCase()
        : '';
    const videoExts = {
      'mp4',
      'mkv',
      'mov',
      'avi',
      'webm',
      'flv',
      'ts',
      'wmv',
      'm4v',
      '3gp',
    };
    const audioExts = {'mp3', 'm4a', 'aac', 'wav', 'flac', 'ogg', 'opus'};
    const imageExts = {'jpg', 'jpeg', 'png', 'webp', 'gif'};

    if (videoExts.contains(ext)) return SharedStorage.video;
    if (audioExts.contains(ext)) return SharedStorage.audio;
    if (imageExts.contains(ext)) return SharedStorage.images;
    return SharedStorage.downloads;
  }

  /// 导出文件到系统媒体库/下载目录；[toDownloads] 为 true 时强制导出到系统下载目录
  static Future<String?> exportFile(
    String sourcePath, {
    bool toDownloads = false,
  }) async {
    try {
      final source = File(sourcePath);
      if (!await source.exists()) {
        Utils.showSnackbar(
          AppStrings.tr('error'),
          AppStrings.tr('export_file_not_found'),
          isError: true,
        );
        return null;
      }

      final fileName = p.basename(sourcePath);
      if (Platform.isAndroid || Platform.isIOS) {
        final dest = toDownloads
            ? SharedStorage.downloads
            : _resolveSharedStorage(fileName);

        if (Platform.isAndroid) {
          var status = await FileDownloader().permissions.status(
            PermissionType.androidSharedStorage,
          );
          if (status != PermissionStatus.granted &&
              status != PermissionStatus.partial) {
            status = await FileDownloader().permissions.request(
              PermissionType.androidSharedStorage,
            );
          }
          if (status != PermissionStatus.granted &&
              status != PermissionStatus.partial) {
            Utils.showSnackbar(
              AppStrings.tr('error'),
              AppStrings.tr('export_need_storage_perm'),
              isError: true,
            );
            return null;
          }
        } else if (Platform.isIOS &&
            (dest == SharedStorage.video || dest == SharedStorage.images)) {
          var status = await FileDownloader().permissions.status(
            PermissionType.iosAddToPhotoLibrary,
          );
          if (status != PermissionStatus.granted &&
              status != PermissionStatus.partial) {
            status = await FileDownloader().permissions.request(
              PermissionType.iosAddToPhotoLibrary,
            );
          }
          if (status != PermissionStatus.granted &&
              status != PermissionStatus.partial) {
            Utils.showSnackbar(
              AppStrings.tr('error'),
              AppStrings.tr('export_need_photo_perm'),
              isError: true,
            );
            return null;
          }
        }

        final tempDir = await getTemporaryDirectory();
        final stagingDir = Directory(
          p.join(
            tempDir.path,
            'tubesavely_export_${DateTime.now().microsecondsSinceEpoch}',
          ),
        );
        await stagingDir.create(recursive: true);
        final tempFile = File(p.join(stagingDir.path, fileName));
        String? exportedPath;
        try {
          await source.copy(tempFile.path);
          exportedPath = await FileDownloader().moveFileToSharedStorage(
            tempFile.path,
            dest,
            directory: 'TubeSavely',
          );
        } finally {
          try {
            if (await stagingDir.exists()) {
              await stagingDir.delete(recursive: true);
            }
          } catch (_) {}
        }
        if (exportedPath != null) {
          Utils.showSnackbar(
            AppStrings.tr('success'),
            toDownloads || dest == SharedStorage.downloads
                ? AppStrings.tr('export_saved_downloads')
                : AppStrings.tr('export_saved_gallery'),
          );
          return exportedPath;
        }
        Utils.showSnackbar(
          AppStrings.tr('error'),
          AppStrings.tr('export_failed_perm'),
          isError: true,
        );
        return null;
      }

      final downloadsDir = await getDownloadsDirectory();
      if (downloadsDir == null) {
        Utils.showSnackbar(
          AppStrings.tr('error'),
          AppStrings.tr('export_no_downloads_dir'),
          isError: true,
        );
        return null;
      }
      final targetDir = Directory(p.join(downloadsDir.path, 'TubeSavely'));
      if (!await targetDir.exists()) {
        await targetDir.create(recursive: true);
      }
      final targetPath = p.join(targetDir.path, fileName);
      if (p.normalize(source.path) != p.normalize(targetPath)) {
        await source.copy(targetPath);
      }
      Utils.showSnackbar(
        AppStrings.tr('success'),
        AppStrings.tr('export_success_path', params: {'path': targetPath}),
      );
      return targetPath;
    } catch (e) {
      Logger.e('Export file error: $e');
      Utils.showSnackbar(
        AppStrings.tr('error'),
        AppStrings.tr('export_failed', params: {'error': '$e'}),
        isError: true,
      );
      return null;
    }
  }
}
