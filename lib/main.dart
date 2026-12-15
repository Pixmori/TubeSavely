import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:toastification/toastification.dart';
import 'package:window_manager/legacy.dart';

import 'app/core/i18n/locale_provider.dart';
import 'app/core/platform/app_platform.dart';
import 'app/core/providers/app_provider_container.dart';
import 'app/core/theme/theme_provider.dart';
import 'app/routes/app_router.dart';
import 'app/services/init_services.dart';
import 'app/theme/app_theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 极速注册核心服务，不阻塞首帧渲染（系统代理与存储初始化在后台并发执行）
  await initServices();

  // 设置系统UI样式
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      statusBarBrightness: Brightness.light,
    ),
  );

  // 设置设备方向（移动端异步设置，不阻塞首帧呈现）
  if (AppPlatform.isMobile) {
    unawaited(SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]));
  }

  runApp(
    UncontrolledProviderScope(
      container: appProviderContainer,
      child: const MyApp(),
    ),
  );

  // 初始化窗口管理器（桌面平台）：放到 runApp 之后异步执行，避免阻塞或隐藏主窗口
  if (!AppPlatform.isMobile) {
    unawaited(() async {
      try {
        await windowManager.ensureInitialized();
        await windowManager.setSize(const Size(950, 650));
        await windowManager.setMinimumSize(const Size(800, 600));
        await windowManager.setTitleBarStyle(
          AppPlatform.isMacOS ? TitleBarStyle.hidden : TitleBarStyle.normal,
        );
        await windowManager.show();
        await windowManager.focus();
      } catch (_) {}
    }());
  }
}

const _windowStyleChannel = MethodChannel('com.tubesavely/window_style');
bool? _lastSyncedWindowsTitleBarDark;

void _syncWindowsTitleBarTheme(bool isDark) {
  if (!AppPlatform.isWindows || _lastSyncedWindowsTitleBarDark == isDark) {
    return;
  }
  _lastSyncedWindowsTitleBarDark = isDark;
  final captionColor =
      isDark ? AppTheme.darkCardBackground : AppTheme.lightCardBackground;
  unawaited(
    _windowStyleChannel
        .invokeMethod<void>('setTitleBarTheme', <String, Object>{
          'isDark': isDark,
          'color': captionColor.toARGB32(),
        })
        .catchError((_) {}),
  );
}

class MyApp extends ConsumerWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
    final locale = ref.watch(localeProvider);
    if (AppPlatform.isWindows) {
      final isDark = ref.watch(isDarkModeProvider);
      _syncWindowsTitleBarTheme(isDark);
    }

    // 桌面平台：直接使用原生桌面缩放，启动原生专属 DesktopHomeView，绝不套用移动端 360px 缩放
    if (!AppPlatform.isMobile) {
      return ToastificationWrapper(
        child: MaterialApp.router(
          title: 'TubeSavely',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: themeMode,
          routerConfig: appRouter,
          locale: locale,
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: kSupportedLocales,
        ),
      );
    }

    // 移动平台：保持适合手机竖屏的自适应缩放
    return ToastificationWrapper(
      child: ScreenUtilInit(
        designSize: const Size(360, 690),
        minTextAdapt: true,
        splitScreenMode: true,
        builder: (context, child) {
          return MaterialApp.router(
            title: 'TubeSavely',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: themeMode,
            routerConfig: appRouter,
            locale: locale,
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: kSupportedLocales,
          );
        },
      ),
    );
  }
}
