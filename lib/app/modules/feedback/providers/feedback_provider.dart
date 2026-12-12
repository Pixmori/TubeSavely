import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tubesavely/app/core/i18n/app_strings.dart';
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

  List<Map<String, dynamic>> get feedbackTypes => [
    {'value': 'bug', 'label': AppStrings.tr('feedback_type_bug')},
    {'value': 'feature', 'label': AppStrings.tr('feedback_type_feature')},
    {'value': 'general', 'label': AppStrings.tr('feedback_type_general')},
    {'value': 'other', 'label': AppStrings.tr('feedback_type_other')},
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

  Future<bool> submitFeedback() async {
    if (contentController.text.trim().isEmpty) {
      Utils.showSnackbar(AppStrings.tr('error'), AppStrings.tr('feedback_enter_content'), isError: true);
      return false;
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
      if (!ref.mounted) return false;

      if (success) {
        Utils.showSnackbar(AppStrings.tr('success'), AppStrings.tr('feedback_thanks'));
        contentController.clear();
        emailController.clear();
        nameController.clear();
        state = state.copyWith(selectedType: 'bug');
        return true;
      } else {
        Utils.showSnackbar(AppStrings.tr('error'), AppStrings.tr('feedback_submit_fail'), isError: true);
      }
    } catch (e) {
      Logger.e('Error submitting feedback: $e');
      if (ref.mounted) {
        Utils.showSnackbar(AppStrings.tr('error'), AppStrings.tr('feedback_submit_error', params: {'error': '$e'}), isError: true);
      }
    } finally {
      if (ref.mounted) state = state.copyWith(isSubmitting: false);
    }
    return false;
  }
}

final feedbackProvider =
    NotifierProvider.autoDispose<FeedbackNotifier, FeedbackState>(
  FeedbackNotifier.new,
);
