import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../theme/app_colors.dart';
import '../../../theme/app_spacing.dart';
import '../../../theme/app_text_styles.dart';
import '../../../widgets/studio_widgets.dart';
import '../controllers/settings_controller.dart';

/// 应用设置视图 (Studio Obsidian & Alabaster)
class SettingsView extends GetView<SettingsController> {
  const SettingsView({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(title: const Text('应用设置')),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.pagePaddingHorizontal,
            vertical: AppSpacing.md,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _sectionTitle(context, '外观与语言'),
              StudioCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    Obx(() => SwitchListTile.adaptive(
                          title: const Text('深色模式'),
                          subtitle: const Text('Obsidian Studio 暗黑视觉'),
                          secondary: const Icon(Icons.dark_mode_outlined),
                          value: controller.isDarkMode.value,
                          activeTrackColor: AppColors.primary,
                          onChanged: (_) => controller.toggleTheme(),
                        )),
                    Divider(height: 1, indent: 54, color: context.appBorder),
                    Obx(() => ListTile(
                          leading: const Icon(Icons.language_rounded),
                          title: const Text('应用语言'),
                          subtitle: Text(_languageLabel(
                            controller.currentLanguage.value,
                          )),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: () => _showLanguageSheet(context),
                        )),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              _sectionTitle(context, '下载偏好'),
              StudioCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    Obx(() => ListTile(
                          leading: const Icon(Icons.folder_outlined),
                          title: const Text('下载保存目录'),
                          subtitle: Text(
                            controller.downloadPath.value.isEmpty
                                ? '系统默认目录'
                                : controller.downloadPath.value,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: controller.selectDownloadPath,
                        )),
                    Divider(height: 1, indent: 54, color: context.appBorder),
                    Obx(() => ListTile(
                          leading: const Icon(Icons.high_quality_outlined),
                          title: const Text('默认清晰度'),
                          subtitle: Text('${controller.defaultVideoQuality.value}P'),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: () => _showQualitySheet(context),
                        )),
                    Divider(height: 1, indent: 54, color: context.appBorder),
                    Obx(() => ListTile(
                          leading: const Icon(Icons.video_file_outlined),
                          title: const Text('默认封装格式'),
                          subtitle: Text(
                            controller.defaultVideoFormat.value.toUpperCase(),
                          ),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: () => _showFormatSheet(context),
                        )),
                    Divider(height: 1, indent: 54, color: context.appBorder),
                    Obx(() => SwitchListTile.adaptive(
                          title: const Text('仅 Wi-Fi 下载'),
                          subtitle: const Text('避免消耗移动蜂窝流量'),
                          secondary: const Icon(Icons.wifi_rounded),
                          value: controller.wifiOnly.value,
                          activeTrackColor: AppColors.primary,
                          onChanged: controller.setWifiOnly,
                        )),
                    Divider(height: 1, indent: 54, color: context.appBorder),
                    Obx(() => SwitchListTile.adaptive(
                          title: const Text('自动开始下载'),
                          subtitle: const Text('解析完成后自动加入队列'),
                          secondary: const Icon(Icons.bolt_rounded),
                          value: controller.autoDownload.value,
                          activeTrackColor: AppColors.primary,
                          onChanged: controller.setAutoDownload,
                        )),
                    Divider(height: 1, indent: 54, color: context.appBorder),
                    Obx(() => SwitchListTile.adaptive(
                          title: const Text('下载完成通知'),
                          secondary: const Icon(Icons.notifications_none_rounded),
                          value: controller.showNotification.value,
                          activeTrackColor: AppColors.primary,
                          onChanged: controller.setShowNotification,
                        )),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              _sectionTitle(context, '存储与关于'),
              StudioCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    Obx(() => ListTile(
                          leading: const Icon(Icons.cleaning_services_outlined),
                          title: const Text('清理临时缓存'),
                          subtitle: Text(
                            '当前占用 ${controller.cacheSize.value}',
                            style: AppTextStyles.dataSmall.copyWith(
                              color: context.appTextSecondary,
                            ),
                          ),
                          trailing: TextButton(
                            onPressed: controller.clearCache,
                            child: const Text('清理'),
                          ),
                        )),
                    Divider(height: 1, indent: 54, color: context.appBorder),
                    ListTile(
                      leading: const Icon(Icons.privacy_tip_outlined),
                      title: const Text('隐私政策'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: controller.showPrivacyPolicy,
                    ),
                    Divider(height: 1, indent: 54, color: context.appBorder),
                    ListTile(
                      leading: const Icon(Icons.description_outlined),
                      title: const Text('服务条款'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: controller.showTermsOfService,
                    ),
                    Divider(height: 1, indent: 54, color: context.appBorder),
                    ListTile(
                      leading: const Icon(Icons.info_outline_rounded),
                      title: const Text('关于 TubeSavely'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: controller.showAboutApp,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sectionTitle(BuildContext context, String text) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: AppSpacing.sm),
      child: Text(
        text,
        style: AppTextStyles.labelMedium.copyWith(
          color: context.appTextSecondary,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  String _languageLabel(String code) {
    switch (code) {
      case 'zh_CN':
        return '简体中文';
      case 'en_US':
        return 'English';
      case 'ja_JP':
        return '日本語';
      case 'ko_KR':
        return '한국어';
      default:
        return code;
    }
  }

  void _showLanguageSheet(BuildContext context) {
    const options = [
      ('简体中文', 'zh', 'CN'),
      ('English', 'en', 'US'),
      ('日本語', 'ja', 'JP'),
      ('한국어', 'ko', 'KR'),
    ];
    Get.bottomSheet(
      Container(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: options
                .map((opt) => ListTile(
                      title: Text(opt.$1),
                      onTap: () {
                        controller.setLanguage(opt.$2, opt.$3);
                        Get.back();
                      },
                    ))
                .toList(),
          ),
        ),
      ),
    );
  }

  void _showQualitySheet(BuildContext context) {
    const qualities = [2160, 1440, 1080, 720, 480];
    Get.bottomSheet(
      Container(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: qualities
                .map((q) => ListTile(
                      title: Text('${q}P'),
                      trailing: controller.defaultVideoQuality.value == q
                          ? const Icon(Icons.check_rounded,
                              color: AppColors.primary)
                          : null,
                      onTap: () {
                        controller.setDefaultVideoQuality(q);
                        Get.back();
                      },
                    ))
                .toList(),
          ),
        ),
      ),
    );
  }

  void _showFormatSheet(BuildContext context) {
    const formats = ['mp4', 'mkv', 'webm', 'mp3'];
    Get.bottomSheet(
      Container(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: formats
                .map((f) => ListTile(
                      title: Text(f.toUpperCase()),
                      trailing: controller.defaultVideoFormat.value == f
                          ? const Icon(Icons.check_rounded,
                              color: AppColors.primary)
                          : null,
                      onTap: () {
                        controller.setDefaultVideoFormat(f);
                        Get.back();
                      },
                    ))
                .toList(),
          ),
        ),
      ),
    );
  }
}
