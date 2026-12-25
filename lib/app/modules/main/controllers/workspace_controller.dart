import 'dart:io';

import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:open_file/open_file.dart';
import 'package:path/path.dart' as p;

import '../../../core/i18n/app_strings.dart';
import '../../../core/providers/app_services_providers.dart' as providers;
import '../../../data/models/download_task_model.dart';
import '../../../data/repositories/download_repository.dart';
import '../../../services/download_service.dart';
import '../../../utils/logger.dart';
import '../../../utils/utils.dart';
import '../../home/providers/home_provider.dart';
import '../../video/compress/providers/compress_provider.dart';
import '../../video/convert/providers/convert_provider.dart';

/// 桌面工作台分类栏目标识
enum WorkspaceSection {
  all, // 全部传输
  downloading, // 正在下载
  completed, // 已完成传输 / 历史
  convert, // 视频转换
  compress, // 智能压缩
  trending, // 热门发现
  profile, // 个人与设置
}

class WorkspaceState {
  final WorkspaceSection currentSection;
  final DownloadTaskModel? activeTask;
  final bool isInspectorOpen;
  final bool isCompactTableView;
  final String searchKeyword;
  final bool isGlobalParsing;
  final List<DownloadTaskModel> tasks;

  const WorkspaceState({
    this.currentSection = WorkspaceSection.all,
    this.activeTask,
    this.isInspectorOpen = true,
    this.isCompactTableView = false,
    this.searchKeyword = '',
    this.isGlobalParsing = false,
    this.tasks = const [],
  });

  List<DownloadTaskModel> get filteredTasks {
    var list = List<DownloadTaskModel>.from(tasks);

    switch (currentSection) {
      case WorkspaceSection.downloading:
        list = list
            .where((t) =>
                t.status == DownloadStatus.downloading ||
                t.status == DownloadStatus.pending ||
                t.status == DownloadStatus.paused)
            .toList();
        break;
      case WorkspaceSection.completed:
        list = list.where((t) => t.status == DownloadStatus.completed).toList();
        break;
      default:
        break;
    }

    final kw = searchKeyword.trim().toLowerCase();
    if (kw.isNotEmpty) {
      list = list
          .where((t) =>
              t.title.toLowerCase().contains(kw) ||
              (t.platform?.toLowerCase().contains(kw) ?? false) ||
              (t.format?.toLowerCase().contains(kw) ?? false))
          .toList();
    }

    list.sort((a, b) {
      final aActive = a.status == DownloadStatus.downloading ? 0 : 1;
      final bActive = b.status == DownloadStatus.downloading ? 0 : 1;
      final activeCompare = aActive.compareTo(bActive);
      if (activeCompare != 0) return activeCompare;
      return b.createdAt.compareTo(a.createdAt);
    });

    return list;
  }

  int get totalCount => tasks.length;

  int get downloadingCount => tasks
      .where((t) =>
          t.status == DownloadStatus.downloading ||
          t.status == DownloadStatus.pending)
      .length;

  int get completedCount =>
      tasks.where((t) => t.status == DownloadStatus.completed).length;

  double get globalSpeedMBs {
    final activeCount = downloadingCount;
    if (activeCount == 0) return 0.0;
    return activeCount * 4.8;
  }

  WorkspaceState copyWith({
    WorkspaceSection? currentSection,
    DownloadTaskModel? activeTask,
    bool clearActiveTask = false,
    bool? isInspectorOpen,
    bool? isCompactTableView,
    String? searchKeyword,
    bool? isGlobalParsing,
    List<DownloadTaskModel>? tasks,
  }) {
    return WorkspaceState(
      currentSection: currentSection ?? this.currentSection,
      activeTask: clearActiveTask ? null : (activeTask ?? this.activeTask),
      isInspectorOpen: isInspectorOpen ?? this.isInspectorOpen,
      isCompactTableView: isCompactTableView ?? this.isCompactTableView,
      searchKeyword: searchKeyword ?? this.searchKeyword,
      isGlobalParsing: isGlobalParsing ?? this.isGlobalParsing,
      tasks: tasks ?? this.tasks,
    );
  }
}

/// 现代一体化工作台主 Notifier (Downie + Motrix 风格)
class WorkspaceNotifier extends Notifier<WorkspaceState> {
  DownloadService get _downloadService =>
      ref.read(providers.downloadServiceProvider);
  DownloadRepository get _downloadRepository =>
      ref.read(providers.downloadRepositoryProvider);

  late final TextEditingController globalUrlController;

  @override
  WorkspaceState build() {
    globalUrlController = TextEditingController();
    final downloadService = _downloadService;

    void onTasksChanged() {
      final currentTasks = List<DownloadTaskModel>.from(downloadService.tasks);
      DownloadTaskModel? nextActive = state.activeTask;
      if (currentTasks.isNotEmpty) {
        if (nextActive == null) {
          nextActive = currentTasks.first;
        } else {
          final updated =
              currentTasks.firstWhereOrNull((t) => t.id == nextActive!.id);
          if (updated != null) {
            nextActive = updated;
          }
        }
      } else {
        nextActive = null;
      }
      state = state.copyWith(
        tasks: currentTasks,
        activeTask: nextActive,
        clearActiveTask: nextActive == null,
      );
    }

    downloadService.addListener(onTasksChanged);
    ref.onDispose(() {
      downloadService.removeListener(onTasksChanged);
      globalUrlController.dispose();
    });

    final initialTasks = List<DownloadTaskModel>.from(downloadService.tasks);
    return WorkspaceState(
      tasks: initialTasks,
      activeTask: initialTasks.isNotEmpty ? initialTasks.first : null,
    );
  }

  // ==================== 交互与视图动作 ====================

  void setSection(WorkspaceSection section) {
    state = state.copyWith(currentSection: section);
  }

  void selectTask(DownloadTaskModel task) {
    state = state.copyWith(activeTask: task);
  }

  void toggleInspector() {
    state = state.copyWith(isInspectorOpen: !state.isInspectorOpen);
  }

  void toggleTableView() {
    state = state.copyWith(isCompactTableView: !state.isCompactTableView);
  }

  void setSearchKeyword(String value) {
    state = state.copyWith(searchKeyword: value);
  }

  // ==================== 顶部常驻全局快速解析 ====================

  Future<void> pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (data?.text != null && data!.text!.trim().isNotEmpty) {
      globalUrlController.text = data.text!.trim();
      await triggerGlobalParse();
    } else {
      Utils.showSnackbar(
        AppStrings.tr('tips'),
        AppStrings.tr('ws_clipboard_empty'),
      );
    }
  }

  Future<void> triggerGlobalParse() async {
    final url = globalUrlController.text.trim();
    if (url.isEmpty) {
      Utils.showSnackbar(
        AppStrings.tr('tips'),
        AppStrings.tr('ws_enter_or_paste_url'),
      );
      return;
    }

    try {
      state = state.copyWith(isGlobalParsing: true);

      await ref.read(homeProvider.notifier).parseVideo(url);

      globalUrlController.clear();
      if (ref.read(homeProvider).currentVideo != null) {
        state = state.copyWith(currentSection: WorkspaceSection.all);
      }
    } catch (e) {
      Logger.e('全局解析失败: $e');
    } finally {
      state = state.copyWith(isGlobalParsing: false);
    }
  }

  // ==================== 任务控制操作 ====================

  bool canPause(DownloadTaskModel task) => _downloadService.canPause(task);

  Future<void> togglePauseResume(DownloadTaskModel task) async {
    final paused = task.status == DownloadStatus.paused;
    final ok = paused ? await _downloadRepository.resumeDownloadTask(task.id)
        : canPause(task) && await _downloadRepository.pauseDownloadTask(task.id);
    if (!ok) {
      Utils.showSnackbar(AppStrings.tr('error'),
          AppStrings.tr(paused ? 'tasks_resume_fail' : 'tasks_pause_fail'), isError: true);
    }
  }

  Future<void> pauseAll() async {
    final active = _downloadService.tasks.where(canPause).toList();
    var paused = 0;
    for (final task in active) {
      if (await _downloadRepository.pauseDownloadTask(task.id)) paused++;
    }
    if (active.isEmpty) return;
    Utils.showSnackbar(
      AppStrings.tr('tips'),
      '${AppStrings.tr('tasks_paused_ok')} ($paused) / ${AppStrings.tr('tasks_pause_fail')} (${active.length - paused})',
    );
  }

  Future<void> resumeAll() async {
    final paused = _downloadService.tasks
        .where((task) => task.status == DownloadStatus.paused)
        .toList();
    var resumed = paused.isNotEmpty;
    for (final task in paused) {
      if (!await _downloadRepository.resumeDownloadTask(task.id)) resumed = false;
    }
    Utils.showSnackbar(
      AppStrings.tr('tips'),
      AppStrings.tr(resumed ? 'ws_all_resumed_msg' : 'resume_failed'),
    );
  }

  Future<void> clearCompleted() async {
    final toRemove = _downloadService.tasks
        .where((t) => t.status == DownloadStatus.completed)
        .map((t) => t.id)
        .toList();
    for (final id in toRemove) {
      await _downloadRepository.deleteDownloadTask(id);
    }
    Utils.showSnackbar(
      AppStrings.tr('success'),
      AppStrings.tr('ws_cleared_completed_msg'),
    );
  }

  Future<void> deleteTask(String taskId) async {
    await _downloadRepository.deleteDownloadTask(taskId);
    if (state.activeTask?.id == taskId) {
      final filtered = state.filteredTasks;
      state = state.copyWith(
        activeTask: filtered.isNotEmpty ? filtered.first : null,
        clearActiveTask: filtered.isEmpty,
      );
    }
  }

  // ==================== 检视器连带协同动作 ====================

  Future<void> openTaskFile(DownloadTaskModel task) async {
    if (task.savePath == null || task.savePath!.isEmpty) {
      Utils.showSnackbar(
        AppStrings.tr('tips'),
        AppStrings.tr('ws_no_local_file_yet'),
      );
      return;
    }
    final file = File(task.savePath!);
    if (await file.exists()) {
      await OpenFile.open(task.savePath!);
    } else {
      Utils.showSnackbar(
        AppStrings.tr('error'),
        AppStrings.tr('ws_local_file_missing'),
      );
    }
  }

  Future<void> openTaskFolder(DownloadTaskModel task) async {
    if (task.savePath == null || task.savePath!.isEmpty) {
      Utils.showSnackbar(
        AppStrings.tr('tips'),
        AppStrings.tr('ws_local_path_missing'),
      );
      return;
    }

    final folder = p.dirname(task.savePath!);
    if (Platform.isWindows) {
      Process.run('explorer.exe', ['/select,', task.savePath!]);
    } else if (Platform.isMacOS) {
      Process.run('open', ['-R', task.savePath!]);
    } else if (Platform.isLinux) {
      Process.run('xdg-open', [folder]);
    }
  }

  Future<void> sendToConvert(DownloadTaskModel task) async {
    if (task.savePath == null || !(await File(task.savePath!).exists())) {
      Utils.showSnackbar(
        AppStrings.tr('tips'),
        AppStrings.tr('ws_cannot_convert_missing'),
      );
      return;
    }

    try {
      ref.read(convertProvider.notifier).addDownloadedFile(task.savePath!);
      state = state.copyWith(currentSection: WorkspaceSection.convert);
      Utils.showSnackbar(
        AppStrings.tr('ws_imported'),
        AppStrings.tr('ws_loaded_to_convert'),
      );
    } catch (e) {
      Logger.e('导入转换失败: $e');
    }
  }

  Future<void> sendToCompress(DownloadTaskModel task) async {
    if (task.savePath == null || !(await File(task.savePath!).exists())) {
      Utils.showSnackbar(
        AppStrings.tr('tips'),
        AppStrings.tr('ws_cannot_compress_missing'),
      );
      return;
    }

    try {
      await ref.read(compressProvider.notifier).addVideoFiles([task.savePath!]);
      state = state.copyWith(currentSection: WorkspaceSection.compress);
      Utils.showSnackbar(
        AppStrings.tr('ws_imported'),
        AppStrings.tr('ws_loaded_to_compress'),
      );
    } catch (e) {
      Logger.e('导入压缩失败: $e');
    }
  }
}

final workspaceProvider =
    NotifierProvider<WorkspaceNotifier, WorkspaceState>(
  WorkspaceNotifier.new,
);
