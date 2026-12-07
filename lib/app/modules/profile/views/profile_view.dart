import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../routes/app_pages.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_spacing.dart';
import '../../../theme/app_text_styles.dart';
import '../../../utils/dev_utils.dart';
import '../../../widgets/studio_widgets.dart';
import '../controllers/profile_controller.dart';

/// 个人中心视图 (Studio Obsidian & Alabaster)
class ProfileView extends GetView<ProfileController> {
  const ProfileView({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('我的'),
        actions: [
          IconButton(
            tooltip: '应用设置',
            icon: const Icon(Icons.settings_outlined, size: 21),
            onPressed: controller.goToSettings,
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: RefreshIndicator(
          onRefresh: controller.refreshUserInfo,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.pagePaddingHorizontal,
              vertical: AppSpacing.md,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildAccountCard(context),
                const SizedBox(height: AppSpacing.lg),
                _buildMenuGroup(
                  context,
                  title: '媒体与记录',
                  items: [
                    _MenuItem(
                      icon: Icons.download_outlined,
                      title: '下载队列',
                      subtitle: '管理进行中与暂停任务',
                      color: AppColors.primary,
                      onTap: controller.goToTasks,
                    ),
                    _MenuItem(
                      icon: Icons.history_rounded,
                      title: '解析历史',
                      subtitle: '查看最近解析与下载记录',
                      color: AppColors.info,
                      onTap: controller.goToHistory,
                    ),
                    _MenuItem(
                      icon: Icons.swap_horiz_rounded,
                      title: '格式转换',
                      subtitle: '视频与音频格式互转、提取音频',
                      color: AppColors.success,
                      onTap: controller.goToConvert,
                    ),
                    _MenuItem(
                      icon: Icons.compress_rounded,
                      title: '视频压缩',
                      subtitle: '画质平衡与体积优化',
                      color: AppColors.info,
                      onTap: controller.goToCompress,
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),
                _buildMenuGroup(
                  context,
                  title: '系统与支持',
                  items: [
                    _MenuItem(
                      icon: Icons.tune_rounded,
                      title: '应用设置',
                      subtitle: '主题、语言、下载路径与清晰度',
                      color: context.appTextPrimary,
                      onTap: controller.goToSettings,
                    ),
                    _MenuItem(
                      icon: Icons.feedback_outlined,
                      title: '意见反馈',
                      subtitle: '提交问题或功能建议',
                      color: AppColors.warning,
                      onTap: () => Get.toNamed(Routes.FEEDBACK),
                    ),
                    _MenuItem(
                      icon: Icons.info_outline_rounded,
                      title: '更多与关于',
                      subtitle: '更新日志、社交链接与开源许可',
                      color: AppColors.primary,
                      onTap: controller.goToMore,
                    ),
                    if (DevUtils.isDevMode)
                      _MenuItem(
                        icon: Icons.developer_mode_rounded,
                        title: '开发者选项',
                        subtitle: '接口调试与运行日志',
                        color: AppColors.info,
                        onTap: controller.goToDeveloper,
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),
                Obx(() {
                  if (!controller.isLoggedIn.value) {
                    return const SizedBox.shrink();
                  }
                  return SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: OutlinedButton.icon(
                      onPressed: controller.logout,
                      icon: const Icon(
                        Icons.logout_rounded,
                        size: 18,
                        color: AppColors.error,
                      ),
                      label: const Text(
                        '退出登录',
                        style: TextStyle(
                          color: AppColors.error,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(
                          color: AppColors.error.withValues(alpha: 0.35),
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  );
                }),
                const SizedBox(height: AppSpacing.xl),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAccountCard(BuildContext context) {
    return Obx(() {
      final isLoggedIn = controller.isLoggedIn.value;
      final user = controller.user.value;

      if (!isLoggedIn || user == null) {
        return StudioCard(
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainer,
                  shape: BoxShape.circle,
                  border: Border.all(color: context.appBorder),
                ),
                child: Icon(
                  Icons.person_outline_rounded,
                  size: 26,
                  color: context.appTextSecondary,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '登录 TubeSavely 账号',
                      style: AppTextStyles.titleSmall.copyWith(
                        color: context.appTextPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '开源免费，登录后即可解析并下载全网媒体',
                      style: AppTextStyles.bodySmall.copyWith(
                        color: context.appTextSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              ElevatedButton(
                onPressed: controller.login,
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                ),
                child: const Text('登录'),
              ),
            ],
          ),
        );
      }

      final username = user.username ?? '';
      final email = user.email ?? '';

      return StudioCard(
        child: Row(
          children: [
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                gradient: AppColors.primaryGradient,
                shape: BoxShape.circle,
              ),
              child: Center(
                child: Text(
                  username.isNotEmpty
                      ? username.characters.first.toUpperCase()
                      : 'U',
                  style: AppTextStyles.titleLarge.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          username.isNotEmpty ? username : 'TubeSavely 用户',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.titleMedium.copyWith(
                            color: context.appTextPrimary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      const StudioStatusBadge(
                        label: '开源免费',
                        color: AppColors.success,
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    email.isNotEmpty
                        ? email
                        : '注册时间 ${controller.getRegistrationDate()}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.bodySmall.copyWith(
                      color: context.appTextSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    });
  }

  Widget _buildMenuGroup(
    BuildContext context, {
    required String title,
    required List<_MenuItem> items,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: AppSpacing.sm),
          child: Text(
            title,
            style: AppTextStyles.labelMedium.copyWith(
              color: context.appTextSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        StudioCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (int i = 0; i < items.length; i++) ...[
                _buildMenuTile(context, items[i]),
                if (i < items.length - 1)
                  Divider(
                    height: 1,
                    indent: 54,
                    color: context.appBorder,
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMenuTile(BuildContext context, _MenuItem item) {
    return InkWell(
      onTap: item.onTap,
      borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: item.color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(item.icon, color: item.color, size: 18),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    style: AppTextStyles.bodyMedium.copyWith(
                      color: context.appTextPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    item.subtitle,
                    style: AppTextStyles.labelSmall.copyWith(
                      color: context.appTextSecondary,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: context.appTextSecondary,
            ),
          ],
        ),
      ),
    );
  }
}

class _MenuItem {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback onTap;

  const _MenuItem({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.onTap,
  });
}
