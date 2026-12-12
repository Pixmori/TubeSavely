import 'dart:async';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:media_kit/media_kit.dart';
import '../core/i18n/locale_provider.dart';
import '../core/providers/app_provider_container.dart';
import '../core/theme/theme_provider.dart';
import '../utils/logger.dart';
import '../utils/system_proxy.dart';
import '../data/providers/api_provider.dart';
import '../data/providers/storage_provider.dart';
import '../data/repositories/download_repository.dart';
import '../data/repositories/task_repository.dart';
import '../data/repositories/user_repository.dart';
import '../data/repositories/video_repository.dart';
import '../data/repositories/video_converter_repository.dart';
import '../data/repositories/video_player_repository.dart';
import 'theme_service.dart';
import 'translation_service.dart';
import 'video_parser_service.dart';
import 'download_service.dart';
import 'video_converter_service.dart';
import 'video_compress_service.dart';
import 'video_player_service.dart';
import 'user_service.dart';

final Completer<void> _servicesReadyCompleter = Completer<void>();

/// 提供给 Splash 或其它页面的异步初始化就绪信号
Future<void> get servicesReady => _servicesReadyCompleter.future;

bool _isAsyncInitialized = false;

/// 阶段一：极速注册核心基础服务（0ms 同步，不阻塞 runApp，避免首帧黑屏）
Future<void> initCoreServices() async {
  Logger.i('正在注册核心基础服务...');

  // 1. 注册核心本地存储（延迟到首帧渲染后在后台初始化 SharedPreferences，避免阻塞首帧渲染）
  final storageProvider = StorageProvider();
  Get.put(storageProvider, permanent: true);

  // 2. 注册网络 API 提供者
  Get.put(
    ApiProvider(
      storageProvider: storageProvider,
      onUnauthorizedNavigate: () {
        final currentRoute = Get.currentRoute;
        if (currentRoute != '/splash' && currentRoute.isNotEmpty) {
          Get.offAllNamed('/login');
        }
      },
    ),
    permanent: true,
  );

  // 3. 注册主题服务与多语言翻译服务（先使用默认配置，待存储就绪后自动同步）
  Get.put(ThemeService(), permanent: true);
  Get.put(TranslationService(), permanent: true);

  Logger.i('核心基础服务注册完成');
}

/// 阶段二：后台并行初始化所有重型服务与仓库（不阻塞首帧渲染）
Future<void> initAsyncServices() async {
  if (_isAsyncInitialized) return;
  _isAsyncInitialized = true;

  Logger.i('正在后台并行初始化重型组件与业务服务...');

  try {
    // 优先初始化存储与系统代理（已在 Splash 首帧呈现后执行）
    await Future.wait([
      SystemProxy.initialize(),
      () async {
        await Get.find<StorageProvider>().init();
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
      try {
        MediaKit.ensureInitialized();
        final videoPlayerService =
            await VideoPlayerService().init().timeout(initTimeout);
        Get.put(videoPlayerService, permanent: true);
      } catch (e) {
        Logger.e('MediaKit / VideoPlayerService 初始化失败: $e');
        if (!Get.isRegistered<VideoPlayerService>()) {
          Get.put(VideoPlayerService(), permanent: true);
        }
      }
    }();

    // 并行组 2：视频解析、下载与格式转换（内部也并行，避免串行累加耗时）
    final videoFuture = Future.wait([
      () async {
        try {
          final videoParserService =
              await VideoParserService().init().timeout(initTimeout);
          Get.put(videoParserService, permanent: true);
        } catch (e) {
          Logger.e('VideoParserService 初始化失败: $e');
          if (!Get.isRegistered<VideoParserService>()) {
            Get.put(VideoParserService(), permanent: true);
          }
        }
      }(),
      () async {
        try {
          final downloadService =
              await DownloadService().init().timeout(initTimeout);
          Get.put(downloadService, permanent: true);
        } catch (e) {
          Logger.e('DownloadService 初始化失败: $e');
          if (!Get.isRegistered<DownloadService>()) {
            Get.put(DownloadService(), permanent: true);
          }
        }
      }(),
      () async {
        try {
          final videoConverterService =
              await VideoConverterService().init().timeout(initTimeout);
          Get.put(videoConverterService, permanent: true);
        } catch (e) {
          Logger.e('VideoConverterService 初始化失败: $e');
          if (!Get.isRegistered<VideoConverterService>()) {
            Get.put(VideoConverterService(), permanent: true);
          }
        }
      }(),
    ]);

    Get.put(VideoCompressService(), permanent: true);

    // 并行组 3：用户服务
    final userFuture = () async {
      try {
        final userService = await UserService().init().timeout(initTimeout);
        Get.put(userService, permanent: true);
      } catch (e) {
        Logger.e('UserService 初始化失败: $e');
        if (!Get.isRegistered<UserService>()) {
          Get.put(UserService(), permanent: true);
        }
      }
    }();

    // 等待所有服务并行初始化完成
    await Future.wait([
      mediaFuture,
      videoFuture,
      userFuture,
    ]);

    Logger.i('所有后台业务服务已就绪');
  } catch (e) {
    Logger.e('后台服务初始化异常: $e');
  } finally {
    // 无论前面是否超时/异常，确保所有仓库均已注册再放行首页
    if (!Get.isRegistered<UserRepository>()) {
      Get.put(UserRepository(), permanent: true);
    }
    if (!Get.isRegistered<VideoRepository>()) {
      Get.put(VideoRepository(), permanent: true);
    }
    if (!Get.isRegistered<DownloadRepository>()) {
      Get.put(DownloadRepository(), permanent: true);
    }
    if (!Get.isRegistered<VideoConverterRepository>()) {
      Get.put(VideoConverterRepository(), permanent: true);
    }
    if (!Get.isRegistered<VideoPlayerRepository>()) {
      Get.put(VideoPlayerRepository(), permanent: true);
    }
    if (!Get.isRegistered<TaskRepository>()) {
      Get.put(TaskRepository(), permanent: true);
    }

    if (!_servicesReadyCompleter.isCompleted) {
      _servicesReadyCompleter.complete();
    }

    // 延迟到首页呈现后再尝试一次性迁移旧 GetStorage.gs 数据，避免启动阶段弹出目录权限提示
    unawaited(
      Future<void>.delayed(const Duration(seconds: 1), () async {
        try {
          if (Get.isRegistered<StorageProvider>()) {
            await Get.find<StorageProvider>().migrateLegacyGetStorageIfNeeded();
          }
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
