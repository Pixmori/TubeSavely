import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../../core/providers/app_provider_container.dart';
import '../../../core/providers/app_services_providers.dart' as providers;
import '../../../data/providers/api_provider.dart';
import '../../../data/providers/app_http_response.dart';
import '../../../utils/logger.dart';

/// API测试控制器
class ApiTestController extends ChangeNotifier {
  final ApiProvider _apiProvider;

  ApiTestController({ApiProvider? apiProvider})
      : _apiProvider =
            apiProvider ?? appProviderContainer.read(providers.apiProvider) {
    updateParamsForSelectedApi();
  }

  bool isLoading = false;
  String apiResponse = '';
  String selectedApi = '获取用户信息';
  final Map<String, dynamic> apiParams = <String, dynamic>{};
  final Map<String, TextEditingController> paramControllers = {};

  final List<String> apiList = [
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
  void dispose() {
    for (final controller in paramControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  TextEditingController getControllerForParam(String key) {
    if (!paramControllers.containsKey(key)) {
      paramControllers[key] = TextEditingController(
        text: apiParams[key]?.toString() ?? '',
      );
    }
    return paramControllers[key]!;
  }

  void setSelectedApi(String value) {
    selectedApi = value;
    updateParamsForSelectedApi();
  }

  void updateParamsForSelectedApi() {
    apiParams.clear();

    switch (selectedApi) {
      case '获取用户信息':
        break;
      case '更新用户信息':
        apiParams['username'] = '';
        apiParams['email'] = '';
        break;
      case '上传用户头像':
        apiParams['filePath'] = '';
        break;
      case '解析视频':
        apiParams['url'] = '';
        break;
      case '获取用户积分':
        break;
      case '获取积分历史':
        apiParams['offset'] = 1;
        apiParams['limit'] = 20;
        break;
      case '添加用户积分':
        apiParams['credits'] = 100;
        apiParams['action'] = 'test';
        apiParams['description'] = '测试添加积分';
        break;
      case '扣除用户积分':
        apiParams['credits'] = 10;
        apiParams['action'] = 'test';
        apiParams['description'] = '测试扣除积分';
        break;
      case '获取积分套餐':
        break;
      case '创建订单':
        apiParams['packageId'] = '';
        apiParams['paymentMethod'] = 'alipay';
        apiParams['currency'] = 'CNY';
        break;
      case '获取订单状态':
        apiParams['orderId'] = '';
        break;
      case '获取交易记录':
        apiParams['offset'] = 0;
        apiParams['limit'] = 10;
        break;
      case '获取视频历史':
        apiParams['offset'] = 1;
        apiParams['limit'] = 20;
        break;
      case '创建视频转换任务':
        apiParams['title'] = '测试转换任务';
        apiParams['creditsCost'] = 10;
        apiParams['description'] = '测试描述';
        apiParams['inputUrl'] = '';
        apiParams['outputFormat'] = 'mp4';
        break;
      case '创建视频生成任务':
        apiParams['title'] = '测试生成任务';
        apiParams['creditsCost'] = 20;
        apiParams['description'] = '测试描述';
        apiParams['inputUrl'] = '';
        apiParams['outputFormat'] = 'mp4';
        break;
      case '获取任务列表':
        apiParams['skip'] = 0;
        apiParams['limit'] = 10;
        apiParams['taskType'] = '';
        break;
      case '获取任务详情':
        apiParams['taskId'] = 0;
        break;
      case '取消任务':
        apiParams['taskId'] = 0;
        break;
      case '创建视频':
        apiParams['title'] = '测试视频';
        apiParams['url'] = '';
        apiParams['thumbnail'] = '';
        break;
      case '删除视频':
        apiParams['id'] = 0;
        break;
    }

    paramControllers.forEach((key, controller) {
      if (!apiParams.containsKey(key)) {
        controller.text = '';
      } else {
        controller.text = apiParams[key]?.toString() ?? '';
      }
    });
    notifyListeners();
  }

  Map<String, dynamic> getParamsFromControllers() {
    final Map<String, dynamic> params = {};

    apiParams.forEach((key, value) {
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
      isLoading = true;
      notifyListeners();

      final params = getParamsFromControllers();
      AppHttpResponse<dynamic> response;

      switch (selectedApi) {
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
          apiResponse = '上传头像需要文件选择器，请在应用中测试';
          isLoading = false;
          notifyListeners();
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
            taskType: params['taskType'].isEmpty ? null : params['taskType'],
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
          apiResponse = '未知API: $selectedApi';
          isLoading = false;
          notifyListeners();
          return;
      }

      _formatResponse(response);
    } catch (e) {
      Logger.e('API测试错误: $e');
      apiResponse = '错误: $e';
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  void _formatResponse(AppHttpResponse<dynamic> response) {
    final buffer = StringBuffer();

    buffer.writeln('状态码: ${response.statusCode}');
    buffer.writeln('状态文本: ${response.statusText}');
    buffer.writeln('');

    if (response.bodyString != null) {
      try {
        final json = jsonDecode(response.bodyString!);
        final prettyJson = const JsonEncoder.withIndent('  ').convert(json);
        buffer.writeln('响应体:');
        buffer.writeln(prettyJson);
      } catch (e) {
        buffer.writeln('响应体:');
        buffer.writeln(response.bodyString);
      }
    } else {
      buffer.writeln('响应体为空');
    }

    apiResponse = buffer.toString();
  }
}

final apiTestProvider = ChangeNotifierProvider.autoDispose<ApiTestController>(
  (ref) => ApiTestController(
    apiProvider: ref.read(providers.apiProvider),
  ),
);
