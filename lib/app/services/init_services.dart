import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:media_kit/media_kit.dart';

import '../core/i18n/locale_provider.dart';
import '../core/providers/app_provider_container.dart';
import '../core/providers/app_services_providers.dart';
import '../core/theme/theme_provider.dart';
import '../data/providers/storage_provider.dart';
import '../data/repositories/download_repository.dart';
import '../data/repositories/task_repository.dart';
import '../data/repositories/user_repository.dart';
import '../data/repositories/video_converter_repository.dart';
import '../data/repositories/video_player_repository.dart';
import '../data/repositories/video_repository.dart';
import '../utils/logger.dart';
import '../utils/system_proxy.dart';
import 'download_service.dart';
import 'theme_service.dart';
import 'translation_service.dart';
import 'user_service.dart';
import 'video_compress_service.dart';
import 'video_converter_service.dart';
import 'video_parser_service.dart';
import 'video_player_service.dart';

final Completer<void> _servicesReadyCompleter = Completer<void>();

/// 提供给 Splash 或其它页面的异步初始化就绪信号
Future<void> get servicesReady => _servicesReadyCompleter.future;

bool _isAsyncInitialized = false;

/// 阶段一：极速注册核心基础服务（0ms 同步，不阻塞 runApp，避免首帧黑屏）
Future<void> initCoreServices() async {
  Logger.i('正在注册核心基础服务...');

  // 从 Riverpod 容器获取唯一单例，并在过渡期登记到 GetX 兼容未迁移模块
  final storage = appProviderContainer.read(storageProvider);
  final api = appProviderContainer.read(apiProvider);
  Get.put(storage, permanent: true);
  Get.put(api, permanent: true);

  Get.put(ThemeService(storageProvider: storage), permanent: true);
  Get.put(TranslationService(storageProvider: storage), permanent: true);

  Logger.i('核心基础服务注册完成');
}

/// 阶段二：后台并行初始化所有重型服务与仓库（不阻塞首帧渲染）
Future<void> initAsyncServices() async {
  if (_isAsyncInitialized) return;
  _isAsyncInitialized = true;

  Logger.i('正在后台并行初始化重型组件与业务服务...');

  try {
    final storage = appProviderContainer.read(storageProvider);

    // 优先初始化存储与系统代理（已在 Splash 首帧呈现后执行）
    await Future.wait([
      SystemProxy.initialize(),
      () async {
        await storage.init();
        await ThemeService.to.init();
        if (ThemeService.to.themeMode.value != ThemeMode.system) {
          appProviderContainer
              .read(themeModeProvider.notifier)
              .setThemeMode(ThemeService.to.themeMode.value);
        }
        final savedLocale = Get.find<TranslationService>().locale;
        if (savedLocale != null) {
          appProviderContainer
              .read(localeProvider.notifier)
              .setLocale(savedLocale);
        }
      }(),
    ]);

    const initTimeout = Duration(seconds: 5);

    // 并行组 1：播放器与 MediaKit
    final mediaFuture = () async {
      final videoPlayerService =
          appProviderContainer.read(videoPlayerServiceProvider);
      try {
        MediaKit.ensureInitialized();
        await videoPlayerService.init().timeout(initTimeout);
      } catch (e) {
        Logger.e('MediaKit / VideoPlayerService 初始化失败: $e');
      } finally {
        if (!Get.isRegistered<VideoPlayerService>()) {
          Get.put(videoPlayerService, permanent: true);
        }
      }
    }();

    // 并行组 2：视频解析、下载与格式转换
    final videoFuture = Future.wait([
      () async {
        final service = appProviderContainer.read(videoParserServiceProvider);
        try {
          await service.init().timeout(initTimeout);
        } catch (e) {
          Logger.e('VideoParserService 初始化失败: $e');
        } finally {
          if (!Get.isRegistered<VideoParserService>()) {
            Get.put(service, permanent: true);
          }
        }
      }(),
      () async {
        final service = appProviderContainer.read(downloadServiceProvider);
        try {
          await service.init().timeout(initTimeout);
        } catch (e) {
          Logger.e('DownloadService 初始化失败: $e');
        } finally {
          if (!Get.isRegistered<DownloadService>()) {
            Get.put(service, permanent: true);
          }
        }
      }(),
      () async {
        final service = appProviderContainer.read(videoConverterServiceProvider);
        try {
          await service.init().timeout(initTimeout);
        } catch (e) {
          Logger.e('VideoConverterService 初始化失败: $e');
        } finally {
          if (!Get.isRegistered<VideoConverterService>()) {
            Get.put(service, permanent: true);
          }
        }
      }(),
    ]);

    Get.put(
      appProviderContainer.read(videoCompressServiceProvider),
      permanent: true,
    );

    // 并行组 3：用户服务
    final userFuture = () async {
      final service = appProviderContainer.read(userServiceProvider);
      try {
        await service.init().timeout(initTimeout);
      } catch (e) {
        Logger.e('UserService 初始化失败: $e');
      } finally {
        if (!Get.isRegistered<UserService>()) {
          Get.put(service, permanent: true);
        }
      }
    }();

    await Future.wait([
      mediaFuture,
      videoFuture,
      userFuture,
    ]);

    Logger.i('所有后台业务服务已就绪');
  } catch (e) {
    Logger.e('后台服务初始化异常: $e');
  } finally {
    if (!Get.isRegistered<UserRepository>()) {
      Get.put(appProviderContainer.read(userRepositoryProvider), permanent: true);
    }
    if (!Get.isRegistered<VideoRepository>()) {
      Get.put(
        appProviderContainer.read(videoRepositoryProvider),
        permanent: true,
      );
    }
    if (!Get.isRegistered<DownloadRepository>()) {
      Get.put(
        appProviderContainer.read(downloadRepositoryProvider),
        permanent: true,
      );
    }
    if (!Get.isRegistered<VideoConverterRepository>()) {
      Get.put(
        appProviderContainer.read(videoConverterRepositoryProvider),
        permanent: true,
      );
    }
    if (!Get.isRegistered<VideoPlayerRepository>()) {
      Get.put(
        appProviderContainer.read(videoPlayerRepositoryProvider),
        permanent: true,
      );
    }
    if (!Get.isRegistered<TaskRepository>()) {
      Get.put(appProviderContainer.read(taskRepositoryProvider), permanent: true);
    }

    if (!_servicesReadyCompleter.isCompleted) {
      _servicesReadyCompleter.complete();
    }

    // 延迟到首页呈现后再尝试一次性迁移旧 GetStorage.gs 数据，避免启动阶段弹出目录权限提示
    unawaited(
      Future<void>.delayed(const Duration(seconds: 1), () async {
        try {
          await appProviderContainer
              .read(storageProvider)
              .migrateLegacyGetStorageIfNeeded();
        } catch (_) {}
      }),
    );
  }
}

/// 统一入口：全端非阻塞快速启动，立即呈现启动页后再在后台并行加载服务
Future<void> initServices() async {
  await initCoreServices();
  unawaited(initAsyncServices());
}
