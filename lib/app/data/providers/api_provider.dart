import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show debugPrint;

import '../../core/i18n/app_strings.dart';
import '../../core/platform/app_platform.dart';
import '../../utils/constants.dart';
import '../../utils/logger.dart';
import '../models/api_response_model.dart';
import 'app_http_response.dart';
import 'storage_provider.dart';

/// API提供者
///
/// 负责与后端API通信，基于 Dio 提供各种API请求方法。
/// Dio 默认使用 IOHttpClientAdapter（dart:io HttpClient），自动继承 SystemProxy 注入的 HttpOverrides.global。
class ApiProvider {
  final StorageProvider _storageProvider;
  final void Function()? _onUnauthorizedNavigate;
  final Dio _dio;
  final Dio _parseDio;

  String? _authToken;
  Future<void> Function()? _unauthorizedHandler;
  int _sessionRevision = 0;
  Future<void> _sessionWrites = Future<void>.value();
  static const _sessionRevisionKey = 'sessionRevision';

  ApiProvider({
    required StorageProvider storageProvider,
    void Function()? onUnauthorizedNavigate,
    Dio? dio,
    Dio? parseDio,
  })  : _storageProvider = storageProvider,
        _onUnauthorizedNavigate = onUnauthorizedNavigate,
        _dio = dio ??
            Dio(
              BaseOptions(
                baseUrl: Constants.API_BASE_URL,
                connectTimeout:
                    const Duration(milliseconds: Constants.API_TIMEOUT),
                receiveTimeout:
                    const Duration(milliseconds: Constants.API_TIMEOUT),
                validateStatus: (_) => true,
              ),
            ),
        _parseDio = parseDio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 25),
                receiveTimeout: const Duration(seconds: 45),
                validateStatus: (_) => true,
              ),
            ) {
    _configureInterceptors();
  }

  void _configureInterceptors() {
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          options.headers['Accept'] = 'application/json';
          if (options.data is! FormData) {
            options.headers['Content-Type'] = 'application/json';
          }
          final token = _authToken;
          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
            options.extra[_sessionRevisionKey] = _sessionRevision;
          }
          handler.next(options);
        },
        onResponse: (response, handler) {
          final request = response.requestOptions;
          final revision = request.extra[_sessionRevisionKey];
          if (response.statusCode == 401 && revision is int) {
            final authorization = request.headers['Authorization'];
            if (authorization is String && authorization.startsWith('Bearer ')) {
              unawaited(_handleUnauthorized(authorization.substring(7), revision));
            }
          }
          handler.next(response);
        },
      ),
    );
  }

  void setAuthToken(String? token) {
    _authToken = token;
    _sessionRevision++;
  }

  Future<void> _writeSession(Future<void> Function() write) {
    final operation = _sessionWrites.then((_) => write());
    _sessionWrites = operation.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return operation;
  }

  Future<void> saveAuthToken(String token) => _writeSession(() async {
        await _storageProvider.saveUserToken(token);
        setAuthToken(token);
      });

  Future<void> clearAuthSession() => _writeSession(_clearAuthSession);

  Future<void> _clearAuthSession() async {
    setAuthToken(null);
    await _storageProvider.clearUserData();
  }

  void setUnauthorizedHandler(Future<void> Function()? handler) {
    _unauthorizedHandler = handler;
  }

  Future<void> _handleUnauthorized(String token, int revision) async {
    try {
      await _writeSession(() async {
        if (revision != _sessionRevision) return;
        final activeToken = _authToken ?? await _storageProvider.getUserToken();
        if (revision != _sessionRevision || activeToken != token) return;
        await _clearAuthSession();
        await _unauthorizedHandler?.call();
        if (AppPlatform.isMobile && _sessionRevision == revision + 1) {
          _onUnauthorizedNavigate?.call();
        }
      });
    } catch (error) {
      Logger.e('Could not clear expired session: $error');
    }
  }

  /// 通用请求封装（非抛异常响应契约，统一包装为 AppHttpResponse）。
  Future<AppHttpResponse<dynamic>> get(
    String path, {
    Map<String, dynamic>? query,
    Map<String, String>? headers,
  }) async {
    try {
      final response = await _dio.get<dynamic>(
        path,
        queryParameters: query,
        options: headers != null ? Options(headers: headers) : null,
      );
      return AppHttpResponse<dynamic>.fromDio(
        statusCode: response.statusCode,
        statusMessage: response.statusMessage,
        data: response.data,
      );
    } on DioException catch (e) {
      return _errorResponseFromDioException(e);
    } catch (e) {
      return AppHttpResponse<dynamic>(
        statusCode: 500,
        statusText: e.toString(),
      );
    }
  }

  Future<AppHttpResponse<dynamic>> post(
    String path,
    dynamic data, {
    Map<String, dynamic>? query,
    Map<String, String>? headers,
  }) async {
    try {
      final response = await _dio.post<dynamic>(
        path,
        data: data,
        queryParameters: query,
        options: headers != null ? Options(headers: headers) : null,
      );
      return AppHttpResponse<dynamic>.fromDio(
        statusCode: response.statusCode,
        statusMessage: response.statusMessage,
        data: response.data,
      );
    } on DioException catch (e) {
      return _errorResponseFromDioException(e);
    } catch (e) {
      return AppHttpResponse<dynamic>(
        statusCode: 500,
        statusText: e.toString(),
      );
    }
  }

  Future<AppHttpResponse<dynamic>> put(
    String path,
    dynamic data, {
    Map<String, dynamic>? query,
    Map<String, String>? headers,
  }) async {
    try {
      final response = await _dio.put<dynamic>(
        path,
        data: data,
        queryParameters: query,
        options: headers != null ? Options(headers: headers) : null,
      );
      return AppHttpResponse<dynamic>.fromDio(
        statusCode: response.statusCode,
        statusMessage: response.statusMessage,
        data: response.data,
      );
    } on DioException catch (e) {
      return _errorResponseFromDioException(e);
    } catch (e) {
      return AppHttpResponse<dynamic>(
        statusCode: 500,
        statusText: e.toString(),
      );
    }
  }

  Future<AppHttpResponse<dynamic>> delete(
    String path, {
    Map<String, dynamic>? query,
    Map<String, String>? headers,
  }) async {
    try {
      final response = await _dio.delete<dynamic>(
        path,
        queryParameters: query,
        options: headers != null ? Options(headers: headers) : null,
      );
      return AppHttpResponse<dynamic>.fromDio(
        statusCode: response.statusCode,
        statusMessage: response.statusMessage,
        data: response.data,
      );
    } on DioException catch (e) {
      return _errorResponseFromDioException(e);
    } catch (e) {
      return AppHttpResponse<dynamic>(
        statusCode: 500,
        statusText: e.toString(),
      );
    }
  }

  AppHttpResponse<dynamic> _errorResponseFromDioException(DioException e) {
    return AppHttpResponse<dynamic>.fromDio(
      statusCode: e.response?.statusCode ?? 500,
      statusMessage: e.message ?? e.error?.toString() ?? 'Network error',
      data: e.response?.data,
    );
  }

  /// 处理API响应
  ///
  /// [response] 统一 HTTP 响应对象
  /// [fromJson] 可选的数据转换函数，用于将响应数据转换为特定类型
  /// 返回统一的API响应模型
  ApiResponseModel<T> handleResponse<T>(
    AppHttpResponse<dynamic> response, {
    T? Function(dynamic)? fromJson,
  }) {
    try {
      if (!response.status.isOk) {
        return ApiResponseModel<T>.error(
          response.statusCode ?? 500,
          response.statusText ?? 'Unknown error',
        );
      }

      if (response.body == null) {
        return ApiResponseModel<T>.error(
          500,
          'Empty response body',
        );
      }

      final Map<String, dynamic> body = response.body is Map<String, dynamic>
          ? response.body as Map<String, dynamic>
          : Map<String, dynamic>.from(
              jsonDecode(response.bodyString ?? '{}') as Map,
            );

      final int code = (body['code'] as num?)?.toInt() ?? 200;

      if (code != 200) {
        return ApiResponseModel<T>.error(
          code,
          body['msg']?.toString() ?? 'Unknown error',
        );
      }

      final data = body['data'];
      Logger.d('API response data structure: ${data?.runtimeType}');

      if (data != null) {
        if (fromJson != null) {
          return ApiResponseModel<T>.success(
            fromJson(data),
            message: body['msg']?.toString() ?? 'Success',
          );
        } else if (data is Map<String, dynamic> &&
            T.toString() == 'Map<String, dynamic>') {
          return ApiResponseModel<T>.success(
            data as T,
            message: body['msg']?.toString() ?? 'Success',
          );
        } else {
          try {
            return ApiResponseModel<T>.success(
              data as T,
              message: body['msg']?.toString() ?? 'Success',
            );
          } catch (e) {
            Logger.e('Error converting data to type $T: $e');
            return ApiResponseModel<T>.success(
              null,
              message: body['msg']?.toString() ?? 'Success',
            );
          }
        }
      }

      return ApiResponseModel<T>.success(
        null,
        message: body['msg']?.toString() ?? 'Success',
      );
    } catch (e) {
      Logger.e('Error handling API response: $e');
      return ApiResponseModel<T>.error(
        500,
        'Error parsing response: $e',
      );
    }
  }

  // ==================== 视频相关 ====================

  /// Allow the backend to finish its YouTube failover before timing out.
  Future<AppHttpResponse<dynamic>> parseVideo(String url) async {
    final requestId = '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}-'
        '${Random.secure().nextInt(1 << 24).toRadixString(36)}';
    final timer = Stopwatch()..start();
    var stage = 'session';
    int? httpStatus;
    int? apiCode;
    String? failure;
    try {
      final revision = _sessionRevision;
      final token = _authToken ?? await _storageProvider.getUserToken();
      stage = 'request';
      final response = await _parseDio.get<dynamic>(
        '${Constants.API_BASE_URL}/api/v1/videos/parse',
        queryParameters: {'url': url},
        options: Options(
          headers: {
            'Accept': 'application/json',
            'X-Request-ID': requestId,
            if (token != null && token.isNotEmpty)
              'Authorization': 'Bearer $token',
          },
        ),
      );
      stage = 'response';
      httpStatus = response.statusCode;
      final body = response.data;
      if (body is Map) apiCode = int.tryParse('${body['code']}');
      final wrapped = AppHttpResponse<dynamic>.fromDio(
        statusCode: response.statusCode,
        statusMessage: response.statusMessage,
        data: response.data,
      );
      if (wrapped.status.isUnauthorized &&
          token != null &&
          token.isNotEmpty) {
        await _handleUnauthorized(token, revision);
      }
      return wrapped;
    } on DioException catch (e) {
      failure = e.type.name;
      httpStatus = e.response?.statusCode;
      if (httpStatus != null) return _errorResponseFromDioException(e);
      final messageKey = switch (e.type) {
        DioExceptionType.connectionTimeout ||
        DioExceptionType.sendTimeout ||
        DioExceptionType.receiveTimeout => 'parse_timeout',
        DioExceptionType.connectionError ||
        DioExceptionType.badCertificate => 'parse_connection_failed',
        _ => 'home_parse_failed_url',
      };
      return AppHttpResponse<dynamic>(statusText: AppStrings.tr(messageKey));
    } catch (e) {
      failure = e.runtimeType.toString();
      return AppHttpResponse<dynamic>(
        statusText: AppStrings.tr('home_parse_failed_url'),
      );
    } finally {
      debugPrint(
        '[TubeSavely] parse id=$requestId stage=$stage '
        'http=${httpStatus ?? "-"} code=${apiCode ?? "-"} '
        'error=${failure ?? "-"} elapsed_ms=${timer.elapsedMilliseconds}',
      );
    }
  }

  /// 获取视频信息
  Future<AppHttpResponse<dynamic>> getVideoInfo(String videoId) {
    Logger.d('Getting video info: $videoId');
    return get('/api/v1/videos/$videoId');
  }

  /// 获取视频下载选项
  Future<AppHttpResponse<dynamic>> getVideoDownloadOptions(String videoId) {
    Logger.d('Getting video download options: $videoId');
    return get('/api/v1/videos/$videoId/download-options');
  }

  // ==================== 用户相关 ====================

  /// 用户登录
  Future<AppHttpResponse<dynamic>> login(String email, String password) {
    Logger.d('User login: $email');
    return post('/api/v1/auth/login', {
      'email': email,
      'password': password,
    });
  }

  /// 用户注册
  Future<AppHttpResponse<dynamic>> register(
      String email, String password, String name) {
    Logger.d('User register: $email');
    return post('/api/v1/auth/register', {
      'email': email,
      'password': password,
      'username': name,
    });
  }

  /// 修改密码
  Future<AppHttpResponse<dynamic>> changePassword(
      String oldPassword, String newPassword) {
    Logger.d('User change password');
    return post('/api/v1/auth/change-password', {
      'current_password': oldPassword,
      'new_password': newPassword,
    });
  }

  /// 设置密码（第三方登录用户）
  Future<AppHttpResponse<dynamic>> setPassword(String password) {
    Logger.d('User set password');
    return post('/api/v1/auth/set-password', {
      'password': password,
    });
  }

  /// 使用 Apple 登录
  Future<AppHttpResponse<dynamic>> loginWithApple(Map<String, dynamic> data) {
    Logger.d('User login with Apple');
    return post('/api/v1/auth/oauth/apple/callback', data);
  }

  /// 使用 Google 登录
  Future<AppHttpResponse<dynamic>> loginWithGoogle(Map<String, dynamic> data) {
    Logger.d('User login with Google');
    return post('/api/v1/auth/oauth/google/callback', data);
  }

  /// 获取用户信息
  Future<AppHttpResponse<dynamic>> getUserInfo() {
    Logger.d('Getting user info');
    return get('/api/v1/users/profile');
  }

  /// 更新用户信息
  Future<AppHttpResponse<dynamic>> updateUserInfo(Map<String, dynamic> data) {
    Logger.d('Updating user info');
    return put('/api/v1/users/profile', data);
  }

  /// 上传用户头像
  Future<AppHttpResponse<dynamic>> uploadAvatar(File file) async {
    Logger.d('Uploading user avatar');
    final formData = FormData.fromMap({
      'file': await MultipartFile.fromFile(file.path, filename: 'avatar.jpg'),
    });
    return post('/api/v1/users/avatar', formData);
  }

  /// 获取下载历史
  Future<AppHttpResponse<dynamic>> getDownloadHistory(
      {int offset = 1, int limit = 20}) {
    Logger.d('Getting download history');
    return get('/api/v1/videos/history', query: {
      'offset': offset.toString(),
      'limit': limit.toString(),
    });
  }

  /// 删除下载历史
  Future<AppHttpResponse<dynamic>> deleteDownloadHistory(int id) {
    Logger.d('Deleting download history: $id');
    return delete('/api/v1/videos/$id');
  }

  // ==================== 平台相关 ====================

  /// 获取支持的平台
  Future<AppHttpResponse<dynamic>> getSupportedPlatforms() {
    Logger.d('Getting supported platforms');
    return get('/api/v1/platforms');
  }

  /// 获取热门视频
  Future<AppHttpResponse<dynamic>> getTrendingVideos() {
    Logger.d('Getting trending videos');
    return get('/api/v1/videos/trending');
  }

  // ==================== 会员相关 ====================

  /// 获取会员套餐
  Future<AppHttpResponse<dynamic>> getMembershipPlans() {
    Logger.d('Getting membership plans');
    return get('/api/v1/membership/plans');
  }

  /// 获取积分套餐
  Future<AppHttpResponse<dynamic>> getCreditsPackages() {
    Logger.d('Getting credit amounts');
    return get('/api/v1/credit_amount/active/list');
  }

  Future<AppHttpResponse<dynamic>> getPaymentMethods() =>
      get('/api/v1/payments/methods');

  // ==================== 订单相关 ====================

  /// 创建订单
  Future<AppHttpResponse<dynamic>> createOrder(
      String packageId, String paymentMethod,
      {String currency = 'CNY'}) {
    Logger.d('Creating order: $packageId, $paymentMethod, $currency');
    return post('/api/v1/payments/create', null, query: {
      'credit_amount_id': packageId,
      'payment_method': paymentMethod,
      'currency': currency,
    });
  }

  /// 获取订单状态
  Future<AppHttpResponse<dynamic>> getOrderStatus(String orderId) {
    Logger.d('Getting order status: $orderId');
    return get('/api/v1/payments/status/$orderId');
  }

  /// 验证支付
  Future<AppHttpResponse<dynamic>> verifyPayment(Map<String, dynamic> data) {
    Logger.d('Verifying payment');
    return getOrderStatus(data['order_id'].toString());
  }

  /// 获取交易记录
  Future<AppHttpResponse<dynamic>> getTransactions(
      {int offset = 0, int limit = 10}) {
    Logger.d('Getting transactions');
    return get('/api/v1/payments/history', query: {
      'page': (offset ~/ limit + 1).toString(),
      'limit': limit.toString(),
    });
  }

  /// 获取支付回调
  Future<AppHttpResponse<dynamic>> getPaymentCallback(
      String provider, Map<String, dynamic> data) {
    Logger.d('Getting payment callback: $provider');
    return post('/api/v1/payments/webhook/$provider', data);
  }

  /// 发送重置密码邮件
  Future<AppHttpResponse<dynamic>> sendResetPasswordEmail(String email) {
    Logger.d('Sending reset password email: $email');
    return post('/api/v1/auth/reset-password', {
      'email': email,
    });
  }

  /// 获取支付宝支付参数
  Future<AppHttpResponse<dynamic>> getAlipayParams(String orderId) {
    Logger.d('Getting Alipay params: $orderId');
    return get('/api/v1/payments/alipay/$orderId');
  }

  /// 获取微信支付参数
  Future<AppHttpResponse<dynamic>> getWechatPayParams(String orderId) {
    Logger.d('Getting WeChat Pay params: $orderId');
    return get('/api/v1/payments/wechat-pay/$orderId');
  }

  /// 获取用户积分
  Future<AppHttpResponse<dynamic>> getUserCredits() {
    Logger.d('Getting user credits');
    return get('/api/v1/credits/');
  }

  /// 获取用户积分历史
  Future<AppHttpResponse<dynamic>> getUserCreditsHistory(
      {int offset = 1, int limit = 20}) {
    Logger.d('Getting user credits history');
    return get('/api/v1/credits/history', query: {
      'offset': offset.toString(),
      'limit': limit.toString(),
    });
  }

  /// 添加用户积分
  Future<AppHttpResponse<dynamic>> addUserCredits(int credits, String action,
      {String? description}) {
    Logger.d('Adding user credits: $credits, $action');
    final Map<String, dynamic> query = {
      'credits': credits.toString(),
      'action': action,
    };
    if (description != null) {
      query['description'] = description;
    }
    return post('/api/v1/credits/add', null, query: query);
  }

  /// 扣除用户积分
  Future<AppHttpResponse<dynamic>> deductUserCredits(int credits, String action,
      {String? description}) {
    Logger.d('Deducting user credits: $credits, $action');
    final Map<String, dynamic> query = {
      'credits': credits.toString(),
      'action': action,
    };
    if (description != null) {
      query['description'] = description;
    }
    return post('/api/v1/credits/deduct', null, query: query);
  }

  /// 获取积分套餐列表
  Future<AppHttpResponse<dynamic>> getCreditAmounts() {
    Logger.d('Getting credit amounts');
    return get('/api/v1/credit_amount/active/list');
  }

  /// 获取积分套餐详情
  Future<AppHttpResponse<dynamic>> getCreditAmount(int id) {
    Logger.d('Getting credit amount: $id');
    return get('/api/v1/credit_amount/$id');
  }

  /// 提交反馈
  Future<AppHttpResponse<dynamic>> submitFeedback(String content,
      {String? name, String? email, String type = 'bug'}) {
    Logger.d('Submitting feedback');
    final Map<String, dynamic> data = {
      'content': content,
      'type': type,
    };
    if (name != null) {
      data['name'] = name;
    }
    if (email != null) {
      data['email'] = email;
    }
    return post('/api/v1/feedback/', data);
  }

  // ==================== 任务相关 ====================

  /// 创建视频转换任务
  Future<AppHttpResponse<dynamic>> createConvertTask(
      String title, int creditsCost,
      {String? description,
      String? inputUrl,
      Map<String, dynamic>? inputParams,
      String? outputFormat}) {
    Logger.d('Creating convert task: $title');
    final Map<String, dynamic> data = {
      'title': title,
      'credits_cost': creditsCost,
    };
    if (description != null) {
      data['description'] = description;
    }
    if (inputUrl != null) {
      data['input_url'] = inputUrl;
    }
    if (inputParams != null) {
      data['input_params'] = inputParams;
    }
    if (outputFormat != null) {
      data['output_format'] = outputFormat;
    }
    return post('/api/v1/tasks/convert', data);
  }

  /// 创建视频生成任务
  Future<AppHttpResponse<dynamic>> createGenerateTask(
      String title, int creditsCost,
      {String? description,
      String? inputUrl,
      Map<String, dynamic>? inputParams,
      String? outputFormat}) {
    Logger.d('Creating generate task: $title');
    final Map<String, dynamic> data = {
      'title': title,
      'credits_cost': creditsCost,
    };
    if (description != null) {
      data['description'] = description;
    }
    if (inputUrl != null) {
      data['input_url'] = inputUrl;
    }
    if (inputParams != null) {
      data['input_params'] = inputParams;
    }
    if (outputFormat != null) {
      data['output_format'] = outputFormat;
    }
    return post('/api/v1/tasks/generate', data);
  }

  /// 获取任务列表
  Future<AppHttpResponse<dynamic>> getTaskList({
    int skip = 0,
    int limit = 10,
    String? taskType,
  }) {
    Logger.d('Getting task list');
    final Map<String, dynamic> query = {
      'skip': skip.toString(),
      'limit': limit.toString(),
    };
    if (taskType != null) {
      query['task_type'] = taskType;
    }
    return get('/api/v1/tasks/list', query: query);
  }

  /// 获取任务详情
  Future<AppHttpResponse<dynamic>> getTaskDetail(int taskId) {
    Logger.d('Getting task detail: $taskId');
    return get('/api/v1/tasks/$taskId');
  }

  /// 取消任务
  Future<AppHttpResponse<dynamic>> cancelTask(int taskId) {
    Logger.d('Canceling task: $taskId');
    return delete('/api/v1/tasks/$taskId');
  }

  /// 创建视频
  Future<AppHttpResponse<dynamic>> createVideo(Map<String, dynamic> videoData) {
    Logger.d('Creating video');
    return post('/api/v1/videos/', videoData);
  }

  /// 删除视频
  Future<AppHttpResponse<dynamic>> deleteVideo(int id) {
    Logger.d('Deleting video: $id');
    return delete('/api/v1/videos/$id');
  }

  /// 获取视频历史
  Future<AppHttpResponse<dynamic>> getVideoHistory(
      {int offset = 1, int limit = 20}) {
    Logger.d('Getting video history');
    return get('/api/v1/videos/history', query: {
      'offset': offset.toString(),
      'limit': limit.toString(),
    });
  }
}
