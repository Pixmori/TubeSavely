import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../../utils/constants.dart';
import '../../../utils/utils.dart';
import '../../../widgets/app_about_dialog.dart';
import '../../more/providers/more_provider.dart';
import 'package:tubesavely/app/core/i18n/app_strings.dart';

/// 桌面端关于对话框
class DesktopAboutDialog extends StatelessWidget {
  const DesktopAboutDialog({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        const SizedBox(
          width: 88,
          height: 88,
          child: Image(
            image: AssetImage('assets/images/ic_logo.png'),
            fit: BoxFit.contain,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          AppStrings.tr('app_name'),
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.bold,
            color: theme.colorScheme.onSurface,
          ),
        ),
        const SizedBox(height: 4),
        FutureBuilder<PackageInfo>(
          future: PackageInfo.fromPlatform(),
          builder: (context, snapshot) {
            final version = snapshot.data?.version.trim();
            if (version == null || version.isEmpty) {
              return const SizedBox.shrink();
            }
            return Text(
              AppStrings.tr('common_version', params: {'version': version}),
              style: TextStyle(
                fontSize: 13,
                color: theme.colorScheme.onSurface.withOpacity(0.6),
              ),
            );
          },
        ),
        const SizedBox(height: 16),
        Text(
          AppStrings.tr('app_summary'),
          textAlign: TextAlign.justify,
          style: TextStyle(
            fontSize: 12,
            height: 1.5,
            color: theme.colorScheme.onSurface.withOpacity(0.55),
          ),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          alignment: WrapAlignment.center,
          children: [
            TextButton.icon(
              onPressed: () => Utils.launchURL(Constants.WEB_URL),
              icon: const Icon(Icons.language_rounded, size: 15),
              label: Text(
                AppStrings.tr('about_official_site'),
                style: const TextStyle(fontSize: 12),
              ),
            ),
            TextButton.icon(
              onPressed: () => Utils.launchURL(AppAboutDialog.githubUrl),
              icon: const Icon(Icons.code_rounded, size: 15),
              label: const Text('GitHub', style: TextStyle(fontSize: 12)),
            ),
            if (context.findAncestorWidgetOfExactType<
                    UncontrolledProviderScope>() !=
                null)
              Consumer(
                builder: (context, ref, _) {
                  final isCheckingUpdate = ref
                      .watch(moreProvider.select((s) => s.isCheckingUpdate));
                  return TextButton.icon(
                    onPressed: isCheckingUpdate
                        ? null
                        : () =>
                            ref.read(moreProvider.notifier).checkForUpdates(),
                    icon: isCheckingUpdate
                        ? const SizedBox(
                            width: 13,
                            height: 13,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.system_update_alt_rounded, size: 15),
                    label: Text(
                      AppStrings.tr('more_check_update'),
                      style: const TextStyle(fontSize: 12),
                    ),
                  );
                },
              ),
            TextButton.icon(
              onPressed: () {
                Navigator.of(context).pop();
                AppAboutDialog.showLicenses();
              },
              icon: const Icon(Icons.verified_user_outlined, size: 15),
              label: Text(
                AppStrings.tr('about_licenses'),
                style: const TextStyle(fontSize: 12),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          AppStrings.tr('app_copyright'),
          style: TextStyle(
            fontSize: 11,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
          ),
        ),
        const SizedBox(height: 10),
      ],
    );
  }
}
