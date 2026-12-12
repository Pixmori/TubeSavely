import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:tubesavely/app/core/navigation/app_navigator.dart';
import 'package:tubesavely/app/theme/app_colors.dart';
import 'package:tubesavely/app/theme/app_spacing.dart';
import 'package:tubesavely/app/theme/app_text_styles.dart';
import '../../../widgets/adaptive/adaptive_scaffold.dart';
import '../providers/feedback_provider.dart';

class FeedbackView extends ConsumerWidget {
  const FeedbackView({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(feedbackProvider);
    final notifier = ref.read(feedbackProvider.notifier);

    return AdaptiveScaffold(
      appBar: AppBar(
        title: const Text('意见反馈'),
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => AppNavigator.pop(),
        ),
      ),
      cupertinoNavBar: CupertinoNavigationBar(
        middle: const Text('意见反馈'),
        leading: CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: () => AppNavigator.pop(),
          child: const Icon(CupertinoIcons.back),
        ),
      ),
      body: SingleChildScrollView(
        child: Padding(
          padding: EdgeInsets.all(16.w),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 反馈类型
              Text(
                '反馈类型',
                style: AppTextStyles.titleMedium,
              ),
              SizedBox(height: 8.h),
              _buildFeedbackTypeSelector(context, state, notifier),
              SizedBox(height: 16.h),

              // 反馈内容
              Text(
                '反馈内容',
                style: AppTextStyles.titleMedium,
              ),
              SizedBox(height: 8.h),
              _buildFeedbackContentField(notifier),
              SizedBox(height: 16.h),

              // 姓名
              Text(
                '姓名（选填）',
                style: AppTextStyles.titleMedium,
              ),
              SizedBox(height: 8.h),
              _buildNameField(notifier),
              SizedBox(height: 16.h),

              // 邮箱
              Text(
                '邮箱（选填）',
                style: AppTextStyles.titleMedium,
              ),
              SizedBox(height: 8.h),
              _buildEmailField(notifier),
              SizedBox(height: 24.h),

              // 提交按钮
              _buildSubmitButton(state, notifier),
            ],
          ),
        ),
      ),
    );
  }

  // 反馈类型选择器
  Widget _buildFeedbackTypeSelector(
    BuildContext context,
    FeedbackState state,
    FeedbackNotifier notifier,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Wrap(
      spacing: 8.w,
      runSpacing: 8.h,
      children: notifier.feedbackTypes.map((type) {
        final value = type['value'] as String;
        final bool isSelected = state.selectedType == value;
        return InkWell(
          onTap: () => notifier.selectType(value),
          borderRadius: BorderRadius.circular(10),
          child: AnimatedContainer(
            duration: AppSpacing.durationFast,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            decoration: BoxDecoration(
              color: isSelected
                  ? AppColors.primary.withValues(alpha: 0.14)
                  : (isDark
                      ? const Color(0xFF1A1A22)
                      : const Color(0xFFF4F4F5)),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isSelected ? AppColors.primary : context.appBorder,
                width: isSelected ? 1.4 : 1,
              ),
            ),
            child: Text(
              type['label'] ?? '',
              style: AppTextStyles.dataSmall.copyWith(
                color: isSelected ? AppColors.primary : context.appTextPrimary,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  // 反馈内容输入框
  Widget _buildFeedbackContentField(FeedbackNotifier notifier) {
    return TextField(
      controller: notifier.contentController,
      maxLines: 5,
      maxLength: 500,
      decoration: InputDecoration(
        hintText: '请描述您的问题或建议...',
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8.r),
        ),
        filled: true,
        fillColor: AppColors.background,
      ),
    );
  }

  // 姓名输入框
  Widget _buildNameField(FeedbackNotifier notifier) {
    return TextField(
      controller: notifier.nameController,
      decoration: InputDecoration(
        hintText: '请输入您的姓名',
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8.r),
        ),
        filled: true,
        fillColor: AppColors.background,
      ),
    );
  }

  // 邮箱输入框
  Widget _buildEmailField(FeedbackNotifier notifier) {
    return TextField(
      controller: notifier.emailController,
      keyboardType: TextInputType.emailAddress,
      decoration: InputDecoration(
        hintText: '请输入您的邮箱',
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8.r),
        ),
        filled: true,
        fillColor: AppColors.background,
      ),
    );
  }

  // 提交按钮
  Widget _buildSubmitButton(FeedbackState state, FeedbackNotifier notifier) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: state.isSubmitting ? null : notifier.submitFeedback,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          padding: EdgeInsets.symmetric(vertical: 12.h),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8.r),
          ),
        ),
        child: state.isSubmitting
            ? SizedBox(
                width: 20.w,
                height: 20.h,
                child: CircularProgressIndicator(
                  strokeWidth: 2.w,
                  valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
                ),
              )
            : Text(
                '提交反馈',
                style: TextStyle(
                  fontSize: 16.sp,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
      ),
    );
  }
}
