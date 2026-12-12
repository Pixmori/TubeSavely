import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:toastification/toastification.dart';
import 'package:window_manager/legacy.dart';

import 'app/core/navigation/app_navigator.dart';
import 'app/core/platform/app_platform.dart';
import 'app/core/providers/app_provider_container.dart';
import 'app/routes/app_pages.dart';
import 'app/services/init_services.dart';
import 'app/services/theme_service.dart';
import 'app/services/translation_service.dart';
import 'app/theme/app_theme.dart';
import 'app/translations/app_translations.dart';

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

class MyApp extends StatelessWidget {
  const MyApp({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    // 桌面平台：直接使用原生桌面缩放，启动原生专属 DesktopHomeView，绝不套用移动端 360px 缩放
    if (!AppPlatform.isMobile) {
      return ToastificationWrapper(
        child: GetMaterialApp(
          navigatorKey: rootNavigatorKey,
          title: 'TubeSavely',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: ThemeService.to.themeMode.value,
          initialRoute: AppPages.INITIAL,
          getPages: AppPages.routes,
          defaultTransition: Transition.fade,
          transitionDuration: const Duration(milliseconds: 200),
          translations: AppTranslations(),
          locale: Get.find<TranslationService>().locale ??
              Get.deviceLocale ??
              const Locale('zh', 'CN'),
          fallbackLocale: const Locale('en', 'US'),
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: const [
            Locale('zh', 'CN'),
            Locale('en', 'US'),
            Locale('ja', 'JP'),
            Locale('ko', 'KR'),
          ],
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
          return GetMaterialApp(
            navigatorKey: rootNavigatorKey,
            title: 'TubeSavely',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: ThemeService.to.themeMode.value,
            initialRoute: AppPages.INITIAL,
            getPages: AppPages.routes,
            defaultTransition: Transition.fade,
            transitionDuration: const Duration(milliseconds: 300),
            translations: AppTranslations(),
            locale: Get.find<TranslationService>().locale ??
                Get.deviceLocale ??
                const Locale('zh', 'CN'),
            fallbackLocale: const Locale('en', 'US'),
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: const [
              Locale('zh', 'CN'),
              Locale('en', 'US'),
              Locale('ja', 'JP'),
              Locale('ko', 'KR'),
            ],
          );
        },
      ),
    );
  }
}
