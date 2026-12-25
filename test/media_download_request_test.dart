import 'package:flutter_test/flutter_test.dart';
import 'package:tubesavely/app/data/models/video_model.dart';
import 'package:tubesavely/app/data/providers/storage_provider.dart';
import 'package:tubesavely/app/services/media_download_request.dart';
import 'package:tubesavely/app/services/video_parser_service.dart';

void main() {
  test('default resolution belongs to the chosen container', () {
    final video = VideoModel.fromJson({
      'url': 'https://example.test/watch',
      'formats': [
        {
          'ext': 'mp4',
          'width': 1280,
          'height': 720,
          'url': 'https://example.test/a.mp4',
        },
        {
          'ext': 'webm',
          'width': 1920,
          'height': 1080,
          'url': 'https://example.test/a.webm',
        },
      ],
    });
    final storage = StorageProvider();
    for (final source in [
      video,
      video.copyWith(formats: []),
      video.copyWith(qualities: []),
    ]) {
      final format = storage.resolvePreferredFormat(source);
      final quality = storage.resolvePreferredQuality(source);
      expect(quality, '720p');
      expect(storage.resolvePreferredQuality(source, format: 'WEBM'), '1080p');
      expect(
        MediaDownloadRequest.forVideo(
          source,
          null,
          quality: quality,
          format: format,
        ).url,
        endsWith('/a.mp4'),
      );
    }
  });

  test('automatic preview can fall back to a pure audio stream', () async {
    for (final ext in ['mp3', 'm4a']) {
      final url = 'https://example.test/track.$ext';
      final video = (await VideoParserService().parseVideo(url))!;
      expect(MediaDownloadRequest.forVideo(video, null).url, url);
      expect(
        () => MediaDownloadRequest.forVideo(video, null, format: 'mp4'),
        throwsStateError,
      );
    }
  });

  test('unavailable video and audio selections do not silently change', () {
    final video = VideoModel(title: 'Mixed', url: 'https://example.test/watch', formats: [
      VideoFormat(label: 'mp4', mimeType: 'video/mp4', url: 'https://example.test/360.mp4',
          height: 360, width: 640),
      VideoFormat(label: 'webm', mimeType: 'video/webm', url: 'https://example.test/1080.webm',
          height: 1080, width: 1920),
      VideoFormat(label: 'opus', mimeType: 'audio/opus', url: 'https://example.test/audio.opus',
          vcodec: 'none', acodec: 'opus'),
    ]);
    for (final format in ['mp4', 'mp3', 'm4a']) {
      expect(() => MediaDownloadRequest.forVideo(video, null, format: format, quality: '1080p'),
          throwsStateError);
    }
  });

  test('YouTube audio without a relay identifier keeps its real container', () {
    final video = VideoModel(title: 'Audio', url: 'https://youtube.com/watch?v=fixture',
        formats: [VideoFormat(label: 'm4a', mimeType: 'audio/mp4', url: 'https://example.test/audio.m4a',
            vcodec: 'none', acodec: 'aac')]);
    expect(MediaDownloadRequest.availableFormats(video), ['m4a']);
    expect(() => MediaDownloadRequest.forVideo(video, null, format: 'mp3'), throwsStateError);
    expect(MediaDownloadRequest.forVideo(video, null, format: 'm4a').outputExtension, 'm4a');
  });

  test('a qualities-only response uses the chosen resolution', () {
    final video = VideoModel(
      title: 'Video',
      url: 'https://example.test/watch',
      qualities: [
        for (final height in [360, 1080])
          VideoQuality(
            label: '${height}P',
            height: height,
            width: 1920,
            bitrate: 1000,
            url: 'https://example.test/$height.mp4',
          ),
      ],
    );
    expect(
      MediaDownloadRequest.forVideo(video, null, quality: '1080p').url,
      endsWith('/1080.mp4'),
    );
  });

  test('audio selection prefers the requested container', () {
    final video = VideoModel(
      title: 'Audio',
      url: 'https://example.test/watch',
      formats: [
        VideoFormat(
          label: 'm4a',
          mimeType: 'audio/mp4',
          url: 'https://example.test/a.m4a',
          vcodec: 'none',
          acodec: 'aac',
          tbr: 128,
        ),
        VideoFormat(
          label: 'opus',
          mimeType: 'audio/opus',
          url: 'https://example.test/a.opus',
          vcodec: 'none',
          acodec: 'opus',
          tbr: 160,
        ),
      ],
    );
    expect(
      MediaDownloadRequest.forVideo(video, null, format: 'M4A').outputExtension,
      'm4a',
    );
  });

  test(
      'Parsed formats use direct CDN GET request even when authenticated',
      () {
    final video = VideoModel.fromJson({
      'video_id': '123',
      'title': 'Fixture',
      'url': 'https://www.tiktok.com/@example/video/123',
      'formats': [
        {
          'format_id': 'bitrate-1-2',
          'ext': 'mp4',
          'width': 1080,
          'height': 1920,
          'url': 'https://www.tiktok.com/play'
        }
      ]
    });
    final request = MediaDownloadRequest.forVideo(video, 'fixture-token',
        quality: '1080p', format: 'mp4');
    expect(request.method, 'GET');
    expect(request.url, 'https://www.tiktok.com/play');
    expect(request.body, isNull);
    expect(request.headers.containsKey('Authorization'), isFalse);
    expect(request.headers['Referer'], 'https://www.tiktok.com/');
  });
  test('Local direct media remains a GET request with source headers', () {
    final video =
        VideoModel(title: 'Local', url: 'https://media.example/video.mp4');
    final request = MediaDownloadRequest.forVideo(video, null);
    expect(request.method, 'GET');
    expect(request.url, video.url);
    expect(request.headers.containsKey('Authorization'), isFalse);
    expect(request.headers['Referer'], 'https://media.example/');
  });

  test('direct HLS with a query string is packaged as MP4', () {
    final video = VideoModel(
      title: 'HLS sample',
      url: 'https://media.example/stream.M3U8?token=fixture',
    );
    final request = MediaDownloadRequest.forVideo(video, null);
    expect(request.isDirectHls, isTrue);
    expect(request.outputExtension, 'mp4');
  });

  test('YouTube parsed formats route via backend POST /api/v1/videos/download',
      () {
    final video = VideoModel.fromJson({
      'video_id': 'Ek1QD7AH9XQ',
      'title': 'YouTube Fixture',
      'url': 'https://www.youtube.com/watch?v=Ek1QD7AH9XQ',
      'formats': [
        {
          'format_id': '270',
          'ext': 'mp4',
          'width': 1920,
          'height': 1080,
          'acodec': 'none',
          'url': 'https://manifest.googlevideo.com/api/manifest/hls_playlist/index.m3u8'
        }
      ]
    });
    final request = MediaDownloadRequest.forVideo(video, 'fixture-token',
        quality: '1080p', format: 'mp4');
    expect(request.method, 'POST');
    expect(request.isDirectHls, isFalse);
    expect(request.url, endsWith('/api/v1/videos/download'));
    expect(request.headers['Content-Type'], 'application/json');
    expect(request.headers['Authorization'], 'Bearer fixture-token');
    expect(request.body?['url'], video.url);
    expect(request.body?['format_id'], '270');
    expect(request.body?['include_audio'], isTrue);
  });

  test('4K and 2K quality labels match 2160p and 1440p formats', () {
    final video = VideoModel.fromJson({
      'video_id': 'uhd-1',
      'title': 'UHD Fixture',
      'url': 'https://example.com/watch/uhd-1',
      'formats': [
        {
          'format_id': '720',
          'ext': 'mp4',
          'width': 1280,
          'height': 720,
          'url': 'https://cdn.example.com/720.mp4',
        },
        {
          'format_id': '1440',
          'ext': 'mp4',
          'width': 2560,
          'height': 1440,
          'url': 'https://cdn.example.com/1440.mp4',
        },
        {
          'format_id': '2160',
          'ext': 'mp4',
          'width': 3840,
          'height': 2160,
          'url': 'https://cdn.example.com/2160.mp4',
        },
      ],
    });

    final req4k = MediaDownloadRequest.forVideo(
      video,
      null,
      quality: '4K',
      format: 'MP4',
    );
    expect(req4k.url, 'https://cdn.example.com/2160.mp4');

    final req2k = MediaDownloadRequest.forVideo(
      video,
      null,
      quality: '2K',
      format: 'MP4',
    );
    expect(req2k.url, 'https://cdn.example.com/1440.mp4');
  });

  VideoModel youtubeFixture() => VideoModel.fromJson({
        'video_id': 'abc123',
        'title': 'YouTube Fixture',
        'url': 'https://www.youtube.com/watch?v=abc123',
        'platform': 'YouTube',
        'duration': 213,
        'formats': [
          {
            'format_id': '248',
            'ext': 'webm',
            'width': 1920,
            'height': 1080,
            'vcodec': 'vp9',
            'acodec': 'none',
            'url': 'https://rr1.googlevideo.com/videoplayback?itag=248',
          },
          {
            'format_id': '139',
            'ext': 'm4a',
            'vcodec': 'none',
            'acodec': 'mp4a.40.5',
            'tbr': 48,
            'filesize': 1300631,
            'url': 'https://rr1.googlevideo.com/videoplayback?itag=139',
          },
          {
            'format_id': '251',
            'ext': 'webm',
            'vcodec': 'none',
            'acodec': 'opus',
            'tbr': 160,
            'filesize': 3433755,
            'url': 'https://rr1.googlevideo.com/videoplayback?itag=251',
          },
        ],
      });

  test('WEBM selection downloads the WebM video, not audio', () {
    final request = MediaDownloadRequest.forVideo(youtubeFixture(), null,
        quality: '1080p', format: 'WEBM');
    expect(request.method, 'POST');
    expect(request.body?['format_id'], '248');
    expect(request.outputExtension, 'webm');
    expect(request.isAudioOnly, isFalse);
  });

  test('MP3 selection picks highest-bitrate audio and estimates MP3 size',
      () {
    final request = MediaDownloadRequest.forVideo(youtubeFixture(), null,
        quality: '1080p', format: 'MP3');
    expect(request.method, 'POST');
    expect(request.body?['format_id'], '251');
    expect(request.outputExtension, 'mp3');
    expect(request.isAudioOnly, isTrue);
    expect(request.estimatedBytes, 213 * 192 * 1000 ~/ 8);
  });

  test('Bilibili/Xiaohongshu/Kuaishou route via server relay', () {
    for (final url in [
      'https://www.bilibili.com/video/BV1xx411c7mD',
      'https://www.xiaohongshu.com/explore/abc',
      'https://www.kuaishou.com/short-video/abc',
    ]) {
      final video = VideoModel.fromJson({
        'title': 'Fixture',
        'url': url,
        'formats': [
          {
            'format_id': 'hd',
            'ext': 'mp4',
            'width': 1280,
            'height': 720,
            'vcodec': 'avc1',
            'acodec': 'mp4a',
            'url': 'https://cdn.example.com/video.mp4',
          }
        ],
      });
      final request = MediaDownloadRequest.forVideo(video, null,
          quality: '720p', format: 'mp4');
      expect(request.method, 'POST', reason: url);
      expect(request.url, endsWith('/api/v1/videos/download'), reason: url);
    }
  });

  test('estimateBytes falls back to tbr * duration and adds audio for video-only streams', () {
    final video = VideoModel.fromJson({
      'video_id': 'est-1',
      'title': 'Estimate Fixture',
      'url': 'https://www.youtube.com/watch?v=est-1',
      'platform': 'YouTube',
      'duration': 100,
      'formats': [
        {
          'format_id': '137',
          'ext': 'mp4',
          'width': 1920,
          'height': 1080,
          'vcodec': 'avc1',
          'acodec': 'none',
          'tbr': 4000,
          'url': 'https://cdn.example.com/1080.mp4',
        },
        {
          'format_id': '18',
          'ext': 'mp4',
          'width': 1280,
          'height': 720,
          'vcodec': 'avc1',
          'acodec': 'mp4a',
          'filesize': 10 * 1024 * 1024,
          'url': 'https://cdn.example.com/720.mp4',
        },
        {
          'format_id': '251',
          'ext': 'webm',
          'vcodec': 'none',
          'acodec': 'opus',
          'tbr': 160,
          'filesize': 2 * 1024 * 1024,
          'url': 'https://cdn.example.com/audio.webm',
        },
      ],
    });

    final expected1080 = (100 * 4000 * 1000 / 8).round() + 2 * 1024 * 1024;
    expect(
      MediaDownloadRequest.estimateBytes(video, quality: '1080p', format: 'MP4'),
      expected1080,
    );
    expect(
      MediaDownloadRequest.estimateBytes(video, quality: '720p', format: 'MP4'),
      10 * 1024 * 1024,
    );
    expect(
      MediaDownloadRequest.estimateBytes(video, quality: '1080p', format: 'MP3'),
      100 * 192 * 1000 ~/ 8,
    );
  });
}
