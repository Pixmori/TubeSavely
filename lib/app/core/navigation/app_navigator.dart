import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// 全局根导航 Key，在 GetX 与 GoRouter 共存及纯 GoRouter 阶段统一用于无 context 弹窗与路由操作。
final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>();

/// 统一导航与无 context 弹窗封装。
class AppNavigator {
  AppNavigator._();

  static bool _isLoadingDialogOpen = false;
  static BuildContext? get currentContext => rootNavigatorKey.currentContext;
  static NavigatorState? get navigator => rootNavigatorKey.currentState;

  static bool get isLoadingDialogOpen => _isLoadingDialogOpen;

  /// 弹出对话框（支持无 BuildContext 调用）。
  static Future<T?> showAppDialog<T>({
    required WidgetBuilder builder,
    bool barrierDismissible = true,
    Color? barrierColor,
    bool useRootNavigator = true,
  }) {
    final context = currentContext;
    if (context == null) return Future.value(null);
    return showDialog<T>(
      context: context,
      barrierDismissible: barrierDismissible,
      barrierColor: barrierColor,
      useRootNavigator: useRootNavigator,
      builder: builder,
    );
  }

  /// 弹出底部表单（支持无 BuildContext 调用）。
  static Future<T?> showAppBottomSheet<T>({
    required WidgetBuilder builder,
    bool isScrollControlled = false,
    bool isDismissible = true,
    bool enableDrag = true,
    Color? backgroundColor,
    ShapeBorder? shape,
    bool useRootNavigator = true,
  }) {
    final context = currentContext;
    if (context == null) return Future.value(null);
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: isScrollControlled,
      isDismissible: isDismissible,
      enableDrag: enableDrag,
      backgroundColor: backgroundColor,
      shape: shape,
      useRootNavigator: useRootNavigator,
      builder: builder,
    );
  }

  /// 显示全局 Loading 遮罩，独立维护状态标记，避免误关业务弹窗。
  static void showLoading({String? message}) {
    if (_isLoadingDialogOpen) return;
    final context = currentContext;
    if (context == null) return;
    _isLoadingDialogOpen = true;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      useRootNavigator: true,
      builder: (_) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        child: Center(
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CircularProgressIndicator(),
                if (message != null && message.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(message),
                ],
              ],
            ),
          ),
        ),
      ),
    ).whenComplete(() {
      _isLoadingDialogOpen = false;
    });
  }

  /// 关闭全局 Loading 遮罩。
  static void hideLoading() {
    if (!_isLoadingDialogOpen) return;
    _isLoadingDialogOpen = false;
    final nav = navigator;
    if (nav != null && nav.canPop()) {
      nav.pop();
    }
  }

  /// 压栈跳转到命名路由（过渡期代理 GetX，Phase 6 收尾时统一切换为 GoRouter）。
  static Future<T?>? toNamed<T>(String route, {Object? arguments}) {
    return Get.toNamed<T>(route, arguments: arguments);
  }

  /// 清栈跳转到命名路由。
  static Future<T?>? offAllNamed<T>(String route, {Object? arguments}) {
    return Get.offAllNamed<T>(route, arguments: arguments);
  }

  /// 回退到指定命名路由。
  static void untilNamed(String route) {
    Get.until((r) => r.settings.name == route);
  }

  /// 当前路由名。
  static String get currentRoute => Get.currentRoute;

  /// 关闭当前栈顶路由/弹窗。
  static void pop<T extends Object?>([T? result]) {
    final nav = navigator;
    if (nav != null && nav.canPop()) {
      nav.pop<T>(result);
    }
  }
}
