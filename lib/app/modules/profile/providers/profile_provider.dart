import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/navigation/app_navigator.dart';
import '../../../core/providers/app_services_providers.dart' as providers;
import '../../../data/models/user_model.dart';
import '../../../routes/app_routes.dart';
import '../../../services/user_service.dart';
import '../../../utils/dev_utils.dart';
import '../../../utils/logger.dart';
import '../../../utils/utils.dart';
import '../../main/providers/main_provider.dart';

class ProfileState {
  final UserModel? user;
  final bool isLoggedIn;
  final bool isLoading;

  const ProfileState({
    this.user,
    this.isLoggedIn = false,
    this.isLoading = false,
  });

  ProfileState copyWith({
    UserModel? user,
    bool clearUser = false,
    bool? isLoggedIn,
    bool? isLoading,
  }) {
    return ProfileState(
      user: clearUser ? null : (user ?? this.user),
      isLoggedIn: isLoggedIn ?? this.isLoggedIn,
      isLoading: isLoading ?? this.isLoading,
    );
  }
}

class ProfileNotifier extends Notifier<ProfileState> {
  UserService get _userService => ref.read(providers.userServiceProvider);

  @override
  ProfileState build() {
    Logger.d('ProfileNotifier initialized');
    final userService = _userService;

    void onUserServiceChanged() {
      final loggedIn = userService.isLoggedIn.value;
      final currentUser = userService.currentUser.value;
      final wasLoggedIn = state.isLoggedIn;
      state = state.copyWith(
        isLoggedIn: loggedIn,
        user: currentUser,
        clearUser: !loggedIn && currentUser == null,
      );
      if (loggedIn && !wasLoggedIn) {
        _loadUserInfo();
      }
    }

    userService.addListener(onUserServiceChanged);
    ref.onDispose(() {
      userService.removeListener(onUserServiceChanged);
    });

    final initialLoggedIn = userService.isLoggedIn.value;
    final initialUser = userService.currentUser.value;

    if (initialLoggedIn && initialUser == null) {
      Future.microtask(_loadUserInfo);
    }

    return ProfileState(
      isLoggedIn: initialLoggedIn,
      user: initialUser,
    );
  }

  Future<void> _loadUserInfo() async {
    try {
      state = state.copyWith(isLoading: true);
      await _userService.getUserInfo();
    } catch (e) {
      Logger.e('Load user info error: $e');
    } finally {
      state = state.copyWith(isLoading: false);
    }
  }

  void login() {
    AppNavigator.toNamed(Routes.LOGIN);
  }

  void logout() {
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
            onPressed: () => Navigator.of(dialogContext).pop(),
            style: TextButton.styleFrom(
              foregroundColor: Colors.grey[600],
            ),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              _performLogout();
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

  Future<void> _performLogout() async {
    try {
      state = state.copyWith(isLoading: true);
      await _userService.logout();
      Utils.showSnackbar('成功', '已退出登录');
    } catch (e) {
      Logger.e('Logout error: $e');
      Utils.showSnackbar('错误', '退出登录时出错: $e', isError: true);
    } finally {
      state = state.copyWith(isLoading: false);
    }
  }

  Future<void> refreshUserInfo() async {
    if (!state.isLoggedIn) return;

    try {
      state = state.copyWith(isLoading: true);
      await _userService.getUserInfo();
      Utils.showSnackbar('成功', '已刷新用户信息');
    } catch (e) {
      Logger.e('Refresh user info error: $e');
      Utils.showSnackbar('错误', '刷新用户信息时出错: $e', isError: true);
    } finally {
      state = state.copyWith(isLoading: false);
    }
  }

  void goToSettings() {
    try {
      AppNavigator.toNamed(Routes.SETTINGS);
    } catch (e) {
      Logger.e('Navigation error: $e');
      Utils.showSnackbar('错误', '导航到设置页面失败', isError: true);
    }
  }

  void goToHistory() {
    try {
      if (AppNavigator.currentRoute != Routes.MAIN) {
        AppNavigator.untilNamed(Routes.MAIN);
      }
      ref.read(mainProvider.notifier).openTransfers(tabIndex: 1);
    } catch (e) {
      Logger.e('Navigation error: $e');
      try {
        AppNavigator.toNamed(Routes.HISTORY);
      } catch (e2) {
        Logger.e('Secondary navigation error: $e2');
        Utils.showSnackbar('错误', '导航到历史记录页面失败', isError: true);
      }
    }
  }

  void goToTasks() {
    try {
      if (AppNavigator.currentRoute != Routes.MAIN) {
        AppNavigator.untilNamed(Routes.MAIN);
      }
      ref.read(mainProvider.notifier).openTransfers(tabIndex: 0);
    } catch (e) {
      Logger.e('Navigation error: $e');
      try {
        AppNavigator.toNamed(Routes.TASKS);
      } catch (e2) {
        Logger.e('Secondary navigation error: $e2');
        Utils.showSnackbar('错误', '导航到下载任务页面失败', isError: true);
      }
    }
  }

  void goToFavorites() {
    try {
      AppNavigator.toNamed(Routes.FAVORITES);
    } catch (e) {
      Logger.e('Navigation error: $e');
      Utils.showSnackbar('错误', '导航到收藏页面失败', isError: true);
    }
  }

  void goToConvert() {
    try {
      AppNavigator.toNamed(Routes.CONVERT);
    } catch (e) {
      Logger.e('Navigation error: $e');
      Utils.showSnackbar('错误', '导航到格式转换页面失败', isError: true);
    }
  }

  void goToCompress() {
    try {
      AppNavigator.toNamed(Routes.COMPRESS);
    } catch (e) {
      Logger.e('Navigation error: $e');
      Utils.showSnackbar('错误', '导航到视频压缩页面失败', isError: true);
    }
  }

  void goToMore() {
    try {
      AppNavigator.toNamed(Routes.MORE);
    } catch (e) {
      Logger.e('Navigation error: $e');
      Utils.showSnackbar('错误', '导航到更多页面失败', isError: true);
    }
  }

  void goToDeveloper() {
    try {
      AppNavigator.toNamed(Routes.DEVELOPER);
    } catch (e) {
      Logger.e('Navigation error: $e');
      Utils.showSnackbar('错误', '导航到开发者测试页面失败', isError: true);
    }
  }

  bool isDevModeEnabled() {
    return DevUtils.isDevMode;
  }

  String getRegistrationDate() {
    if (state.user == null || state.user!.createdAt == null) {
      return '未知';
    }
    final createdAt = state.user!.createdAt!;
    return '${createdAt.year}-${createdAt.month.toString().padLeft(2, '0')}-${createdAt.day.toString().padLeft(2, '0')}';
  }
}

final profileProvider =
    NotifierProvider.autoDispose<ProfileNotifier, ProfileState>(
  ProfileNotifier.new,
);
