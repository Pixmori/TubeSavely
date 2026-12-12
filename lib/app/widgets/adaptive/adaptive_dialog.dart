import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import '../../core/i18n/app_strings.dart';
import '../../utils/platform_util.dart';

const String _adaptiveDefaultSentinel = '__tubesavely_default__';

/// 自适应弹框 - 根据平台自动选择 Material 或 Cupertino 风格
class AdaptiveDialog extends StatelessWidget {
  final String title;
  final String message;
  final String? confirmButtonText;
  final String? cancelButtonText;
  final VoidCallback? onConfirm;
  final VoidCallback? onCancel;
  final bool isDangerousAction;
  final Widget? content;

  const AdaptiveDialog({
    Key? key,
    required this.title,
    required this.message,
    this.confirmButtonText = _adaptiveDefaultSentinel,
    this.cancelButtonText = _adaptiveDefaultSentinel,
    this.onConfirm,
    this.onCancel,
    this.isDangerousAction = false,
    this.content,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    if (PlatformUtil.isIOS) {
      return _buildCupertinoDialog(context);
    } else {
      return _buildMaterialDialog(context);
    }
  }

  /// 构建 Cupertino 风格弹框 (iOS)
  Widget _buildCupertinoDialog(BuildContext context) {
    final resolvedCancel = cancelButtonText == _adaptiveDefaultSentinel
        ? AppStrings.tr('cancel')
        : cancelButtonText;
    final resolvedConfirm = confirmButtonText == _adaptiveDefaultSentinel
        ? AppStrings.tr('confirm')
        : confirmButtonText;
    return CupertinoAlertDialog(
      title: Text(title),
      content: content ?? Text(message),
      actions: [
        if (resolvedCancel != null)
          CupertinoDialogAction(
            onPressed: () {
              Navigator.of(context).pop();
              onCancel?.call();
            },
            child: Text(resolvedCancel),
          ),
        if (resolvedConfirm != null)
          CupertinoDialogAction(
            isDefaultAction: !isDangerousAction,
            isDestructiveAction: isDangerousAction,
            onPressed: () {
              Navigator.of(context).pop();
              onConfirm?.call();
            },
            child: Text(resolvedConfirm),
          ),
      ],
    );
  }

  /// 构建 Material 风格弹框 (Android)
  Widget _buildMaterialDialog(BuildContext context) {
    final resolvedCancel = cancelButtonText == _adaptiveDefaultSentinel
        ? AppStrings.tr('cancel')
        : cancelButtonText;
    final resolvedConfirm = confirmButtonText == _adaptiveDefaultSentinel
        ? AppStrings.tr('confirm')
        : confirmButtonText;
    return AlertDialog(
      title: Text(title),
      content: content ?? Text(message),
      actions: [
        if (resolvedCancel != null)
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              onCancel?.call();
            },
            child: Text(resolvedCancel),
          ),
        if (resolvedConfirm != null)
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              onConfirm?.call();
            },
            child: Text(
              resolvedConfirm,
              style: TextStyle(
                color: isDangerousAction ? Colors.red : Colors.blue,
              ),
            ),
          ),
      ],
    );
  }
}

/// 显示自适应弹框的工具方法
Future<bool?> showAdaptiveDialog({
  required BuildContext context,
  required String title,
  required String message,
  String? confirmButtonText = _adaptiveDefaultSentinel,
  String? cancelButtonText = _adaptiveDefaultSentinel,
  bool isDangerousAction = false,
  Widget? content,
}) {
  return showDialog<bool?>(
    context: context,
    builder: (context) => AdaptiveDialog(
      title: title,
      message: message,
      confirmButtonText: confirmButtonText,
      cancelButtonText: cancelButtonText,
      isDangerousAction: isDangerousAction,
      content: content,
      onConfirm: () => Navigator.of(context).pop(true),
      onCancel: () => Navigator.of(context).pop(false),
    ),
  );
}
