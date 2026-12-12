import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:get/get.dart';
import 'package:open_file/open_file.dart';

import '../../../core/navigation/app_navigator.dart';
import '../../../core/providers/app_services_providers.dart';
import '../../../data/models/download_task_model.dart';
import '../../../data/repositories/download_repository.dart';
import '../../../routes/app_pages.dart';
import '../../../services/download_service.dart';
import '../../../utils/logger.dart';
import '../../../utils/media_export_helper.dart';
import '../../../utils/utils.dart';
import '../../video/convert/controllers/convert_controller.dart';

@immutable
class TasksUiState {
  final bool isLoading;
  final bool isEditing;
  final Set<String> selectedItems;

  const TasksUiState({
    this.isLoading = false,
    this.isEditing = false,
    this.selectedItems = const {},
  });

  TasksUiState copyWith({
    bool? isLoading,
    bool? isEditing,
    Set<String>? selectedItems,
  }) {
    return TasksUiState(
      isLoading: isLoading ?? this.isLoading,
      isEditing: isEditing ?? this.isEditing,
      selectedItems: selectedItems ?? this.selectedItems,
    );
  }
}

class TasksNotifier extends Notifier<TasksUiState> {
  late final DownloadRepository _downloadRepository;
  late final DownloadService _downloadService;

  @override
  TasksUiState build() {
    _downloadRepository = ref.read(downloadRepositoryProvider);
    _downloadService = ref.read(downloadServiceProvider);
    return const TasksUiState();
  }

  List<DownloadTaskModel> get downloadTasks {
    final list = List<DownloadTaskModel>.from(_downloadService.tasks);
    _sortTasks(list);
    return list;
  }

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

  int get activeTasksCount => _downloadService.tasks
      .where((task) => task.status != DownloadStatus.completed)
      .length;

  int get downloadingTasksCount => downloadTasks
      .where((task) =>
          task.status == DownloadStatus.downloading ||
          task.status == DownloadStatus.pending)
      .length;

  int get completedTasksCount => downloadTasks
      .where((task) => task.status == DownloadStatus.completed)
      .length;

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

  void toggleEditMode() {
    final nextEditing = !state.isEditing;
    state = state.copyWith(
      isEditing: nextEditing,
      selectedItems: nextEditing ? state.selectedItems : const {},
    );
  }

  void toggleSelectItem(DownloadTaskModel task) {
    final next = Set<String>.from(state.selectedItems);
    if (next.contains(task.id)) {
      next.remove(task.id);
    } else {
      next.add(task.id);
    }
    state = state.copyWith(selectedItems: next);
  }

  void selectAll({bool activeOnly = false}) {
    final source = activeOnly ? activeTasks : downloadTasks;
    final ids = source.map((t) => t.id).toSet();
    final next = Set<String>.from(state.selectedItems);
    if (ids.isNotEmpty && next.containsAll(ids)) {
      next.removeAll(ids);
    } else {
      next.addAll(ids);
    }
    state = state.copyWith(selectedItems: next);
  }

  Future<void> deleteSelected() async {
    if (state.selectedItems.isEmpty) return;

    try {
      final toDelete = state.selectedItems.toList();
      state = state.copyWith(selectedItems: const {});
      for (final taskId in toDelete) {
        await _downloadRepository.deleteDownloadTask(taskId);
      }
      Utils.showSnackbar('成功', '已删除选中的任务');
    } catch (e) {
      Logger.e('删除任务时出错: $e');
      Utils.showSnackbar('错误', '删除任务时出错: $e', isError: true);
    }
  }

  Future<void> pauseAll() async {
    final active = downloadTasks.where((t) =>
        t.status == DownloadStatus.downloading ||
        t.status == DownloadStatus.pending);
    for (final t in active) {
      await _downloadRepository.pauseDownloadTask(t.id);
    }
  }

  Future<void> resumeAll() async {
    final paused = downloadTasks.where((t) =>
        t.status == DownloadStatus.paused || t.status == DownloadStatus.failed);
    for (final t in paused) {
      await _downloadRepository.resumeDownloadTask(t.id);
    }
  }

  Future<void> openTaskFile(DownloadTaskModel task) async {
    final path = task.savePath;
    if (path == null || path.isEmpty || !File(path).existsSync()) {
      Utils.showSnackbar('提示', '本地文件不存在或已被移动', isError: true);
      return;
    }
    await OpenFile.open(path);
  }

  void convertTaskFile(DownloadTaskModel task) {
    final path = task.savePath;
    if (path == null || path.isEmpty || !File(path).existsSync()) {
      Utils.showSnackbar('提示', '本地文件不存在，无法转换', isError: true);
      return;
    }
    if (Get.isRegistered<ConvertController>()) {
      Get.find<ConvertController>().addDownloadedFile(path);
    }
    AppNavigator.toNamed(Routes.CONVERT, arguments: {'filePath': path});
  }

  Future<void> exportTaskFile(DownloadTaskModel task) async {
    final path = task.savePath;
    if (path == null || path.isEmpty || !File(path).existsSync()) {
      Utils.showSnackbar('提示', '本地文件不存在或已被移动', isError: true);
      return;
    }
    await MediaExportHelper.exportFile(path);
  }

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

  Future<void> copyTaskLink(DownloadTaskModel task) async {
    await Clipboard.setData(ClipboardData(text: task.url));
    Utils.showSnackbar('已复制', '视频链接已复制到剪贴板');
  }
}

final tasksProvider = NotifierProvider<TasksNotifier, TasksUiState>(
  TasksNotifier.new,
);
