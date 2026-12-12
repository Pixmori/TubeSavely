import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import '../../../widgets/adaptive/adaptive_scaffold.dart';
import 'package:tubesavely/app/routes/app_pages.dart';

import '../../../core/navigation/app_navigator.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_text_styles.dart';
import '../../../widgets/app_about_dialog.dart';
import '../controllers/more_controller.dart';

import 'package:flutter/cupertino.dart';

class MoreView extends GetView<MoreController> {
  const MoreView({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return AdaptiveScaffold(
      appBar: AppBar(
        title: Text('更多', style: AppTextStyles.titleLarge),
        centerTitle: true,
      ),
      cupertinoNavBar: const CupertinoNavigationBar(
        middle: Text('更多'),
      ),
      body: SingleChildScrollView(
        child: Padding(
          padding: EdgeInsets.all(16.w),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildAppInfo(),
              SizedBox(height: 24.h),
              _buildSectionTitle('应用'),
              _buildAppSection(),
              SizedBox(height: 24.h),
              _buildSectionTitle('关于'),
              _buildAboutSection(),
              SizedBox(height: 24.h),
              _buildSectionTitle('联系我们'),
              _buildContactSection(),
              SizedBox(height: 24.h),
              _buildSectionTitle('法律'),
              _buildLegalSection(),
              SizedBox(height: 32.h),
              _buildVersionInfo(),
            ],
          ),
        ),
      ),
    );
  }

  // 应用信息
  Widget _buildAppInfo() {
    return Center(
      child: Column(
        children: [
          Container(
            width: 96.w,
            height: 96.w,
            padding: EdgeInsets.all(10.w),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20.r),
              color: AppColors.primary.withValues(alpha: 0.08),
            ),
            child: Image.asset(
              'assets/images/ic_logo.png',
              fit: BoxFit.contain,
            ),
          ),
          SizedBox(height: 16.h),
          Obx(() => Text(
                controller.appName.value,
                style: AppTextStyles.titleLarge,
              )),
          SizedBox(height: 8.h),
          Obx(() => Text(
                '版本 ${controller.version.value} (${controller.buildNumber.value})',
                style: AppTextStyles.bodyMedium.copyWith(
                  color: AppColors.textSecondary,
                ),
              )),
        ],
      ),
    );
  }

  // 版本信息
  Widget _buildVersionInfo() {
    return Center(
      child: Column(
        children: [
          Text(
            '© ${DateTime.now().year} TubeSavely Team',
            style: AppTextStyles.bodySmall.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  // 分区标题
  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: EdgeInsets.only(bottom: 8.h),
      child: Text(
        title,
        style: AppTextStyles.titleMedium.copyWith(
          color: AppColors.primary,
        ),
      ),
    );
  }

  // 应用分区
  Widget _buildAppSection() {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12.r),
        side: BorderSide(color: AppColors.border),
      ),
      child: Column(
        children: [
          _buildListTile(
            icon: Icons.star_outline,
            title: '评分应用',
            onTap: controller.rateApp,
          ),
          _buildDivider(),
          _buildListTile(
            icon: Icons.share_outlined,
            title: '分享应用',
            onTap: controller.shareApp,
          ),
          _buildDivider(),
          _buildListTile(
            icon: Icons.language_outlined,
            title: '访问网站',
            onTap: () => controller.launchUrl(controller.websiteUrl),
          ),
        ],
      ),
    );
  }

  // 关于分区
  Widget _buildAboutSection() {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12.r),
        side: BorderSide(color: AppColors.border),
      ),
      child: Column(
        children: [
          _buildListTile(
            icon: Icons.info_outline,
            title: '关于 TubeSavely',
            onTap: () => _showAboutDialog(),
          ),
          _buildDivider(),
          Obx(() => _buildListTile(
                icon: Icons.update,
                title: '检查更新',
                subtitle: controller.isCheckingUpdate.value ? '正在检查...' : null,
                onTap: controller.checkForUpdates,
              )),
          _buildDivider(),
          _buildListTile(
            icon: Icons.history,
            title: '更新日志',
            onTap: () => _showChangelogDialog(),
          ),
        ],
      ),
    );
  }

  // 联系我们分区
  Widget _buildContactSection() {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12.r),
        side: BorderSide(color: AppColors.border),
      ),
      child: Column(
        children: [
          _buildListTile(
            icon: Icons.feedback_outlined,
            title: '意见反馈',
            onTap: () => Get.toNamed(Routes.FEEDBACK),
          ),
          _buildDivider(),
          _buildListTile(
            icon: Icons.email_outlined,
            title: '发送邮件',
            subtitle: controller.developerEmail,
            onTap: controller.sendEmail,
          ),
          _buildDivider(),
          _buildListTile(
            icon: Icons.code,
            title: 'GitHub',
            onTap: () => controller.launchUrl(controller.githubUrl),
          ),
        ],
      ),
    );
  }

  // 法律分区
  Widget _buildLegalSection() {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12.r),
        side: BorderSide(color: AppColors.border),
      ),
      child: Column(
        children: [
          _buildListTile(
            icon: Icons.privacy_tip_outlined,
            title: '隐私政策',
            onTap: () => controller.launchUrl(controller.privacyPolicyUrl),
          ),
          _buildDivider(),
          _buildListTile(
            icon: Icons.gavel_outlined,
            title: '服务条款',
            onTap: () => controller.launchUrl(controller.termsOfServiceUrl),
          ),
          _buildDivider(),
          _buildListTile(
            icon: Icons.verified_user_outlined,
            title: '开源许可',
            onTap: () => _showLicensesDialog(),
          ),
        ],
      ),
    );
  }

  // 列表项
  Widget _buildListTile({
    required IconData icon,
    required String title,
    String? subtitle,
    required VoidCallback onTap,
  }) {
    return ListTile(
      leading: Icon(icon, color: AppColors.primary),
      title: Text(title, style: AppTextStyles.bodyMedium),
      subtitle: subtitle != null
          ? Text(
              subtitle,
              style: AppTextStyles.bodySmall.copyWith(
                color: AppColors.textSecondary,
              ),
            )
          : null,
      trailing: Icon(
        Icons.arrow_forward_ios,
        size: 16.sp,
        color: AppColors.textSecondary,
      ),
      onTap: onTap,
    );
  }

  // 分隔线
  Widget _buildDivider() {
    return Divider(
      height: 1,
      thickness: 1,
      color: AppColors.border,
      indent: 16.w,
      endIndent: 16.w,
    );
  }

  // 关于对话框（与设置页共用统一弹窗）
  void _showAboutDialog() {
    AppAboutDialog.show();
  }

  // 功能项
  Widget _buildFeatureItem(String text) {
    return Padding(
      padding: EdgeInsets.only(bottom: 4.h),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('• ', style: AppTextStyles.bodyMedium),
          Expanded(
            child: Text(text, style: AppTextStyles.bodyMedium),
          ),
        ],
      ),
    );
  }

  // 更新日志对话框
  void _showChangelogDialog() {
    controller.fetchChangelogs();
    AppNavigator.showAppDialog<void>(
      builder: (dialogContext) => AlertDialog(
        title: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('更新日志', style: AppTextStyles.titleMedium),
            Obx(() => controller.isLoadingChangelog.value
                ? SizedBox(
                    width: 14.w,
                    height: 14.w,
                    child: const CircularProgressIndicator(strokeWidth: 2),
                  )
                : const SizedBox.shrink()),
          ],
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Obx(() => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (int i = 0; i < controller.changelogs.length; i++) ...[
                      if (i > 0) SizedBox(height: 16.h),
                      _buildVersionChangeLog(
                        version: controller.changelogs[i].version,
                        date: controller.changelogs[i].date,
                        changes: controller.changelogs[i].changes,
                      ),
                    ],
                  ],
                )),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              controller.launchUrl(controller.releasesUrl);
            },
            child: const Text('查看全部'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  // 版本更新日志
  Widget _buildVersionChangeLog({
    required String version,
    required String date,
    required List<String> changes,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'v$version - $date',
          style: AppTextStyles.bodyMedium.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        SizedBox(height: 8.h),
        ...changes.map((change) => _buildFeatureItem(change)).toList(),
      ],
    );
  }

  // 许可证对话框
  void _showLicensesDialog() {
    AppAboutDialog.showLicenses(
      version: controller.version.value.isNotEmpty
          ? controller.version.value
          : null,
    );
  }
}
