import 'package:flutter_test/flutter_test.dart';
import 'package:tubesavely/app/data/models/video_model.dart';
import 'package:tubesavely/app/modules/desktop/views/desktop_download_view.dart';

void main() {
  test('DesktopDownloadItem size updates across resolutions (filesize and tbr fallback)', () {
    final video = VideoModel.fromJson({
      'video_id': 'size-1',
      'title': 'Size Fixture',
      'url': 'https://www.youtube.com/watch?v=size-1',
      'platform': 'YouTube',
      'duration': 100,
      'formats': [
        {
          'format_id': '313',
          'ext': 'mp4',
          'width': 3840,
          'height': 2160,
          'vcodec': 'av01',
          'acodec': 'none',
          'filesize': 50 * 1024 * 1024,
          'url': 'https://cdn.example.com/2160.mp4',
        },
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
          'filesize': 12 * 1024 * 1024,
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

    final item = DesktopDownloadItem(
      video: video,
      selectedQuality: '4K',
      selectedFormat: 'MP4',
    );
    // 4K video-only + best audio when includeAudio=true
    expect(item.displayBytes(includeAudio: true), 52 * 1024 * 1024);
    expect(item.displayBytes(includeAudio: false), 50 * 1024 * 1024);

    // Switch to 1080p (no filesize -> tbr * duration + best audio)
    item.selectedQuality = '1080p';
    final expected1080Video = (100 * 4000 * 1000 / 8).round();
    expect(
      item.displayBytes(includeAudio: true),
      expected1080Video + 2 * 1024 * 1024,
    );

    // Switch to 720p (muxed stream -> uses exact filesize without adding audio)
    item.selectedQuality = '720p';
    expect(item.displayBytes(includeAudio: true), 12 * 1024 * 1024);

    // Switch to MP3 -> YouTube MP3 estimate
    item.selectedFormat = 'MP3';
    expect(item.displayBytes(includeAudio: true), 100 * 192 * 1000 ~/ 8);

    // While downloading, response-header totalBytes takes precedence
    item.isDownloading = true;
    item.totalBytes = 18 * 1024 * 1024;
    expect(item.displayBytes(includeAudio: true), 18 * 1024 * 1024);
  });
}
