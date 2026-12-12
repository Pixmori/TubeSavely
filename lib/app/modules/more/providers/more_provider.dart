import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart' as url_launcher;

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
  final List<ReleaseEntry> changelogs;

  const MoreState({
    this.appName = '',
    this.packageName = '',
    this.version = '',
    this.buildNumber = '',
    this.isCheckingUpdate = false,
    this.isLoadingChangelog = false,
    this.changelogs = MoreNotifier.fallbackChangelogs,
  });

  MoreState copyWith({
    String? appName,
    String? packageName,
    String? version,
    String? buildNumber,
    bool? isCheckingUpdate,
    bool? isLoadingChangelog,
    List<ReleaseEntry>? changelogs,
  }) {
    return MoreState(
      appName: appName ?? this.appName,
      packageName: packageName ?? this.packageName,
      version: version ?? this.version,
      buildNumber: buildNumber ?? this.buildNumber,
      isCheckingUpdate: isCheckingUpdate ?? this.isCheckingUpdate,
      isLoadingChangelog: isLoadingChangelog ?? this.isLoadingChangelog,
      changelogs: changelogs ?? this.changelogs,
    );
  }
}

class MoreNotifier extends Notifier<MoreState> {
  final String developerName = 'TubeSavely Team';
  final String developerEmail = 'support@tubesavely.com';
  final String websiteUrl = Constants.WEB_URL;
  final String privacyPolicyUrl = Constants.PRIVACY_URL;
  final String termsOfServiceUrl = Constants.TERMS_URL;

  final String githubUrl = 'https://github.com/Pixmori/TubeSavely';
  final String releasesUrl = 'https://github.com/Pixmori/TubeSavely/releases';
  static const String _releasesApiUrl =
      'https://api.github.com/repos/Pixmori/TubeSavely/releases';
  static const String _releasesAtomUrl =
      'https://github.com/Pixmori/TubeSavely/releases.atom';

  static const List<ReleaseEntry> fallbackChangelogs = [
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
      state = state.copyWith(
        appName: info.appName,
        packageName: info.packageName,
        version: info.version,
        buildNumber: info.buildNumber,
      );
    } catch (e) {
      Logger.e('Error loading app info: $e');
      state = state.copyWith(
        appName: 'TubeSavely',
        version: '1.1.0',
        buildNumber: '9',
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
    return 0;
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
    return lines.isNotEmpty ? lines : const ['常规性能优化与问题修复'];
  }

  String _pickDownloadUrl(Map<String, dynamic> release) {
    final assets = release['assets'];
    if (assets is List) {
      final preferredExt = Platform.isAndroid
          ? '.apk'
          : Platform.isWindows
              ? '.exe'
              : Platform.isMacOS
                  ? '.dmg'
                  : '';
      if (preferredExt.isNotEmpty) {
        String? fallbackUrl;
        for (final asset in assets) {
          if (asset is Map) {
            final name = (asset['name'] ?? '').toString().toLowerCase();
            final dl = (asset['browser_download_url'] ?? '').toString();
            if (name.endsWith(preferredExt) && dl.startsWith('http')) {
              if (!Platform.isAndroid) return dl;
              if (name.contains('arm64') || name.contains('v8a')) {
                return dl;
              }
              fallbackUrl ??= dl;
            }
          }
        }
        if (fallbackUrl != null) return fallbackUrl;
      }
    }
    final htmlUrl = (release['html_url'] ?? '').toString();
    return htmlUrl.startsWith('http') ? htmlUrl : releasesUrl;
  }

  Future<void> checkForUpdates() async {
    if (state.isCheckingUpdate) return;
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
        );
        return;
      }

      AppNavigator.showAppDialog<void>(
        builder: (dialogContext) => AlertDialog(
          title: const Text('检查更新'),
          content: Text(
              '暂时无法自动获取远程版本信息（HTTP ${res.statusCode}），当前版本 v${state.version}，可前往 GitHub Releases 查看最新发布。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('关闭'),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.of(dialogContext).pop();
                launchUrl(releasesUrl);
              },
              child: const Text('前往 Releases'),
            ),
          ],
        ),
      );
    } catch (e) {
      Logger.w('Check update error: $e');
      Utils.showSnackbar('检查更新失败', '网络异常，请稍后重试或前往 GitHub 查看', isError: true);
    } finally {
      state = state.copyWith(isCheckingUpdate: false);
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
  }) {
    final current = state.version.isNotEmpty ? state.version : '1.1.0';
    if (remoteTag.isNotEmpty && compareVersions(remoteTag, current) > 0) {
      AppNavigator.showAppDialog<void>(
        builder: (dialogContext) => AlertDialog(
          title: Text('发现新版本 $remoteTag'),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('当前版本：v$current'),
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
              child: const Text('稍后'),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.of(dialogContext).pop();
                launchUrl(downloadUrl);
              },
              child: const Text('前往下载'),
            ),
          ],
        ),
      );
      return;
    }

    Utils.showSnackbar('检查更新', '当前已是最新版本 (v$current)');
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
        Utils.showSnackbar('错误', '无法打开链接: $url', isError: true);
      }
    } catch (e) {
      Logger.e('Error launching URL: $e');
      Utils.showSnackbar('错误', '打开链接时出错: $e', isError: true);
    }
  }

  Future<void> sendEmail() async {
    final emailUri = Uri(
      scheme: 'mailto',
      path: developerEmail,
      queryParameters: {
        'subject': '关于 TubeSavely 的反馈',
        'body':
            '应用版本: ${state.version} (${state.buildNumber})\n设备: ${Platform.operatingSystem} ${Platform.operatingSystemVersion}\n\n',
      },
    );

    try {
      if (!await url_launcher.launchUrl(emailUri)) {
        Utils.showSnackbar('错误', '无法发送邮件', isError: true);
      }
    } catch (e) {
      Logger.e('Error sending email: $e');
      Utils.showSnackbar('错误', '发送邮件时出错: $e', isError: true);
    }
  }

  Future<void> shareApp() async {
    await Utils.shareText(
      '推荐 TubeSavely — 开源跨平台视频下载与格式转换工具：${Constants.WEB_URL}',
    );
  }

  void rateApp() {
    AppNavigator.showAppDialog<void>(
      builder: (dialogContext) => AlertDialog(
        title: const Text('支持 TubeSavely'),
        content: const Text(
          '如果您觉得 TubeSavely 好用，欢迎前往 GitHub 为我们点亮 Star，或通过意见反馈提出宝贵建议！',
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              AppNavigator.toNamed(Routes.FEEDBACK);
            },
            child: const Text('意见反馈'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              launchUrl(githubUrl);
            },
            child: const Text('前往 GitHub'),
          ),
        ],
      ),
    );
  }
}

final moreProvider = NotifierProvider.autoDispose<MoreNotifier, MoreState>(
  MoreNotifier.new,
);
