import 'dart:io';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:open_file/open_file.dart';
import '../../../data/models/download_task_model.dart';
import '../../../data/repositories/download_repository.dart';
import '../../../services/download_service.dart';
import '../../video/convert/controllers/convert_controller.dart';
import '../../../routes/app_pages.dart';
import '../../../utils/media_export_helper.dart';
import '../../../utils/utils.dart';
import '../../../utils/logger.dart';

class TasksController extends GetxController {
  final DownloadRepository _downloadRepository = Get.find<DownloadRepository>();
  final DownloadService _downloadService = Get.find<DownloadService>();

  // 直接从DownloadService获取响应式任务列表，并提供一个排序后的视图
  List<DownloadTaskModel> get downloadTasks {
    final list = List<DownloadTaskModel>.from(_downloadService.tasks);
    _sortTasks(list);
    return list;
  }

  /// 进行中/未完成任务列表（排除已完成，供传输中心 Active 标签页展示）
  List<DownloadTaskModel> get activeTasks {
    final list = _downloadService.tasks
        .where((t) => t.status != DownloadStatus.completed)
        .toList();
    _sortTasks(list);
    return list;
  }

  void _sortTasks(List<DownloadTaskModel> list) {
    const statusOrder = {
      DownloadStatus.downloading: 0,
      DownloadStatus.pending: 1,
      DownloadStatus.paused: 2,
      DownloadStatus.failed: 3,
      DownloadStatus.canceled: 4,
      DownloadStatus.completed: 5,
    };
    list.sort((a, b) {
      final aOrder = statusOrder[a.status] ?? 99;
      final bOrder = statusOrder[b.status] ?? 99;
      final statusCompare = aOrder.compareTo(bOrder);
      if (statusCompare != 0) return statusCompare;
      return b.createdAt.compareTo(a.createdAt);
    });
  }

  // 是否正在加载
  final RxBool isLoading = false.obs;

  // 是否正在编辑
  final RxBool isEditing = false.obs;

  // 选中的项目（RxSet 保证 O(1) 切换与局部刷新）
  final RxSet<String> selectedItems = <String>{}.obs;
  
  // 暂停下载任务
  Future<void> pauseTask(String taskId) async {
    try {
      final result = await _downloadRepository.pauseDownloadTask(taskId);
      if (result) {
        Utils.showSnackbar('成功', '任务已暂停');
      } else {
        Utils.showSnackbar('错误', '暂停任务失败', isError: true);
      }
    } catch (e) {
      Logger.e('暂停任务时出错: $e');
      Utils.showSnackbar('错误', '暂停任务时出错: $e', isError: true);
    }
  }
  
  // 恢复下载任务
  Future<void> resumeTask(String taskId) async {
    try {
      final result = await _downloadRepository.resumeDownloadTask(taskId);
      if (result) {
        Utils.showSnackbar('成功', '任务已恢复');
      } else {
        Utils.showSnackbar('错误', '恢复任务失败', isError: true);
      }
    } catch (e) {
      Logger.e('恢复任务时出错: $e');
      Utils.showSnackbar('错误', '恢复任务时出错: $e', isError: true);
    }
  }
  
  // 取消下载任务
  Future<void> cancelTask(String taskId) async {
    try {
      final result = await _downloadRepository.cancelDownloadTask(taskId);
      if (result) {
        Utils.showSnackbar('成功', '任务已取消');
      } else {
        Utils.showSnackbar('错误', '取消任务失败', isError: true);
      }
    } catch (e) {
      Logger.e('取消任务时出错: $e');
      Utils.showSnackbar('错误', '取消任务时出错: $e', isError: true);
    }
  }
  
  // 删除下载任务
  Future<void> deleteTask(String taskId) async {
    try {
      final result = await _downloadRepository.deleteDownloadTask(taskId);
      if (result) {
        Utils.showSnackbar('成功', '任务已删除');
      } else {
        Utils.showSnackbar('错误', '删除任务失败', isError: true);
      }
    } catch (e) {
      Logger.e('删除任务时出错: $e');
      Utils.showSnackbar('错误', '删除任务时出错: $e', isError: true);
    }
  }
  
  // 切换编辑模式
  void toggleEditMode() {
    isEditing.value = !isEditing.value;
    if (!isEditing.value) {
      selectedItems.clear();
    }
  }
  
  // 切换选中状态
  void toggleSelectItem(DownloadTaskModel task) {
    if (selectedItems.contains(task.id)) {
      selectedItems.remove(task.id);
    } else {
      selectedItems.add(task.id);
    }
  }
  
  // 是否选中
  bool isSelected(DownloadTaskModel task) {
    return selectedItems.contains(task.id);
  }
  
  // 全选
  void selectAll({bool activeOnly = false}) {
    final source = activeOnly ? activeTasks : downloadTasks;
    final ids = source.map((t) => t.id).toSet();
    if (ids.isNotEmpty && selectedItems.containsAll(ids)) {
      selectedItems.removeAll(ids);
    } else {
      selectedItems.assignAll(ids);
    }
  }

  // 删除选中项
  Future<void> deleteSelected() async {
    if (selectedItems.isEmpty) return;

    try {
      final toDelete = selectedItems.toList();
      selectedItems.clear();
      for (var taskId in toDelete) {
        await _downloadRepository.deleteDownloadTask(taskId);
      }

      Utils.showSnackbar('成功', '已删除选中的任务');
    } catch (e) {
      Logger.e('删除任务时出错: $e');
      Utils.showSnackbar('错误', '删除任务时出错: $e', isError: true);
    }
  }

  // 进行中标签页展示的任务总数（与 Active 列表数量一致）
  int get activeTasksCount {
    return _downloadService.tasks
        .where((task) => task.status != DownloadStatus.completed)
        .length;
  }
  
  // 获取正在下载的任务数量
  int get downloadingTasksCount {
    return downloadTasks.where((task) => 
      task.status == DownloadStatus.downloading || 
      task.status == DownloadStatus.pending
    ).length;
  }
  
  // 获取已完成的任务数量
  int get completedTasksCount {
    return downloadTasks.where((task) => 
      task.status == DownloadStatus.completed
    ).length;
  }
  
  // 获取失败的任务数量
  int get failedTasksCount {
    return downloadTasks.where((task) => 
      task.status == DownloadStatus.failed || 
      task.status == DownloadStatus.canceled
    ).length;
  }

  /// 全部暂停
  Future<void> pauseAll() async {
    final active = downloadTasks.where((t) =>
        t.status == DownloadStatus.downloading ||
        t.status == DownloadStatus.pending);
    for (final t in active) {
      await _downloadRepository.pauseDownloadTask(t.id);
    }
  }

  /// 全部继续
  Future<void> resumeAll() async {
    final paused = downloadTasks.where((t) =>
        t.status == DownloadStatus.paused || t.status == DownloadStatus.failed);
    for (final t in paused) {
      await _downloadRepository.resumeDownloadTask(t.id);
    }
  }

  /// 打开本地已下载文件
  Future<void> openTaskFile(DownloadTaskModel task) async {
    final path = task.savePath;
    if (path == null || path.isEmpty || !File(path).existsSync()) {
      Utils.showSnackbar('提示', '本地文件不存在或已被移动', isError: true);
      return;
    }
    await OpenFile.open(path);
  }

  /// 一键发送已下载文件到格式转换页
  void convertTaskFile(DownloadTaskModel task) {
    final path = task.savePath;
    if (path == null || path.isEmpty || !File(path).existsSync()) {
      Utils.showSnackbar('提示', '本地文件不存在，无法转换', isError: true);
      return;
    }
    if (Get.isRegistered<ConvertController>()) {
      Get.find<ConvertController>().addDownloadedFile(path);
    }
    Get.toNamed(Routes.CONVERT, arguments: {'filePath': path});
  }

  /// 导出已下载文件到系统相册/下载目录
  Future<void> exportTaskFile(DownloadTaskModel task) async {
    final path = task.savePath;
    if (path == null || path.isEmpty || !File(path).existsSync()) {
      Utils.showSnackbar('提示', '本地文件不存在或已被移动', isError: true);
      return;
    }
    await MediaExportHelper.exportFile(path);
  }

  /// 重试失败/已取消的下载任务
  Future<void> retryTask(String taskId) async {
    try {
      final result = await _downloadService.retryTask(taskId);
      if (result) {
        Utils.showSnackbar('成功', '已重新加入下载队列');
      } else {
        Utils.showSnackbar('错误', '重试任务失败', isError: true);
      }
    } catch (e) {
      Logger.e('重试任务时出错: $e');
      Utils.showSnackbar('错误', '重试任务时出错: $e', isError: true);
    }
  }

  /// 复制原链接（便于分享）
  Future<void> copyTaskLink(DownloadTaskModel task) async {
    await Clipboard.setData(ClipboardData(text: task.url));
    Utils.showSnackbar('已复制', '视频链接已复制到剪贴板');
  }
}
