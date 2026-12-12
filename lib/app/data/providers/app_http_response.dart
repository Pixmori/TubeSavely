import 'dart:convert';

/// 框架无关的 HTTP 状态封装，兼容原 GetX Response.status 语义。
class AppHttpStatus {
  final int? code;

  const AppHttpStatus(this.code);

  bool get isOk => code != null && code! >= 200 && code! < 300;
  bool get isUnauthorized => code == 401;
  bool get hasError => !isOk;
}

/// 框架无关的 HTTP 响应包装类，替代 GetConnect 的 Response。
class AppHttpResponse<T> {
  final int? statusCode;
  final String? statusText;
  final T? body;
  final String? bodyString;
  final Map<String, List<String>>? headers;

  const AppHttpResponse({
    this.statusCode,
    this.statusText,
    this.body,
    this.bodyString,
    this.headers,
  });

  AppHttpStatus get status => AppHttpStatus(statusCode);
  bool get isOk => status.isOk;
  bool get isUnauthorized => status.isUnauthorized;

  factory AppHttpResponse.fromDio({
    required int? statusCode,
    required String? statusMessage,
    required dynamic data,
    Map<String, List<String>>? headers,
  }) {
    String? rawBodyString;
    if (data is String) {
      rawBodyString = data;
    } else if (data != null) {
      try {
        rawBodyString = jsonEncode(data);
      } catch (_) {
        rawBodyString = data.toString();
      }
    }

    return AppHttpResponse<T>(
      statusCode: statusCode,
      statusText: statusMessage,
      body: data as T?,
      bodyString: rawBodyString,
      headers: headers,
    );
  }
}
