import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/navigation/app_navigator.dart';
import '../../../core/providers/app_services_providers.dart' as providers;
import '../../../data/models/video_model.dart';
import '../../../data/providers/storage_provider.dart';
import '../../../data/repositories/video_repository.dart';
import '../../../utils/logger.dart';
import '../../../utils/utils.dart';

class HistoryState {
  final List<VideoModel> historyList;
  final bool isLoading;
  final bool isEditing;
  final List<String> selectedItems;

  const HistoryState({
    this.historyList = const [],
    this.isLoading = false,
    this.isEditing = false,
    this.selectedItems = const [],
  });

  HistoryState copyWith({
    List<VideoModel>? historyList,
    bool? isLoading,
    bool? isEditing,
    List<String>? selectedItems,
  }) {
    return HistoryState(
      historyList: historyList ?? this.historyList,
      isLoading: isLoading ?? this.isLoading,
      isEditing: isEditing ?? this.isEditing,
      selectedItems: selectedItems ?? this.selectedItems,
    );
  }
}

class HistoryNotifier extends Notifier<HistoryState> {
  VideoRepository get _videoRepository =>
      ref.read(providers.videoRepositoryProvider);
  StorageProvider get _storageProvider =>
      ref.read(providers.storageProvider);

  @override
  HistoryState build() {
    Logger.d('HistoryNotifier initialized');
    final history = _fetchSortedHistory();
    return HistoryState(historyList: history);
  }

  List<VideoModel> _fetchSortedHistory() {
    final history = _videoRepository.getDownloadHistory();
    history.sort((a, b) {
      if (a.createdAt == null || b.createdAt == null) return 0;
      return b.createdAt!.compareTo(a.createdAt!);
    });
    return history;
  }

  // 加载历史记录
  void loadHistory() {
    try {
      state = state.copyWith(isLoading: true);
      final history = _fetchSortedHistory();
      state = state.copyWith(historyList: history, isLoading: false);
    } catch (e) {
      Logger.e('加载历史记录时出错: $e');
      Utils.showSnackbar('错误', '加载历史记录时出错: $e', isError: true);
      state = state.copyWith(isLoading: false);
    }
  }

  // 清空历史记录
  Future<void> clearHistory() async {
    try {
      await _videoRepository.clearDownloadHistory();
      state = state.copyWith(historyList: const [], selectedItems: const []);
      Utils.showSnackbar('成功', '历史记录已清空');
    } catch (e) {
      Logger.e('清空历史记录时出错: $e');
      Utils.showSnackbar('错误', '清空历史记录时出错: $e', isError: true);
    }
  }

  // 查看视频详情
  void viewVideoDetail(VideoModel video) {
    if (state.isEditing) {
      toggleSelectItem(video);
    } else {
      AppNavigator.toNamed('/video-detail', arguments: video);
    }
  }

  // 切换编辑模式
  void toggleEditMode() {
    final nextEditing = !state.isEditing;
    state = state.copyWith(
      isEditing: nextEditing,
      selectedItems: nextEditing ? state.selectedItems : const [],
    );
  }

  // 切换选中状态
  void toggleSelectItem(VideoModel video) {
    final videoId = video.id ?? video.url;
    final next = List<String>.from(state.selectedItems);
    if (next.contains(videoId)) {
      next.remove(videoId);
    } else {
      next.add(videoId);
    }
    state = state.copyWith(selectedItems: next);
  }

  // 是否选中
  bool isSelected(VideoModel video) {
    final videoId = video.id ?? video.url;
    return state.selectedItems.contains(videoId);
  }

  // 全选
  void selectAll() {
    if (state.selectedItems.length == state.historyList.length) {
      state = state.copyWith(selectedItems: const []);
    } else {
      state = state.copyWith(
        selectedItems:
            state.historyList.map((v) => v.id ?? v.url).toList(growable: false),
      );
    }
  }

  // 删除选中项
  Future<void> deleteSelected() async {
    if (state.selectedItems.isEmpty) return;

    try {
      final remainingItems = state.historyList.where((video) {
        final videoId = video.id ?? video.url;
        return !state.selectedItems.contains(videoId);
      }).toList();

      await _storageProvider.saveDownloadHistory(remainingItems);
      state = state.copyWith(
        historyList: remainingItems,
        selectedItems: const [],
      );

      Utils.showSnackbar('成功', '已删除选中的历史记录');
    } catch (e) {
      Logger.e('删除历史记录时出错: $e');
      Utils.showSnackbar('错误', '删除历史记录时出错: $e', isError: true);
    }
  }

  // 搜索历史记录
  void searchHistory(String keyword) {
    if (keyword.isEmpty) {
      loadHistory();
      return;
    }

    try {
      final allHistory = _videoRepository.getDownloadHistory();
      final lower = keyword.toLowerCase();
      final filteredHistory = allHistory.where((video) {
        return video.title.toLowerCase().contains(lower) ||
            (video.platform?.toLowerCase().contains(lower) ?? false) ||
            (video.author?.toLowerCase().contains(lower) ?? false);
      }).toList();

      filteredHistory.sort((a, b) {
        if (a.createdAt == null || b.createdAt == null) return 0;
        return b.createdAt!.compareTo(a.createdAt!);
      });

      state = state.copyWith(historyList: filteredHistory);
    } catch (e) {
      Logger.e('搜索历史记录时出错: $e');
      Utils.showSnackbar('错误', '搜索历史记录时出错: $e', isError: true);
    }
  }
}

final historyProvider =
    NotifierProvider.autoDispose<HistoryNotifier, HistoryState>(
  HistoryNotifier.new,
);
