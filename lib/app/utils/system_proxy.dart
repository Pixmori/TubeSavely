import 'dart:io';

import 'package:flutter/services.dart';

import 'logger.dart';

/// 跨平台系统 HTTP 代理探测与注入工具。
///
/// 解决非 TUN 模式下（仅开启系统 HTTP 代理，如 127.0.0.1:7890）
/// Dart HttpClient 与 media_kit (libmpv) 默认绕过系统代理的问题。
class SystemProxy {
  static const MethodChannel _channel =
      MethodChannel('com.xhx.tubesavely/system_proxy');

  static String? _proxyHostPort;
  static bool _initialized = false;
  static Future<String?>? _inFlightRefresh;
  static DateTime? _lastRefreshAt;
  static const Duration _refreshTtl = Duration(seconds: 5);

  /// 形如 `127.0.0.1:7890`，未检测到代理时为 null
  static String? get hostPort => _proxyHostPort;

  /// 形如 `http://127.0.0.1:7890`，供 libmpv `http-proxy` 使用
  static String? get httpProxyUrl =>
      _proxyHostPort != null ? 'http://$_proxyHostPort' : null;

  /// 启动时初始化系统代理并注入 Dart 全局 HttpOverrides
  static Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;
    await refresh(force: true);
  }

  /// 重新探测系统代理并更新全局 HttpOverrides（内置并发去重与短 TTL 缓存）
  static Future<String?> refresh({bool force = false}) {
    if (!force &&
        _lastRefreshAt != null &&
        DateTime.now().difference(_lastRefreshAt!) < _refreshTtl) {
      return Future<String?>.value(_proxyHostPort);
    }
    final existing = _inFlightRefresh;
    if (existing != null) {
      return existing;
    }

    final future = () async {
      try {
        final resolved = await _detectProxyHostPort();
        _proxyHostPort = resolved;
        _lastRefreshAt = DateTime.now();
        if (resolved != null && resolved.isNotEmpty) {
          HttpOverrides.global = _SystemProxyHttpOverrides(resolved);
          Logger.i('SystemProxy enabled: http://$resolved');
        } else {
          HttpOverrides.global = null;
          Logger.d('SystemProxy: direct (no system HTTP proxy detected)');
        }
        return _proxyHostPort;
      } finally {
        _inFlightRefresh = null;
      }
    }();
    _inFlightRefresh = future;
    return future;
  }

  /// 仅用于单元测试的解析方法
  static String? parseProxyString(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    // 兼容 Windows 多协议格式: http=127.0.0.1:7890;https=127.0.0.1:7890
    if (trimmed.contains('=')) {
      String? httpEntry;
      String? httpsEntry;
      for (final part in trimmed.split(';')) {
        final kv = part.trim().split('=');
        if (kv.length != 2) continue;
        final key = kv[0].trim().toLowerCase();
        final value = kv[1].trim();
        if (key == 'http' && value.isNotEmpty) {
          httpEntry = value;
        } else if (key == 'https' && value.isNotEmpty) {
          httpsEntry = value;
        }
      }
      final picked = httpEntry ?? httpsEntry;
      if (picked == null) return null;
      return _normalizeHostPort(picked);
    }

    return _normalizeHostPort(trimmed);
  }

  static String? _normalizeHostPort(String value) {
    var v = value.trim();
    if (v.isEmpty) return null;
    if (v.contains('://')) {
      final uri = Uri.tryParse(v);
      if (uri == null || uri.host.isEmpty || uri.port <= 0) return null;
      // 仅对 HTTP/HTTPS 代理构造 http://host:port
      if (uri.scheme.startsWith('socks')) return null;
      return '${uri.host}:${uri.port}';
    }
    v = v.replaceAll(RegExp(r'/+$'), '');
    final idx = v.lastIndexOf(':');
    if (idx <= 0 || idx >= v.length - 1) return null;
    final host = v.substring(0, idx).trim();
    final port = int.tryParse(v.substring(idx + 1).trim());
    if (host.isEmpty || port == null || port <= 0 || port > 65535) return null;
    return '$host:$port';
  }

  static Future<String?> _detectProxyHostPort() async {
    // 1. 环境变量优先
    final env = Platform.environment;
    for (final key in const [
      'HTTPS_PROXY',
      'https_proxy',
      'HTTP_PROXY',
      'http_proxy',
    ]) {
      final val = env[key];
      if (val != null && val.trim().isNotEmpty) {
        final parsed = parseProxyString(val);
        if (parsed != null) return parsed;
      }
    }

    // 2. Windows 注册表系统代理
    if (Platform.isWindows) {
      return await _detectWindowsProxy();
    }

    // 3. macOS scutil 系统代理
    if (Platform.isMacOS) {
      return await _detectMacOSProxy();
    }

    // 4. Android 系统 Wi-Fi / 全局 HTTP 代理
    if (Platform.isAndroid) {
      return await _detectAndroidProxy();
    }

    return null;
  }

  static Future<String?> _detectWindowsProxy() async {
    try {
      const regKey =
          r'HKCU\Software\Microsoft\Windows\CurrentVersion\Internet Settings';
      final enableRes = await Process.run(
        'reg',
        ['query', regKey, '/v', 'ProxyEnable'],
      ).timeout(const Duration(seconds: 2));
      if (enableRes.exitCode != 0) return null;
      final enableOut = enableRes.stdout.toString();
      if (!RegExp(r'ProxyEnable\s+REG_DWORD\s+0x0*1\b', caseSensitive: false)
          .hasMatch(enableOut)) {
        return null;
      }

      final serverRes = await Process.run(
        'reg',
        ['query', regKey, '/v', 'ProxyServer'],
      ).timeout(const Duration(seconds: 2));
      if (serverRes.exitCode != 0) return null;
      final match = RegExp(
        r'ProxyServer\s+REG_SZ\s+(.+)',
        caseSensitive: false,
      ).firstMatch(serverRes.stdout.toString());
      if (match == null) return null;
      return parseProxyString(match.group(1) ?? '');
    } catch (e) {
      Logger.w('Failed to detect Windows system proxy: $e');
      return null;
    }
  }

  static Future<String?> _detectMacOSProxy() async {
    try {
      final res = await Process.run('scutil', ['--proxy'])
          .timeout(const Duration(seconds: 2));
      if (res.exitCode != 0) return null;
      final out = res.stdout.toString();
      final httpEnabled =
          RegExp(r'HTTPEnable\s*:\s*1\b').hasMatch(out);
      final httpsEnabled =
          RegExp(r'HTTPSEnable\s*:\s*1\b').hasMatch(out);
      if (httpEnabled) {
        final host = RegExp(r'HTTPProxy\s*:\s*(\S+)').firstMatch(out)?.group(1);
        final port = RegExp(r'HTTPPort\s*:\s*(\d+)').firstMatch(out)?.group(1);
        if (host != null && port != null) {
          return parseProxyString('$host:$port');
        }
      }
      if (httpsEnabled) {
        final host =
            RegExp(r'HTTPSProxy\s*:\s*(\S+)').firstMatch(out)?.group(1);
        final port = RegExp(r'HTTPSPort\s*:\s*(\d+)').firstMatch(out)?.group(1);
        if (host != null && port != null) {
          return parseProxyString('$host:$port');
        }
      }
      return null;
    } catch (e) {
      Logger.w('Failed to detect macOS system proxy: $e');
      return null;
    }
  }

  static Future<String?> _detectAndroidProxy() async {
    try {
      final result = await _channel
          .invokeMethod<String>('getSystemProxy')
          .timeout(const Duration(seconds: 2));
      if (result == null || result.trim().isEmpty) return null;
      return parseProxyString(result);
    } catch (e) {
      Logger.w('Failed to detect Android system proxy: $e');
      return null;
    }
  }
}

class _SystemProxyHttpOverrides extends HttpOverrides {
  final String proxyHostPort;

  _SystemProxyHttpOverrides(this.proxyHostPort);

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    final client = super.createHttpClient(context);
    client.findProxy = (uri) {
      final host = uri.host.toLowerCase();
      if (host == 'localhost' || host == '127.0.0.1' || host == '::1') {
        return 'DIRECT';
      }
      return 'PROXY $proxyHostPort; DIRECT';
    };
    return client;
  }
}
