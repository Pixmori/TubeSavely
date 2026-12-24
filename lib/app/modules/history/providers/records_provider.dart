import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:open_file/open_file.dart';
import 'package:path/path.dart' as p;

import '../../../core/i18n/app_strings.dart';
import '../../../core/providers/app_services_providers.dart' as providers;
import '../../../data/models/activity_record_model.dart';
import '../../../services/record_service.dart';
import '../../../utils/logger.dart';
import '../../../utils/media_export_helper.dart';
import '../../../utils/utils.dart';

/// 用于隔离不同入口（桌面弹窗 / 传输中心内嵌 / 个人中心历史页）的记录状态作用域
@immutable
class RecordsScope {
  final String id;
  final RecordType initialType;

  const RecordsScope({
    required this.id,
    this.initialType = RecordType.parse,
  });

  static const mobileTransfers = RecordsScope(
    id: 'mobile_transfers',
    initialType: RecordType.download,
  );

  static const mobileHistory = RecordsScope(
    id: 'mobile_history',
    initialType: RecordType.parse,
  );

  static RecordsScope desktopDialog(RecordType initialType) => RecordsScope(
        id: 'desktop_dialog',
        initialType: initialType,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RecordsScope &&
          id == other.id &&
          initialType == other.initialType;

  @override
  int get hashCode => Object.hash(id, initialType);
}

@immutable
class RecordsState {
  final RecordType activeType;
  final RecordStatus? statusFilter;
  final String searchKeyword;
  final List<ActivityRecord> records;
  final Map<RecordType, int> counts;
  final CompressRecordStats compressStats;
  final bool isLoading;
  final bool isEditing;
  final Set<String> selectedIds;

  const RecordsState({
    this.activeType = RecordType.parse,
    this.statusFilter,
    this.searchKeyword = '',
    this.records = const [],
    this.counts = const {
      RecordType.parse: 0,
      RecordType.download: 0,
      RecordType.convert: 0,
      RecordType.compress: 0,
    },
    this.compressStats = const CompressRecordStats(),
    this.isLoading = false,
    this.isEditing = false,
    this.selectedIds = const {},
  });

  int countFor(RecordType type) => counts[type] ?? 0;

  int get totalCount => counts.values.fold(0, (a, b) => a + b);

  RecordsState copyWith({
    RecordType? activeType,
    RecordStatus? statusFilter,
    bool clearStatusFilter = false,
    String? searchKeyword,
    List<ActivityRecord>? records,
    Map<RecordType, int>? counts,
    CompressRecordStats? compressStats,
    bool? isLoading,
    bool? isEditing,
    Set<String>? selectedIds,
  }) {
    return RecordsState(
      activeType: activeType ?? this.activeType,
      statusFilter:
          clearStatusFilter ? null : (statusFilter ?? this.statusFilter),
      searchKeyword: searchKeyword ?? this.searchKeyword,
      records: records ?? this.records,
      counts: counts ?? this.counts,
      compressStats: compressStats ?? this.compressStats,
      isLoading: isLoading ?? this.isLoading,
      isEditing: isEditing ?? this.isEditing,
      selectedIds: selectedIds ?? this.selectedIds,
    );
  }
}

class RecordsNotifier extends Notifier<RecordsState> {
  RecordsNotifier(this.scope);

  final RecordsScope scope;
  late final RecordService _recordService;
  int _loadSeq = 0;

  @override
  RecordsState build() {
    _recordService = ref.read(providers.recordServiceProvider);

    void onChanged() {
      if (ref.mounted) {
        unawaited(refresh(showLoading: false));
      }
    }

    _recordService.addListener(onChanged);
    ref.onDispose(() {
      _recordService.removeListener(onChanged);
    });

    Future.microtask(() => refresh(showLoading: true));
    return RecordsState(activeType: scope.initialType, isLoading: true);
  }

  Future<void> refresh({bool showLoading = false}) async {
    final seq = ++_loadSeq;
    if (showLoading) {
      state = state.copyWith(isLoading: true);
    }

    try {
      final results = await Future.wait([
        _recordService.queryRecords(
          type: state.activeType,
          status: state.statusFilter,
          keyword: state.searchKeyword,
        ),
        _recordService.getCounts(),
        _recordService.getCompressStats(),
      ]);

      if (!ref.mounted || seq != _loadSeq) return;

      final records = results[0] as List<ActivityRecord>;
      final counts = results[1] as Map<RecordType, int>;
      final compressStats = results[2] as CompressRecordStats;
      final validIds = records.map((r) => r.id).toSet();

      state = state.copyWith(
        records: records,
        counts: counts,
        compressStats: compressStats,
        isLoading: false,
        selectedIds: state.selectedIds.intersection(validIds),
      );
    } catch (e) {
      Logger.e('Failed to load activity records: $e');
      if (!ref.mounted || seq != _loadSeq) return;
      state = state.copyWith(isLoading: false);
    }
  }

  void setActiveType(RecordType type) {
    if (state.activeType == type) return;
    state = state.copyWith(
      activeType: type,
      isEditing: false,
      selectedIds: const {},
    );
    unawaited(refresh(showLoading: true));
  }

  void setStatusFilter(RecordStatus? status) {
    if (state.statusFilter == status) return;
    state = state.copyWith(
      statusFilter: status,
      clearStatusFilter: status == null,
      selectedIds: const {},
    );
    unawaited(refresh(showLoading: false));
  }

  void setSearchKeyword(String keyword) {
    if (state.searchKeyword == keyword) return;
    state = state.copyWith(
      searchKeyword: keyword,
      selectedIds: const {},
    );
    unawaited(refresh(showLoading: false));
  }

  void toggleEditMode() {
    final next = !state.isEditing;
    state = state.copyWith(
      isEditing: next,
      selectedIds: next ? state.selectedIds : const {},
    );
  }

  void toggleSelect(String id) {
    final next = Set<String>.from(state.selectedIds);
    if (!next.add(id)) {
      next.remove(id);
    }
    state = state.copyWith(selectedIds: next);
  }

  void selectAll() {
    if (state.selectedIds.length == state.records.length &&
        state.records.isNotEmpty) {
      state = state.copyWith(selectedIds: const {});
    } else {
      state = state.copyWith(
        selectedIds: state.records.map((r) => r.id).toSet(),
      );
    }
  }

  Future<void> deleteRecord(
    String id, {
    bool deleteLocalFile = false,
  }) async {
    try {
      await _recordService.deleteRecords(
        [id],
        deleteLocalFiles: deleteLocalFile,
      );
      if (!ref.mounted) return;
      await refresh(showLoading: false);
    } catch (e) {
      Logger.e('Failed to delete record $id: $e');
      Utils.showSnackbar(
        AppStrings.tr('error'),
        AppStrings.tr('history_delete_error', params: {'error': '$e'}),
        isError: true,
      );
    }
  }

  Future<void> deleteSelected({bool deleteLocalFiles = false}) async {
    if (state.selectedIds.isEmpty) return;
    try {
      await _recordService.deleteRecords(
        state.selectedIds,
        deleteLocalFiles: deleteLocalFiles,
      );
      if (!ref.mounted) return;
      state = state.copyWith(selectedIds: const {}, isEditing: false);
      await refresh(showLoading: false);
      Utils.showSnackbar(
        AppStrings.tr('success'),
        AppStrings.tr('history_deleted_selected'),
      );
    } catch (e) {
      Logger.e('Failed to delete selected records: $e');
      Utils.showSnackbar(
        AppStrings.tr('error'),
        AppStrings.tr('history_delete_error', params: {'error': '$e'}),
        isError: true,
      );
    }
  }

  Future<void> clearCurrentCategory() async {
    try {
      await _recordService.clearRecords(type: state.activeType);
      if (!ref.mounted) return;
      state = state.copyWith(selectedIds: const {}, isEditing: false);
      await refresh(showLoading: false);
      Utils.showSnackbar(
        AppStrings.tr('success'),
        AppStrings.tr('records_cleared_category'),
      );
    } catch (e) {
      Logger.e('Failed to clear records: $e');
      Utils.showSnackbar(
        AppStrings.tr('error'),
        AppStrings.tr('history_clear_error', params: {'error': '$e'}),
        isError: true,
      );
    }
  }

  Future<void> copySourceUrl(ActivityRecord record) async {
    final url = record.sourceUrl?.trim() ?? '';
    if (url.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: url));
    Utils.showSnackbar(
      AppStrings.tr('success'),
      AppStrings.tr('records_link_copied'),
    );
  }

  Future<void> openOutputFile(ActivityRecord record) async {
    final path = record.outputPath?.trim() ?? '';
    if (path.isEmpty || !await File(path).exists()) {
      Utils.showSnackbar(
        AppStrings.tr('tips'),
        AppStrings.tr('file_not_exist'),
        isError: true,
      );
      return;
    }
    await OpenFile.open(path);
  }

  Future<void> openOutputDirectory(ActivityRecord record) async {
    final path = record.outputPath?.trim() ?? '';
    final file = File(path);
    final exists = path.isNotEmpty && await file.exists();
    var dirPath = path.isNotEmpty ? p.dirname(path) : '';
    if (!exists && (dirPath.isEmpty || !await Directory(dirPath).exists())) {
      final storage = ref.read(providers.storageProvider);
      dirPath = switch (record.type) {
        RecordType.download => await storage.resolveDownloadsDir(),
        RecordType.convert => await storage.resolveConvertedDir(),
        RecordType.compress => await storage.resolveCompressedDir(),
        RecordType.parse => await storage.resolveBaseOutputDir(),
      };
    }

    try {
      if (Platform.isMacOS) {
        if (exists) {
          await Process.run('open', ['-R', path]);
        } else {
          await Process.run('open', [dirPath]);
        }
      } else if (Platform.isWindows) {
        if (exists) {
          await Process.run('explorer.exe', ['/select,', path]);
        } else {
          await Process.run('explorer.exe', [dirPath]);
        }
      } else if (Platform.isLinux) {
        await Process.run('xdg-open', [dirPath]);
      } else {
        await OpenFile.open(exists ? path : dirPath);
      }
    } catch (e) {
      Logger.w('Failed to open output directory: $e');
      Utils.showSnackbar(
        AppStrings.tr('error'),
        AppStrings.tr('open_location_error', params: {'error': '$e'}),
        isError: true,
      );
    }
  }

  Future<void> exportOutputFile(ActivityRecord record) async {
    final path = record.outputPath?.trim() ?? '';
    if (path.isEmpty || !await File(path).exists()) {
      Utils.showSnackbar(
        AppStrings.tr('tips'),
        AppStrings.tr('file_not_exist'),
        isError: true,
      );
      return;
    }
    await MediaExportHelper.exportFile(path);
  }
}

final recordsProvider = NotifierProvider.autoDispose
    .family<RecordsNotifier, RecordsState, RecordsScope>(
  RecordsNotifier.new,
);
