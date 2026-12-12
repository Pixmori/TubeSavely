import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../utils/constants.dart';

/// 统一用户头像组件：
/// 1. 优先渲染后端返回的头像（支持 SVG 与位图格式）；
/// 2. 未设置头像时按用户名/邮箱调用 DiceBear 个性插画接口生成；
/// 3. 加载中或离线失败时回退为基于用户名的柔和配色首字母头像。
class UserAvatar extends StatelessWidget {
  const UserAvatar({
    super.key,
    this.avatarUrl,
    this.username,
    this.email,
    this.size = 36,
    this.isLoggedIn = true,
    this.loggedOutIcon = Icons.account_circle_outlined,
    this.loggedOutColor,
  });

  final String? avatarUrl;
  final String? username;
  final String? email;
  final double size;
  final bool isLoggedIn;
  final IconData loggedOutIcon;
  final Color? loggedOutColor;

  static const List<Color> _fallbackPalette = [
    Color(0xFFF32B2B),
    Color(0xFF0EA5E9),
    Color(0xFF10B981),
    Color(0xFF8B5CF6),
    Color(0xFFF59E0B),
    Color(0xFFEC4899),
    Color(0xFF14B8A6),
    Color(0xFF6366F1),
  ];

  String? get _seed {
    final name = username?.trim();
    if (name != null && name.isNotEmpty) return name;
    final mail = email?.trim();
    if (mail != null && mail.isNotEmpty) return mail;
    return null;
  }

  String? get _resolvedUrl {
    final raw = avatarUrl?.trim();
    if (raw != null && raw.isNotEmpty) {
      if (raw.startsWith('http://') || raw.startsWith('https://')) {
        return raw;
      }
      if (raw.startsWith('/')) {
        final base = Constants.API_BASE_URL.replaceAll(RegExp(r'/+$'), '');
        return '$base$raw';
      }
    }
    final seed = _seed;
    if (seed == null) return null;
    final encoded = Uri.encodeComponent(seed);
    return 'https://api.dicebear.com/7.x/avataaars/png?seed=$encoded&size=128';
  }

  bool _isSvgUrl(String url) {
    final lower = url.toLowerCase();
    final path = Uri.tryParse(lower)?.path ?? lower;
    return path.endsWith('.svg') || path.contains('/svg');
  }

  @override
  Widget build(BuildContext context) {
    if (!isLoggedIn) {
      return SizedBox(
        width: size,
        height: size,
        child: Center(
          child: Icon(
            loggedOutIcon,
            size: size,
            color: loggedOutColor ??
                Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.55),
          ),
        ),
      );
    }

    final url = _resolvedUrl;
    final fallback = _buildFallback(context);

    if (url == null) return fallback;

    return ClipOval(
      child: SizedBox(
        width: size,
        height: size,
        child: _isSvgUrl(url)
            ? SvgPicture.network(
                url,
                width: size,
                height: size,
                fit: BoxFit.cover,
                placeholderBuilder: (_) => fallback,
                errorBuilder: (_, __, ___) => fallback,
              )
            : CachedNetworkImage(
                imageUrl: url,
                width: size,
                height: size,
                fit: BoxFit.cover,
                placeholder: (_, __) => fallback,
                errorWidget: (_, __, ___) => fallback,
              ),
      ),
    );
  }

  Widget _buildFallback(BuildContext context) {
    final seed = _seed;
    if (seed == null) {
      final color = Theme.of(context).primaryColor;
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          shape: BoxShape.circle,
        ),
        child: Icon(Icons.person_rounded, size: size * 0.56, color: color),
      );
    }

    final bg = _fallbackPalette[seed.hashCode.abs() % _fallbackPalette.length];
    final initial = seed.characters.first.toUpperCase();

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: bg,
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: Text(
        initial,
        style: TextStyle(
          color: Colors.white,
          fontSize: size * 0.44,
          fontWeight: FontWeight.w700,
          height: 1,
        ),
      ),
    );
  }
}
