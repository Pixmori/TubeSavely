import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/app_strings.dart';
import '../../../core/providers/app_services_providers.dart' as providers;
import '../../../data/providers/api_provider.dart';
import '../../../data/providers/app_http_response.dart';
import '../../../utils/logger.dart';

class ApiTestState {
  final bool isLoading;
  final String apiResponse;
  final String selectedApi;
  final Map<String, dynamic> apiParams;

  const ApiTestState({
    this.isLoading = false,
    this.apiResponse = '',
    this.selectedApi = '获取用户信息',
    this.apiParams = const {},
  });

  ApiTestState copyWith({
    bool? isLoading,
    String? apiResponse,
    String? selectedApi,
    Map<String, dynamic>? apiParams,
  }) {
    return ApiTestState(
      isLoading: isLoading ?? this.isLoading,
      apiResponse: apiResponse ?? this.apiResponse,
      selectedApi: selectedApi ?? this.selectedApi,
      apiParams: apiParams ?? this.apiParams,
    );
  }
}

/// API测试 Notifier
class ApiTestNotifier extends Notifier<ApiTestState> {
  ApiProvider get _apiProvider => ref.read(providers.apiProvider);

  final Map<String, TextEditingController> paramControllers = {};

  final List<String> apiList = const [
    '获取用户信息',
    '更新用户信息',
    '上传用户头像',
    '解析视频',
    '获取用户积分',
    '获取积分历史',
    '添加用户积分',
    '扣除用户积分',
    '获取积分套餐',
    '创建订单',
    '获取订单状态',
    '获取交易记录',
    '获取视频历史',
    '创建视频转换任务',
    '创建视频生成任务',
    '获取任务列表',
    '获取任务详情',
    '取消任务',
    '创建视频',
    '删除视频',
  ];

  @override
  ApiTestState build() {
    ref.onDispose(() {
      for (final controller in paramControllers.values) {
        controller.dispose();
      }
      paramControllers.clear();
    });
    return ApiTestState(apiParams: _paramsForApi('获取用户信息'));
  }

  TextEditingController getControllerForParam(String key) {
    if (!paramControllers.containsKey(key)) {
      paramControllers[key] = TextEditingController(
        text: state.apiParams[key]?.toString() ?? '',
      );
    }
    return paramControllers[key]!;
  }

  void setSelectedApi(String value) {
    final nextParams = _paramsForApi(value);
    paramControllers.forEach((key, controller) {
      controller.text = nextParams[key]?.toString() ?? '';
    });
    state = state.copyWith(selectedApi: value, apiParams: nextParams);
  }

  Map<String, dynamic> _paramsForApi(String apiName) {
    switch (apiName) {
      case '获取用户信息':
      case '获取用户积分':
      case '获取积分套餐':
        return const {};
      case '更新用户信息':
        return const {'username': '', 'email': ''};
      case '上传用户头像':
        return const {'filePath': ''};
      case '解析视频':
        return const {'url': ''};
      case '获取积分历史':
      case '获取视频历史':
        return const {'offset': 1, 'limit': 20};
      case '添加用户积分':
        return const {
          'credits': 100,
          'action': 'test',
          'description': '测试添加积分',
        };
      case '扣除用户积分':
        return const {
          'credits': 10,
          'action': 'test',
          'description': '测试扣除积分',
        };
      case '创建订单':
        return const {
          'packageId': '',
          'paymentMethod': 'alipay',
          'currency': 'CNY',
        };
      case '获取订单状态':
        return const {'orderId': ''};
      case '获取交易记录':
        return const {'offset': 0, 'limit': 10};
      case '创建视频转换任务':
        return const {
          'title': '测试转换任务',
          'creditsCost': 10,
          'description': '测试描述',
          'inputUrl': '',
          'outputFormat': 'mp4',
        };
      case '创建视频生成任务':
        return const {
          'title': '测试生成任务',
          'creditsCost': 20,
          'description': '测试描述',
          'inputUrl': '',
          'outputFormat': 'mp4',
        };
      case '获取任务列表':
        return const {'skip': 0, 'limit': 10, 'taskType': ''};
      case '获取任务详情':
      case '取消任务':
        return const {'taskId': 0};
      case '创建视频':
        return const {'title': '测试视频', 'url': '', 'thumbnail': ''};
      case '删除视频':
        return const {'id': 0};
      default:
        return const {};
    }
  }

  Map<String, dynamic> getParamsFromControllers() {
    final Map<String, dynamic> params = {};
    state.apiParams.forEach((key, value) {
      if (paramControllers.containsKey(key)) {
        final text = paramControllers[key]!.text;
        if (value is int) {
          params[key] = int.tryParse(text) ?? value;
        } else if (value is double) {
          params[key] = double.tryParse(text) ?? value;
        } else {
          params[key] = text;
        }
      } else {
        params[key] = value;
      }
    });
    return params;
  }

  Future<void> sendApiRequest() async {
    try {
      state = state.copyWith(isLoading: true);

      final params = getParamsFromControllers();
      AppHttpResponse<dynamic> response;

      switch (state.selectedApi) {
        case '获取用户信息':
          response = await _apiProvider.getUserInfo();
          break;
        case '更新用户信息':
          response = await _apiProvider.updateUserInfo({
            'username': params['username'],
            'email': params['email'],
          });
          break;
        case '上传用户头像':
          state = state.copyWith(
            apiResponse: AppStrings.tr('api_test_upload_avatar_hint'),
            isLoading: false,
          );
          return;
        case '解析视频':
          response = await _apiProvider.parseVideo(params['url']);
          break;
        case '获取用户积分':
          response = await _apiProvider.getUserCredits();
          break;
        case '获取积分历史':
          response = await _apiProvider.getUserCreditsHistory(
            offset: params['offset'],
            limit: params['limit'],
          );
          break;
        case '添加用户积分':
          response = await _apiProvider.addUserCredits(
            params['credits'],
            params['action'],
            description: params['description'],
          );
          break;
        case '扣除用户积分':
          response = await _apiProvider.deductUserCredits(
            params['credits'],
            params['action'],
            description: params['description'],
          );
          break;
        case '获取积分套餐':
          response = await _apiProvider.getCreditAmounts();
          break;
        case '创建订单':
          response = await _apiProvider.createOrder(
            params['packageId'],
            params['paymentMethod'],
            currency: params['currency'],
          );
          break;
        case '获取订单状态':
          response = await _apiProvider.getOrderStatus(params['orderId']);
          break;
        case '获取交易记录':
          response = await _apiProvider.getTransactions(
            offset: params['offset'],
            limit: params['limit'],
          );
          break;
        case '获取视频历史':
          response = await _apiProvider.getVideoHistory(
            offset: params['offset'],
            limit: params['limit'],
          );
          break;
        case '创建视频转换任务':
          response = await _apiProvider.createConvertTask(
            params['title'],
            params['creditsCost'],
            description: params['description'],
            inputUrl: params['inputUrl'],
            outputFormat: params['outputFormat'],
          );
          break;
        case '创建视频生成任务':
          response = await _apiProvider.createGenerateTask(
            params['title'],
            params['creditsCost'],
            description: params['description'],
            inputUrl: params['inputUrl'],
            outputFormat: params['outputFormat'],
          );
          break;
        case '获取任务列表':
          response = await _apiProvider.getTaskList(
            skip: params['skip'],
            limit: params['limit'],
            taskType:
                (params['taskType'] as String).isEmpty ? null : params['taskType'],
          );
          break;
        case '获取任务详情':
          response = await _apiProvider.getTaskDetail(params['taskId']);
          break;
        case '取消任务':
          response = await _apiProvider.cancelTask(params['taskId']);
          break;
        case '创建视频':
          response = await _apiProvider.createVideo({
            'title': params['title'],
            'url': params['url'],
            'thumbnail': params['thumbnail'],
          });
          break;
        case '删除视频':
          response = await _apiProvider.deleteVideo(params['id']);
          break;
        default:
          state = state.copyWith(
            apiResponse: AppStrings.tr('api_test_unknown_api', params: {'api': state.selectedApi}),
            isLoading: false,
          );
          return;
      }

      state = state.copyWith(apiResponse: _formatResponse(response));
    } catch (e) {
      Logger.e('API测试错误: $e');
      state = state.copyWith(apiResponse: AppStrings.tr('api_test_error_prefix', params: {'error': '$e'}));
    } finally {
      state = state.copyWith(isLoading: false);
    }
  }

  String _formatResponse(AppHttpResponse<dynamic> response) {
    final buffer = StringBuffer();
    buffer.writeln(AppStrings.tr('api_test_status_code', params: {
      'code': response.statusCode?.toString() ?? '—',
    }));
    buffer.writeln(AppStrings.tr('api_test_status_text', params: {'text': '${response.statusText}'}));
    buffer.writeln('');

    if (response.bodyString != null) {
      try {
        final json = jsonDecode(response.bodyString!);
        final prettyJson = const JsonEncoder.withIndent('  ').convert(json);
        buffer.writeln(AppStrings.tr('api_test_body'));
        buffer.writeln(prettyJson);
      } catch (e) {
        buffer.writeln(AppStrings.tr('api_test_body'));
        buffer.writeln(response.bodyString);
      }
    } else {
      buffer.writeln(AppStrings.tr('api_test_body_empty'));
    }
    return buffer.toString();
  }
}

final apiTestProvider =
    NotifierProvider.autoDispose<ApiTestNotifier, ApiTestState>(
  ApiTestNotifier.new,
);
