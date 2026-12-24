import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart' as url_launcher;

import '../../../core/i18n/app_strings.dart';
import '../../../core/navigation/app_navigator.dart';
import '../../../routes/app_routes.dart';
import '../../../utils/constants.dart';
import '../../../utils/logger.dart';
import '../../../utils/utils.dart';

class ReleaseEntry {
  final String version;
  final String date;
  final List<String> changes;
  final String? htmlUrl;

  const ReleaseEntry({
    required this.version,
    required this.date,
    required this.changes,
    this.htmlUrl,
  });
}

class MoreState {
  final String appName;
  final String packageName;
  final String version;
  final String buildNumber;
  final bool isCheckingUpdate;
  final bool isLoadingChangelog;
  final bool hasUpdate;
  final String? latestTag;
  final List<String> latestNotes;
  final String? latestDownloadUrl;
  final List<ReleaseEntry> changelogs;

  const MoreState({
    this.appName = '',
    this.packageName = '',
    this.version = '',
    this.buildNumber = '',
    this.isCheckingUpdate = false,
    this.isLoadingChangelog = false,
    this.hasUpdate = false,
    this.latestTag,
    this.latestNotes = const [],
    this.latestDownloadUrl,
    this.changelogs = MoreNotifier.fallbackChangelogs,
  });

  MoreState copyWith({
    String? appName,
    String? packageName,
    String? version,
    String? buildNumber,
    bool? isCheckingUpdate,
    bool? isLoadingChangelog,
    bool? hasUpdate,
    String? latestTag,
    List<String>? latestNotes,
    String? latestDownloadUrl,
    List<ReleaseEntry>? changelogs,
  }) {
    return MoreState(
      appName: appName ?? this.appName,
      packageName: packageName ?? this.packageName,
      version: version ?? this.version,
      buildNumber: buildNumber ?? this.buildNumber,
      isCheckingUpdate: isCheckingUpdate ?? this.isCheckingUpdate,
      isLoadingChangelog: isLoadingChangelog ?? this.isLoadingChangelog,
      hasUpdate: hasUpdate ?? this.hasUpdate,
      latestTag: latestTag ?? this.latestTag,
      latestNotes: latestNotes ?? this.latestNotes,
      latestDownloadUrl: latestDownloadUrl ?? this.latestDownloadUrl,
      changelogs: changelogs ?? this.changelogs,
    );
  }
}

class MoreNotifier extends Notifier<MoreState> {
  static const _androidChannel = MethodChannel('com.xhx.tubesavely/plugin');
  String _androidBuildNumber = Constants.APP_BUILD_NUMBER;
  List<String> _androidAbis = const [];
  final String developerName = Constants.DEVELOPER_NAME;
  final String developerEmail = Constants.SUPPORT_EMAIL;
  final String websiteUrl = Constants.WEB_URL;
  final String privacyPolicyUrl = Constants.PRIVACY_URL;
  final String termsOfServiceUrl = Constants.TERMS_URL;

  final String githubUrl = Constants.GITHUB_URL;
  final String releasesUrl = Constants.GITHUB_RELEASES_URL;
  static const String _releasesApiUrl = Constants.GITHUB_RELEASES_API_URL;
  static const String _releasesAtomUrl = Constants.GITHUB_RELEASES_ATOM_URL;

  static const List<ReleaseEntry> fallbackChangelogs = [
    ReleaseEntry(
      version: '1.2.0',
      date: '2026-12-12',
      changes: [
        '全面迁移至 Riverpod + GoRouter 架构，彻底移除 GetX 依赖',
        '支持 8 种界面语言（英/简中/繁中/西/法/德/日/韩）与实时切换',
        '重构语义化主题 Token 系统，启动页与桌面端弹窗全面适配浅色/深色主题',
        '优化桌面端下拉菜单、下载空状态链接输入、实时速度显示与统一任务状态样式',
        '新增统一用户头像组件，支持 SVG 与按用户名生成个性插画头像',
      ],
    ),
    ReleaseEntry(
      version: '1.1.0',
      date: '2026-12-11',
      changes: [
        '新增跨平台系统 HTTP 代理自动探测与播放器代理注入（适配非 TUN 模式）',
        '支持 YouTube / HLS 服务端中转下载与自动合并音视频',
        'PC 端下载列表新增清晰度、格式下拉选择及文件大小预估',
        '完善桌面端与移动端默认画质、默认格式、自动合并音频、仅 Wi-Fi 下载等设置项',
        '优化 TikTok 解析逻辑与移动端 H.264 兼容选流，修复播放误报问题',
        'Windows 桌面端新增 800×600 最小窗口尺寸限制与下载文件高亮定位',
      ],
    ),
    ReleaseEntry(
      version: '1.0.2',
      date: '2026-10-15',
      changes: [
        '优化多平台视频解析稳定性与错误提示',
        '完善桌面端格式转换与视频压缩体验',
        '修复若干 UI 与下载任务持久化问题',
      ],
    ),
    ReleaseEntry(
      version: '1.0.0',
      date: '2024-05-01',
      changes: [
        '初始版本发布',
        '支持多平台视频下载、格式转换、后台下载与高清播放',
      ],
    ),
  ];

  @override
  MoreState build() {
    Future.microtask(_loadAppInfo);
    return const MoreState();
  }

  Future<void> _loadAppInfo() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (Platform.isAndroid) {
        try {
          final metadata = await _androidChannel.invokeMapMethod<String, Object?>(
            'getReleaseInfo',
          );
          _androidBuildNumber = metadata?['buildNumber']?.toString() ??
              Constants.APP_BUILD_NUMBER;
          _androidAbis = (metadata?['supportedAbis'] as List?)
                  ?.whereType<String>()
                  .toList() ??
              const [];
        } on PlatformException catch (e) {
          Logger.w('Could not read Android release metadata: $e');
        } on MissingPluginException catch (e) {
          Logger.w('Could not read Android release metadata: $e');
        }
      }
      if (!ref.mounted) return;
      state = state.copyWith(
        appName: info.appName,
        packageName: info.packageName,
        version: info.version,
        buildNumber: info.buildNumber,
      );
    } catch (e) {
      Logger.e('Error loading app info: $e');
      if (!ref.mounted) return;
      state = state.copyWith(
        appName: 'TubeSavely',
        version: Constants.APP_VERSION,
        buildNumber: Constants.APP_BUILD_NUMBER,
      );
    }
  }

  static int compareVersions(String remote, String local) {
    List<int> parseCore(String raw) {
      final cleaned = raw
          .trim()
          .replaceFirst(RegExp(r'^[vV]'), '')
          .split(RegExp(r'[+\-]'))
          .first;
      final parts = <int>[];
      for (final part in cleaned.split('.')) {
        final n = int.tryParse(part);
        if (n == null) break;
        parts.add(n);
      }
      return parts;
    }

    final r = parseCore(remote);
    final l = parseCore(local);
    final len = r.length > l.length ? r.length : l.length;
    for (int i = 0; i < len; i++) {
      final rv = i < r.length ? r[i] : 0;
      final lv = i < l.length ? l[i] : 0;
      if (rv != lv) return rv - lv;
    }
    final buildPattern = RegExp(r'\+(\d+)(?:-b\d+)?$');
    final remoteBuild =
        int.tryParse(buildPattern.firstMatch(remote.trim())?.group(1) ?? '');
    final localBuild =
        int.tryParse(buildPattern.firstMatch(local.trim())?.group(1) ?? '');
    return remoteBuild == null || localBuild == null
        ? 0
        : remoteBuild.compareTo(localBuild);
  }

  List<String> _parseReleaseNotes(String body) {
    final lines = body
        .split('\n')
        .map((line) => line
            .trim()
            .replaceFirst(RegExp(r'^[-*•]\s+'), '')
            .replaceFirst(RegExp(r'^#+\s+'), ''))
        .where((line) => line.isNotEmpty)
        .toList();
    return lines.isNotEmpty ? lines : [AppStrings.tr('more_changelog_default')];
  }

  String _pickDownloadUrl(Map<String, dynamic> release) {
    final suffixes = Platform.isAndroid
        ? _androidAbis
            .where((abi) => abi == 'arm64-v8a' || abi == 'armeabi-v7a')
            .map((abi) => '-$abi-release.apk')
        : Platform.isWindows
            ? const ['.exe']
            : Platform.isMacOS
                ? const ['.dmg']
                : Platform.isLinux
                    ? const ['.tar.gz']
                    : const <String>[];
    return releaseDownloadUrl(release, suffixes);
  }

  static String releaseDownloadUrl(
    Map<String, dynamic> release,
    Iterable<String> suffixes,
  ) {
    final assets = release['assets'];
    if (assets is List) {
      for (final suffix in suffixes) {
        for (final asset in assets) {
          if (asset is Map) {
            final name = (asset['name'] ?? '').toString().toLowerCase();
            final dl = (asset['browser_download_url'] ?? '').toString();
            if (name.endsWith(suffix) && dl.startsWith('http')) return dl;
          }
        }
      }
    }
    final htmlUrl = (release['html_url'] ?? '').toString();
    return htmlUrl.startsWith('http') ? htmlUrl : Constants.GITHUB_RELEASES_URL;
  }

  Future<void> checkForUpdates({bool silent = false}) async {
    if (state.isCheckingUpdate) return;
    if (state.version.isEmpty) {
      await _loadAppInfo();
    }
    state = state.copyWith(isCheckingUpdate: true);
    try {
      final res = await http.get(
        Uri.parse('$_releasesApiUrl/latest'),
        headers: {
          'Accept': 'application/vnd.github+json',
          'User-Agent': 'TubeSavely/${state.version}',
        },
      ).timeout(const Duration(seconds: 8));

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        if (data is Map<String, dynamic>) {
          final tag = (data['tag_name'] ?? '').toString().trim();
          final body = (data['body'] ?? '').toString();
          final downloadUrl = _pickDownloadUrl(data);
          _handleUpdateResult(
            remoteTag: tag,
            notes: _parseReleaseNotes(body),
            downloadUrl: downloadUrl,
            silent: silent,
          );
          return;
        }
      }

      final atomEntries = await _fetchReleasesFromAtom();
      if (atomEntries.isNotEmpty) {
        final latest = atomEntries.first;
        _handleUpdateResult(
          remoteTag: 'v${latest.version}',
          notes: latest.changes,
          downloadUrl: latest.htmlUrl ?? releasesUrl,
          silent: silent,
        );
        return;
      }

      if (!silent) {
        AppNavigator.showAppDialog<void>(
          builder: (dialogContext) => AlertDialog(
            title: Text(AppStrings.tr('more_check_update')),
            content: Text(
                AppStrings.tr('more_check_update_fallback', params: {'code': '${res.statusCode}', 'version': state.version})),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: Text(AppStrings.tr('common_close')),
              ),
              ElevatedButton(
                onPressed: () {
                  Navigator.of(dialogContext).pop();
                  launchUrl(releasesUrl);
                },
                child: Text(AppStrings.tr('more_goto_releases')),
              ),
            ],
          ),
        );
      }
    } catch (e) {
      Logger.w('Check update error: $e');
      if (!silent) {
        Utils.showSnackbar(AppStrings.tr('more_check_update_fail'), AppStrings.tr('more_check_update_network_err'), isError: true);
      }
    } finally {
      if (ref.mounted) {
        state = state.copyWith(isCheckingUpdate: false);
      }
    }
  }

  Future<void> fetchChangelogs() async {
    if (state.isLoadingChangelog) return;
    state = state.copyWith(isLoadingChangelog: true);
    try {
      final res = await http.get(
        Uri.parse('$_releasesApiUrl?per_page=6'),
        headers: {
          'Accept': 'application/vnd.github+json',
          'User-Agent': 'TubeSavely/${state.version}',
        },
      ).timeout(const Duration(seconds: 6));

      if (res.statusCode == 200) {
        final list = jsonDecode(res.body);
        if (list is List && list.isNotEmpty) {
          final parsed = <ReleaseEntry>[];
          for (final item in list) {
            if (item is Map<String, dynamic>) {
              final tag = (item['tag_name'] ?? '')
                  .toString()
                  .trim()
                  .replaceFirst(RegExp(r'^[vV]'), '');
              if (tag.isEmpty) continue;
              final publishedAt = (item['published_at'] ?? '').toString();
              final date = publishedAt.length >= 10
                  ? publishedAt.substring(0, 10)
                  : '';
              final body = (item['body'] ?? '').toString();
              parsed.add(ReleaseEntry(
                version: tag,
                date: date,
                changes: _parseReleaseNotes(body),
                htmlUrl: item['html_url']?.toString(),
              ));
            }
          }
          if (parsed.isNotEmpty) {
            state = state.copyWith(changelogs: parsed);
            return;
          }
        }
      }

      final atomEntries = await _fetchReleasesFromAtom();
      if (atomEntries.isNotEmpty) {
        state = state.copyWith(changelogs: atomEntries.take(6).toList());
      }
    } catch (e) {
      Logger.w('Fetch changelogs error (using local fallback): $e');
    } finally {
      state = state.copyWith(isLoadingChangelog: false);
    }
  }

  void _handleUpdateResult({
    required String remoteTag,
    required List<String> notes,
    required String downloadUrl,
    bool silent = false,
  }) {
    final current =
        state.version.isNotEmpty ? state.version : Constants.APP_VERSION;
    final buildNumber = Platform.isAndroid ? _androidBuildNumber : state.buildNumber;
    final localTag = buildNumber.isEmpty ? current : '$current+$buildNumber';
    final hasNew =
        remoteTag.isNotEmpty && compareVersions(remoteTag, localTag) > 0;
    if (ref.mounted) {
      state = state.copyWith(
        hasUpdate: hasNew,
        latestTag: hasNew ? remoteTag : null,
        latestNotes: hasNew ? notes : const [],
        latestDownloadUrl: hasNew ? downloadUrl : null,
      );
    }
    if (hasNew) {
      if (silent) return;
      AppNavigator.showAppDialog<void>(
        builder: (dialogContext) => AlertDialog(
          title: Text(AppStrings.tr('more_new_version_found', params: {'tag': remoteTag})),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(AppStrings.tr('more_current_version', params: {'version': current})),
                const SizedBox(height: 12),
                ...notes.take(8).map((n) => Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text('• $n'),
                    )),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(AppStrings.tr('later')),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.of(dialogContext).pop();
                launchUrl(downloadUrl);
              },
              child: Text(AppStrings.tr('more_goto_download')),
            ),
          ],
        ),
      );
      return;
    }

    if (!silent) {
      Utils.showSnackbar(AppStrings.tr('more_check_update'), AppStrings.tr('more_latest_version', params: {'version': current}));
    }
  }

  Future<List<ReleaseEntry>> _fetchReleasesFromAtom() async {
    try {
      final res = await http.get(
        Uri.parse(_releasesAtomUrl),
        headers: {'Accept': 'application/atom+xml,application/xml'},
      ).timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return const [];

      final entries = <ReleaseEntry>[];
      final entryReg = RegExp(r'<entry>([\s\S]*?)</entry>');
      for (final m in entryReg.allMatches(res.body)) {
        final block = m.group(1) ?? '';
        final link = RegExp(r'href="([^"]+)"').firstMatch(block)?.group(1);
        final idText =
            RegExp(r'<id>([^<]+)</id>').firstMatch(block)?.group(1) ?? '';
        final updated =
            RegExp(r'<updated>([^<]+)</updated>').firstMatch(block)?.group(1) ??
                '';
        final title =
            RegExp(r'<title>([^<]+)</title>').firstMatch(block)?.group(1) ?? '';
        final contentRaw =
            RegExp(r'<content[^>]*>([\s\S]*?)</content>')
                    .firstMatch(block)
                    ?.group(1) ??
                '';

        var tag =
            idText.split('/').last.trim().replaceFirst(RegExp(r'^[vV]'), '');
        if (tag.isEmpty) {
          tag = title.trim();
        }
        if (tag.isEmpty) continue;

        final date = updated.length >= 10 ? updated.substring(0, 10) : '';
        final decoded = contentRaw
            .replaceAll('&lt;', '<')
            .replaceAll('&gt;', '>')
            .replaceAll('&amp;', '&')
            .replaceAll('&quot;', '"')
            .replaceAll('&#39;', "'")
            .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
            .replaceAll(
              RegExp(r'</(li|p|h\d|blockquote|div)>', caseSensitive: false),
              '\n',
            )
            .replaceAll(RegExp(r'<[^>]+>'), '');

        entries.add(ReleaseEntry(
          version: tag,
          date: date,
          changes: _parseReleaseNotes(decoded),
          htmlUrl: link,
        ));
      }
      return entries;
    } catch (e) {
      Logger.w('Fetch releases.atom failed: $e');
      return const [];
    }
  }

  Future<void> launchUrl(String url) async {
    try {
      final uri = Uri.parse(url);
      if (!await url_launcher.launchUrl(
        uri,
        mode: url_launcher.LaunchMode.externalApplication,
      )) {
        Utils.showSnackbar(AppStrings.tr('error'), AppStrings.tr('more_cannot_open_url', params: {'url': url}), isError: true);
      }
    } catch (e) {
      Logger.e('Error launching URL: $e');
      Utils.showSnackbar(AppStrings.tr('error'), AppStrings.tr('more_open_url_error', params: {'error': '$e'}), isError: true);
    }
  }

  Future<void> sendEmail() async {
    final emailUri = Uri(
      scheme: 'mailto',
      path: developerEmail,
      queryParameters: {
        'subject': AppStrings.tr('more_email_subject'),
        'body': AppStrings.tr('more_email_body', params: {
          'version': state.version,
          'build': state.buildNumber,
          'os': Platform.operatingSystem,
          'osVersion': Platform.operatingSystemVersion,
        }),
      },
    );

    try {
      if (!await url_launcher.launchUrl(emailUri)) {
        Utils.showSnackbar(AppStrings.tr('error'), AppStrings.tr('more_cannot_send_email'), isError: true);
      }
    } catch (e) {
      Logger.e('Error sending email: $e');
      Utils.showSnackbar(AppStrings.tr('error'), AppStrings.tr('more_send_email_error', params: {'error': '$e'}), isError: true);
    }
  }

  Future<void> shareApp() async {
    await Utils.shareText(
      AppStrings.tr('more_share_text', params: {'url': Constants.WEB_URL}),
    );
  }

  void rateApp() {
    AppNavigator.showAppDialog<void>(
      builder: (dialogContext) => AlertDialog(
        title: Text(AppStrings.tr('more_support_title')),
        content: Text(AppStrings.tr('more_support_msg')),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              AppNavigator.toNamed(Routes.FEEDBACK);
            },
            child: Text(AppStrings.tr('more_feedback_btn')),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              launchUrl(githubUrl);
            },
            child: Text(AppStrings.tr('more_goto_github')),
          ),
        ],
      ),
    );
  }
}

final moreProvider = NotifierProvider.autoDispose<MoreNotifier, MoreState>(
  MoreNotifier.new,
);
