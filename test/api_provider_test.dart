import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tubesavely/app/core/i18n/app_strings.dart';
import 'package:tubesavely/app/data/models/video_model.dart';
import 'package:tubesavely/app/data/providers/api_provider.dart';
import 'package:tubesavely/app/data/providers/app_http_response.dart';
import 'package:tubesavely/app/data/providers/storage_provider.dart';
import 'package:tubesavely/app/data/repositories/video_repository.dart';
import 'package:tubesavely/app/services/video_parser_service.dart';
import 'package:tubesavely/app/utils/constants.dart';

class _StubAdapter implements HttpClientAdapter {
  final Future<ResponseBody> Function(RequestOptions options) handler;
  RequestOptions? lastOptions;

  _StubAdapter(this.handler);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    lastOptions = options;
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonResponse(Map<String, dynamic> body, int statusCode) {
  return ResponseBody.fromString(
    jsonEncode(body),
    statusCode,
    headers: {
      Headers.contentTypeHeader: ['application/json; charset=utf-8'],
    },
  );
}

class _NoLocalStream extends VideoParserService {
  @override
  Future<VideoModel?> parseVideo(String url) async => null;
}

class _MemoryStorageProvider extends StorageProvider {
  String? token;

  @override
  Future<String?> getUserToken() async => token;

  @override
  Future<void> saveUserToken(String value) async {
    token = value;
  }

  @override
  Future<void> clearUserToken() async {
    token = null;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Constants initialization', () {
    expect(Constants.API_BASE_URL, 'https://api.tubesavely.com');
    expect(Constants.API_TIMEOUT, 15000);
  });

  group('ApiProvider Dio integration', () {
    late _MemoryStorageProvider storage;
    late Dio dio;
    late Dio parseDio;
    late _StubAdapter mainAdapter;
    late _StubAdapter parseAdapter;
    late ApiProvider apiProvider;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      storage = _MemoryStorageProvider();
      await storage.init();

      dio = Dio(
        BaseOptions(
          baseUrl: Constants.API_BASE_URL,
          validateStatus: (_) => true,
        ),
      );
      parseDio = Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 25),
          receiveTimeout: const Duration(seconds: 45),
          validateStatus: (_) => true,
        ),
      );

      mainAdapter = _StubAdapter(
        (options) async => _jsonResponse(
          {'code': 200, 'msg': 'ok', 'data': {'id': 1}},
          200,
        ),
      );
      parseAdapter = _StubAdapter(
        (options) async => _jsonResponse(
          {'code': 200, 'msg': 'parsed', 'data': {'title': 'Demo'}},
          200,
        ),
      );
      dio.httpClientAdapter = mainAdapter;
      parseDio.httpClientAdapter = parseAdapter;

      apiProvider = ApiProvider(
        storageProvider: storage,
        dio: dio,
        parseDio: parseDio,
      );
    });

    test('injects Bearer token and unwraps handleResponse', () async {
      apiProvider.setAuthToken('jwt-123');
      final response = await apiProvider.getUserInfo();

      expect(response.status.isOk, isTrue);
      expect(mainAdapter.lastOptions?.headers['Authorization'], 'Bearer jwt-123');

      final parsed = apiProvider.handleResponse<Map<String, dynamic>>(response);
      expect(parsed.isSuccess, isTrue);
      expect(parsed.data?['id'], 1);
    });

    test('401 clears token and invokes unauthorized handler once', () async {
      storage.token = 'stored-token';
      apiProvider.setAuthToken('stored-token');
      int handlerCalls = 0;
      apiProvider.setUnauthorizedHandler(() async {
        handlerCalls++;
      });

      dio.httpClientAdapter = _StubAdapter(
        (options) async => _jsonResponse({'code': 401, 'msg': 'expired'}, 401),
      );

      final response = await apiProvider.getUserInfo();
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(response.status.isUnauthorized, isTrue);
      expect(storage.token, isNull);
      expect(handlerCalls, 1);
    });

    for (final parse in [false, true]) {
      test('a late 401 preserves the new session (parse: $parse)', () async {
        await apiProvider.saveAuthToken('old-session');
        final started = Completer<void>();
        final reply = Completer<ResponseBody>();
        final client = parse ? parseDio : dio;
        client.httpClientAdapter = _StubAdapter((options) {
          expect(options.headers['Authorization'], 'Bearer old-session');
          started.complete();
          return reply.future;
        });
        var cleared = false;
        apiProvider.setUnauthorizedHandler(() async => cleared = true);
        final request = parse
            ? apiProvider.parseVideo('https://example.com/video')
            : apiProvider.getUserInfo();
        await started.future;
        await apiProvider.saveAuthToken('new-session');
        reply.complete(_jsonResponse({'code': 401}, 401));

        expect((await request).status.isUnauthorized, isTrue);
        await Future<void>.delayed(Duration.zero);
        expect(storage.token, 'new-session');
        expect(cleared, isFalse);
      });
    }

    test('parseVideo sends the token and a request ID for each attempt', () async {
      storage.token = 'parse-token';
      final response = await apiProvider.parseVideo('https://youtu.be/abc');

      expect(response.status.isOk, isTrue);
      expect(parseAdapter.lastOptions?.queryParameters['url'],
          'https://youtu.be/abc');
      expect(parseAdapter.lastOptions?.headers['Authorization'],
          'Bearer parse-token');
      final id = parseAdapter.lastOptions!.headers['X-Request-ID'];
      expect(id, isNotEmpty);
      await apiProvider.parseVideo('https://youtu.be/abc');
      expect(parseAdapter.lastOptions!.headers['X-Request-ID'], isNot(id));
    });

    test('parse distinguishes transport failures from HTTP and API errors', () async {
      final repository = VideoRepository(
        apiProvider: apiProvider,
        storageProvider: storage,
        videoParserService: _NoLocalStream(),
      );
      const url = 'https://youtu.be/abcdefghijk';
      for (final entry in {
        DioExceptionType.receiveTimeout: 'parse_timeout',
        DioExceptionType.connectionError: 'parse_connection_failed',
      }.entries) {
        parseDio.httpClientAdapter = _StubAdapter((options) async {
          throw DioException(requestOptions: options, type: entry.key);
        });
        final response = await apiProvider.parseVideo(url);
        expect(response.statusCode, isNull);
        await expectLater(
          repository.parseVideo(url),
          throwsA(isA<StateError>().having(
            (e) => e.message, 'message', AppStrings.tr(entry.value),
          )),
        );
      }
      for (final status in [200, 500]) {
        parseDio.httpClientAdapter = _StubAdapter((options) async =>
            _jsonResponse({'code': 500, 'msg': 'Server error'}, status));
        await expectLater(
          repository.parseVideo(url),
          throwsA(isA<StateError>().having(
            (e) => e.message, 'message', 'Server error',
          )),
        );
      }
      parseDio.httpClientAdapter = parseAdapter;
      expect((await repository.parseVideo(url))?.title, 'Demo');
    });

    test('handleResponse returns error on non-200 business code', () {
      const response = AppHttpResponse<dynamic>(
        statusCode: 200,
        statusText: 'OK',
        body: {'code': 422, 'msg': 'invalid url', 'data': null},
      );
      final result = apiProvider.handleResponse<dynamic>(response);
      expect(result.isSuccess, isFalse);
      expect(result.code, 422);
      expect(result.message, 'invalid url');
    });
  });
}
