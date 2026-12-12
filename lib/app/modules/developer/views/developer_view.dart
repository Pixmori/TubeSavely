import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../../core/i18n/app_strings.dart';
import '../../../core/i18n/locale_provider.dart';
import '../../../core/navigation/app_navigator.dart';
import '../../../routes/app_routes.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_text_styles.dart';
import '../../../widgets/adaptive/adaptive_scaffold.dart';
import '../controllers/developer_controller.dart';

/// 开发者测试页面
class DeveloperView extends ConsumerWidget {
  const DeveloperView({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(localeProvider);
    final state = ref.watch(developerProvider);
    final notifier = ref.read(developerProvider.notifier);

    return AdaptiveScaffold(
      appBar: AppBar(
        title: Text(
          AppStrings.tr('dev_title'),
          style: AppTextStyles.titleLarge,
        ),
        centerTitle: true,
        elevation: 0,
      ),
      cupertinoNavBar: CupertinoNavigationBar(
        middle: Text(AppStrings.tr('dev_title')),
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.all(16.w),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 功能分组标题
            _buildSectionTitle(AppStrings.tr('dev_sec_account')),
            _buildLoginTestSection(state, notifier),
            SizedBox(height: 16.h),
            _buildMockLoginSection(state, notifier),
            SizedBox(height: 24.h),

            // 用户信息区域
            _buildSectionTitle(AppStrings.tr('dev_sec_user_info')),
            _buildUserInfoSection(state, notifier),
            SizedBox(height: 24.h),

            // 高级用户测试
            _buildSectionTitle(AppStrings.tr('dev_sec_membership')),
            _buildPremiumTestSection(state, notifier),
            SizedBox(height: 24.h),

            // API测试（放在最后，不常用）
            _buildSectionTitle(AppStrings.tr('dev_sec_api_tools')),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => AppNavigator.toNamed(Routes.API_TEST),
                    icon: const Icon(Icons.api),
                    label: Text(AppStrings.tr('dev_open_api_tool')),
                    style: ElevatedButton.styleFrom(
                      padding: EdgeInsets.symmetric(vertical: 12.h),
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: 8.h),
            _buildApiTestSection(state, notifier),
          ],
        ),
      ),
    );
  }

  /// 构建分组标题
  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: EdgeInsets.only(bottom: 8.h),
      child: Row(
        children: [
          Container(
            width: 4.w,
            height: 20.h,
            decoration: BoxDecoration(
              color: AppColors.primary,
              borderRadius: BorderRadius.circular(2.r),
            ),
          ),
          SizedBox(width: 8.w),
          Text(
            title,
            style: AppTextStyles.titleMedium.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  /// 构建用户信息区域
  Widget _buildUserInfoSection(
    DeveloperState state,
    DeveloperNotifier notifier,
  ) {
    final isLoggedIn = state.isLoggedIn;
    final user = state.currentUser;

    return Card(
        elevation: 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12.r),
        ),
        child: Padding(
          padding: EdgeInsets.all(16.w),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (isLoggedIn && user != null) ...[
                // 用户基本信息头部
                Row(
                  children: [
                    Container(
                      width: 60.w,
                      height: 60.w,
                      decoration: BoxDecoration(
                        color: AppColors.primary.withAlpha(30),
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: Icon(
                          Icons.person,
                          size: 30.sp,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                    SizedBox(width: 16.w),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            user.username ?? AppStrings.tr('dev_no_username'),
                            style: AppTextStyles.titleMedium.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          SizedBox(height: 4.h),
                          Text(
                            user.email ?? AppStrings.tr('dev_no_email'),
                            style: AppTextStyles.bodyMedium,
                          ),
                          SizedBox(height: 4.h),
                          Row(
                            children: [
                              Container(
                                padding: EdgeInsets.symmetric(
                                  horizontal: 8.w,
                                  vertical: 2.h,
                                ),
                                decoration: BoxDecoration(
                                  color: user.isPremium
                                      ? AppColors.warning.withAlpha(50)
                                      : AppColors.textSecondary.withAlpha(50),
                                  borderRadius: BorderRadius.circular(4.r),
                                ),
                                child: Text(
                                  user.isPro
                                      ? AppStrings.tr('dev_tier_pro')
                                      : (user.isPremium ? AppStrings.tr('dev_tier_premium') : AppStrings.tr('dev_tier_free')),
                                  style: TextStyle(
                                    fontSize: 10.sp,
                                    color: user.isPremium
                                        ? AppColors.warning
                                        : AppColors.textSecondary,
                                  ),
                                ),
                              ),
                              SizedBox(width: 8.w),
                              Container(
                                padding: EdgeInsets.symmetric(
                                  horizontal: 8.w,
                                  vertical: 2.h,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.info.withAlpha(50),
                                  borderRadius: BorderRadius.circular(4.r),
                                ),
                                child: Text(
                                  AppStrings.tr('dev_credits_count', params: {'count': '${user.credits}'}),
                                  style: TextStyle(
                                    fontSize: 10.sp,
                                    color: AppColors.info,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 16.h),

                // 用户详细信息
                Container(
                  width: double.infinity,
                  padding: EdgeInsets.all(12.w),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceVariant,
                    borderRadius: BorderRadius.circular(8.r),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildInfoRow('ID', user.id?.toString() ?? ''),
                      _buildInfoRow(AppStrings.tr('dev_user_id'), user.userId ?? ''),
                      _buildInfoRow(AppStrings.tr('dev_level'), '${user.level}'),
                      _buildInfoRow(
                          AppStrings.tr('dev_membership_expiry'),
                          user.membershipExpiry != null
                              ? '${user.membershipExpiry!.year}-${user.membershipExpiry!.month.toString().padLeft(2, '0')}-${user.membershipExpiry!.day.toString().padLeft(2, '0')}'
                              : AppStrings.tr('dev_none')),
                      _buildInfoRow(
                          AppStrings.tr('dev_membership_status'),
                          user.isMembershipActive ? AppStrings.tr('dev_status_active') : AppStrings.tr('dev_status_inactive')),
                    ],
                  ),
                ),
                SizedBox(height: 16.h),

                // 退出登录按钮
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: notifier.logout,
                    icon: Icon(Icons.logout),
                    label: Text(AppStrings.tr('dev_logout')),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.error.withAlpha(30),
                      foregroundColor: AppColors.error,
                      padding: EdgeInsets.symmetric(vertical: 12.h),
                    ),
                  ),
                ),
              ] else
                // 未登录状态
                Container(
                  padding: EdgeInsets.all(16.w),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceVariant,
                    borderRadius: BorderRadius.circular(8.r),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    children: [
                      Icon(
                        Icons.person_off_outlined,
                        size: 48.sp,
                        color: AppColors.textSecondary,
                      ),
                      SizedBox(height: 16.h),
                      Text(
                        AppStrings.tr('dev_not_logged_in'),
                        style: AppTextStyles.titleMedium.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                      SizedBox(height: 8.h),
                      Text(
                        AppStrings.tr('dev_login_prompt'),
                        style: AppTextStyles.bodyMedium.copyWith(
                          color: AppColors.textSecondary,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      );
  }

  /// 构建API测试区域
  Widget _buildApiTestSection(
    DeveloperState state,
    DeveloperNotifier notifier,
  ) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12.r),
      ),
      child: Padding(
        padding: EdgeInsets.all(16.w),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // API请求区域
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: notifier.apiUrlController,
                    decoration: InputDecoration(
                      labelText: AppStrings.tr('dev_api_path'),
                      hintText: '/parse',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.link),
                    ),
                  ),
                ),
                SizedBox(width: 12.w),
                Expanded(
                  flex: 1,
                  child: DropdownButtonFormField<String>(
                    value: state.selectedMethod,
                    decoration: InputDecoration(
                      labelText: AppStrings.tr('dev_method'),
                      border: OutlineInputBorder(),
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 12.w,
                        vertical: 16.h,
                      ),
                    ),
                    items: notifier.httpMethods
                        .map((method) => DropdownMenuItem(
                              value: method,
                              child: Text(method),
                            ))
                        .toList(),
                    onChanged: (value) {
                      if (value != null) {
                        notifier.setSelectedMethod(value);
                      }
                    },
                  ),
                ),
              ],
            ),
            SizedBox(height: 12.h),

            // 参数输入区域
            TextField(
              controller: notifier.apiParamsController,
              decoration: InputDecoration(
                labelText: AppStrings.tr('dev_params_json'),
                hintText: '{"url": "https://example.com/video"}',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.code),
              ),
              maxLines: 3,
            ),
            SizedBox(height: 12.h),

            // 发送请求按钮
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: state.isApiLoading ? null : notifier.sendApiRequest,
                icon: state.isApiLoading
                        ? SizedBox(
                            width: 20.w,
                            height: 20.w,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.w,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                  AppColors.onPrimary),
                            ),
                          )
                        : Icon(Icons.send),
                    label: Text(AppStrings.tr('dev_send_request')),
                    style: ElevatedButton.styleFrom(
                      padding: EdgeInsets.symmetric(vertical: 12.h),
                    ),
                  ),
            ),
            SizedBox(height: 16.h),

            // 响应结果区域
            Row(
              children: [
                Icon(Icons.receipt_long, size: 16.sp),
                SizedBox(width: 4.w),
                Text(
                  AppStrings.tr('dev_response_label'),
                  style: AppTextStyles.bodyMedium.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            SizedBox(height: 8.h),
            Container(
              width: double.infinity,
              padding: EdgeInsets.all(12.w),
              decoration: BoxDecoration(
                color: AppColors.surfaceVariant,
                borderRadius: BorderRadius.circular(8.r),
                border: Border.all(color: AppColors.border),
              ),
              constraints: BoxConstraints(
                minHeight: 100.h,
                maxHeight: 200.h,
              ),
              child: Text(
                state.apiResponse.isEmpty ? AppStrings.tr('dev_send_request_hint') : state.apiResponse,
                style: AppTextStyles.code,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 构建登录测试区域
  Widget _buildLoginTestSection(
    DeveloperState state,
    DeveloperNotifier notifier,
  ) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12.r),
      ),
      child: Padding(
        padding: EdgeInsets.all(16.w),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 输入区域
            TextField(
              controller: notifier.emailController,
              decoration: InputDecoration(
                labelText: AppStrings.tr('login_email'),
                hintText: 'user@example.com',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.email_outlined),
              ),
              keyboardType: TextInputType.emailAddress,
            ),
            SizedBox(height: 12.h),
            TextField(
              controller: notifier.passwordController,
              decoration: InputDecoration(
                labelText: AppStrings.tr('dev_password'),
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.lock_outline),
              ),
              obscureText: true,
            ),
            SizedBox(height: 12.h),
            TextField(
              controller: notifier.mockNameController,
              decoration: InputDecoration(
                labelText: AppStrings.tr('dev_username_register'),
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.person_outline),
              ),
            ),
            SizedBox(height: 16.h),

            // 主要操作按钮
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: state.isLoginLoading ? null : notifier.apiLogin,
                    icon: state.isLoginLoading
                        ? SizedBox(
                            width: 20.w,
                            height: 20.w,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.w,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                  AppColors.onPrimary),
                            ),
                          )
                        : Icon(Icons.login),
                    label: Text(AppStrings.tr('dev_login')),
                    style: ElevatedButton.styleFrom(
                      padding: EdgeInsets.symmetric(vertical: 12.h),
                    ),
                  ),
                ),
                SizedBox(width: 12.w),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed:
                        state.isLoginLoading ? null : notifier.apiRegister,
                    icon: Icon(Icons.person_add),
                    label: Text(AppStrings.tr('dev_register')),
                    style: ElevatedButton.styleFrom(
                      padding: EdgeInsets.symmetric(vertical: 12.h),
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: 12.h),

            // 次要操作按钮
            Wrap(
              spacing: 8.w,
              runSpacing: 8.h,
              children: [
                OutlinedButton.icon(
                  onPressed:
                      state.isLoginLoading ? null : notifier.apiResetPassword,
                  icon: Icon(Icons.restore, size: 16.sp),
                  label: Text(AppStrings.tr('dev_reset_password')),
                ),
                OutlinedButton.icon(
                  onPressed:
                      state.isLoginLoading ? null : notifier.apiGetUserInfo,
                  icon: Icon(Icons.info_outline, size: 16.sp),
                  label: Text(AppStrings.tr('dev_get_user_info')),
                ),
                state.isLoggedIn
                    ? OutlinedButton.icon(
                        onPressed: notifier.logout,
                        icon: Icon(Icons.logout, size: 16.sp),
                        label: Text(AppStrings.tr('dev_logout')),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.error,
                          side: BorderSide(color: AppColors.error),
                        ),
                      )
                    : SizedBox(),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// 构建模拟登录区域
  Widget _buildMockLoginSection(
    DeveloperState state,
    DeveloperNotifier notifier,
  ) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12.r),
      ),
      child: Padding(
        padding: EdgeInsets.all(16.w),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 基本信息
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: notifier.mockNameController,
                    decoration: InputDecoration(
                      labelText: AppStrings.tr('dev_username'),
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.person_outline),
                    ),
                  ),
                ),
                SizedBox(width: 12.w),
                Expanded(
                  child: TextField(
                    controller: notifier.mockEmailController,
                    decoration: InputDecoration(
                      labelText: AppStrings.tr('login_email'),
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.email_outlined),
                    ),
                    keyboardType: TextInputType.emailAddress,
                  ),
                ),
              ],
            ),
            SizedBox(height: 12.h),

            // 用户ID和等级
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: notifier.mockIdController,
                    decoration: InputDecoration(
                      labelText: AppStrings.tr('dev_user_id'),
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.badge_outlined),
                    ),
                  ),
                ),
                SizedBox(width: 12.w),
                Expanded(
                  child: TextFormField(
                    decoration: InputDecoration(
                      labelText: AppStrings.tr('dev_user_level'),
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.star_outline),
                      hintText: AppStrings.tr('dev_user_level_hint'),
                    ),
                    keyboardType: TextInputType.number,
                    initialValue: state.mockUserLevel.toString(),
                    onChanged: (value) {
                      if (value.isNotEmpty) {
                        notifier.setMockUserLevel(int.tryParse(value) ?? 0);
                      }
                    },
                  ),
                ),
              ],
            ),
            SizedBox(height: 12.h),

            // 积分
            TextFormField(
              decoration: InputDecoration(
                labelText: AppStrings.tr('dev_credits'),
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.monetization_on_outlined),
              ),
              keyboardType: TextInputType.number,
              initialValue: state.mockUserCredits.toString(),
              onChanged: (value) {
                if (value.isNotEmpty) {
                  notifier.setMockUserCredits(int.tryParse(value) ?? 0);
                }
              },
            ),
            SizedBox(height: 16.h),

            // 模拟登录按钮
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: notifier.mockLogin,
                icon: Icon(Icons.login),
                label: Text(AppStrings.tr('dev_mock_login')),
                style: ElevatedButton.styleFrom(
                  padding: EdgeInsets.symmetric(vertical: 12.h),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 构建高级用户测试区域
  Widget _buildPremiumTestSection(
    DeveloperState state,
    DeveloperNotifier notifier,
  ) {
    final isLoggedIn = state.isLoggedIn;
    final isPremium = state.isPremiumUser;
    final isPro = state.isProUser;

    return Card(
        elevation: 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12.r),
        ),
        child: Padding(
          padding: EdgeInsets.all(16.w),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!isLoggedIn)
                Container(
                  padding: EdgeInsets.all(12.w),
                  decoration: BoxDecoration(
                    color: AppColors.warning.withAlpha(30),
                    borderRadius: BorderRadius.circular(8.r),
                    border: Border.all(color: AppColors.warning.withAlpha(100)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.info_outline, color: AppColors.warning),
                      SizedBox(width: 8.w),
                      Expanded(
                        child: Text(
                          AppStrings.tr('dev_login_first_membership'),
                          style: AppTextStyles.bodyMedium,
                        ),
                      ),
                    ],
                  ),
                )
              else ...[
                // 会员等级说明
                Container(
                  width: double.infinity,
                  padding: EdgeInsets.all(12.w),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceVariant,
                    borderRadius: BorderRadius.circular(8.r),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        AppStrings.tr('dev_membership_desc_title'),
                        style: AppTextStyles.bodyMedium.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      SizedBox(height: 4.h),
                      Text(
                        AppStrings.tr('dev_membership_desc_body'),
                        style: AppTextStyles.bodySmall,
                      ),
                    ],
                  ),
                ),
                SizedBox(height: 16.h),

                // 会员切换开关
                Container(
                  decoration: BoxDecoration(
                    color: AppColors.surfaceVariant,
                    borderRadius: BorderRadius.circular(8.r),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    children: [
                      SwitchListTile(
                        title: Row(
                          children: [
                            Icon(
                              Icons.star,
                              color: isPremium
                                  ? AppColors.primary
                                  : AppColors.textSecondary,
                              size: 20.sp,
                            ),
                            SizedBox(width: 8.w),
                            Text(AppStrings.tr('dev_tier_premium')),
                          ],
                        ),
                        subtitle: Text(AppStrings.tr('dev_tier_premium_desc')),
                        value: isPremium,
                        onChanged: (_) => notifier.togglePremiumUser(),
                        activeColor: AppColors.primary,
                      ),
                      Divider(height: 1),
                      SwitchListTile(
                        title: Row(
                          children: [
                            Icon(
                              Icons.workspace_premium,
                              color: isPro
                                  ? AppColors.primary
                                  : AppColors.textSecondary,
                              size: 20.sp,
                            ),
                            SizedBox(width: 8.w),
                            Text(AppStrings.tr('dev_tier_pro')),
                          ],
                        ),
                        subtitle: Text(AppStrings.tr('dev_tier_pro_desc')),
                        value: isPro,
                        onChanged: (_) => notifier.toggleProUser(),
                        activeColor: AppColors.primary,
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      );
  }

  /// 构建信息行
  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 2.h),
      child: Row(
        children: [
          Text(
            '$label: ',
            style: AppTextStyles.bodyMedium.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: AppTextStyles.bodyMedium,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
