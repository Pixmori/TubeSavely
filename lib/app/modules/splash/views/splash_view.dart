import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/i18n/app_strings.dart';
import '../../../core/navigation/app_navigator.dart';
import '../../../core/platform/app_platform.dart';
import '../../../routes/app_routes.dart';
import '../../../services/init_services.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_spacing.dart';
import '../../../theme/app_text_styles.dart';
import '../../../utils/logger.dart';

/// 启动页视图 (Studio Obsidian，与原生 launch_background 无缝衔接)
class SplashView extends StatefulWidget {
  const SplashView({
    super.key,
    this.prepareStorage = initializeStorage,
    this.prepareServices = initAsyncServices,
  });

  final Future<void> Function() prepareStorage;
  final Future<void> Function() prepareServices;

  @override
  State<SplashView> createState() => _SplashViewState();
}

class _SplashViewState extends State<SplashView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animationController;
  late final Animation<double> _animation;
  bool _storageError = false;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _animation = CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeOutCubic,
    );
    _animationController.forward();
    _startStartupFlow();
  }

  Future<void> _startStartupFlow() async {
    if (_storageError) setState(() => _storageError = false);
    try {
      await Future.wait([
        Future.delayed(const Duration(milliseconds: 800)),
        widget.prepareStorage().timeout(const Duration(seconds: 10)),
      ]);
    } catch (e) {
      Logger.e('Splash 本地存储初始化未完成: $e');
      if (mounted) setState(() => _storageError = true);
      return;
    }
    if (!mounted) return;

    try {
      await widget.prepareServices().timeout(const Duration(seconds: 10));
    } catch (e) {
      Logger.w('Splash 后台服务初始化未完成: $e');
    }
    _navigateToHome();
  }

  void _navigateToHome() {
    if (!mounted) return;
    final targetRoute =
        AppPlatform.isMobile ? Routes.MAIN : Routes.DESKTOP_HOME;
    try {
      Logger.d('All repositories & services ready, navigating to $targetRoute');
      AppNavigator.offAllNamed(targetRoute);
    } catch (e) {
      Logger.e('Error navigating to $targetRoute: $e');
      Future.delayed(const Duration(milliseconds: 300), () {
        if (mounted) {
          AppNavigator.offAllNamed(targetRoute);
        }
      });
    }
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final isDark = context.isDarkMode;

    return Scaffold(
      backgroundColor: colors.background,
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0, -0.15),
            radius: 0.9,
            colors: [
              AppColors.primary.withValues(alpha: isDark ? 0.15 : 0.08),
              colors.background,
            ],
          ),
        ),
        child: SafeArea(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              FadeTransition(
                opacity: _animation,
                child: ScaleTransition(
                  scale: _animation,
                  child: Container(
                    width: 104,
                    height: 104,
                    decoration: BoxDecoration(
                      color: isDark ? null : colors.surface,
                      borderRadius: BorderRadius.circular(24),
                      boxShadow: isDark
                          ? AppSpacing.shadowPrimaryGlow
                          : [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.06),
                                blurRadius: 24,
                                offset: const Offset(0, 8),
                              ),
                            ],
                      border: Border.all(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.1)
                            : colors.border,
                        width: 1,
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Image.asset(
                        'assets/images/ic_logo.png',
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              FadeTransition(
                opacity: _animation,
                child: Text(
                  'TubeSavely',
                  style: AppTextStyles.headlineMedium.copyWith(
                    color: colors.textPrimary,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.5,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              FadeTransition(
                opacity: _animation,
                child: Text(
                  AppStrings.tr('home_subtitle'),
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
              ),
              const SizedBox(height: 48),
              if (_storageError) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Text(
                    AppStrings.tr('startup_storage_error'),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: colors.textPrimary),
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () {
                    if (_storageError) _startStartupFlow();
                  },
                  child: Text(AppStrings.tr('retry')),
                ),
              ] else
                const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
