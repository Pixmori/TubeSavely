import 'dart:io';
import '../../core/providers/app_provider_container.dart';
import '../../core/providers/app_services_providers.dart' as providers;
import '../models/user_model.dart';
import '../providers/api_provider.dart';
import '../providers/storage_provider.dart';

class UserRepository {
  final ApiProvider _apiProvider;
  final StorageProvider _storageProvider;

  UserRepository({
    ApiProvider? apiProvider,
    StorageProvider? storageProvider,
  })  : _apiProvider =
            apiProvider ?? appProviderContainer.read(providers.apiProvider),
        _storageProvider = storageProvider ??
            appProviderContainer.read(providers.storageProvider);

  // 获取用户信息
  Future<UserModel?> getUserInfo() async {
    // 先尝试从本地获取
    UserModel? user = _storageProvider.getUserInfo();
    if (user != null) return user;

    // 如果本地没有，则从API获取
    try {
      final response = await _apiProvider.getUserInfo();
      if (response.status.isOk) {
        user = UserModel.fromJson(response.body['data'] ?? {});
        // 保存到本地
        await _storageProvider.saveUserInfo(user);
        return user;
      }
      return null;
    } catch (e) {
      return null;
    }
  }

  // 更新用户信息
  Future<bool> updateUserInfo(Map<String, dynamic> userData) async {
    try {
      final response = await _apiProvider.updateUserInfo(userData);
      if (response.status.isOk) {
        // 更新本地用户信息
        final user = UserModel.fromJson(response.body['data'] ?? {});
        await _storageProvider.saveUserInfo(user);
        return true;
      }
      return false;
    } catch (e) {
      return false;
    }
  }

  // 上传用户头像
  Future<bool> uploadAvatar(String filePath) async {
    try {
      final file = File(filePath);
      final response = await _apiProvider.uploadAvatar(file);
      if (response.status.isOk) {
        // 更新本地用户信息
        final user = UserModel.fromJson(response.body['data'] ?? {});
        await _storageProvider.saveUserInfo(user);
        return true;
      }
      return false;
    } catch (e) {
      return false;
    }
  }

  // 保存用户令牌
  Future<void> saveUserToken(String token) async {
    await _storageProvider.saveUserToken(token);
  }

  // 获取用户令牌
  Future<String?> getUserToken() {
    return _storageProvider.getUserToken();
  }

  // 清除用户数据
  Future<void> clearUserData() async {
    await _storageProvider.clearUserData();
  }

  // 检查用户是否已登录
  Future<bool> isLoggedIn() async {
    final token = await getUserToken();
    return token != null && token.isNotEmpty;
  }

  // 检查用户是否是会员
  bool isPremiumUser() {
    final user = _storageProvider.getUserInfo();
    return user != null && user.isPremium && user.isMembershipActive;
  }
}
