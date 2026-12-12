import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/navigation/app_navigator.dart';
import '../../../core/providers/app_services_providers.dart' as providers;
import '../../../data/models/user_model.dart';
import '../../../data/providers/api_provider.dart';
import '../../../data/providers/app_http_response.dart';
import '../../../routes/app_routes.dart';
import '../../../services/user_service.dart';
import '../../../utils/logger.dart';
import '../../../utils/utils.dart';

class DeveloperState {
  final String apiResponse;
  final bool isApiLoading;
  final String selectedMethod;
  final bool isLoginLoading;
  final int mockUserLevel;
  final int mockUserCredits;
  final DateTime? mockMembershipExpiry;
  final bool isPremiumUser;
  final bool isProUser;
  final UserModel? currentUser;
  final bool isLoggedIn;

  const DeveloperState({
    this.apiResponse = '',
    this.isApiLoading = false,
    this.selectedMethod = 'GET',
    this.isLoginLoading = false,
    this.mockUserLevel = 0,
    this.mockUserCredits = 100,
    this.mockMembershipExpiry,
    this.isPremiumUser = false,
    this.isProUser = false,
    this.currentUser,
    this.isLoggedIn = false,
  });

  DeveloperState copyWith({
    String? apiResponse,
    bool? isApiLoading,
    String? selectedMethod,
    bool? isLoginLoading,
    int? mockUserLevel,
    int? mockUserCredits,
    DateTime? mockMembershipExpiry,
    bool? isPremiumUser,
    bool? isProUser,
    UserModel? currentUser,
    bool clearCurrentUser = false,
    bool? isLoggedIn,
  }) {
    return DeveloperState(
      apiResponse: apiResponse ?? this.apiResponse,
      isApiLoading: isApiLoading ?? this.isApiLoading,
      selectedMethod: selectedMethod ?? this.selectedMethod,
      isLoginLoading: isLoginLoading ?? this.isLoginLoading,
      mockUserLevel: mockUserLevel ?? this.mockUserLevel,
      mockUserCredits: mockUserCredits ?? this.mockUserCredits,
      mockMembershipExpiry: mockMembershipExpiry ?? this.mockMembershipExpiry,
      isPremiumUser: isPremiumUser ?? this.isPremiumUser,
      isProUser: isProUser ?? this.isProUser,
      currentUser: clearCurrentUser ? null : (currentUser ?? this.currentUser),
      isLoggedIn: isLoggedIn ?? this.isLoggedIn,
    );
  }
}

/// 开发者测试页面 Notifier
class DeveloperNotifier extends Notifier<DeveloperState> {
  UserService get _userService => ref.read(providers.userServiceProvider);
  ApiProvider get _apiProvider => ref.read(providers.apiProvider);

  late final TextEditingController apiUrlController;
  late final TextEditingController apiParamsController;
  late final TextEditingController emailController;
  late final TextEditingController passwordController;
  late final TextEditingController mockNameController;
  late final TextEditingController mockEmailController;
  late final TextEditingController mockIdController;

  final List<String> httpMethods = const ['GET', 'POST', 'PUT', 'DELETE'];

  @override
  DeveloperState build() {
    Logger.d('DeveloperNotifier initialized');
    apiUrlController = TextEditingController(text: '/parse');
    apiParamsController = TextEditingController(
      text: '{"url": "https://www.youtube.com/watch?v=dQw4w9WgXcQ"}',
    );
    emailController = TextEditingController();
    passwordController = TextEditingController();
    mockNameController = TextEditingController(text: 'Test User');
    mockEmailController = TextEditingController(text: 'test@example.com');
    mockIdController = TextEditingController(text: 'test123');

    final userService = _userService;

    void onUserServiceChanged() {
      final wasLoggedIn = state.isLoggedIn;
      final loggedIn = userService.isLoggedIn.value;
      final user = userService.currentUser.value;
      state = state.copyWith(
        isLoggedIn: loggedIn,
        currentUser: user,
        clearCurrentUser: user == null,
        isPremiumUser: user?.isPremium ?? state.isPremiumUser,
        isProUser: user?.isPro ?? state.isProUser,
      );
      if (loggedIn && !wasLoggedIn) {
        _loadUserInfo();
      }
    }

    userService.addListener(onUserServiceChanged);
    ref.onDispose(() {
      userService.removeListener(onUserServiceChanged);
      apiUrlController.dispose();
      apiParamsController.dispose();
      emailController.dispose();
      passwordController.dispose();
      mockNameController.dispose();
      mockEmailController.dispose();
      mockIdController.dispose();
    });

    final initialUser = userService.currentUser.value;
    return DeveloperState(
      mockUserLevel: 0,
      mockUserCredits: 100,
      mockMembershipExpiry: DateTime.now().add(const Duration(days: 30)),
      isLoggedIn: userService.isLoggedIn.value,
      currentUser: initialUser,
      isPremiumUser: initialUser?.isPremium ?? false,
      isProUser: initialUser?.isPro ?? false,
    );
  }

  void setSelectedMethod(String method) {
    state = state.copyWith(selectedMethod: method);
  }

  void setMockUserLevel(int level) {
    state = state.copyWith(mockUserLevel: level);
  }

  void setMockUserCredits(int credits) {
    state = state.copyWith(mockUserCredits: credits);
  }

  Future<void> _loadUserInfo() async {
    try {
      await _userService.getUserInfo();
    } catch (e) {
      Logger.e('Load user info error: $e');
    }
  }

  Future<void> sendApiRequest() async {
    try {
      state = state.copyWith(isApiLoading: true, apiResponse: '');

      final url = apiUrlController.text.trim();
      if (url.isEmpty) {
        Utils.showSnackbar('错误', 'API路径不能为空', isError: true);
        return;
      }

      Map<String, dynamic>? params;
      if (apiParamsController.text.isNotEmpty) {
        try {
          params = json.decode(apiParamsController.text);
        } catch (e) {
          Utils.showSnackbar('错误', '参数格式错误: $e', isError: true);
          return;
        }
      }

      AppHttpResponse<dynamic> response;
      switch (state.selectedMethod) {
        case 'GET':
          response = await _apiProvider.get(url, query: params);
          break;
        case 'POST':
          response = await _apiProvider.post(url, params);
          break;
        case 'PUT':
          response = await _apiProvider.put(url, params);
          break;
        case 'DELETE':
          response = await _apiProvider.delete(url, query: params);
          break;
        default:
          response = await _apiProvider.get(url, query: params);
      }

      state = state.copyWith(apiResponse: _formatResponse(response));
    } catch (e) {
      Logger.e('API request error: $e');
      state = state.copyWith(apiResponse: 'Error: $e');
    } finally {
      state = state.copyWith(isApiLoading: false);
    }
  }

  String _formatResponse(AppHttpResponse<dynamic> response) {
    try {
      final buffer = StringBuffer();
      buffer.writeln('Status: ${response.statusCode} ${response.statusText}');
      buffer.writeln('Headers: ${response.headers}');
      buffer.writeln('Body:');

      if (response.body != null) {
        if (response.body is Map || response.body is List) {
          const encoder = JsonEncoder.withIndent('  ');
          buffer.writeln(encoder.convert(response.body));
        } else {
          buffer.writeln(response.body.toString());
        }
      } else {
        buffer.writeln('null');
      }

      return buffer.toString();
    } catch (e) {
      return 'Error formatting response: $e\nRaw response: ${response.body}';
    }
  }

  Future<void> apiLogin() async {
    try {
      state = state.copyWith(isLoginLoading: true);

      final email = emailController.text.trim();
      final password = passwordController.text;

      if (email.isEmpty || password.isEmpty) {
        Utils.showSnackbar('错误', '邮箱和密码不能为空', isError: true);
        return;
      }

      final result = await _userService.login(email, password);

      if (result['success'] == true) {
        Utils.showSnackbar('成功', 'API登录成功');
      } else {
        Utils.showSnackbar(
          '错误',
          result['message'] ?? 'API登录失败，请检查邮箱和密码',
          isError: true,
        );
      }
    } catch (e) {
      Logger.e('API login error: $e');
      Utils.showSnackbar('错误', 'API登录时出错: $e', isError: true);
    } finally {
      state = state.copyWith(isLoginLoading: false);
    }
  }

  Future<void> apiRegister() async {
    try {
      state = state.copyWith(isLoginLoading: true);

      final email = emailController.text.trim();
      final password = passwordController.text;
      final name = mockNameController.text.trim();

      if (email.isEmpty || password.isEmpty || name.isEmpty) {
        Utils.showSnackbar('错误', '邮箱、密码和用户名不能为空', isError: true);
        return;
      }

      final result = await _userService.register(email, password, name);

      if (result['success'] == true) {
        Utils.showSnackbar('成功', 'API注册成功');
      } else {
        Utils.showSnackbar(
          '错误',
          result['message'] ?? 'API注册失败，请检查输入信息',
          isError: true,
        );
      }
    } catch (e) {
      Logger.e('API register error: $e');
      Utils.showSnackbar('错误', 'API注册时出错: $e', isError: true);
    } finally {
      state = state.copyWith(isLoginLoading: false);
    }
  }

  Future<void> apiResetPassword() async {
    try {
      state = state.copyWith(isLoginLoading: true);

      final email = emailController.text.trim();

      if (email.isEmpty) {
        Utils.showSnackbar('错误', '邮箱不能为空', isError: true);
        return;
      }

      final result = await _userService.sendResetPasswordEmail(email);

      if (result['success'] == true) {
        Utils.showSnackbar('成功', 'API重置密码邮件已发送');
      } else {
        Utils.showSnackbar(
          '错误',
          result['message'] ?? 'API重置密码邮件发送失败',
          isError: true,
        );
      }
    } catch (e) {
      Logger.e('API reset password error: $e');
      Utils.showSnackbar('错误', 'API重置密码时出错: $e', isError: true);
    } finally {
      state = state.copyWith(isLoginLoading: false);
    }
  }

  Future<void> apiGetUserInfo() async {
    try {
      state = state.copyWith(isLoginLoading: true);

      final user = await _userService.getUserInfo();

      if (user != null) {
        Utils.showSnackbar('成功', 'API获取用户信息成功');
        state = state.copyWith(apiResponse: json.encode(user.toJson()));
      } else {
        Utils.showSnackbar('错误', 'API获取用户信息失败', isError: true);
      }
    } catch (e) {
      Logger.e('API get user info error: $e');
      Utils.showSnackbar('错误', 'API获取用户信息时出错: $e', isError: true);
    } finally {
      state = state.copyWith(isLoginLoading: false);
    }
  }

  void mockLogin() {
    try {
      final user = UserModel(
        id: int.tryParse(mockIdController.text.trim()),
        userId: 'user_${DateTime.now().millisecondsSinceEpoch}',
        username: mockNameController.text.trim(),
        email: mockEmailController.text.trim(),
        level: state.mockUserLevel,
        credits: state.mockUserCredits,
        membershipExpiry: state.mockMembershipExpiry,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      _userService.mockLogin(user);
      Utils.showSnackbar('成功', '模拟登录成功');
      AppNavigator.offAllNamed(Routes.MAIN);
    } catch (e) {
      Logger.e('Mock login error: $e');
      Utils.showSnackbar('错误', '模拟登录时出错: $e', isError: true);
    }
  }

  Future<void> logout() async {
    try {
      await _userService.logout();
      Utils.showSnackbar('成功', '已退出登录');
    } catch (e) {
      Logger.e('Logout error: $e');
      Utils.showSnackbar('错误', '退出登录时出错: $e', isError: true);
    }
  }

  void togglePremiumUser() {
    if (!state.isLoggedIn || state.currentUser == null) {
      Utils.showSnackbar('错误', '请先登录', isError: true);
      return;
    }

    try {
      final user = state.currentUser!;
      final nextPremium = !state.isPremiumUser;
      final newLevel = nextPremium ? 1 : 0;
      final updatedUser = user.copyWith(level: newLevel);
      _userService.mockUpdateUser(updatedUser);

      state = state.copyWith(isPremiumUser: nextPremium);
      Utils.showSnackbar('成功', nextPremium ? '已切换为高级用户' : '已切换为普通用户');
    } catch (e) {
      Logger.e('Toggle premium user error: $e');
      Utils.showSnackbar('错误', '切换高级用户状态时出错: $e', isError: true);
    }
  }

  void toggleProUser() {
    if (!state.isLoggedIn || state.currentUser == null) {
      Utils.showSnackbar('错误', '请先登录', isError: true);
      return;
    }

    try {
      final user = state.currentUser!;
      final nextPro = !state.isProUser;
      final newLevel = nextPro ? 2 : 1;
      final updatedUser = user.copyWith(level: newLevel);
      _userService.mockUpdateUser(updatedUser);

      state = state.copyWith(isProUser: nextPro);
      Utils.showSnackbar('成功', nextPro ? '已切换为专业用户' : '已切换为高级用户');
    } catch (e) {
      Logger.e('Toggle pro user error: $e');
      Utils.showSnackbar('错误', '切换专业用户状态时出错: $e', isError: true);
    }
  }
}

final developerProvider =
    NotifierProvider.autoDispose<DeveloperNotifier, DeveloperState>(
  DeveloperNotifier.new,
);
