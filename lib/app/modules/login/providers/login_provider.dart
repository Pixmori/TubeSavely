import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import '../../../core/i18n/app_strings.dart';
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
      Utils.showSnackbar(
        AppStrings.tr('error'),
        AppStrings.tr('login_invalid_email_password'),
        isError: true,
      );
      return;
    }

    try {
      state = state.copyWith(isLoading: true);

      final email = emailController.text.trim();
      final password = passwordController.text;

      final result = await _userService.login(email, password);
      if (!ref.mounted) return;

      if (result['success'] == true) {
        Utils.showSnackbar(
          AppStrings.tr('success'),
          AppStrings.tr('login_success'),
        );
        AppNavigator.offAllNamed(Routes.MAIN);
      } else {
        Utils.showSnackbar(
          AppStrings.tr('error'),
          result['message'] ?? AppStrings.tr('login_failed'),
          isError: true,
        );
      }
    } catch (e) {
      Logger.e('Login error: $e');
      if (ref.mounted) {
        Utils.showSnackbar(
          AppStrings.tr('error'),
          AppStrings.tr('login_error_detail', params: {'error': '$e'}),
          isError: true,
        );
      }
    } finally {
      if (ref.mounted) state = state.copyWith(isLoading: false);
    }
  }

  Future<void> register() async {
    if (!state.isFormValid) {
      Utils.showSnackbar(
        AppStrings.tr('error'),
        AppStrings.tr('register_invalid_info'),
        isError: true,
      );
      return;
    }

    try {
      state = state.copyWith(isLoading: true);

      final email = emailController.text.trim();
      final password = passwordController.text;
      final name = nameController.text.trim();

      final result = await _userService.register(email, password, name);
      if (!ref.mounted) return;

      if (result['success'] == true) {
        Utils.showSnackbar(
          AppStrings.tr('success'),
          AppStrings.tr('register_success'),
        );
        AppNavigator.offAllNamed(Routes.MAIN);
      } else {
        Utils.showSnackbar(
          AppStrings.tr('error'),
          result['message'] ?? AppStrings.tr('register_failed'),
          isError: true,
        );
      }
    } catch (e) {
      Logger.e('Register error: $e');
      if (ref.mounted) {
        Utils.showSnackbar(
          AppStrings.tr('error'),
          AppStrings.tr('register_error_detail', params: {'error': '$e'}),
          isError: true,
        );
      }
    } finally {
      if (ref.mounted) state = state.copyWith(isLoading: false);
    }
  }

  void forgotPassword() {
    AppNavigator.showAppDialog<void>(
      builder: (dialogContext) => AlertDialog(
        title: Text(
          AppStrings.tr('forgot_password_title'),
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(AppStrings.tr('forgot_password_desc')),
            const SizedBox(height: 16),
            TextField(
              controller: emailController,
              decoration: InputDecoration(
                labelText: AppStrings.tr('login_email'),
                hintText: AppStrings.tr('forgot_password_email_hint'),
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
            child: Text(AppStrings.tr('cancel')),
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
            child: Text(AppStrings.tr('send')),
          ),
        ],
      ),
    );
  }

  Future<void> _sendResetPasswordEmail() async {
    try {
      if (emailController.text.isEmpty) {
        Utils.showSnackbar(
          AppStrings.tr('error'),
          AppStrings.tr('enter_email'),
          isError: true,
        );
        return;
      }

      if (!AppValidators.isEmail(emailController.text)) {
        Utils.showSnackbar(
          AppStrings.tr('error'),
          AppStrings.tr('enter_valid_email'),
          isError: true,
        );
        return;
      }

      AppNavigator.pop();
      state = state.copyWith(isLoading: true);

      final result = await _userService.sendResetPasswordEmail(
        emailController.text,
      );
      if (!ref.mounted) return;

      if (result['success'] == true) {
        Utils.showSnackbar(
          AppStrings.tr('success'),
          AppStrings.tr('reset_email_sent'),
        );
      } else {
        Utils.showSnackbar(
          AppStrings.tr('error'),
          result['message'] ?? AppStrings.tr('reset_email_failed'),
          isError: true,
        );
      }
    } catch (e) {
      Logger.e('Send reset password email error: $e');
      if (ref.mounted) {
        Utils.showSnackbar(
          AppStrings.tr('error'),
          AppStrings.tr('reset_email_error_detail', params: {'error': '$e'}),
          isError: true,
        );
      }
    } finally {
      if (ref.mounted) state = state.copyWith(isLoading: false);
    }
  }

  Future<void> loginWithGoogle() async {
    try {
      state = state.copyWith(isLoading: true);

      final googleSignIn = GoogleSignIn.instance;
      if (!_googleSignInInitialized) {
        await googleSignIn.initialize();
        _googleSignInInitialized = true;
        if (!ref.mounted) return;
      }

      if (!googleSignIn.supportsAuthenticate()) {
        Utils.showSnackbar(
          AppStrings.tr('error'),
          AppStrings.tr('google_login_unsupported'),
          isError: true,
        );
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
          if (ref.mounted) {
            Utils.showSnackbar(
              AppStrings.tr('tips'),
              AppStrings.tr('google_login_canceled'),
            );
          }
          return;
        }
        rethrow;
      }
      if (!ref.mounted) return;

      final GoogleSignInAuthentication googleAuth = googleUser.authentication;
      final String? idToken = googleAuth.idToken;

      if (idToken == null) {
        Utils.showSnackbar(
          AppStrings.tr('error'),
          AppStrings.tr('google_login_failed'),
          isError: true,
        );
        return;
      }

      final result = await _userService.loginWithGoogle(
        idToken: idToken,
        email: googleUser.email,
        name: googleUser.displayName,
      );
      if (!ref.mounted) return;

      if (result['success'] == true) {
        Utils.showSnackbar(
          AppStrings.tr('success'),
          AppStrings.tr('google_login_success'),
        );
        AppNavigator.offAllNamed(Routes.MAIN);
      } else {
        Utils.showSnackbar(
          AppStrings.tr('error'),
          result['message'] ?? AppStrings.tr('google_login_failed'),
          isError: true,
        );
      }
    } catch (e) {
      Logger.e('Google login error: $e');
      if (ref.mounted) {
        Utils.showSnackbar(
          AppStrings.tr('error'),
          AppStrings.tr('google_login_error_detail', params: {'error': '$e'}),
          isError: true,
        );
      }
    } finally {
      if (ref.mounted) state = state.copyWith(isLoading: false);
    }
  }

  Future<void> loginWithApple() async {
    try {
      state = state.copyWith(isLoading: true);

      final isAvailable = await SignInWithApple.isAvailable();
      if (!ref.mounted) return;
      if (!isAvailable && Platform.isIOS) {
        Utils.showSnackbar(
          AppStrings.tr('error'),
          AppStrings.tr('apple_login_unsupported'),
          isError: true,
        );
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
      if (!ref.mounted) return;

      final String? email = credential.email;
      final String? givenName = credential.givenName;
      final String? familyName = credential.familyName;
      final String? identityToken = credential.identityToken;

      if (identityToken == null) {
        Utils.showSnackbar(
          AppStrings.tr('error'),
          AppStrings.tr('apple_login_failed'),
          isError: true,
        );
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
      if (!ref.mounted) return;

      if (result['success'] == true) {
        Utils.showSnackbar(
          AppStrings.tr('success'),
          AppStrings.tr('apple_login_success'),
        );
        AppNavigator.offAllNamed(Routes.MAIN);
      } else {
        Utils.showSnackbar(
          AppStrings.tr('error'),
          result['message'] ?? AppStrings.tr('apple_login_failed'),
          isError: true,
        );
      }
    } catch (e) {
      Logger.e('Apple login error: $e');
      if (ref.mounted) {
        Utils.showSnackbar(
          AppStrings.tr('error'),
          AppStrings.tr('apple_login_error_detail', params: {'error': '$e'}),
          isError: true,
        );
      }
    } finally {
      if (ref.mounted) state = state.copyWith(isLoading: false);
    }
  }

  void goBack() {
    if (AppNavigator.navigator?.canPop() ?? false) {
      AppNavigator.pop();
    } else {
      AppNavigator.offAllNamed(Routes.MAIN);
    }
  }
}

final loginProvider =
    NotifierProvider.autoDispose<LoginNotifier, LoginState>(
  LoginNotifier.new,
);
