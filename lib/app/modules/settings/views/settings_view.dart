import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../theme/app_colors.dart';
import '../../../theme/app_spacing.dart';
import '../../../theme/app_text_styles.dart';
import '../../../widgets/studio_widgets.dart';
import '../controllers/settings_controller.dart';
import 'package:tubesavely/app/core/i18n/app_strings.dart';

/// 应用设置视图 (Studio Obsidian & Alabaster)
class SettingsView extends GetView<SettingsController> {
  const SettingsView({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(title: Text(AppStrings.tr('settings_title'))),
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
              _sectionTitle(context, AppStrings.tr('settings_appearance_lang')),
              StudioCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    Obx(() => SwitchListTile.adaptive(
                          title: Text(AppStrings.tr('settings_dark_mode')),
                          subtitle: Text(AppStrings.tr('settings_dark_mode_sub')),
                          secondary: const Icon(Icons.dark_mode_outlined),
                          value: controller.isDarkMode.value,
                          activeTrackColor: AppColors.primary,
                          onChanged: (_) => controller.toggleTheme(),
                        )),
                    Divider(height: 1, indent: 54, color: context.appBorder),
                    Obx(() => ListTile(
                          leading: const Icon(Icons.language_rounded),
                          title: Text(AppStrings.tr('settings_app_lang')),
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
              _sectionTitle(context, AppStrings.tr('settings_download_prefs')),
              StudioCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    Obx(() => ListTile(
                          leading: const Icon(Icons.folder_outlined),
                          title: Text(AppStrings.tr('settings_download_dir')),
                          subtitle: Text(
                            controller.downloadPath.value.isEmpty
                                ? AppStrings.tr('settings_default_dir')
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
                          title: Text(AppStrings.tr('settings_default_quality')),
                          subtitle: Text('${controller.defaultVideoQuality.value}P'),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: () => _showQualitySheet(context),
                        )),
                    Divider(height: 1, indent: 54, color: context.appBorder),
                    Obx(() => ListTile(
                          leading: const Icon(Icons.video_file_outlined),
                          title: Text(AppStrings.tr('settings_default_format')),
                          subtitle: Text(
                            controller.defaultVideoFormat.value.toUpperCase(),
                          ),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: () => _showFormatSheet(context),
                        )),
                    Divider(height: 1, indent: 54, color: context.appBorder),
                    Obx(() => SwitchListTile.adaptive(
                          title: Text(AppStrings.tr('settings_wifi_only')),
                          subtitle: Text(AppStrings.tr('settings_wifi_only_sub')),
                          secondary: const Icon(Icons.wifi_rounded),
                          value: controller.wifiOnly.value,
                          activeTrackColor: AppColors.primary,
                          onChanged: controller.setWifiOnly,
                        )),
                    Divider(height: 1, indent: 54, color: context.appBorder),
                    Obx(() => SwitchListTile.adaptive(
                          title: Text(AppStrings.tr('settings_auto_download')),
                          subtitle: Text(AppStrings.tr('settings_auto_download_sub')),
                          secondary: const Icon(Icons.bolt_rounded),
                          value: controller.autoDownload.value,
                          activeTrackColor: AppColors.primary,
                          onChanged: controller.setAutoDownload,
                        )),
                    Divider(height: 1, indent: 54, color: context.appBorder),
                    Obx(() => SwitchListTile.adaptive(
                          title: Text(AppStrings.tr('settings_notifications')),
                          secondary: const Icon(Icons.notifications_none_rounded),
                          value: controller.showNotification.value,
                          activeTrackColor: AppColors.primary,
                          onChanged: controller.setShowNotification,
                        )),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              _sectionTitle(context, AppStrings.tr('settings_storage_about')),
              StudioCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    Obx(() => ListTile(
                          leading: const Icon(Icons.cleaning_services_outlined),
                          title: Text(AppStrings.tr('settings_clear_cache')),
                          subtitle: Text(
                            AppStrings.tr('settings_cache_used', params: {
                              'size': controller.cacheSize.value,
                            }),
                            style: AppTextStyles.dataSmall.copyWith(
                              color: context.appTextSecondary,
                            ),
                          ),
                          trailing: TextButton(
                            onPressed: controller.clearCache,
                            child: Text(AppStrings.tr('settings_clear')),
                          ),
                        )),
                    Divider(height: 1, indent: 54, color: context.appBorder),
                    ListTile(
                      leading: const Icon(Icons.privacy_tip_outlined),
                      title: Text(AppStrings.tr('privacy_policy')),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: controller.showPrivacyPolicy,
                    ),
                    Divider(height: 1, indent: 54, color: context.appBorder),
                    ListTile(
                      leading: const Icon(Icons.description_outlined),
                      title: Text(AppStrings.tr('terms_of_service')),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: controller.showTermsOfService,
                    ),
                    Divider(height: 1, indent: 54, color: context.appBorder),
                    ListTile(
                      leading: const Icon(Icons.info_outline_rounded),
                      title: Text(AppStrings.tr('settings_about_app')),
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
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => Container(
        decoration: BoxDecoration(
          color: Theme.of(sheetContext).colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: options
                .map((opt) {
                  final code = '${opt.$2}_${opt.$3}';
                  final selected = controller.currentLanguage.value == code;
                  return ListTile(
                    title: Text(opt.$1),
                    trailing: selected
                        ? const Icon(Icons.check_rounded,
                            color: AppColors.primary)
                        : null,
                    onTap: () {
                      controller.setLanguage(opt.$2, opt.$3);
                      Navigator.of(sheetContext).pop();
                    },
                  );
                })
                .toList(),
          ),
        ),
      ),
    );
  }

  void _showQualitySheet(BuildContext context) {
    const qualities = [2160, 1440, 1080, 720, 480];
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => Container(
        decoration: BoxDecoration(
          color: Theme.of(sheetContext).colorScheme.surface,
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
                        Navigator.of(sheetContext).pop();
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
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => Container(
        decoration: BoxDecoration(
          color: Theme.of(sheetContext).colorScheme.surface,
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
                        Navigator.of(sheetContext).pop();
                      },
                    ))
                .toList(),
          ),
        ),
      ),
    );
  }
}
