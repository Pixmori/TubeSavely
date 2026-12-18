import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import '../../../core/i18n/locale_provider.dart';
import '../../../core/providers/app_services_providers.dart';
import '../../../data/models/activity_record_model.dart';
import '../../../utils/utils.dart';
import '../../../widgets/user_avatar.dart';
import '../../more/providers/more_provider.dart';
import '../../video/compress/providers/compress_provider.dart';
import '../widgets/desktop_dialog_wrapper.dart';
import 'desktop_about_dialog.dart';
import 'desktop_auth_dialog.dart';
import 'desktop_compress_view.dart';
import 'desktop_convert_view.dart';
import 'desktop_download_view.dart';
import 'desktop_records_dialog.dart';
import 'desktop_setting_dialog.dart';
import 'package:tubesavely/app/core/i18n/app_strings.dart';

enum DesktopTabType {
  download,
  convert,
  compress,
}

/// 桌面端主框架页面（完全兼容原生桌面端布局，对应用户截图）
class DesktopHomeView extends ConsumerStatefulWidget {
  const DesktopHomeView({super.key});

  @override
  ConsumerState<DesktopHomeView> createState() => _DesktopHomeViewState();
}

class _DesktopHomeViewState extends ConsumerState<DesktopHomeView> {
  DesktopTabType _currentTab = DesktopTabType.download;
  late final PageController _pageController;
  late final Future<PackageInfo> _packageInfoFuture;
  final DesktopDownloadController _downloadController =
      DesktopDownloadController();

  RecordType _initialRecordTypeForCurrentTab() {
    return switch (_currentTab) {
      DesktopTabType.download => RecordType.download,
      DesktopTabType.convert => RecordType.convert,
      DesktopTabType.compress => RecordType.compress,
    };
  }

  void _openRecordsDialog(BuildContext context) {
    DesktopRecordsDialog.show(
      context,
      initialType: _initialRecordTypeForCurrentTab(),
      onReparseUrl: (url) {
        _switchTab(DesktopTabType.download);
        _downloadController.parseUrl(url);
      },
      onSendToConvert: (filePath) async {
        final exists = await File(filePath).exists();
        if (!mounted) return;
        if (!exists) {
          Utils.showSnackbar(
            AppStrings.tr('tips'),
            AppStrings.tr('file_not_exist'),
            isError: true,
          );
          return;
        }
        _switchTab(DesktopTabType.convert);
        final preferredFormat =
            ref.read(storageProvider).getDefaultVideoFormat().toLowerCase();
        await ref.read(videoConverterServiceProvider).createTask(
              sourceFilePath: filePath,
              format: preferredFormat,
              resolution: '原画质',
            );
      },
      onSendToCompress: (filePath) async {
        final exists = await File(filePath).exists();
        if (!mounted) return;
        if (!exists) {
          Utils.showSnackbar(
            AppStrings.tr('tips'),
            AppStrings.tr('file_not_exist'),
            isError: true,
          );
          return;
        }
        _switchTab(DesktopTabType.compress);
        await ref.read(compressProvider.notifier).addVideoFiles([filePath]);
      },
    );
  }

  @override
  void initState() {
    super.initState();
    _pageController = PageController(initialPage: 0);
    _packageInfoFuture = PackageInfo.fromPlatform();
    Future.microtask(
      () => ref.read(moreProvider.notifier).checkForUpdates(silent: true),
    );
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _switchTab(DesktopTabType tab) {
    setState(() {
      _currentTab = tab;
    });
    _pageController.jumpToPage(tab.index);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(localeProvider);
    final isCheckingUpdate =
        ref.watch(moreProvider.select((s) => s.isCheckingUpdate));
    final hasUpdate = ref.watch(moreProvider.select((s) => s.hasUpdate));
    final latestTag = ref.watch(moreProvider.select((s) => s.latestTag));
    final theme = Theme.of(context);
    final primaryColor = theme.primaryColor;
    final isMac = Platform.isMacOS;

    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      body: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.only(
            top: isMac ? 14 : 8,
            left: 14,
            right: 14,
            bottom: 8,
          ),
          child: Column(
            children: [
              // 顶部 Header 栏（Logo/版本号、中间胶囊Tab切换、右侧设置/关于按钮）
              SizedBox(
                height: 44,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    // 左侧 Logo 与名称（靠左对齐，不与中间胶囊冲突）
                    Positioned(
                      left: 0,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Image.asset(
                            'assets/images/ic_logo.png',
                            width: 36,
                            height: 36,
                            fit: BoxFit.contain,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            AppStrings.tr('app_name'),
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                          const SizedBox(width: 6),
                          FutureBuilder<PackageInfo>(
                            future: _packageInfoFuture,
                            builder: (context, snapshot) {
                              final version = snapshot.data?.version ?? '1.2.0';
                              return Tooltip(
                                message: hasUpdate && latestTag != null
                                    ? AppStrings.tr('more_new_version_found',
                                        params: {'tag': latestTag})
                                    : AppStrings.tr('more_check_update'),
                                child: MouseRegion(
                                  cursor: SystemMouseCursors.click,
                                  child: Material(
                                    color: Colors.transparent,
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(50),
                                      onTap: isCheckingUpdate
                                          ? null
                                          : () => ref
                                              .read(moreProvider.notifier)
                                              .checkForUpdates(),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          borderRadius:
                                              BorderRadius.circular(50),
                                          color: hasUpdate
                                              ? primaryColor.withValues(
                                                  alpha: 0.1)
                                              : theme.colorScheme.onSurface
                                                  .withValues(alpha: 0.055),
                                          border: Border.all(
                                            color: hasUpdate
                                                ? primaryColor.withValues(
                                                    alpha: 0.35)
                                                : theme.dividerColor
                                                    .withValues(alpha: 0.38),
                                            width: 0.7,
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              'v$version',
                                              textHeightBehavior:
                                                  const TextHeightBehavior(
                                                applyHeightToFirstAscent: false,
                                                applyHeightToLastDescent: false,
                                              ),
                                              style: TextStyle(
                                                fontSize: 10.5,
                                                height: 1.0,
                                                fontWeight: FontWeight.w500,
                                                color: hasUpdate
                                                    ? primaryColor
                                                    : theme
                                                        .colorScheme.onSurface
                                                        .withValues(
                                                            alpha: 0.68),
                                              ),
                                            ),
                                            if (isCheckingUpdate) ...[
                                              const SizedBox(width: 4),
                                              SizedBox(
                                                width: 9,
                                                height: 9,
                                                child:
                                                    CircularProgressIndicator(
                                                  strokeWidth: 1.4,
                                                  color: primaryColor,
                                                ),
                                              ),
                                            ] else if (hasUpdate) ...[
                                              const SizedBox(width: 4),
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        horizontal: 4.5,
                                                        vertical: 1.5),
                                                decoration: BoxDecoration(
                                                  color: primaryColor,
                                                  borderRadius:
                                                      BorderRadius.circular(50),
                                                ),
                                                child: const Text(
                                                  'NEW',
                                                  textHeightBehavior:
                                                      TextHeightBehavior(
                                                    applyHeightToFirstAscent:
                                                        false,
                                                    applyHeightToLastDescent:
                                                        false,
                                                  ),
                                                  style: TextStyle(
                                                    fontSize: 8.5,
                                                    height: 1.0,
                                                    fontWeight: FontWeight.w700,
                                                    letterSpacing: 0.3,
                                                    color: Colors.white,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),

                    // 中间胶囊切换器（下载 / 转换 / 压缩）
                    Center(
                      child: Container(
                        height: 34,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(50),
                          border: Border.all(color: primaryColor, width: 0.8),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(50),
                          child: Material(
                            type: MaterialType.transparency,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                // 下载 Tab
                                InkWell(
                                  borderRadius: const BorderRadius.horizontal(
                                    left: Radius.circular(50),
                                  ),
                                  onTap: () => _switchTab(DesktopTabType.download),
                                  child: Tooltip(
                                    message: AppStrings.tr('download'),
                                    child: Container(
                                      width: 62,
                                      height: 34,
                                      alignment: Alignment.center,
                                      color: _currentTab == DesktopTabType.download
                                          ? primaryColor
                                          : Colors.transparent,
                                      child: Icon(
                                        Icons.file_download,
                                        size: 20,
                                        color: _currentTab == DesktopTabType.download
                                            ? Colors.white
                                            : primaryColor,
                                      ),
                                    ),
                                  ),
                                ),
                                Container(width: 0.8, color: primaryColor),
                                // 转换 Tab
                                InkWell(
                                  onTap: () => _switchTab(DesktopTabType.convert),
                                  child: Tooltip(
                                    message: AppStrings.tr('convert'),
                                    child: Container(
                                      width: 62,
                                      height: 34,
                                      alignment: Alignment.center,
                                      color: _currentTab == DesktopTabType.convert
                                          ? primaryColor
                                          : Colors.transparent,
                                      child: Icon(
                                        Icons.cached_rounded,
                                        size: 20,
                                        color: _currentTab == DesktopTabType.convert
                                            ? Colors.white
                                            : primaryColor,
                                      ),
                                    ),
                                  ),
                                ),
                                Container(width: 0.8, color: primaryColor),
                                // 压缩 Tab
                                InkWell(
                                  borderRadius: const BorderRadius.horizontal(
                                    right: Radius.circular(50),
                                  ),
                                  onTap: () => _switchTab(DesktopTabType.compress),
                                  child: Tooltip(
                                    message: AppStrings.tr('compress'),
                                    child: Container(
                                      width: 62,
                                      height: 34,
                                      alignment: Alignment.center,
                                      color: _currentTab == DesktopTabType.compress
                                          ? primaryColor
                                          : Colors.transparent,
                                      child: Icon(
                                        Icons.compress,
                                        size: 20,
                                        color: _currentTab == DesktopTabType.compress
                                            ? Colors.white
                                            : primaryColor,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),

                  // 右侧用户登录/设置/关于按钮
                  Positioned(
                    right: 0,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // 用户登录 / 账号中心 按钮
                        ListenableBuilder(
                          listenable: ref.read(userServiceProvider),
                          builder: (context, _) {
                            final userService = ref.read(userServiceProvider);
                            final isLoggedIn = userService.isLoggedIn.value;
                            final user = userService.currentUser.value;

                            return Tooltip(
                              message: isLoggedIn
                                  ? (user?.username ?? user?.email ?? AppStrings.tr('account_settings'))
                                  : AppStrings.tr('login'),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(20),
                                onTap: () => DesktopAuthDialog.show(context),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(20),
                                    color: isLoggedIn
                                        ? primaryColor.withOpacity(0.1)
                                        : Colors.transparent,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      UserAvatar(
                                        avatarUrl: user?.avatar,
                                        username: user?.username,
                                        email: user?.email,
                                        size: 20,
                                        isLoggedIn: isLoggedIn,
                                        loggedOutColor: theme
                                            .colorScheme.onSurface
                                            .withOpacity(0.55),
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        isLoggedIn
                                            ? (user?.username ?? AppStrings.tr('user'))
                                            : AppStrings.tr('login'),
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: isLoggedIn ? FontWeight.w600 : FontWeight.normal,
                                          color: isLoggedIn
                                              ? primaryColor
                                              : theme.colorScheme.onSurface.withOpacity(0.7),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                        const SizedBox(width: 4),
                        IconButton(
                          iconSize: 20,
                          splashRadius: 18,
                          tooltip: AppStrings.tr('records_center_title'),
                          icon: Icon(
                            Icons.history_rounded,
                            color: theme.colorScheme.onSurface.withOpacity(0.55),
                          ),
                          onPressed: () => _openRecordsDialog(context),
                        ),
                        IconButton(
                          iconSize: 20,
                          splashRadius: 18,
                          tooltip: AppStrings.tr('general_settings'),
                          icon: Icon(
                            Icons.settings,
                            color: theme.colorScheme.onSurface.withOpacity(0.55),
                          ),
                          onPressed: () => DesktopSettingDialog.show(context),
                        ),
                        IconButton(
                          iconSize: 20,
                          splashRadius: 18,
                          tooltip: AppStrings.tr('about_us'),
                          icon: Icon(
                            Icons.info_outline,
                            color: theme.colorScheme.onSurface.withOpacity(0.55),
                          ),
                          onPressed: () {
                            showDialog(
                              context: context,
                              barrierColor: Colors.black.withOpacity(0.35),
                              builder: (context) => const DesktopDialogWrapper(
                                width: 380,
                                child: DesktopAboutDialog(),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),

              // 主体 PageView
              Expanded(
                child: PageView(
                  controller: _pageController,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    DesktopDownloadView(controller: _downloadController),
                    const DesktopConvertView(),
                    const DesktopCompressView(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
