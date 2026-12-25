import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../core/i18n/app_strings.dart';

Future<String> publishMediaOutput(File temporaryFile, String targetPath) async {
  final extension = p.extension(targetPath);
  final stem = p.withoutExtension(targetPath);
  for (var suffix = 0; ; suffix++) {
    final output = File(suffix == 0 ? targetPath : '$stem ($suffix)$extension');
    try {
      await output.create(exclusive: true);
    } on PathExistsException {
      continue;
    }
    try {
      return (await temporaryFile.rename(output.path)).path;
    } catch (_) {
      await output.delete();
      rethrow;
    }
  }
}

int _completeRangeLength(String? header, {required bool allowResume}) {
  final range = RegExp(
    r'^bytes (\d+)-(\d+)/(\d+)$',
    caseSensitive: false,
  ).firstMatch(header?.trim() ?? '');
  final start = int.tryParse(range?.group(1) ?? '');
  final end = int.tryParse(range?.group(2) ?? '');
  final total = int.tryParse(range?.group(3) ?? '');
  if (start == null ||
      end == null ||
      total == null ||
      start > end ||
      (!allowResume && start != 0) ||
      end != total - 1) {
    throw StateError(AppStrings.tr('dl_failed_retry'));
  }
  return total;
}

Future<int> validateDownloadedMedia(
  File file, {
  Map<String, String>? headers,
  bool partialResponse = false,
}) async {
  final length = await file.length();
  if (length == 0) throw StateError(AppStrings.tr('dl_failed_retry'));
  final contentType = headers?['content-type']?.toLowerCase() ?? '';
  final reader = await file.open();
  try {
    final bytes = await reader.read(512);
    final prefix = String.fromCharCodes(bytes)
        .replaceFirst(String.fromCharCodes(const [0xef, 0xbb, 0xbf]), '')
        .trimLeft()
        .toLowerCase();
    if (contentType.startsWith('text/') ||
        contentType.contains('json') ||
        prefix.startsWith('<') ||
        prefix.startsWith('#extm3u') ||
        bytes.every(
          (byte) =>
              byte == 9 ||
              byte == 10 ||
              byte == 13 ||
              (byte >= 32 && byte <= 126),
        ) ||
        prefix.startsWith('{') ||
        prefix.startsWith('[')) {
      throw StateError(AppStrings.tr('dl_html_content_error'));
    }
  } finally {
    await reader.close();
  }
  final expected = partialResponse
      ? _completeRangeLength(headers?['content-range'], allowResume: true)
      : headers?['content-encoding'] == null
      ? int.tryParse(headers?['content-length'] ?? '')
      : null;
  if (expected != null && expected != length) {
    throw StateError(AppStrings.tr('dl_failed_retry'));
  }
  return length;
}

Future<void> writeMediaResponse(
  http.StreamedResponse response,
  File file, {
  required void Function(int) onProgress,
  bool Function()? interrupted,
}) async {
  final partial = response.statusCode == 206;
  if (partial) {
    _completeRangeLength(response.headers['content-range'], allowResume: false);
  } else if (response.statusCode != 200) {
    throw StateError('Unexpected media response: HTTP ${response.statusCode}');
  }
  final sink = file.openWrite();
  var received = 0;
  var buffered = 0;
  try {
    await for (final chunk in response.stream.timeout(
      const Duration(seconds: 60),
    )) {
      if (interrupted?.call() == true) throw StateError('Download interrupted');
      sink.add(chunk);
      received += chunk.length;
      buffered += chunk.length;
      if (buffered >= 1024 * 1024) {
        await sink.flush();
        buffered = 0;
      }
      onProgress(received);
    }
    await sink.flush();
  } finally {
    await sink.close();
  }
  await validateDownloadedMedia(
    file,
    headers: response.headers,
    partialResponse: partial,
  );
}

Future<String> readMediaError(
  http.StreamedResponse response,
  String fallback,
) async {
  final body = <int>[];
  try {
    await for (final chunk in response.stream.timeout(
      const Duration(seconds: 10),
    )) {
      final remaining = 8192 - body.length;
      body.addAll(chunk.take(remaining));
      if (body.length >= 8192) break;
    }
    final decoded = jsonDecode(utf8.decode(body));
    if (decoded is Map)
      return (decoded['msg'] ?? decoded['detail'] ?? fallback).toString();
  } catch (_) {
    // The status code is sufficient when the response has no readable detail.
  }
  return fallback;
}
