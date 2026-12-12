import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import '../../../core/navigation/app_navigator.dart';
import '../../../core/providers/app_services_providers.dart' as providers;
import '../../../core/utils/app_validators.dart';
import '../../../routes/app_routes.dart';
import '../../../services/user_service.dart';
import '../../../utils/constants.dart';
import '../../../utils/logger.dart';
import '../../../utils/utils.dart';

class LoginState {
  final bool obscurePassword;
  final bool isLoading;
  final bool isRegisterMode;
  final bool isEmailValid;
  final bool isPasswordValid;
  final bool isNameValid;

  const LoginState({
    this.obscurePassword = true,
    this.isLoading = false,
    this.isRegisterMode = false,
    this.isEmailValid = false,
    this.isPasswordValid = false,
    this.isNameValid = false,
  });

  bool get isFormValid {
    if (isRegisterMode) {
      return isEmailValid && isPasswordValid && isNameValid;
    }
    return isEmailValid && isPasswordValid;
  }

  LoginState copyWith({
    bool? obscurePassword,
    bool? isLoading,
    bool? isRegisterMode,
    bool? isEmailValid,
    bool? isPasswordValid,
    bool? isNameValid,
  }) {
    return LoginState(
      obscurePassword: obscurePassword ?? this.obscurePassword,
      isLoading: isLoading ?? this.isLoading,
      isRegisterMode: isRegisterMode ?? this.isRegisterMode,
      isEmailValid: isEmailValid ?? this.isEmailValid,
      isPasswordValid: isPasswordValid ?? this.isPasswordValid,
      isNameValid: isNameValid ?? this.isNameValid,
    );
  }
}

class LoginNotifier extends Notifier<LoginState> {
  UserService get _userService => ref.read(providers.userServiceProvider);

  late final TextEditingController emailController;
  late final TextEditingController passwordController;
  late final TextEditingController nameController;

  late final FocusNode emailFocus;
  late final FocusNode passwordFocus;
  late final FocusNode nameFocus;

  static bool _googleSignInInitialized = false;

  @override
  LoginState build() {
    Logger.d('LoginNotifier initialized');
    emailController = TextEditingController();
    passwordController = TextEditingController();
    nameController = TextEditingController();
    emailFocus = FocusNode();
    passwordFocus = FocusNode();
    nameFocus = FocusNode();

    emailController.addListener(_validateEmail);
    passwordController.addListener(_validatePassword);
    nameController.addListener(_validateName);

    ref.onDispose(() {
      emailController.dispose();
      passwordController.dispose();
      nameController.dispose();
      emailFocus.dispose();
      passwordFocus.dispose();
      nameFocus.dispose();
    });

    return const LoginState();
  }

  void togglePasswordVisibility() {
    state = state.copyWith(obscurePassword: !state.obscurePassword);
  }

  void toggleMode() {
    final nextRegister = !state.isRegisterMode;
    state = state.copyWith(isRegisterMode: nextRegister);

    if (nextRegister) {
      passwordController.clear();
    } else {
      nameController.clear();
    }
  }

  void _validateEmail() {
    final email = emailController.text.trim();
    state = state.copyWith(isEmailValid: AppValidators.isEmail(email));
  }

  void _validatePassword() {
    state = state.copyWith(isPasswordValid: passwordController.text.length >= 6);
  }

  void _validateName() {
    state = state.copyWith(isNameValid: nameController.text.trim().length >= 2);
  }

  Future<void> login() async {
    if (!state.isFormValid) {
      Utils.showSnackbar('错误', '请填写正确的邮箱和密码', isError: true);
      return;
    }

    try {
      state = state.copyWith(isLoading: true);

      final email = emailController.text.trim();
      final password = passwordController.text;

      final result = await _userService.login(email, password);

      if (result['success'] == true) {
        Utils.showSnackbar('成功', '登录成功');
        AppNavigator.offAllNamed(Routes.MAIN);
      } else {
        Utils.showSnackbar(
          '错误',
          result['message'] ?? '登录失败，请检查邮箱和密码',
          isError: true,
        );
      }
    } catch (e) {
      Logger.e('Login error: $e');
      Utils.showSnackbar('错误', '登录时出错: $e', isError: true);
    } finally {
      state = state.copyWith(isLoading: false);
    }
  }

  Future<void> register() async {
    if (!state.isFormValid) {
      Utils.showSnackbar('错误', '请填写正确的信息', isError: true);
      return;
    }

    try {
      state = state.copyWith(isLoading: true);

      final email = emailController.text.trim();
      final password = passwordController.text;
      final name = nameController.text.trim();

      final result = await _userService.register(email, password, name);

      if (result['success'] == true) {
        Utils.showSnackbar('成功', '注册成功');
        AppNavigator.offAllNamed(Routes.MAIN);
      } else {
        Utils.showSnackbar(
          '错误',
          result['message'] ?? '注册失败，请稍后重试',
          isError: true,
        );
      }
    } catch (e) {
      Logger.e('Register error: $e');
      Utils.showSnackbar('错误', '注册时出错: $e', isError: true);
    } finally {
      state = state.copyWith(isLoading: false);
    }
  }

  void forgotPassword() {
    AppNavigator.showAppDialog<void>(
      builder: (dialogContext) => AlertDialog(
        title: const Text('忘记密码', style: TextStyle(fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('请输入您的注册邮箱，我们将向您发送重置密码的链接'),
            const SizedBox(height: 16),
            TextField(
              controller: emailController,
              decoration: InputDecoration(
                labelText: '邮箱',
                hintText: '请输入您的邮箱',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                filled: true,
                fillColor: Theme.of(dialogContext).colorScheme.surface,
              ),
              keyboardType: TextInputType.emailAddress,
            ),
          ],
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(dialogContext).colorScheme.onSurface,
            ),
            child: const Text('取消'),
          ),
          ElevatedButton(
            onPressed: () => _sendResetPasswordEmail(),
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.primary,
              foregroundColor: Theme.of(dialogContext).colorScheme.onPrimary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text('发送'),
          ),
        ],
      ),
    );
  }

  Future<void> _sendResetPasswordEmail() async {
    try {
      if (emailController.text.isEmpty) {
        Utils.showSnackbar('错误', '请输入邮箱', isError: true);
        return;
      }

      if (!AppValidators.isEmail(emailController.text)) {
        Utils.showSnackbar('错误', '请输入有效的邮箱', isError: true);
        return;
      }

      AppNavigator.pop();
      state = state.copyWith(isLoading: true);

      final result =
          await _userService.sendResetPasswordEmail(emailController.text);

      if (result['success'] == true) {
        Utils.showSnackbar('成功', '重置密码邮件已发送，请查收');
      } else {
        Utils.showSnackbar(
          '错误',
          result['message'] ?? '发送重置密码邮件失败，请稍后重试',
          isError: true,
        );
      }
    } catch (e) {
      Logger.e('Send reset password email error: $e');
      Utils.showSnackbar('错误', '发送重置密码邮件时出错: $e', isError: true);
    } finally {
      state = state.copyWith(isLoading: false);
    }
  }

  Future<void> loginWithGoogle() async {
    try {
      state = state.copyWith(isLoading: true);

      final googleSignIn = GoogleSignIn.instance;
      if (!_googleSignInInitialized) {
        await googleSignIn.initialize();
        _googleSignInInitialized = true;
      }

      if (!googleSignIn.supportsAuthenticate()) {
        Utils.showSnackbar('错误', '当前平台暂不支持 Google 登录', isError: true);
        return;
      }

      final GoogleSignInAccount googleUser;
      try {
        googleUser = await googleSignIn.authenticate(
          scopeHint: ['email', 'profile'],
        );
      } on GoogleSignInException catch (e) {
        if (e.code == GoogleSignInExceptionCode.canceled ||
            e.code == GoogleSignInExceptionCode.interrupted) {
          Utils.showSnackbar('提示', '已取消 Google 登录');
          return;
        }
        rethrow;
      }

      final GoogleSignInAuthentication googleAuth = googleUser.authentication;
      final String? idToken = googleAuth.idToken;

      if (idToken == null) {
        Utils.showSnackbar('错误', 'Google 登录失败，请稍后重试', isError: true);
        return;
      }

      final result = await _userService.loginWithGoogle(
        idToken: idToken,
        email: googleUser.email,
        name: googleUser.displayName,
      );

      if (result['success'] == true) {
        Utils.showSnackbar('成功', 'Google 登录成功');
        AppNavigator.offAllNamed(Routes.MAIN);
      } else {
        Utils.showSnackbar(
          '错误',
          result['message'] ?? 'Google 登录失败，请稍后重试',
          isError: true,
        );
      }
    } catch (e) {
      Logger.e('Google login error: $e');
      Utils.showSnackbar('错误', 'Google 登录时出错: $e', isError: true);
    } finally {
      state = state.copyWith(isLoading: false);
    }
  }

  Future<void> loginWithApple() async {
    try {
      state = state.copyWith(isLoading: true);

      final isAvailable = await SignInWithApple.isAvailable();
      if (!isAvailable && Platform.isIOS) {
        Utils.showSnackbar('错误', '您的设备不支持 Apple 登录', isError: true);
        return;
      }

      final credential = await SignInWithApple.getAppleIDCredential(
        scopes: [
          AppleIDAuthorizationScopes.email,
          AppleIDAuthorizationScopes.fullName,
        ],
        webAuthenticationOptions: Platform.isAndroid
            ? WebAuthenticationOptions(
                clientId: Constants.APPLE_SIGNIN_CLIENT_ID,
                redirectUri: Uri.parse(
                  Constants.APPLE_SIGNIN_REDIRECT_URL,
                ),
              )
            : null,
      );

      final String? email = credential.email;
      final String? givenName = credential.givenName;
      final String? familyName = credential.familyName;
      final String? identityToken = credential.identityToken;

      if (identityToken == null) {
        Utils.showSnackbar('错误', 'Apple 登录失败，请稍后重试', isError: true);
        return;
      }

      String? name;
      if (givenName != null || familyName != null) {
        name = [givenName, familyName].where((n) => n != null).join(' ');
      }

      final result = await _userService.loginWithApple(
        identityToken: identityToken,
        email: email,
        name: name,
      );

      if (result['success'] == true) {
        Utils.showSnackbar('成功', 'Apple 登录成功');
        AppNavigator.offAllNamed(Routes.MAIN);
      } else {
        Utils.showSnackbar(
          '错误',
          result['message'] ?? 'Apple 登录失败，请稍后重试',
          isError: true,
        );
      }
    } catch (e) {
      Logger.e('Apple login error: $e');
      Utils.showSnackbar('错误', 'Apple 登录时出错: $e', isError: true);
    } finally {
      state = state.copyWith(isLoading: false);
    }
  }

  void goBack() {
    AppNavigator.pop();
  }
}

final loginProvider =
    NotifierProvider.autoDispose<LoginNotifier, LoginState>(
  LoginNotifier.new,
);
