import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_strings.dart';
import '../../../../core/i18n/locale_provider.dart';
import '../../../../theme/app_colors.dart';
import '../../../../theme/app_spacing.dart';
import '../../../../widgets/user_avatar.dart';
import '../../../profile/providers/profile_provider.dart';
import '../../controllers/workspace_controller.dart';

/// 桌面工作台左侧分类导航栏 (Downie + Motrix 风格)
class WorkspaceSidebar extends ConsumerWidget {
  const WorkspaceSidebar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(localeProvider);
    final state = ref.watch(workspaceProvider);
    final notifier = ref.read(workspaceProvider.notifier);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      width: 220,
      decoration: BoxDecoration(
        color: (isDark ? AppColorTokens.dark : AppColorTokens.light).panelBg,
        border: Border(
          right: BorderSide(
            color: (isDark ? AppColorTokens.dark : AppColorTokens.light).panelBorder,
            width: 1,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: AppSpacing.sm),

          // 主分类导航区域
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
              children: [
                // 1. 传输与队列
                _buildSectionHeader(AppStrings.tr('ws_section_transfers'), isDark),
                const SizedBox(height: 4),
                _buildNavItem(
                  label: AppStrings.tr('ws_all_tasks'),
                  icon: Icons.layers_rounded,
                  section: WorkspaceSection.all,
                  count: state.totalCount,
                  isSelected: state.currentSection == WorkspaceSection.all,
                  onTap: () => notifier.setSection(WorkspaceSection.all),
                  isDark: isDark,
                ),
                const SizedBox(height: 2),
                _buildNavItem(
                  label: AppStrings.tr('ws_downloading'),
                  icon: Icons.arrow_downward_rounded,
                  section: WorkspaceSection.downloading,
                  count: state.downloadingCount,
                  isSelected:
                      state.currentSection == WorkspaceSection.downloading,
                  highlightCount: state.downloadingCount > 0,
                  onTap: () =>
                      notifier.setSection(WorkspaceSection.downloading),
                  isDark: isDark,
                ),
                const SizedBox(height: 2),
                _buildNavItem(
                  label: AppStrings.tr('ws_completed'),
                  icon: Icons.check_circle_outline_rounded,
                  section: WorkspaceSection.completed,
                  count: state.completedCount,
                  isSelected:
                      state.currentSection == WorkspaceSection.completed,
                  onTap: () => notifier.setSection(WorkspaceSection.completed),
                  isDark: isDark,
                ),

                const SizedBox(height: AppSpacing.md),
                _buildDivider(isDark),

                // 2. 媒体处理工具箱
                _buildSectionHeader(AppStrings.tr('ws_section_tools'), isDark),
                const SizedBox(height: 4),
                _buildNavItem(
                  label: AppStrings.tr('ws_convert'),
                  icon: Icons.transform_rounded,
                  section: WorkspaceSection.convert,
                  isSelected:
                      state.currentSection == WorkspaceSection.convert,
                  onTap: () => notifier.setSection(WorkspaceSection.convert),
                  isDark: isDark,
                ),
                const SizedBox(height: 2),
                _buildNavItem(
                  label: AppStrings.tr('ws_compress'),
                  icon: Icons.compress_rounded,
                  section: WorkspaceSection.compress,
                  isSelected:
                      state.currentSection == WorkspaceSection.compress,
                  onTap: () => notifier.setSection(WorkspaceSection.compress),
                  isDark: isDark,
                ),

                const SizedBox(height: AppSpacing.md),
                _buildDivider(isDark),

                // 3. 发现
                _buildSectionHeader(AppStrings.tr('ws_section_explore'), isDark),
                const SizedBox(height: 4),
                _buildNavItem(
                  label: AppStrings.tr('ws_trending'),
                  icon: Icons.local_fire_department_rounded,
                  section: WorkspaceSection.trending,
                  isSelected:
                      state.currentSection == WorkspaceSection.trending,
                  onTap: () => notifier.setSection(WorkspaceSection.trending),
                  isDark: isDark,
                ),
              ],
            ),
          ),

          // 底部用户简要卡片
          _buildUserFooter(context, notifier, isDark),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title, bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: (isDark ? AppColorTokens.dark : AppColorTokens.light).textSubtle,
          letterSpacing: 0.5,
        ),
      ),
    );
  }

  Widget _buildDivider(bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Divider(
        height: 1,
        thickness: 1,
        color: (isDark ? AppColorTokens.dark : AppColorTokens.light).panelBorder,
      ),
    );
  }

  Widget _buildNavItem({
    required String label,
    required IconData icon,
    required WorkspaceSection section,
    required bool isSelected,
    required VoidCallback onTap,
    required bool isDark,
    int? count,
    bool highlightCount = false,
  }) {
    final activeBg = (isDark ? AppColorTokens.dark : AppColorTokens.light).panelBorder;
    final activeFg = (isDark ? AppColorTokens.dark : AppColorTokens.light).textPrimary;
    final inactiveFg = (isDark ? AppColorTokens.dark : AppColorTokens.light).textMuted;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: isSelected ? activeBg : Colors.transparent,
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
          border: isSelected
              ? Border.all(
                  color: (isDark ? AppColorTokens.dark : AppColorTokens.light).panelBorderStrong,
                  width: 1,
                )
              : null,
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 17,
              color: isSelected ? AppColors.primary : inactiveFg,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                  color: isSelected ? activeFg : inactiveFg,
                ),
              ),
            ),
            if (count != null) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: highlightCount
                      ? AppColors.primary.withValues(alpha: 0.15)
                      : ((isDark ? AppColorTokens.dark : AppColorTokens.light).panelBorder),
                  borderRadius: BorderRadius.circular(AppSpacing.radiusRound),
                ),
                child: Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: highlightCount ? AppColors.primary : ((isDark ? AppColorTokens.dark : AppColorTokens.light).textMuted),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildUserFooter(
    BuildContext context,
    WorkspaceNotifier notifier,
    bool isDark,
  ) {
    return Consumer(
      builder: (context, ref, _) {
        final profileState = ref.watch(profileProvider);
        final isLogged = profileState.isLoggedIn;
        final user = profileState.user;
        final name = user?.username ??
            (isLogged
                ? AppStrings.tr('ws_logged_in_member')
                : AppStrings.tr('ws_guest'));

        return Container(
          padding: const EdgeInsets.all(AppSpacing.sm),
          decoration: BoxDecoration(
            color: (isDark ? AppColorTokens.dark : AppColorTokens.light).panelElevated,
            border: Border(
              top: BorderSide(
                color: (isDark ? AppColorTokens.dark : AppColorTokens.light).panelBorder,
                width: 1,
              ),
            ),
          ),
          child: InkWell(
            onTap: () => notifier.setSection(WorkspaceSection.profile),
            borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              child: Row(
                children: [
                  UserAvatar(
                    avatarUrl: user?.avatar,
                    username: user?.username,
                    email: user?.email,
                    size: 28,
                    isLoggedIn: isLogged,
                    loggedOutIcon: Icons.person_rounded,
                    loggedOutColor: AppColors.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: (isDark ? AppColorTokens.dark : AppColorTokens.light).textPrimary,
                        ),
                      ),
                      Text(
                        isLogged
                            ? AppStrings.tr('ws_vip_member')
                            : AppStrings.tr('ws_click_to_login'),
                        style: TextStyle(
                          fontSize: 10,
                          color: (isDark ? AppColorTokens.dark : AppColorTokens.light).textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 16,
                  color: (isDark ? AppColorTokens.dark : AppColorTokens.light).textSubtle,
                ),
              ],
            ),
          ),
        ),
        );
      },
    );
  }
}
