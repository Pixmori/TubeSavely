import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:toastification/toastification.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/navigation/app_navigator.dart';
import '../core/platform/app_platform.dart';
import '../theme/app_color_tokens.dart';
import 'package:tubesavely/app/core/i18n/app_strings.dart';

class Utils {
  Utils._();

  /// 显示现代 Toast 通知（使用 toastification）
  static void showSnackbar(
    String title,
    String message, {
    bool isError = false,
    ToastificationType? type,
  }) {
    final navContext = AppNavigator.currentContext;
    final isDark = navContext != null
        ? Theme.of(navContext).brightness == Brightness.dark
        : false;
    final resolvedType = type ??
        (isError
            ? ToastificationType.error
            : (title == AppStrings.tr('tips') || title == '提示'
                ? ToastificationType.info
                : ToastificationType.success));

    if (AppPlatform.isMobile) {
      toastification.dismissAll(delayForAnimation: false);
      final displayText = message.isNotEmpty ? message : title;
      final accentColor = resolvedType == ToastificationType.error
          ? AppColorTokens.light.error
          : (resolvedType == ToastificationType.info
              ? AppColorTokens.light.info
              : AppColorTokens.light.success);
      final iconData = resolvedType == ToastificationType.error
          ? Icons.error_outline_rounded
          : (resolvedType == ToastificationType.info
              ? Icons.info_outline_rounded
              : Icons.check_circle_outline_rounded);

      toastification.showCustom(
        alignment: Alignment.bottomCenter,
        autoCloseDuration: const Duration(milliseconds: 1600),
        animationDuration: const Duration(milliseconds: 180),
        builder: (context, holder) {
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 72),
              child: Center(
                heightFactor: 1,
                child: Material(
                  color: Colors.transparent,
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 340),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: isDark
                          ? AppColorTokens.dark.panelElevated.withValues(alpha: 0.94)
                          : const Color(0xFF1F2329).withValues(alpha: 0.9),
                      borderRadius: BorderRadius.circular(24),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.18),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(iconData, size: 16, color: accentColor),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            displayText,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              height: 1.25,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      );
      return;
    }

    toastification.show(
      type: resolvedType,
      style: ToastificationStyle.flat,
      title: Text(
        title,
        style: const TextStyle(
          fontWeight: FontWeight.w600,
          fontSize: 14,
        ),
      ),
      description: message.isNotEmpty
          ? Text(
              message,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13),
            )
          : null,
      alignment: Alignment.topRight,
      autoCloseDuration: const Duration(milliseconds: 1800),
      animationDuration: const Duration(milliseconds: 200),
      borderRadius: BorderRadius.circular(12),
      backgroundColor: isDark
          ? AppColorTokens.dark.panelElevated
          : AppColorTokens.light.surface,
      foregroundColor: isDark
          ? AppColorTokens.dark.textPrimary
          : AppColorTokens.light.textPrimary,
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.08),
          blurRadius: 20,
          offset: const Offset(0, 8),
        ),
      ],
      showProgressBar: true,
      pauseOnHover: true,
      dragToClose: true,
      closeButton: const ToastCloseButton(
        showType: CloseButtonShowType.onHover,
      ),
    );
  }

  /// 显示加载对话框
  static void showLoading({String? message}) {
    AppNavigator.showLoading(message: message);
  }

  /// 隐藏加载对话框
  static void hideLoading() {
    AppNavigator.hideLoading();
  }

  /// 打开URL
  static Future<bool> launchURL(String url) async {
    final Uri uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      return await launchUrl(uri);
    } else {
      return false;
    }
  }

  /// 格式化文件大小
  static String formatFileSize(int bytes) {
    if (bytes < 1024) {
      return '$bytes B';
    } else if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(2)} KB';
    } else if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
    } else {
      return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
    }
  }

  /// 格式化时间
  static String formatDuration(Duration duration) {
    String twoDigits(int n) => n.toString().padLeft(2, '0');
    String twoDigitMinutes = twoDigits(duration.inMinutes.remainder(60));
    String twoDigitSeconds = twoDigits(duration.inSeconds.remainder(60));
    if (duration.inHours > 0) {
      return '${twoDigits(duration.inHours)}:$twoDigitMinutes:$twoDigitSeconds';
    } else {
      return '$twoDigitMinutes:$twoDigitSeconds';
    }
  }

  /// 检查URL是否有效
  static bool isValidUrl(String url) {
    final RegExp urlRegExp = RegExp(
      r'^(http|https)://',
      caseSensitive: false,
    );
    return urlRegExp.hasMatch(url);
  }

  /// 从URL中提取视频ID
  static String? extractVideoId(String url, String platform) {
    switch (platform.toLowerCase()) {
      case 'youtube':
        // YouTube URL格式: https://www.youtube.com/watch?v=VIDEO_ID 或 https://youtu.be/VIDEO_ID
        final RegExp regExp1 = RegExp(r'youtube\.com/watch\?v=([^&]+)');
        final RegExp regExp2 = RegExp(r'youtu\.be/([^?&]+)');

        final match1 = regExp1.firstMatch(url);
        if (match1 != null && match1.groupCount >= 1) {
          return match1.group(1);
        }

        final match2 = regExp2.firstMatch(url);
        if (match2 != null && match2.groupCount >= 1) {
          return match2.group(1);
        }

        return null;

      case 'bilibili':
        // Bilibili URL格式: https://www.bilibili.com/video/BV1xx411c7mD
        final RegExp regExp = RegExp(r'bilibili\.com/video/([^/?&]+)');
        final match = regExp.firstMatch(url);
        if (match != null && match.groupCount >= 1) {
          return match.group(1);
        }
        return null;

      case 'tiktok':
        // TikTok URL格式: https://www.tiktok.com/@username/video/1234567890123456789
        final RegExp regExp = RegExp(r'tiktok\.com/.*?/video/(\d+)');
        final match = regExp.firstMatch(url);
        if (match != null && match.groupCount >= 1) {
          return match.group(1);
        }
        return null;

      case 'instagram':
        // Instagram URL格式: https://www.instagram.com/p/CODE/ 或 https://www.instagram.com/reel/CODE/
        final RegExp regExp1 = RegExp(r'instagram\.com/p/([^/?&]+)');
        final RegExp regExp2 = RegExp(r'instagram\.com/reel/([^/?&]+)');

        final match1 = regExp1.firstMatch(url);
        if (match1 != null && match1.groupCount >= 1) {
          return match1.group(1);
        }

        final match2 = regExp2.firstMatch(url);
        if (match2 != null && match2.groupCount >= 1) {
          return match2.group(1);
        }

        return null;

      default:
        return null;
    }
  }

  /// 检测URL所属平台
  static String? detectPlatform(String url) {
    if (url.contains('youtube.com') || url.contains('youtu.be')) {
      return 'youtube';
    } else if (url.contains('bilibili.com')) {
      return 'bilibili';
    } else if (url.contains('tiktok.com') || url.contains('douyin.com')) {
      return 'tiktok';
    } else if (url.contains('instagram.com')) {
      return 'instagram';
    } else {
      return null;
    }
  }

  /// 格式化日期时间
  ///
  /// [dateTime] 日期时间
  /// [format] 格式，默认为 'yyyy-MM-dd HH:mm:ss'
  static String formatDateTime(DateTime dateTime,
      {String format = 'yyyy-MM-dd HH:mm:ss'}) {
    return DateFormat(format).format(dateTime);
  }

  /// 分享文本
  ///
  /// [text] 要分享的文本
  static Future<void> shareText(String text) async {
    // 使用剪贴板代替分享功能
    await Clipboard.setData(ClipboardData(text: text));
    showSnackbar(AppStrings.tr('copied'), AppStrings.tr('copied_to_clipboard'));
  }
}
