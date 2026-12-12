import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../../theme/app_colors.dart';
import '../../../theme/app_text_styles.dart';
import '../../../widgets/adaptive/adaptive_scaffold.dart';
import '../controllers/api_test_controller.dart';

/// API测试页面
class ApiTestView extends ConsumerWidget {
  const ApiTestView({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.watch(apiTestProvider);

    return AdaptiveScaffold(
      appBar: AppBar(
        title: Text(
          'API测试',
          style: AppTextStyles.titleLarge,
        ),
        centerTitle: true,
        elevation: 0,
      ),
      cupertinoNavBar: const CupertinoNavigationBar(
        middle: Text('API测试'),
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.all(16.w),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildApiTestSection(controller),
            SizedBox(height: 16.h),
            _buildApiResponseSection(controller),
          ],
        ),
      ),
    );
  }

  /// 构建API测试区域
  Widget _buildApiTestSection(ApiTestController controller) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12.r),
      ),
      child: Padding(
        padding: EdgeInsets.all(16.w),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'API测试',
              style: AppTextStyles.titleMedium.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            SizedBox(height: 16.h),
            _buildApiSelector(controller),
            SizedBox(height: 16.h),
            _buildApiParamsSection(controller),
            SizedBox(height: 16.h),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: controller.isLoading
                    ? null
                    : controller.sendApiRequest,
                child: controller.isLoading
                    ? SizedBox(
                        width: 20.w,
                        height: 20.w,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.w,
                          valueColor: const AlwaysStoppedAnimation<Color>(
                            Colors.white,
                          ),
                        ),
                      )
                    : const Text('发送请求'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 构建API选择器
  Widget _buildApiSelector(ApiTestController controller) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '选择API',
          style: AppTextStyles.bodyMedium.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        SizedBox(height: 8.h),
        DropdownButtonFormField<String>(
          value: controller.selectedApi,
          decoration: const InputDecoration(
            labelText: 'API接口',
            border: OutlineInputBorder(),
          ),
          items: controller.apiList
              .map((api) => DropdownMenuItem(
                    value: api,
                    child: Text(api),
                  ))
              .toList(),
          onChanged: (value) {
            if (value != null) {
              controller.setSelectedApi(value);
            }
          },
        ),
      ],
    );
  }

  /// 构建API参数区域
  Widget _buildApiParamsSection(ApiTestController controller) {
    final params = controller.apiParams;

    if (params.isEmpty) {
      return Text(
        '该API不需要参数',
        style: AppTextStyles.bodyMedium,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '参数',
          style: AppTextStyles.bodyMedium.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        SizedBox(height: 8.h),
        ...params.entries.map(
          (entry) => _buildParamField(controller, entry.key, entry.value),
        ),
      ],
    );
  }

  /// 构建参数输入字段
  Widget _buildParamField(
    ApiTestController controller,
    String key,
    dynamic defaultValue,
  ) {
    return Padding(
      padding: EdgeInsets.only(bottom: 8.h),
      child: TextField(
        controller: controller.getControllerForParam(key),
        decoration: InputDecoration(
          labelText: key,
          hintText: defaultValue?.toString() ?? '',
          border: const OutlineInputBorder(),
        ),
      ),
    );
  }

  /// 构建API响应区域
  Widget _buildApiResponseSection(ApiTestController controller) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12.r),
      ),
      child: Padding(
        padding: EdgeInsets.all(16.w),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '响应结果',
              style: AppTextStyles.titleMedium.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            SizedBox(height: 8.h),
            Container(
              width: double.infinity,
              padding: EdgeInsets.all(8.w),
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                borderRadius: BorderRadius.circular(8.r),
                border: Border.all(color: Colors.grey.shade300),
              ),
              constraints: BoxConstraints(
                minHeight: 200.h,
                maxHeight: 400.h,
              ),
              child: Text(
                controller.apiResponse.isEmpty
                    ? '请发送请求...'
                    : controller.apiResponse,
                style: AppTextStyles.bodySmall.copyWith(
                  fontFamily: 'monospace',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
