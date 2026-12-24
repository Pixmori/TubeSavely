import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tubesavely/app/modules/more/providers/more_provider.dart';
import 'package:tubesavely/app/services/media_download_request.dart';
import 'package:tubesavely/app/services/video_player_service.dart';

void main() {
  for (final prefix in ['app', 'TubeSavely-Android']) {
    test('Android release link finds the matching ABI for $prefix APKs', () {
      final release = {
        'html_url': 'https://example.com/release',
        'assets': [
          {
            'name': '$prefix-arm64-v8a-release.apk',
            'browser_download_url': 'https://example.com/arm64.apk',
          },
          {
            'name': '$prefix-armeabi-v7a-release.apk',
            'browser_download_url': 'https://example.com/armv7.apk',
          },
        ],
      };
      expect(
        MoreNotifier.releaseDownloadUrl(release, ['-armeabi-v7a-release.apk']),
        'https://example.com/armv7.apk',
      );
      expect(
        MoreNotifier.releaseDownloadUrl(release, [
          '-arm64-v8a-release.apk',
          '-armeabi-v7a-release.apk',
        ]),
        'https://example.com/arm64.apk',
      );
      expect(
        MoreNotifier.releaseDownloadUrl(release, []),
        'https://example.com/release',
      );
    });
  }

  test(
    'release comparison uses app build number, not the GitHub run number',
    () {
      expect(
        MoreNotifier.compareVersions('v1.3.0+12-b24', '1.3.0+11'),
        greaterThan(0),
      );
      expect(MoreNotifier.compareVersions('v1.3.0+11-b24', '1.3.0+11'), 0);
      expect(
        MoreNotifier.compareVersions('v1.3.0+11-b24', '1.2.0+10'),
        greaterThan(0),
      );
      expect(
        MoreNotifier.compareVersions('v1.2.0+99-b24', '1.3.0+11'),
        lessThan(0),
      );
    },
  );

  test(
    'replacing playback preserves the newly prepared upstream request',
    () async {
      final upstream = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => upstream.close(force: true));
      var requests = 0;
      upstream.listen((request) async {
        expect(request.method, 'POST');
        await request.drain<void>();
        requests++;
        request.response.headers.contentType = ContentType('video', 'mp4');
        request.response.contentLength = 3;
        request.response.add([1, 2, 3]);
        await request.response.close();
      });

      final player = VideoPlayerService();
      addTearDown(player.onClose);
      final mediaRequest = MediaDownloadRequest(
        'http://127.0.0.1:${upstream.port}/download',
        const {'Content-Type': 'application/json'},
        const {'url': 'https://example.invalid/video'},
      );
      final previous = await player.registerRelayRequest(mediaRequest);
      final current = await player.registerRelayRequest(mediaRequest);
      expect(player.canSeek, isFalse);

      final client = HttpClient();
      addTearDown(() => client.close(force: true));
      final stale = await (await client.getUrl(Uri.parse(previous))).close();
      expect(stale.statusCode, HttpStatus.notFound);
      await stale.drain<void>();

      final positionRequest = await client.getUrl(Uri.parse(current));
      positionRequest.headers.set(HttpHeaders.rangeHeader, 'bytes=1-');
      final positionResponse = await positionRequest.close();
      expect(
        positionResponse.statusCode,
        HttpStatus.requestedRangeNotSatisfiable,
      );
      await positionResponse.drain<void>();

      final initialRequest = await client.getUrl(Uri.parse(current));
      initialRequest.headers.set(HttpHeaders.rangeHeader, 'bytes=0-');
      final response = await initialRequest.close();
      expect(response.statusCode, HttpStatus.ok);
      expect(response.headers.value(HttpHeaders.acceptRangesHeader), 'none');
      expect(await response.expand((bytes) => bytes).toList(), [1, 2, 3]);

      final repeated = await (await client.getUrl(Uri.parse(current))).close();
      expect(repeated.statusCode, HttpStatus.gone);
      await repeated.drain<void>();
      final seekRequest = await client.getUrl(Uri.parse(current));
      seekRequest.headers.set(HttpHeaders.rangeHeader, 'bytes=1-');
      final seekResponse = await seekRequest.close();
      expect(seekResponse.statusCode, HttpStatus.requestedRangeNotSatisfiable);
      await seekResponse.drain<void>();
      expect(requests, 2);
      await player.stop();
      expect(player.canSeek, isTrue);
    },
  );
}
