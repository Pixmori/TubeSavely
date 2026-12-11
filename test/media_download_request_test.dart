import 'package:flutter_test/flutter_test.dart';
import 'package:tubesavely/app/data/models/video_model.dart';
import 'package:tubesavely/app/services/media_download_request.dart';

void main() {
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
}
