import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/app_strings.dart';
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
        title: Text(
          AppStrings.tr('profile_logout_confirm_title'),
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        content: Text(
          AppStrings.tr('profile_logout_confirm_msg'),
          style: const TextStyle(fontSize: 14),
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
            child: Text(AppStrings.tr('cancel')),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              _performLogout();
            },
            style: TextButton.styleFrom(
              foregroundColor: Colors.red,
            ),
            child: Text(AppStrings.tr('profile_logout_confirm_btn')),
          ),
        ],
      ),
    );
  }

  Future<void> _performLogout() async {
    try {
      state = state.copyWith(isLoading: true);
      await _userService.logout();
      Utils.showSnackbar(AppStrings.tr('success'), AppStrings.tr('logout_success'));
    } catch (e) {
      Logger.e('Logout error: $e');
      Utils.showSnackbar(AppStrings.tr('error'), AppStrings.tr('profile_logout_error', params: {'error': '$e'}), isError: true);
    } finally {
      state = state.copyWith(isLoading: false);
    }
  }

  Future<void> refreshUserInfo() async {
    if (!state.isLoggedIn) return;

    try {
      state = state.copyWith(isLoading: true);
      await _userService.getUserInfo();
      Utils.showSnackbar(AppStrings.tr('success'), AppStrings.tr('profile_refreshed'));
    } catch (e) {
      Logger.e('Refresh user info error: $e');
      Utils.showSnackbar(AppStrings.tr('error'), AppStrings.tr('profile_refresh_error', params: {'error': '$e'}), isError: true);
    } finally {
      state = state.copyWith(isLoading: false);
    }
  }

  void goToSettings() {
    try {
      AppNavigator.toNamed(Routes.SETTINGS);
    } catch (e) {
      Logger.e('Navigation error: $e');
      Utils.showSnackbar(AppStrings.tr('error'), AppStrings.tr('nav_failed_settings'), isError: true);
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
        Utils.showSnackbar(AppStrings.tr('error'), AppStrings.tr('nav_failed_history'), isError: true);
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
        Utils.showSnackbar(AppStrings.tr('error'), AppStrings.tr('nav_failed_tasks'), isError: true);
      }
    }
  }

  void goToFavorites() {
    try {
      AppNavigator.toNamed(Routes.FAVORITES);
    } catch (e) {
      Logger.e('Navigation error: $e');
      Utils.showSnackbar(AppStrings.tr('error'), AppStrings.tr('nav_failed_favorites'), isError: true);
    }
  }

  void goToConvert() {
    try {
      AppNavigator.toNamed(Routes.CONVERT);
    } catch (e) {
      Logger.e('Navigation error: $e');
      Utils.showSnackbar(AppStrings.tr('error'), AppStrings.tr('nav_failed_convert'), isError: true);
    }
  }

  void goToCompress() {
    try {
      AppNavigator.toNamed(Routes.COMPRESS);
    } catch (e) {
      Logger.e('Navigation error: $e');
      Utils.showSnackbar(AppStrings.tr('error'), AppStrings.tr('nav_failed_compress'), isError: true);
    }
  }

  void goToMore() {
    try {
      AppNavigator.toNamed(Routes.MORE);
    } catch (e) {
      Logger.e('Navigation error: $e');
      Utils.showSnackbar(AppStrings.tr('error'), AppStrings.tr('nav_failed_more'), isError: true);
    }
  }

  void goToDeveloper() {
    try {
      AppNavigator.toNamed(Routes.DEVELOPER);
    } catch (e) {
      Logger.e('Navigation error: $e');
      Utils.showSnackbar(AppStrings.tr('error'), AppStrings.tr('nav_failed_dev'), isError: true);
    }
  }

  bool isDevModeEnabled() {
    return DevUtils.isDevMode;
  }

  String getRegistrationDate() {
    if (state.user == null || state.user!.createdAt == null) {
      return AppStrings.tr('unknown');
    }
    final createdAt = state.user!.createdAt!;
    return '${createdAt.year}-${createdAt.month.toString().padLeft(2, '0')}-${createdAt.day.toString().padLeft(2, '0')}';
  }
}

final profileProvider =
    NotifierProvider.autoDispose<ProfileNotifier, ProfileState>(
  ProfileNotifier.new,
);
