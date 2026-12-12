import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../../core/navigation/app_navigator.dart';
import '../../../core/providers/app_provider_container.dart';
import '../../../core/providers/app_services_providers.dart' as providers;
import '../../../data/models/user_model.dart';
import '../../../data/providers/api_provider.dart';
import '../../../data/providers/app_http_response.dart';
import '../../../routes/app_routes.dart';
import '../../../services/user_service.dart';
import '../../../utils/logger.dart';
import '../../../utils/utils.dart';

/// 开发者测试页面控制器
class DeveloperController extends ChangeNotifier {
  final UserService _userService;
  final ApiProvider _apiProvider;

  DeveloperController({
    UserService? userService,
    ApiProvider? apiProvider,
  })  : _userService = userService ??
            appProviderContainer.read(providers.userServiceProvider),
        _apiProvider =
            apiProvider ?? appProviderContainer.read(providers.apiProvider) {
    Logger.d('DeveloperController initialized');
    apiUrlController.text = '/parse';
    apiParamsController.text =
        '{"url": "https://www.youtube.com/watch?v=dQw4w9WgXcQ"}';

    mockNameController.text = 'Test User';
    mockEmailController.text = 'test@example.com';
    mockIdController.text = 'test123';
    mockUserLevel = 0;
    mockUserCredits = 100;
    mockMembershipExpiry = DateTime.now().add(const Duration(days: 30));

    _userService.addListener(_onUserServiceChanged);
    _syncFromUserService(fetchIfNeeded: false);
  }

  final TextEditingController apiUrlController = TextEditingController();
  final TextEditingController apiParamsController = TextEditingController();
  String apiResponse = '';
  bool isApiLoading = false;
  String selectedMethod = 'GET';
  final List<String> httpMethods = ['GET', 'POST', 'PUT', 'DELETE'];

  final TextEditingController emailController = TextEditingController();
  final TextEditingController passwordController = TextEditingController();
  bool isLoginLoading = false;

  final TextEditingController mockNameController = TextEditingController();
  final TextEditingController mockEmailController = TextEditingController();
  final TextEditingController mockIdController = TextEditingController();
  int mockUserLevel = 0;
  int mockUserCredits = 0;
  DateTime? mockMembershipExpiry;

  bool isPremiumUser = false;
  bool isProUser = false;

  UserModel? currentUser;
  bool isLoggedIn = false;

  void _onUserServiceChanged() {
    _syncFromUserService(fetchIfNeeded: true);
  }

  void _syncFromUserService({required bool fetchIfNeeded}) {
    final wasLoggedIn = isLoggedIn;
    isLoggedIn = _userService.isLoggedIn.value;
    currentUser = _userService.currentUser.value;
    if (currentUser != null) {
      isPremiumUser = currentUser!.isPremium;
      isProUser = currentUser!.isPro;
    }
    if (fetchIfNeeded && isLoggedIn && !wasLoggedIn) {
      _loadUserInfo();
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _userService.removeListener(_onUserServiceChanged);
    apiUrlController.dispose();
    apiParamsController.dispose();
    emailController.dispose();
    passwordController.dispose();
    mockNameController.dispose();
    mockEmailController.dispose();
    mockIdController.dispose();
    super.dispose();
  }

  void setSelectedMethod(String method) {
    selectedMethod = method;
    notifyListeners();
  }

  void setMockUserLevel(int level) {
    mockUserLevel = level;
    notifyListeners();
  }

  void setMockUserCredits(int credits) {
    mockUserCredits = credits;
    notifyListeners();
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
      isApiLoading = true;
      apiResponse = '';
      notifyListeners();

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
      switch (selectedMethod) {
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

      apiResponse = _formatResponse(response);
    } catch (e) {
      Logger.e('API request error: $e');
      apiResponse = 'Error: $e';
    } finally {
      isApiLoading = false;
      notifyListeners();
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
          final encoder = const JsonEncoder.withIndent('  ');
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
      isLoginLoading = true;
      notifyListeners();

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
      isLoginLoading = false;
      notifyListeners();
    }
  }

  Future<void> apiRegister() async {
    try {
      isLoginLoading = true;
      notifyListeners();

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
      isLoginLoading = false;
      notifyListeners();
    }
  }

  Future<void> apiResetPassword() async {
    try {
      isLoginLoading = true;
      notifyListeners();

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
      isLoginLoading = false;
      notifyListeners();
    }
  }

  Future<void> apiGetUserInfo() async {
    try {
      isLoginLoading = true;
      notifyListeners();

      final user = await _userService.getUserInfo();

      if (user != null) {
        Utils.showSnackbar('成功', 'API获取用户信息成功');
        apiResponse = json.encode(user.toJson());
      } else {
        Utils.showSnackbar('错误', 'API获取用户信息失败', isError: true);
      }
    } catch (e) {
      Logger.e('API get user info error: $e');
      Utils.showSnackbar('错误', 'API获取用户信息时出错: $e', isError: true);
    } finally {
      isLoginLoading = false;
      notifyListeners();
    }
  }

  void mockLogin() {
    try {
      final user = UserModel(
        id: int.tryParse(mockIdController.text.trim()),
        userId: 'user_${DateTime.now().millisecondsSinceEpoch}',
        username: mockNameController.text.trim(),
        email: mockEmailController.text.trim(),
        level: mockUserLevel,
        credits: mockUserCredits,
        membershipExpiry: mockMembershipExpiry,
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
    if (!isLoggedIn || currentUser == null) {
      Utils.showSnackbar('错误', '请先登录', isError: true);
      return;
    }

    try {
      final user = currentUser!;
      final newLevel = isPremiumUser ? 0 : 1;
      final updatedUser = user.copyWith(level: newLevel);
      _userService.mockUpdateUser(updatedUser);

      isPremiumUser = !isPremiumUser;
      notifyListeners();
      Utils.showSnackbar('成功', isPremiumUser ? '已切换为高级用户' : '已切换为普通用户');
    } catch (e) {
      Logger.e('Toggle premium user error: $e');
      Utils.showSnackbar('错误', '切换高级用户状态时出错: $e', isError: true);
    }
  }

  void toggleProUser() {
    if (!isLoggedIn || currentUser == null) {
      Utils.showSnackbar('错误', '请先登录', isError: true);
      return;
    }

    try {
      final user = currentUser!;
      final newLevel = isProUser ? 1 : 2;
      final updatedUser = user.copyWith(level: newLevel);
      _userService.mockUpdateUser(updatedUser);

      isProUser = !isProUser;
      notifyListeners();
      Utils.showSnackbar('成功', isProUser ? '已切换为专业用户' : '已切换为高级用户');
    } catch (e) {
      Logger.e('Toggle pro user error: $e');
      Utils.showSnackbar('错误', '切换专业用户状态时出错: $e', isError: true);
    }
  }
}

final developerProvider =
    ChangeNotifierProvider.autoDispose<DeveloperController>(
  (ref) => DeveloperController(
    userService: ref.read(providers.userServiceProvider),
    apiProvider: ref.read(providers.apiProvider),
  ),
);
