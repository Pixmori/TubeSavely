import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/app_strings.dart';
import '../../../core/i18n/locale_provider.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_spacing.dart';
import '../../../theme/app_text_styles.dart';
import '../../../widgets/studio_widgets.dart';
import '../providers/login_provider.dart';

/// 登录与注册视图 (Studio Obsidian & Alabaster)
class LoginView extends ConsumerWidget {
  const LoginView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(localeProvider);
    final state = ref.watch(loginProvider);
    final notifier = ref.read(loginProvider.notifier);
    final isRegister = state.isRegisterMode;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: notifier.goBack,
        ),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.pagePaddingHorizontal,
              vertical: AppSpacing.md,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          color: AppColors.primary.withValues(alpha: 0.08),
                        ),
                        child: Image.asset(
                          'assets/images/ic_logo.png',
                          fit: BoxFit.contain,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isRegister
                                ? AppStrings.tr('login_create_account')
                                : AppStrings.tr('login_welcome_back'),
                            style: AppTextStyles.titleLarge.copyWith(
                              color: context.appTextPrimary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            AppStrings.tr('login_subtitle'),
                            style: AppTextStyles.bodySmall.copyWith(
                              color: context.appTextSecondary,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  StudioCard(
                    child: Column(
                      children: [
                        if (isRegister) ...[
                          TextField(
                            controller: notifier.nameController,
                            decoration: InputDecoration(
                              labelText: AppStrings.tr('login_nickname'),
                              prefixIcon: const Icon(Icons.person_outline_rounded),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),
                        ],
                        TextField(
                          controller: notifier.emailController,
                          keyboardType: TextInputType.emailAddress,
                          decoration: InputDecoration(
                            labelText: AppStrings.tr('login_email'),
                            prefixIcon: const Icon(Icons.mail_outline_rounded),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        TextField(
                          controller: notifier.passwordController,
                          obscureText: state.obscurePassword,
                          decoration: InputDecoration(
                            labelText: AppStrings.tr('login_password'),
                            prefixIcon: const Icon(Icons.lock_outline_rounded),
                            suffixIcon: IconButton(
                              icon: Icon(
                                state.obscurePassword
                                    ? Icons.visibility_off_outlined
                                    : Icons.visibility_outlined,
                              ),
                              onPressed: notifier.togglePasswordVisibility,
                            ),
                          ),
                        ),
                        if (!isRegister)
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              onPressed: notifier.forgotPassword,
                              child: Text(AppStrings.tr('login_forgot_password')),
                            ),
                          ),
                        const SizedBox(height: AppSpacing.md),
                        SizedBox(
                          width: double.infinity,
                          child: StudioPrimaryButton(
                            label: isRegister
                                ? AppStrings.tr('login_register_submit')
                                : AppStrings.tr('login_submit'),
                            isLoading: state.isLoading,
                            onPressed:
                                isRegister ? notifier.register : notifier.login,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        isRegister
                            ? AppStrings.tr('login_has_account')
                            : AppStrings.tr('login_no_account'),
                        style: AppTextStyles.bodySmall.copyWith(
                          color: context.appTextSecondary,
                        ),
                      ),
                      TextButton(
                        onPressed: notifier.toggleMode,
                        child: Text(
                          isRegister
                              ? AppStrings.tr('login_submit')
                              : AppStrings.tr('login_register_free'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    children: [
                      Expanded(child: Divider(color: context.appBorder)),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Text(
                          AppStrings.tr('login_quick_login'),
                          style: AppTextStyles.labelSmall.copyWith(
                            color: context.appTextSecondary,
                          ),
                        ),
                      ),
                      Expanded(child: Divider(color: context.appBorder)),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: notifier.loginWithGoogle,
                          icon: const Icon(Icons.g_mobiledata_rounded, size: 22),
                          label: const Text('Google'),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 44),
                          ),
                        ),
                      ),
                      if (!kIsWeb && (Platform.isIOS || Platform.isMacOS)) ...[
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: notifier.loginWithApple,
                            icon: const Icon(Icons.apple_rounded, size: 20),
                            label: const Text('Apple'),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 44),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
