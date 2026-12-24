import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../core/i18n/app_strings.dart';
import '../core/navigation/app_navigator.dart';
import '../core/platform/app_platform.dart';
import '../modules/desktop/views/desktop_licenses_dialog.dart';
import '../utils/constants.dart';
import '../utils/utils.dart';

/// 统一的“关于 TubeSavely”弹窗与“开源许可”页面入口（移动端设置页、更多页与桌面端共用）
class AppAboutDialog {
  static const String githubUrl = 'https://github.com/Pixmori/TubeSavely';
  static bool _licensesRegistered = false;

  static void ensureCustomLicensesRegistered() {
    if (_licensesRegistered) return;
    _licensesRegistered = true;
    LicenseRegistry.addLicense(() async* {
      yield const LicenseEntryWithLineBreaks(
        ['TubeSavely'],
        'TubeSavely is open-source software.\n'
        'Repository: https://github.com/Pixmori/TubeSavely\n\n'
        'Licensed under the terms specified in the repository LICENSE file.',
      );
      yield const LicenseEntryWithLineBreaks(
        ['FFmpeg (ffmpeg-kit-flutter)'],
        'This application uses FFmpeg libraries via ffmpeg_kit_flutter_new '
        'for media muxing, transcoding, and compression.\n'
        'FFmpeg is licensed under LGPL/GPL. Source & details: https://ffmpeg.org/',
      );
      yield const LicenseEntryWithLineBreaks(
        ['libmpv (media_kit)'],
        'This application uses media_kit / libmpv for cross-platform video playback.\n'
        'libmpv is licensed under GPLv2+ / LGPLv2.1+. Details: https://mpv.io/',
      );
    });
  }

  static void showLicenses({String? version}) {
    ensureCustomLicensesRegistered();
    final navContext = AppNavigator.navigator?.context;
    if (AppPlatform.isDesktop && navContext != null) {
      DesktopLicensesDialog.show(navContext, version: version);
      return;
    }
    AppNavigator.navigator?.push(
      MaterialPageRoute<void>(
        builder: (_) => FutureBuilder<PackageInfo>(
          future: PackageInfo.fromPlatform(),
          builder: (context, snapshot) {
            final resolvedVer =
                version ?? snapshot.data?.version ?? Constants.APP_VERSION;
            return LicensePage(
              applicationName: 'TubeSavely',
              applicationVersion: 'v$resolvedVer',
              applicationLegalese: '© ${DateTime.now().year} TubeSavely Team',
              applicationIcon: Padding(
                padding: const EdgeInsets.all(16),
                child: Container(
                  width: 64,
                  height: 64,
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Theme.of(context)
                        .colorScheme
                        .primary
                        .withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Image.asset(
                    'assets/images/ic_logo.png',
                    fit: BoxFit.contain,
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  static void show() {
    AppNavigator.showAppDialog<void>(
      builder: (dialogContext) => AlertDialog(
        title: Text(AppStrings.tr('settings_about_app')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 68,
                height: 68,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  color: Colors.red.withValues(alpha: 0.08),
                ),
                child: Image.asset(
                  'assets/images/ic_logo.png',
                  fit: BoxFit.contain,
                ),
              ),
              const SizedBox(height: 12),
              FutureBuilder<PackageInfo>(
                future: PackageInfo.fromPlatform(),
                builder: (context, snapshot) {
                  final ver = snapshot.data?.version ?? Constants.APP_VERSION;
                  final build = snapshot.data?.buildNumber ?? '';
                  final versionStr =
                      build.isNotEmpty ? 'v$ver ($build)' : 'v$ver';
                  final label = AppStrings.tr(
                    'common_version',
                    params: {'version': versionStr},
                  );
                  return Text(
                    label,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  );
                },
              ),
              const SizedBox(height: 12),
              Text(
                AppStrings.tr('about_description'),
                textAlign: TextAlign.left,
                style: const TextStyle(fontSize: 13, height: 1.5),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                alignment: WrapAlignment.center,
                children: const [
                  'YouTube',
                  'TikTok',
                  'Bilibili',
                  'X / Twitter',
                  'Facebook',
                  'Instagram',
                ]
                    .map((p) => Chip(
                          label: Text(p, style: const TextStyle(fontSize: 11)),
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                        ))
                    .toList(),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 4,
                alignment: WrapAlignment.center,
                children: [
                  TextButton.icon(
                    onPressed: () => Utils.launchURL(Constants.WEB_URL),
                    icon: const Icon(Icons.language_rounded, size: 16),
                    label: Text(AppStrings.tr('about_official_site')),
                  ),
                  TextButton.icon(
                    onPressed: () => Utils.launchURL(githubUrl),
                    icon: const Icon(Icons.code_rounded, size: 16),
                    label: const Text('GitHub'),
                  ),
                  TextButton.icon(
                    onPressed: () {
                      Navigator.of(dialogContext).pop();
                      showLicenses();
                    },
                    icon: const Icon(Icons.verified_user_outlined, size: 16),
                    label: Text(AppStrings.tr('about_licenses')),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                '© ${DateTime.now().year} TubeSavely Team',
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(AppStrings.tr('common_close')),
          ),
        ],
      ),
    );
  }
}
