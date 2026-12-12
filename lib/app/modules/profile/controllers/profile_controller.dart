import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../../core/providers/app_provider_container.dart';
import '../../../core/navigation/app_navigator.dart';
import '../../../data/models/user_model.dart';
import '../../../routes/app_pages.dart';
import '../../../services/user_service.dart';
import '../../../utils/dev_utils.dart';
import '../../../utils/logger.dart';
import '../../../utils/utils.dart';
import '../../main/providers/main_provider.dart';

/// 用户信息页面控制器
class ProfileController extends GetxController {
  final UserService _userService = Get.find<UserService>();

  // 当前用户
  final Rx<UserModel?> user = Rx<UserModel?>(null);

  // 是否已登录
  final RxBool isLoggedIn = false.obs;

  // 是否正在加载
  final RxBool isLoading = false.obs;

  @override
  void onInit() {
    super.onInit();
    Logger.d('ProfileController initialized');

    // 监听登录状态
    ever(_userService.isLoggedIn, (isLoggedIn) {
      this.isLoggedIn.value = isLoggedIn;
      if (isLoggedIn) {
        _loadUserInfo();
      } else {
        user.value = null;
      }
    });

    // 监听用户信息
    ever(_userService.currentUser, (user) {
      this.user.value = user;
    });

    // 初始化
    isLoggedIn.value = _userService.isLoggedIn.value;
    user.value = _userService.currentUser.value;

    // 如果已登录但没有用户信息，则加载用户信息
    if (isLoggedIn.value && user.value == null) {
      _loadUserInfo();
    }
  }

  /// 加载用户信息
  Future<void> _loadUserInfo() async {
    try {
      isLoading.value = true;
      await _userService.getUserInfo();
    } catch (e) {
      Logger.e('Load user info error: $e');
    } finally {
      isLoading.value = false;
    }
  }

  /// 登录
  void login() {
    Get.toNamed(Routes.LOGIN);
  }

  /// 退出登录
  void logout() {
    // 显示确认对话框
    AppNavigator.showAppDialog<void>(
      builder: (dialogContext) => AlertDialog(
        title: const Text(
          '确认退出',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        content: const Text(
          '您确定要退出登录吗？退出后需要重新登录才能解析和下载视频。',
          style: TextStyle(fontSize: 14),
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(), // 关闭对话框
            style: TextButton.styleFrom(
              foregroundColor: Colors.grey[600],
            ),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(dialogContext).pop(); // 关闭对话框
              _performLogout(); // 执行退出登录
            },
            style: TextButton.styleFrom(
              foregroundColor: Colors.red,
            ),
            child: const Text('确定退出'),
          ),
        ],
      ),
    );
  }

  /// 执行退出登录
  Future<void> _performLogout() async {
    try {
      isLoading.value = true;
      await _userService.logout();
      Utils.showSnackbar('成功', '已退出登录');
    } catch (e) {
      Logger.e('Logout error: $e');
      Utils.showSnackbar('错误', '退出登录时出错: $e', isError: true);
    } finally {
      isLoading.value = false;
    }
  }

  /// 刷新用户信息
  Future<void> refreshUserInfo() async {
    if (!isLoggedIn.value) return;

    try {
      isLoading.value = true;
      await _userService.getUserInfo();
      Utils.showSnackbar('成功', '已刷新用户信息');
    } catch (e) {
      Logger.e('Refresh user info error: $e');
      Utils.showSnackbar('错误', '刷新用户信息时出错: $e', isError: true);
    } finally {
      isLoading.value = false;
    }
  }

  /// 跳转到设置页面
  void goToSettings() {
    try {
      // 使用Routes类中定义的路由常量
      Get.toNamed(Routes.SETTINGS);
    } catch (e) {
      Logger.e('Navigation error: $e');
      Utils.showSnackbar('错误', '导航到设置页面失败', isError: true);
    }
  }

  /// 跳转到历史记录页面
  void goToHistory() {
    try {
      // 先尝试返回到主页面
      if (Get.currentRoute != Routes.MAIN) {
        Get.until((route) => route.settings.name == Routes.MAIN);
      }

      // 切换到传输中心 -> 已完成历史标签页
      appProviderContainer.read(mainProvider.notifier).openTransfers(tabIndex: 1);
    } catch (e) {
      Logger.e('Navigation error: $e');
      try {
        Get.toNamed(Routes.HISTORY);
      } catch (e2) {
        Logger.e('Secondary navigation error: $e2');
        Utils.showSnackbar('错误', '导航到历史记录页面失败', isError: true);
      }
    }
  }

  /// 跳转到下载任务页面
  void goToTasks() {
    try {
      // 先尝试返回到主页面
      if (Get.currentRoute != Routes.MAIN) {
        Get.until((route) => route.settings.name == Routes.MAIN);
      }

      // 切换到传输中心 -> 进行中任务标签页
      appProviderContainer.read(mainProvider.notifier).openTransfers(tabIndex: 0);
    } catch (e) {
      Logger.e('Navigation error: $e');
      try {
        Get.toNamed(Routes.TASKS);
      } catch (e2) {
        Logger.e('Secondary navigation error: $e2');
        Utils.showSnackbar('错误', '导航到下载任务页面失败', isError: true);
      }
    }
  }

  /// 跳转到我的收藏页面
  void goToFavorites() {
    try {
      Get.toNamed(Routes.FAVORITES);
    } catch (e) {
      Logger.e('Navigation error: $e');
      Utils.showSnackbar('错误', '导航到收藏页面失败', isError: true);
    }
  }

  /// 跳转到格式转换页面
  void goToConvert() {
    try {
      Get.toNamed(Routes.CONVERT);
    } catch (e) {
      Logger.e('Navigation error: $e');
      Utils.showSnackbar('错误', '导航到格式转换页面失败', isError: true);
    }
  }

  /// 跳转到视频压缩页面
  void goToCompress() {
    try {
      Get.toNamed(Routes.COMPRESS);
    } catch (e) {
      Logger.e('Navigation error: $e');
      Utils.showSnackbar('错误', '导航到视频压缩页面失败', isError: true);
    }
  }

  /// 跳转到更多页面
  void goToMore() {
    try {
      Get.toNamed(Routes.MORE);
    } catch (e) {
      Logger.e('Navigation error: $e');
      Utils.showSnackbar('错误', '导航到更多页面失败', isError: true);
    }
  }

  /// 跳转到开发者测试页面
  void goToDeveloper() {
    try {
      Get.toNamed(Routes.DEVELOPER);
    } catch (e) {
      Logger.e('Navigation error: $e');
      Utils.showSnackbar('错误', '导航到开发者测试页面失败', isError: true);
    }
  }

  /// 是否显示开发者选项
  bool isDevModeEnabled() {
    return DevUtils.isDevMode;
  }

  /// 获取注册时间
  String getRegistrationDate() {
    if (user.value == null || user.value!.createdAt == null) {
      return '未知';
    }

    final createdAt = user.value!.createdAt!;
    return '${createdAt.year}-${createdAt.month.toString().padLeft(2, '0')}-${createdAt.day.toString().padLeft(2, '0')}';
  }
}
