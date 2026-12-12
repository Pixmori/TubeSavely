import 'dart:async';

import 'package:flutter/material.dart';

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
  const SplashView({super.key});

  @override
  State<SplashView> createState() => _SplashViewState();
}

class _SplashViewState extends State<SplashView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animationController;
  late final Animation<double> _animation;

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
    try {
      await Future.wait([
        Future.delayed(const Duration(milliseconds: 800)),
        servicesReady.timeout(
          const Duration(seconds: 10),
          onTimeout: () {
            Logger.w('后台服务初始化已达安全超时上限，立即放行跳转主页');
          },
        ),
      ]);
    } catch (e) {
      Logger.e('Splash 等待过程出现异常: $e');
    } finally {
      _navigateToHome();
    }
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
    return Scaffold(
      backgroundColor: AppColorTokens.dark.background,
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0, -0.15),
            radius: 0.9,
            colors: [
              AppColors.primary.withValues(alpha: 0.15),
              AppColorTokens.dark.background,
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
                      borderRadius: BorderRadius.circular(24),
                      boxShadow: AppSpacing.shadowPrimaryGlow,
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.1),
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
                    color: AppColorTokens.dark.textPrimary,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.5,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              FadeTransition(
                opacity: _animation,
                child: Text(
                  '媒体解析与下载工作台',
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: AppColorTokens.dark.textSecondary,
                  ),
                ),
              ),
              const SizedBox(height: 48),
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
