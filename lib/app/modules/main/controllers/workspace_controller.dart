import 'dart:io';

import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:open_file/open_file.dart';
import 'package:path/path.dart' as p;

import '../../../core/providers/app_provider_container.dart';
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

/// 现代一体化工作台主控制器 (Downie + Motrix 风格)
class WorkspaceController extends ChangeNotifier {
  final DownloadService _downloadService;
  final DownloadRepository _downloadRepository;

  WorkspaceController({
    DownloadService? downloadService,
    DownloadRepository? downloadRepository,
  })  : _downloadService = downloadService ??
            appProviderContainer.read(providers.downloadServiceProvider),
        _downloadRepository = downloadRepository ??
            appProviderContainer.read(providers.downloadRepositoryProvider) {
    _downloadService.addListener(_onTasksChanged);
    if (_downloadService.tasks.isNotEmpty) {
      activeTask = _downloadService.tasks.first;
    }
  }

  WorkspaceSection currentSection = WorkspaceSection.all;
  DownloadTaskModel? activeTask;
  bool isInspectorOpen = true;
  bool isCompactTableView = false;
  String searchKeyword = '';
  bool isGlobalParsing = false;

  final TextEditingController globalUrlController = TextEditingController();

  void _onTasksChanged() {
    final tasks = _downloadService.tasks;
    if (tasks.isNotEmpty) {
      if (activeTask == null) {
        activeTask = tasks.first;
      } else {
        final updated = tasks.firstWhereOrNull((t) => t.id == activeTask!.id);
        if (updated != null) {
          activeTask = updated;
        }
      }
    } else {
      activeTask = null;
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _downloadService.removeListener(_onTasksChanged);
    globalUrlController.dispose();
    super.dispose();
  }

  // ==================== 任务过滤与统计计算 ====================

  List<DownloadTaskModel> get filteredTasks {
    var list = List<DownloadTaskModel>.from(_downloadService.tasks);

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

  int get totalCount => _downloadService.tasks.length;

  int get downloadingCount => _downloadService.tasks
      .where((t) =>
          t.status == DownloadStatus.downloading ||
          t.status == DownloadStatus.pending)
      .length;

  int get completedCount => _downloadService.tasks
      .where((t) => t.status == DownloadStatus.completed)
      .length;

  double get globalSpeedMBs {
    final activeCount = downloadingCount;
    if (activeCount == 0) return 0.0;
    return activeCount * 4.8;
  }

  // ==================== 交互与视图动作 ====================

  void setSection(WorkspaceSection section) {
    currentSection = section;
    notifyListeners();
  }

  void selectTask(DownloadTaskModel task) {
    activeTask = task;
    notifyListeners();
  }

  void toggleInspector() {
    isInspectorOpen = !isInspectorOpen;
    notifyListeners();
  }

  void toggleTableView() {
    isCompactTableView = !isCompactTableView;
    notifyListeners();
  }

  void setSearchKeyword(String value) {
    searchKeyword = value;
    notifyListeners();
  }

  // ==================== 顶部常驻全局快速解析 ====================

  Future<void> pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (data?.text != null && data!.text!.trim().isNotEmpty) {
      globalUrlController.text = data.text!.trim();
      await triggerGlobalParse();
    } else {
      Utils.showSnackbar('提示', '剪贴板中未发现有效内容');
    }
  }

  Future<void> triggerGlobalParse() async {
    final url = globalUrlController.text.trim();
    if (url.isEmpty) {
      Utils.showSnackbar('提示', '请输入或粘贴视频分享链接');
      return;
    }

    try {
      isGlobalParsing = true;
      notifyListeners();

      await appProviderContainer.read(homeProvider.notifier).parseVideo(url);

      globalUrlController.clear();
      if (appProviderContainer.read(homeProvider).currentVideo != null) {
        currentSection = WorkspaceSection.all;
      }
    } catch (e) {
      Logger.e('全局解析失败: $e');
    } finally {
      isGlobalParsing = false;
      notifyListeners();
    }
  }

  // ==================== 任务控制操作 ====================

  Future<void> togglePauseResume(DownloadTaskModel task) async {
    if (task.status == DownloadStatus.downloading ||
        task.status == DownloadStatus.pending) {
      await _downloadRepository.pauseDownloadTask(task.id);
    } else if (task.status == DownloadStatus.paused) {
      await _downloadRepository.resumeDownloadTask(task.id);
    }
  }

  Future<void> pauseAll() async {
    for (final task in _downloadService.tasks) {
      if (task.status == DownloadStatus.downloading ||
          task.status == DownloadStatus.pending) {
        await _downloadRepository.pauseDownloadTask(task.id);
      }
    }
    Utils.showSnackbar('提示', '已暂停所有下载任务');
  }

  Future<void> resumeAll() async {
    for (final task in _downloadService.tasks) {
      if (task.status == DownloadStatus.paused) {
        await _downloadRepository.resumeDownloadTask(task.id);
      }
    }
    Utils.showSnackbar('提示', '已恢复所有下载任务');
  }

  Future<void> clearCompleted() async {
    final toRemove = _downloadService.tasks
        .where((t) => t.status == DownloadStatus.completed)
        .map((t) => t.id)
        .toList();
    for (final id in toRemove) {
      await _downloadRepository.deleteDownloadTask(id);
    }
    Utils.showSnackbar('成功', '已清空已完成记录');
  }

  Future<void> deleteTask(String taskId) async {
    await _downloadRepository.deleteDownloadTask(taskId);
    if (activeTask?.id == taskId) {
      activeTask = filteredTasks.isNotEmpty ? filteredTasks.first : null;
      notifyListeners();
    }
  }

  // ==================== 检视器连带协同动作 ====================

  Future<void> openTaskFile(DownloadTaskModel task) async {
    if (task.savePath == null || task.savePath!.isEmpty) {
      Utils.showSnackbar('提示', '该任务尚未生成本地文件');
      return;
    }
    final file = File(task.savePath!);
    if (await file.exists()) {
      await OpenFile.open(task.savePath!);
    } else {
      Utils.showSnackbar('错误', '本地文件不存在或已被移动');
    }
  }

  Future<void> openTaskFolder(DownloadTaskModel task) async {
    if (task.savePath == null || task.savePath!.isEmpty) {
      Utils.showSnackbar('提示', '未找到本地路径');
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
      Utils.showSnackbar('提示', '本地视频文件不存在，无法进行转换');
      return;
    }

    try {
      appProviderContainer
          .read(convertProvider.notifier)
          .addDownloadedFile(task.savePath!);

      currentSection = WorkspaceSection.convert;
      notifyListeners();
      Utils.showSnackbar('已导入', '视频已载入格式转换工作台');
    } catch (e) {
      Logger.e('导入转换失败: $e');
    }
  }

  Future<void> sendToCompress(DownloadTaskModel task) async {
    if (task.savePath == null || !(await File(task.savePath!).exists())) {
      Utils.showSnackbar('提示', '本地视频文件不存在，无法进行压缩');
      return;
    }

    try {
      await appProviderContainer
          .read(compressProvider.notifier)
          .addVideoFiles([task.savePath!]);
      currentSection = WorkspaceSection.compress;
      notifyListeners();
      Utils.showSnackbar('已导入', '视频已载入智能压缩工作台');
    } catch (e) {
      Logger.e('导入压缩失败: $e');
    }
  }
}

final workspaceProvider = ChangeNotifierProvider<WorkspaceController>((ref) {
  return WorkspaceController(
    downloadService: ref.read(providers.downloadServiceProvider),
    downloadRepository: ref.read(providers.downloadRepositoryProvider),
  );
});
