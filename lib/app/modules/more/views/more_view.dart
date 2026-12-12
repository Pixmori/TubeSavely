import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:tubesavely/app/routes/app_routes.dart';

import '../../../core/navigation/app_navigator.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_text_styles.dart';
import '../../../widgets/adaptive/adaptive_scaffold.dart';
import '../../../widgets/app_about_dialog.dart';
import '../providers/more_provider.dart';

class MoreView extends ConsumerWidget {
  const MoreView({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(moreProvider);
    final notifier = ref.read(moreProvider.notifier);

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
              _buildAppInfo(state),
              SizedBox(height: 24.h),
              _buildSectionTitle('应用'),
              _buildAppSection(notifier),
              SizedBox(height: 24.h),
              _buildSectionTitle('关于'),
              _buildAboutSection(state, notifier),
              SizedBox(height: 24.h),
              _buildSectionTitle('联系我们'),
              _buildContactSection(notifier),
              SizedBox(height: 24.h),
              _buildSectionTitle('法律'),
              _buildLegalSection(state, notifier),
              SizedBox(height: 32.h),
              _buildVersionInfo(),
            ],
          ),
        ),
      ),
    );
  }

  // 应用信息
  Widget _buildAppInfo(MoreState state) {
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
          Text(
            state.appName,
            style: AppTextStyles.titleLarge,
          ),
          SizedBox(height: 8.h),
          Text(
            '版本 ${state.version} (${state.buildNumber})',
            style: AppTextStyles.bodyMedium.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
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
  Widget _buildAppSection(MoreNotifier notifier) {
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
            onTap: notifier.rateApp,
          ),
          _buildDivider(),
          _buildListTile(
            icon: Icons.share_outlined,
            title: '分享应用',
            onTap: notifier.shareApp,
          ),
          _buildDivider(),
          _buildListTile(
            icon: Icons.language_outlined,
            title: '访问网站',
            onTap: () => notifier.launchUrl(notifier.websiteUrl),
          ),
        ],
      ),
    );
  }

  // 关于分区
  Widget _buildAboutSection(MoreState state, MoreNotifier notifier) {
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
          _buildListTile(
            icon: Icons.update,
            title: '检查更新',
            subtitle: state.isCheckingUpdate ? '正在检查...' : null,
            onTap: notifier.checkForUpdates,
          ),
          _buildDivider(),
          _buildListTile(
            icon: Icons.history,
            title: '更新日志',
            onTap: () => _showChangelogDialog(notifier),
          ),
        ],
      ),
    );
  }

  // 联系我们分区
  Widget _buildContactSection(MoreNotifier notifier) {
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
            onTap: () => AppNavigator.toNamed(Routes.FEEDBACK),
          ),
          _buildDivider(),
          _buildListTile(
            icon: Icons.email_outlined,
            title: '发送邮件',
            subtitle: notifier.developerEmail,
            onTap: notifier.sendEmail,
          ),
          _buildDivider(),
          _buildListTile(
            icon: Icons.code,
            title: 'GitHub',
            onTap: () => notifier.launchUrl(notifier.githubUrl),
          ),
        ],
      ),
    );
  }

  // 法律分区
  Widget _buildLegalSection(MoreState state, MoreNotifier notifier) {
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
            onTap: () => notifier.launchUrl(notifier.privacyPolicyUrl),
          ),
          _buildDivider(),
          _buildListTile(
            icon: Icons.gavel_outlined,
            title: '服务条款',
            onTap: () => notifier.launchUrl(notifier.termsOfServiceUrl),
          ),
          _buildDivider(),
          _buildListTile(
            icon: Icons.verified_user_outlined,
            title: '开源许可',
            onTap: () => _showLicensesDialog(state),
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
  void _showChangelogDialog(MoreNotifier notifier) {
    notifier.fetchChangelogs();
    AppNavigator.showAppDialog<void>(
      builder: (dialogContext) => Consumer(
        builder: (context, ref, _) {
          final state = ref.watch(moreProvider);
          return AlertDialog(
            title: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('更新日志', style: AppTextStyles.titleMedium),
                if (state.isLoadingChangelog)
                  SizedBox(
                    width: 14.w,
                    height: 14.w,
                    child: const CircularProgressIndicator(strokeWidth: 2),
                  ),
              ],
            ),
            content: SizedBox(
              width: double.maxFinite,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (int i = 0; i < state.changelogs.length; i++) ...[
                      if (i > 0) SizedBox(height: 16.h),
                      _buildVersionChangeLog(
                        version: state.changelogs[i].version,
                        date: state.changelogs[i].date,
                        changes: state.changelogs[i].changes,
                      ),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.of(dialogContext).pop();
                  notifier.launchUrl(notifier.releasesUrl);
                },
                child: const Text('查看全部'),
              ),
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('关闭'),
              ),
            ],
          );
        },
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
  void _showLicensesDialog(MoreState state) {
    AppAboutDialog.showLicenses(
      version: state.version.isNotEmpty ? state.version : null,
    );
  }
}
