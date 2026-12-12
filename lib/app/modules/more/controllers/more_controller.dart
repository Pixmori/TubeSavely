import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart' as url_launcher;

import '../../../core/navigation/app_navigator.dart';
import '../../../routes/app_pages.dart';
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

class MoreController extends GetxController {
  // 应用信息
  final RxString appName = ''.obs;
  final RxString packageName = ''.obs;
  final RxString version = ''.obs;
  final RxString buildNumber = ''.obs;
  final RxBool isCheckingUpdate = false.obs;
  final RxBool isLoadingChangelog = false.obs;

  // 开发者信息
  final String developerName = 'TubeSavely Team';
  final String developerEmail = 'support@tubesavely.com';
  final String websiteUrl = Constants.WEB_URL;
  final String privacyPolicyUrl = Constants.PRIVACY_URL;
  final String termsOfServiceUrl = Constants.TERMS_URL;

  // 开源仓库与发布页链接
  final String githubUrl = 'https://github.com/Pixmori/TubeSavely';
  final String releasesUrl = 'https://github.com/Pixmori/TubeSavely/releases';
  static const String _releasesApiUrl =
      'https://api.github.com/repos/Pixmori/TubeSavely/releases';
  static const String _releasesAtomUrl =
      'https://github.com/Pixmori/TubeSavely/releases.atom';

  // 本地兜底更新日志（离线或 GitHub API 限流时展示）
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

  final RxList<ReleaseEntry> changelogs =
      <ReleaseEntry>[...fallbackChangelogs].obs;

  @override
  void onInit() {
    super.onInit();
    _loadAppInfo();
  }

  // 加载应用信息
  Future<void> _loadAppInfo() async {
    try {
      final PackageInfo info = await PackageInfo.fromPlatform();
      appName.value = info.appName;
      packageName.value = info.packageName;
      version.value = info.version;
      buildNumber.value = info.buildNumber;
    } catch (e) {
      Logger.e('Error loading app info: $e');
      appName.value = 'TubeSavely';
      version.value = '1.1.0';
      buildNumber.value = '9';
    }
  }

  /// 比较两个语义化版本号，remote > local 返回正数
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

  // 检查更新（请求 GitHub Releases 最新版本并对比本地版本号）
  Future<void> checkForUpdates() async {
    if (isCheckingUpdate.value) return;
    isCheckingUpdate.value = true;
    try {
      final res = await http.get(
        Uri.parse('$_releasesApiUrl/latest'),
        headers: {
          'Accept': 'application/vnd.github+json',
          'User-Agent': 'TubeSavely/${version.value}',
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

      // GitHub REST API 限流（403/429）时自动回退到免限流的 releases.atom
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

      // 仍失败时再引导前往 Releases 页面查看
      AppNavigator.showAppDialog<void>(
        builder: (dialogContext) => AlertDialog(
          title: const Text('检查更新'),
          content: Text(
              '暂时无法自动获取远程版本信息（HTTP ${res.statusCode}），当前版本 v${version.value}，可前往 GitHub Releases 查看最新发布。'),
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
      isCheckingUpdate.value = false;
    }
  }

  // 加载更新日志（优先拉取 GitHub Releases，失败时保留本地日志）
  Future<void> fetchChangelogs() async {
    if (isLoadingChangelog.value) return;
    isLoadingChangelog.value = true;
    try {
      final res = await http.get(
        Uri.parse('$_releasesApiUrl?per_page=6'),
        headers: {
          'Accept': 'application/vnd.github+json',
          'User-Agent': 'TubeSavely/${version.value}',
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
            changelogs.assignAll(parsed);
            return;
          }
        }
      }

      // API 限流时自动回退到免限流的 releases.atom
      final atomEntries = await _fetchReleasesFromAtom();
      if (atomEntries.isNotEmpty) {
        changelogs.assignAll(atomEntries.take(6));
      }
    } catch (e) {
      Logger.w('Fetch changelogs error (using local fallback): $e');
    } finally {
      isLoadingChangelog.value = false;
    }
  }

  void _handleUpdateResult({
    required String remoteTag,
    required List<String> notes,
    required String downloadUrl,
  }) {
    final current = version.value.isNotEmpty ? version.value : '1.1.0';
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

  /// 通过 GitHub Releases Atom Feed 获取版本列表（无 API 速率限制）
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
        final idText = RegExp(r'<id>([^<]+)</id>').firstMatch(block)?.group(1) ?? '';
        final updated =
            RegExp(r'<updated>([^<]+)</updated>').firstMatch(block)?.group(1) ?? '';
        final title =
            RegExp(r'<title>([^<]+)</title>').firstMatch(block)?.group(1) ?? '';
        final contentRaw =
            RegExp(r'<content[^>]*>([\s\S]*?)</content>').firstMatch(block)?.group(1) ??
                '';

        var tag = idText.split('/').last.trim().replaceFirst(RegExp(r'^[vV]'), '');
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
            .replaceAll(RegExp(r'</(li|p|h\d|blockquote|div)>', caseSensitive: false), '\n')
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

  // 打开URL
  Future<void> launchUrl(String url) async {
    try {
      final Uri uri = Uri.parse(url);
      if (!await url_launcher.launchUrl(uri,
          mode: url_launcher.LaunchMode.externalApplication)) {
        Utils.showSnackbar('错误', '无法打开链接: $url', isError: true);
      }
    } catch (e) {
      Logger.e('Error launching URL: $e');
      Utils.showSnackbar('错误', '打开链接时出错: $e', isError: true);
    }
  }

  // 发送邮件
  Future<void> sendEmail() async {
    final Uri emailUri = Uri(
      scheme: 'mailto',
      path: developerEmail,
      queryParameters: {
        'subject': '关于 TubeSavely 的反馈',
        'body':
            '应用版本: ${version.value} (${buildNumber.value})\n设备: ${Platform.operatingSystem} ${Platform.operatingSystemVersion}\n\n'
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

  // 分享应用
  Future<void> shareApp() async {
    await Utils.shareText(
      '推荐 TubeSavely — 开源跨平台视频下载与格式转换工具：${Constants.WEB_URL}',
    );
  }

  // 评分应用
  void rateApp() {
    AppNavigator.showAppDialog<void>(
      builder: (dialogContext) => AlertDialog(
        title: const Text('支持 TubeSavely'),
        content: const Text(
            '如果您觉得 TubeSavely 好用，欢迎前往 GitHub 为我们点亮 Star，或通过意见反馈提出宝贵建议！'),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              Get.toNamed(Routes.FEEDBACK);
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
