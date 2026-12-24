import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tubesavely/app/core/i18n/app_strings.dart';
import 'package:tubesavely/app/core/i18n/locale_provider.dart';

import '../../../theme/app_colors.dart';
import '../../../theme/app_spacing.dart';
import '../../../theme/app_text_styles.dart';
import '../../../widgets/studio_widgets.dart';
import '../providers/settings_provider.dart';

/// 应用设置视图 (Studio Obsidian & Alabaster)
class SettingsView extends ConsumerWidget {
  const SettingsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(localeProvider);
    final state = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);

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
                    SwitchListTile.adaptive(
                      title: Text(AppStrings.tr('settings_dark_mode')),
                      subtitle: Text(AppStrings.tr('settings_dark_mode_sub')),
                      secondary: const Icon(Icons.dark_mode_outlined),
                      value: state.isDarkMode,
                      activeTrackColor: AppColors.primary,
                      onChanged: (_) => notifier.toggleTheme(),
                    ),
                    Divider(height: 1, indent: 54, color: context.appBorder),
                    ListTile(
                      leading: const Icon(Icons.language_rounded),
                      title: Text(AppStrings.tr('settings_app_lang')),
                      subtitle: Text(_languageLabel(state.currentLanguage)),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => _showLanguageSheet(context, state, notifier),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              _sectionTitle(context, AppStrings.tr('settings_download_prefs')),
              StudioCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.folder_outlined),
                      title: Text(AppStrings.tr('settings_download_dir')),
                      subtitle: Text(
                        state.downloadPath.isEmpty
                            ? AppStrings.tr('settings_default_dir')
                            : state.downloadPath,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: notifier.selectDownloadPath,
                    ),
                    Divider(height: 1, indent: 54, color: context.appBorder),
                    ListTile(
                      leading: const Icon(Icons.high_quality_outlined),
                      title: Text(AppStrings.tr('settings_default_quality')),
                      subtitle: Text('${state.defaultVideoQuality}P'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => _showQualitySheet(context, state, notifier),
                    ),
                    Divider(height: 1, indent: 54, color: context.appBorder),
                    ListTile(
                      leading: const Icon(Icons.video_file_outlined),
                      title: Text(AppStrings.tr('settings_default_format')),
                      subtitle: Text(state.defaultVideoFormat.toUpperCase()),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => _showFormatSheet(context, state, notifier),
                    ),
                    Divider(height: 1, indent: 54, color: context.appBorder),
                    SwitchListTile.adaptive(
                      title: Text(AppStrings.tr('settings_wifi_only')),
                      subtitle: Text(AppStrings.tr('settings_wifi_only_sub')),
                      secondary: const Icon(Icons.wifi_rounded),
                      value: state.wifiOnly,
                      activeTrackColor: AppColors.primary,
                      onChanged: notifier.setWifiOnly,
                    ),
                    Divider(height: 1, indent: 54, color: context.appBorder),
                    SwitchListTile.adaptive(
                      title: Text(AppStrings.tr('settings_auto_download')),
                      subtitle:
                          Text(AppStrings.tr('settings_auto_download_sub')),
                      secondary: const Icon(Icons.bolt_rounded),
                      value: state.autoDownload,
                      activeTrackColor: AppColors.primary,
                      onChanged: notifier.setAutoDownload,
                    ),
                    Divider(height: 1, indent: 54, color: context.appBorder),
                    SwitchListTile.adaptive(
                      title: Text(AppStrings.tr('settings_notifications')),
                      secondary: const Icon(Icons.notifications_none_rounded),
                      value: state.showNotification,
                      activeTrackColor: AppColors.primary,
                      onChanged: notifier.setShowNotification,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              _sectionTitle(context, AppStrings.tr('settings_storage_about')),
              StudioCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.cleaning_services_outlined),
                      title: Text(AppStrings.tr('settings_clear_cache')),
                      subtitle: Text(
                        AppStrings.tr(
                          'settings_cache_used',
                          params: {'size': state.cacheSize},
                        ),
                        style: AppTextStyles.dataSmall.copyWith(
                          color: context.appTextSecondary,
                        ),
                      ),
                      trailing: TextButton(
                        onPressed: notifier.clearCache,
                        child: Text(AppStrings.tr('settings_clear')),
                      ),
                    ),
                    Divider(height: 1, indent: 54, color: context.appBorder),
                    ListTile(
                      leading: const Icon(Icons.privacy_tip_outlined),
                      title: Text(AppStrings.tr('privacy_policy')),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: notifier.showPrivacyPolicy,
                    ),
                    Divider(height: 1, indent: 54, color: context.appBorder),
                    ListTile(
                      leading: const Icon(Icons.description_outlined),
                      title: Text(AppStrings.tr('terms_of_service')),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: notifier.showTermsOfService,
                    ),
                    Divider(height: 1, indent: 54, color: context.appBorder),
                    ListTile(
                      leading: const Icon(Icons.info_outline_rounded),
                      title: Text(AppStrings.tr('settings_about_app')),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: notifier.showAboutApp,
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
      case 'zh_TW':
        return '繁體中文';
      case 'en_US':
        return 'English';
      case 'ja_JP':
        return '日本語';
      case 'ko_KR':
        return '한국어';
      case 'es_ES':
        return 'Español';
      case 'fr_FR':
        return 'Français';
      case 'de_DE':
        return 'Deutsch';
      default:
        return code;
    }
  }

  void _showLanguageSheet(
    BuildContext context,
    SettingsState state,
    SettingsNotifier notifier,
  ) {
    const options = [
      ('English', 'en', 'US'),
      ('简体中文', 'zh', 'CN'),
      ('繁體中文', 'zh', 'TW'),
      ('Español', 'es', 'ES'),
      ('Français', 'fr', 'FR'),
      ('Deutsch', 'de', 'DE'),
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
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: options.map((opt) {
                final code = '${opt.$2}_${opt.$3}';
                final selected = state.currentLanguage == code;
                return ListTile(
                  title: Text(opt.$1),
                  trailing: selected
                      ? const Icon(Icons.check_rounded, color: AppColors.primary)
                      : null,
                  onTap: () {
                    notifier.setLanguage(opt.$2, opt.$3);
                    Navigator.of(sheetContext).pop();
                  },
                );
              }).toList(),
            ),
          ),
        ),
      ),
    );
  }

  void _showQualitySheet(
    BuildContext context,
    SettingsState state,
    SettingsNotifier notifier,
  ) {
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
                      trailing: state.defaultVideoQuality == q
                          ? const Icon(Icons.check_rounded,
                              color: AppColors.primary)
                          : null,
                      onTap: () {
                        notifier.setDefaultVideoQuality(q);
                        Navigator.of(sheetContext).pop();
                      },
                    ))
                .toList(),
          ),
        ),
      ),
    );
  }

  void _showFormatSheet(
    BuildContext context,
    SettingsState state,
    SettingsNotifier notifier,
  ) {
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
                      trailing: state.defaultVideoFormat == f
                          ? const Icon(Icons.check_rounded,
                              color: AppColors.primary)
                          : null,
                      onTap: () {
                        notifier.setDefaultVideoFormat(f);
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
