import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/locale_provider.dart';
import '../../../core/providers/app_services_providers.dart';
import '../../../data/models/activity_record_model.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_spacing.dart';
import '../../../theme/app_text_styles.dart';
import '../../history/providers/records_provider.dart';
import '../../history/views/history_view.dart';
import '../../main/providers/main_provider.dart';
import '../providers/tasks_provider.dart';
import 'tasks_view.dart';
import 'package:tubesavely/app/core/i18n/app_strings.dart';

/// 移动端统一传输中心视图 (进行中任务 + 已完成历史)
class TransfersView extends ConsumerStatefulWidget {
  const TransfersView({super.key});

  @override
  ConsumerState<TransfersView> createState() => _TransfersViewState();
}

class _TransfersViewState extends ConsumerState<TransfersView>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  int _currentTab = 0;

  @override
  void initState() {
    super.initState();
    _currentTab = ref.read(mainProvider).transfersTabIndex.clamp(0, 1);
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: _currentTab,
    );
    _tabController.addListener(() {
      if (_tabController.index != _currentTab) {
        setState(() {
          _currentTab = _tabController.index;
        });
        ref.read(mainProvider.notifier).setTransfersTabIndex(_currentTab);
      }
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(localeProvider);
    ref.listen<int>(
      mainProvider.select((s) => s.transfersTabIndex),
      (_, index) {
        final target = index.clamp(0, 1);
        if (mounted && _tabController.index != target) {
          _tabController.animateTo(target);
        }
      },
    );

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final tasksEditing = ref.watch(tasksProvider).isEditing;
    final historyEditing =
        ref.watch(recordsProvider(RecordsScope.mobileTransfers)).isEditing;
    final isEditing = _currentTab == 0 ? tasksEditing : historyEditing;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: _buildSegmentedHeader(context, isDark),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: isEditing
                ? AppStrings.tr('tasks_manage_done')
                : AppStrings.tr('tasks_manage_batch'),
            icon: Icon(
              isEditing ? Icons.check_rounded : Icons.checklist_rounded,
              size: 21,
              color: isEditing ? AppColors.primary : context.appTextPrimary,
            ),
            onPressed: () {
              if (_currentTab == 0) {
                ref.read(tasksProvider.notifier).toggleEditMode();
              } else {
                ref
                    .read(
                      recordsProvider(RecordsScope.mobileTransfers).notifier,
                    )
                    .toggleEditMode();
              }
            },
          ),
        ],
      ),
      body: TabBarView(
        controller: _tabController,
        children: const [
          TasksView(embedded: true),
          HistoryView(
            embedded: true,
            initialType: RecordType.download,
            scope: RecordsScope.mobileTransfers,
          ),
        ],
      ),
    );
  }

  Widget _buildSegmentedHeader(BuildContext context, bool isDark) {
    final downloadService = ref.read(downloadServiceProvider);

    return Container(
      width: 220,
      height: 36,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: context.appInputFill,
        borderRadius: BorderRadius.circular(AppSpacing.radiusRound),
        border: Border.all(
          color: context.appBorder,
          width: 1,
        ),
      ),
      child: TabBar(
        controller: _tabController,
        indicatorSize: TabBarIndicatorSize.tab,
        dividerColor: Colors.transparent,
        indicator: BoxDecoration(
          gradient: AppColors.primaryGradient,
          borderRadius: BorderRadius.circular(AppSpacing.radiusRound),
        ),
        labelColor: Colors.white,
        unselectedLabelColor: context.appTextSecondary,
        labelStyle: AppTextStyles.labelMedium.copyWith(
          fontWeight: FontWeight.w600,
        ),
        unselectedLabelStyle: AppTextStyles.labelMedium,
        tabs: [
          ListenableBuilder(
            listenable: downloadService.taskListChanges,
            builder: (context, _) {
              final count = ref.read(tasksProvider.notifier).activeTasksCount;
              final label = AppStrings.tr('transfers_in_progress');
              return Tab(text: count > 0 ? '$label ($count)' : label);
            },
          ),
          Tab(text: AppStrings.tr('transfers_completed')),
        ],
      ),
    );
  }
}
