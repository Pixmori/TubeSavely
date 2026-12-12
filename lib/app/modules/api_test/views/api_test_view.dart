import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../../core/i18n/app_strings.dart';
import '../../../core/i18n/locale_provider.dart';
import '../../../theme/app_text_styles.dart';
import '../../../widgets/adaptive/adaptive_scaffold.dart';
import '../controllers/api_test_controller.dart';

/// API测试页面
class ApiTestView extends ConsumerWidget {
  const ApiTestView({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(localeProvider);
    final state = ref.watch(apiTestProvider);
    final notifier = ref.read(apiTestProvider.notifier);

    return AdaptiveScaffold(
      appBar: AppBar(
        title: Text(
          AppStrings.tr('api_test_title'),
          style: AppTextStyles.titleLarge,
        ),
        centerTitle: true,
        elevation: 0,
      ),
      cupertinoNavBar: CupertinoNavigationBar(
        middle: Text(AppStrings.tr('api_test_title')),
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.all(16.w),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildApiTestSection(state, notifier),
            SizedBox(height: 16.h),
            _buildApiResponseSection(state),
          ],
        ),
      ),
    );
  }

  /// 构建API测试区域
  Widget _buildApiTestSection(ApiTestState state, ApiTestNotifier notifier) {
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
              AppStrings.tr('api_test_title'),
              style: AppTextStyles.titleMedium.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            SizedBox(height: 16.h),
            _buildApiSelector(state, notifier),
            SizedBox(height: 16.h),
            _buildApiParamsSection(state, notifier),
            SizedBox(height: 16.h),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: state.isLoading ? null : notifier.sendApiRequest,
                child: state.isLoading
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
                    : Text(AppStrings.tr('dev_send_request')),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 构建API选择器
  Widget _buildApiSelector(ApiTestState state, ApiTestNotifier notifier) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          AppStrings.tr('api_test_select'),
          style: AppTextStyles.bodyMedium.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        SizedBox(height: 8.h),
        DropdownButtonFormField<String>(
          value: state.selectedApi,
          decoration: InputDecoration(
            labelText: AppStrings.tr('api_test_interface'),
            border: const OutlineInputBorder(),
          ),
          items: notifier.apiList
              .map((api) => DropdownMenuItem(
                    value: api,
                    child: Text(api),
                  ))
              .toList(),
          onChanged: (value) {
            if (value != null) {
              notifier.setSelectedApi(value);
            }
          },
        ),
      ],
    );
  }

  /// 构建API参数区域
  Widget _buildApiParamsSection(ApiTestState state, ApiTestNotifier notifier) {
    final params = state.apiParams;

    if (params.isEmpty) {
      return Text(
        AppStrings.tr('api_test_no_params'),
        style: AppTextStyles.bodyMedium,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          AppStrings.tr('api_test_params'),
          style: AppTextStyles.bodyMedium.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        SizedBox(height: 8.h),
        ...params.entries.map(
          (entry) => _buildParamField(notifier, entry.key, entry.value),
        ),
      ],
    );
  }

  /// 构建参数输入字段
  Widget _buildParamField(
    ApiTestNotifier notifier,
    String key,
    dynamic defaultValue,
  ) {
    return Padding(
      padding: EdgeInsets.only(bottom: 8.h),
      child: TextField(
        controller: notifier.getControllerForParam(key),
        decoration: InputDecoration(
          labelText: key,
          hintText: defaultValue?.toString() ?? '',
          border: const OutlineInputBorder(),
        ),
      ),
    );
  }

  /// 构建API响应区域
  Widget _buildApiResponseSection(ApiTestState state) {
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
              AppStrings.tr('api_test_response'),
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
                state.apiResponse.isEmpty ? AppStrings.tr('dev_send_request_hint') : state.apiResponse,
                style: AppTextStyles.code,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
