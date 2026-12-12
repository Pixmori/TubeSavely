import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../theme/app_colors.dart';
import '../../../theme/app_spacing.dart';
import '../../../theme/app_text_styles.dart';
import '../../history/controllers/history_controller.dart';
import '../../history/views/history_view.dart';
import '../../main/controllers/main_controller.dart';
import '../controllers/tasks_controller.dart';
import 'tasks_view.dart';
import 'package:tubesavely/app/core/i18n/app_strings.dart';

/// 移动端统一传输中心视图 (进行中任务 + 已完成历史)
class TransfersView extends StatefulWidget {
  const TransfersView({super.key});

  @override
  State<TransfersView> createState() => _TransfersViewState();
}

class _TransfersViewState extends State<TransfersView>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TasksController _tasksController = Get.find<TasksController>();
  final HistoryController _historyController = Get.find<HistoryController>();
  final MainController _mainController = Get.find<MainController>();
  Worker? _tabWorker;
  int _currentTab = 0;

  @override
  void initState() {
    super.initState();
    _currentTab = _mainController.transfersTabIndex.value.clamp(0, 1);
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
        _mainController.transfersTabIndex.value = _currentTab;
      }
    });
    _tabWorker = ever(_mainController.transfersTabIndex, (int index) {
      final target = index.clamp(0, 1);
      if (mounted && _tabController.index != target) {
        _tabController.animateTo(target);
      }
    });
  }

  @override
  void dispose() {
    _tabWorker?.dispose();
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: _buildSegmentedHeader(context, isDark),
        centerTitle: true,
        actions: [
          Obx(() {
            final isEditing = _currentTab == 0
                ? _tasksController.isEditing.value
                : _historyController.isEditing.value;
            return IconButton(
              tooltip: isEditing ? '完成管理' : '批量管理',
              icon: Icon(
                isEditing ? Icons.check_rounded : Icons.checklist_rounded,
                size: 21,
                color: isEditing ? AppColors.primary : context.appTextPrimary,
              ),
              onPressed: () {
                if (_currentTab == 0) {
                  _tasksController.toggleEditMode();
                } else {
                  _historyController.toggleEditMode();
                }
              },
            );
          }),
        ],
      ),
      body: TabBarView(
        controller: _tabController,
        children: const [
          TasksView(embedded: true),
          HistoryView(embedded: true),
        ],
      ),
    );
  }

  Widget _buildSegmentedHeader(BuildContext context, bool isDark) {
    return Container(
      width: 220,
      height: 36,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1A1A22) : const Color(0xFFF4F4F5),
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
          Obx(() {
            final count = _tasksController.activeTasksCount;
            final label = AppStrings.tr('transfers_in_progress');
            return Tab(text: count > 0 ? '$label ($count)' : label);
          }),
          Tab(text: AppStrings.tr('transfers_completed')),
        ],
      ),
    );
  }
}
