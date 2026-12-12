import '../../core/i18n/app_strings.dart';
import '../../core/providers/app_provider_container.dart';
import '../../core/providers/app_services_providers.dart' as providers;
import '../models/download_task_model.dart';
import '../models/video_model.dart';
import '../providers/storage_provider.dart';
import '../../services/download_service.dart';
import '../../utils/utils.dart';

class DownloadRepository {
  final DownloadService _downloadService;
  final StorageProvider _storageProvider;

  DownloadRepository({
    DownloadService? downloadService,
    StorageProvider? storageProvider,
  })  : _downloadService = downloadService ??
            appProviderContainer.read(providers.downloadServiceProvider),
        _storageProvider = storageProvider ??
            appProviderContainer.read(providers.storageProvider);

  // 获取下载任务列表
  List<DownloadTaskModel> getDownloadTasks() {
    return _storageProvider.getDownloadTasks();
  }

  // 添加下载任务
  Future<DownloadTaskModel?> addDownloadTask(
    VideoModel video, {
    required String quality,
    required String format,
    String? savePath,
  }) async {
    return await _downloadService.enqueueNewTask(
      video,
      quality: quality,
      format: format,
      savePath: savePath,
    );
  }

  // 暂停下载任务
  Future<bool> pauseDownloadTask(String taskId) async {
    try {
      return await _downloadService.pauseTask(taskId);
    } catch (e) {
      Utils.showSnackbar(
        AppStrings.tr('pause_failed'),
        AppStrings.tr('pause_task_error', params: {'error': '$e'}),
        isError: true,
      );
      return false;
    }
  }

  // 恢复下载任务
  Future<bool> resumeDownloadTask(String taskId) async {
    try {
      return await _downloadService.resumeTask(taskId);
    } catch (e) {
      Utils.showSnackbar(
        AppStrings.tr('resume_failed'),
        AppStrings.tr('resume_task_error', params: {'error': '$e'}),
        isError: true,
      );
      return false;
    }
  }

  // 取消下载任务
  Future<bool> cancelDownloadTask(String taskId) async {
    try {
      return await _downloadService.cancelTask(taskId);
    } catch (e) {
      Utils.showSnackbar(
        AppStrings.tr('cancel_failed'),
        AppStrings.tr('cancel_task_error', params: {'error': '$e'}),
        isError: true,
      );
      return false;
    }
  }

  // 删除下载任务
  Future<bool> deleteDownloadTask(String taskId) async {
    try {
      return await _downloadService.deleteTask(taskId);
    } catch (e) {
      Utils.showSnackbar(
        AppStrings.tr('delete_failed'),
        AppStrings.tr('delete_task_error', params: {'error': '$e'}),
        isError: true,
      );
      return false;
    }
  }
}
