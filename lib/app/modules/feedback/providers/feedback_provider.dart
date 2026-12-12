import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tubesavely/app/core/navigation/app_navigator.dart';
import 'package:tubesavely/app/core/providers/app_services_providers.dart'
    as providers;
import 'package:tubesavely/app/data/repositories/feedback_repository.dart';
import 'package:tubesavely/app/utils/logger.dart';
import 'package:tubesavely/app/utils/utils.dart';

class FeedbackState {
  final String selectedType;
  final bool isSubmitting;

  const FeedbackState({
    this.selectedType = 'bug',
    this.isSubmitting = false,
  });

  FeedbackState copyWith({
    String? selectedType,
    bool? isSubmitting,
  }) {
    return FeedbackState(
      selectedType: selectedType ?? this.selectedType,
      isSubmitting: isSubmitting ?? this.isSubmitting,
    );
  }
}

class FeedbackNotifier extends Notifier<FeedbackState> {
  FeedbackRepository get _feedbackRepository =>
      ref.read(providers.feedbackRepositoryProvider);

  late final TextEditingController contentController;
  late final TextEditingController emailController;
  late final TextEditingController nameController;

  final List<Map<String, dynamic>> feedbackTypes = [
    {'value': 'bug', 'label': '问题报告'},
    {'value': 'feature', 'label': '功能建议'},
    {'value': 'general', 'label': '一般反馈'},
    {'value': 'other', 'label': '其他'},
  ];

  @override
  FeedbackState build() {
    contentController = TextEditingController();
    emailController = TextEditingController();
    nameController = TextEditingController();

    ref.onDispose(() {
      contentController.dispose();
      emailController.dispose();
      nameController.dispose();
    });

    return const FeedbackState();
  }

  void selectType(String type) {
    state = state.copyWith(selectedType: type);
  }

  Future<void> submitFeedback() async {
    if (contentController.text.trim().isEmpty) {
      Utils.showSnackbar('错误', '请输入反馈内容', isError: true);
      return;
    }

    try {
      state = state.copyWith(isSubmitting: true);

      final success = await _feedbackRepository.submitFeedback(
        contentController.text.trim(),
        email: emailController.text.trim().isNotEmpty
            ? emailController.text.trim()
            : null,
        name: nameController.text.trim().isNotEmpty
            ? nameController.text.trim()
            : null,
        type: state.selectedType,
      );

      if (success) {
        Utils.showSnackbar('成功', '感谢您的反馈！');
        contentController.clear();
        emailController.clear();
        nameController.clear();
        state = state.copyWith(selectedType: 'bug');
        AppNavigator.pop();
      } else {
        Utils.showSnackbar('错误', '提交反馈失败，请稍后重试', isError: true);
      }
    } catch (e) {
      Logger.e('Error submitting feedback: $e');
      Utils.showSnackbar('错误', '提交反馈时出错: $e', isError: true);
    } finally {
      state = state.copyWith(isSubmitting: false);
    }
  }
}

final feedbackProvider =
    NotifierProvider.autoDispose<FeedbackNotifier, FeedbackState>(
  FeedbackNotifier.new,
);
