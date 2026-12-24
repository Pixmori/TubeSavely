import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../core/providers/app_provider_container.dart';
import '../../core/providers/app_services_providers.dart' as providers;
import '../models/video_model.dart';
import '../providers/api_provider.dart';
import '../providers/storage_provider.dart';
import '../../services/record_service.dart';
import '../../services/video_parser_service.dart';
import '../../utils/logger.dart';
import '../../utils/constants.dart';

class VideoRepository {
  final ApiProvider _apiProvider;
  final StorageProvider _storageProvider;
  final VideoParserService _videoParserService;
  final RecordService _recordService;

  VideoRepository({
    ApiProvider? apiProvider,
    StorageProvider? storageProvider,
    VideoParserService? videoParserService,
    RecordService? recordService,
  })  : _apiProvider =
            apiProvider ?? appProviderContainer.read(providers.apiProvider),
        _storageProvider = storageProvider ??
            appProviderContainer.read(providers.storageProvider),
        _videoParserService = videoParserService ??
            appProviderContainer.read(providers.videoParserServiceProvider),
        _recordService = recordService ??
            appProviderContainer.read(providers.recordServiceProvider);

  bool _isDirectMediaUrl(String candidate) {
    final uri = Uri.tryParse(candidate);
    final path = uri?.path.toLowerCase() ?? '';
    return path.endsWith('.mp4') ||
        path.endsWith('.mov') ||
        path.endsWith('.m4v') ||
        path.endsWith('.webm') ||
        path.endsWith('.m3u8') ||
        path.endsWith('.flv') ||
        path.endsWith('.mkv') ||
        path.endsWith('.avi') ||
        path.endsWith('.ts') ||
        path.endsWith('.mp3') ||
        path.endsWith('.m4a') ||
        path.endsWith('.aac') ||
        path.endsWith('.wav') ||
        path.endsWith('.flac') ||
        path.endsWith('.ogg') ||
        path.endsWith('.opus') ||
        path.endsWith('.wma');
  }

  bool _hasPlayableStream(VideoModel video, String sourceUrl) {
    if (video.platform == 'DirectLink' &&
        video.url.startsWith('http') &&
        _isDirectMediaUrl(video.url)) {
      return true;
    }

    bool isRealMediaUrl(String candidate) {
      if (candidate.isEmpty || !candidate.startsWith('http')) return false;
      if (candidate == sourceUrl && !_isDirectMediaUrl(candidate)) return false;
      final lower = candidate.toLowerCase();
      if (lower.contains('youtube.com/watch') || lower.contains('youtu.be/')) {
        return false;
      }
      return true;
    }

    return video.qualities.any((q) => isRealMediaUrl(q.url)) ||
        video.formats.any((f) => isRealMediaUrl(f.url));
  }

  // 解析视频链接（统一本地解析优先，本地无真实直链时自动回退服务端解析）
  Future<VideoModel?> parseVideo(
    String url, {
    bool recordHistory = true,
  }) async {
    final stopwatch = Stopwatch()..start();

    void logParse({
      VideoModel? video,
      required bool success,
      String? errorMessage,
      String? parseSource,
    }) {
      if (!recordHistory) return;
      stopwatch.stop();
      unawaited(
        _recordService
            .recordParse(
              url: url,
              video: video,
              success: success,
              errorMessage: errorMessage,
              durationMs: stopwatch.elapsedMilliseconds,
              parseSource: parseSource,
            )
            .then<void>((_) {}, onError: (Object e, StackTrace _) {
              Logger.w('Failed to record parse history: $e');
            }),
      );
    }

    try {
      // YouTube 本地解析只能生成占位格式且要先请求 oEmbed（国内网络最长
      // 白等 6 秒超时），必然回退服务端，直接走服务端解析。
      final lowerUrl = url.toLowerCase();
      final isYouTube =
          lowerUrl.contains('youtube.com/') || lowerUrl.contains('youtu.be/');
      // 1. 优先使用客户端本地解析器（免登录、使用用户本地网络）
      final localVideo =
          isYouTube ? null : await _videoParserService.parseVideo(url);
      if (localVideo != null && _hasPlayableStream(localVideo, url)) {
        Logger.d('Video parsed successfully using local VideoParserService');
        logParse(video: localVideo, success: true, parseSource: 'local');
        return localVideo;
      }

      // 2. 本地解析失败或仅返回占位页链接时，自动回退服务端解析（服务端集成 yt-dlp）
      Logger.d(
          'Local parser returned no playable stream, falling back to backend API');
      String? backendError;
      try {
        final response = await _apiProvider.parseVideo(url);
        if (response.status.isOk && response.body != null) {
          final body = response.body;
          if (body is Map) {
            final map = Map<String, dynamic>.from(body);
            final code = map['code'];
            final data = map['data'];
            if ((code == 200 || code == '200' || code == null) && data is Map) {
              final parsed =
                  VideoModel.fromJson(Map<String, dynamic>.from(data));
              logParse(video: parsed, success: true, parseSource: 'backend');
              return parsed;
            }
            if (map.containsKey('title') || map.containsKey('qualities')) {
              final parsed = VideoModel.fromJson(map);
              logParse(video: parsed, success: true, parseSource: 'backend');
              return parsed;
            }
            backendError =
                (map['msg'] ?? map['detail'] ?? map['message'])?.toString();
          }
        } else {
          final body = response.body;
          if (body is Map) {
            backendError =
                (body['msg'] ?? body['detail'] ?? body['message'])?.toString();
          }
          backendError ??= response.statusCode == null
              ? response.statusText
              : 'HTTP ${response.statusCode}';
        }
      } catch (apiError) {
        Logger.w('Backend API parsing error: $apiError');
        backendError = apiError.toString();
      }

      if (backendError != null && backendError.isNotEmpty) {
        logParse(
          video: localVideo,
          success: false,
          errorMessage: backendError,
          parseSource: 'backend',
        );
        throw StateError(backendError);
      }

      Logger.w('Failed to parse video: $url');
      logParse(
        video: localVideo,
        success: false,
        errorMessage: 'No playable stream found',
      );
      return null;
    } on StateError {
      rethrow;
    } catch (e) {
      Logger.e('Error parsing video: $e');
      logParse(success: false, errorMessage: '$e');
      return null;
    }
  }

  // 获取下载历史
  List<VideoModel> getDownloadHistory() {
    return _storageProvider.getDownloadHistory();
  }

  // 添加到下载历史
  Future<void> addToDownloadHistory(VideoModel video) async {
    await _storageProvider.addToDownloadHistory(video);
  }

  // 清除下载历史
  Future<void> clearDownloadHistory() async {
    await _storageProvider.clearDownloadHistory();
  }

  // 获取视频历史（从服务器）
  Future<List<VideoModel>> getVideoHistory({
    int offset = 1,
    int limit = 20,
  }) async {
    try {
      Logger.d('Getting video history from server');

      final response = await _apiProvider.getVideoHistory(
        offset: offset,
        limit: limit,
      );

      if (response.status.isOk) {
        final dynamic payload = response.body['data'];
        final List<dynamic> data = payload is Map
            ? (payload['records'] as List? ?? [])
            : (payload as List? ?? []);
        return data.map((item) => VideoModel.fromJson(item)).toList();
      }

      return [];
    } catch (e) {
      Logger.e('Error getting video history from server: $e');
      return [];
    }
  }

  // 创建视频
  Future<bool> createVideo(VideoModel video) async {
    try {
      Logger.d('Creating video: ${video.title}');

      final response = await _apiProvider.createVideo(video.toJson());

      return response.status.isOk;
    } catch (e) {
      Logger.e('Error creating video: $e');
      return false;
    }
  }

  // 删除视频
  Future<bool> deleteVideo(String id) async {
    try {
      Logger.d('Deleting video: $id');

      final response = await _apiProvider.deleteVideo(int.parse(id));

      return response.status.isOk;
    } catch (e) {
      Logger.e('Error deleting video: $e');
      return false;
    }
  }

  // 获取支持的平台
  Future<List<Map<String, dynamic>>> getSupportedPlatforms() async {
    try {
      final response = await _apiProvider.getSupportedPlatforms();
      if (response.status.isOk) {
        return List<Map<String, dynamic>>.from(response.body);
      }
      return Constants.SUPPORTED_PLATFORMS;
    } catch (e) {
      return Constants.SUPPORTED_PLATFORMS;
    }
  }

  // 获取热门/示例视频（优先拉取公开热门榜单 -> 真实历史记录 -> 公开示例兜底）
  Future<List<VideoModel>> getTrendingVideos() async {
    try {
      final publicTrending = await _fetchBilibiliPopular();
      if (publicTrending.isNotEmpty) {
        return publicTrending;
      }
    } catch (e) {
      Logger.w('Public trending fetch failed, falling back: $e');
    }

    try {
      // 1. 已登录时拉取服务端真实历史记录
      final token = await _storageProvider.getUserToken();
      if (token != null && token.isNotEmpty) {
        final remoteHistory = await getVideoHistory(limit: 10);
        if (remoteHistory.isNotEmpty) {
          return remoteHistory;
        }
      }

      // 2. 其次读取本地真实下载/解析历史
      final localHistory = _storageProvider.getDownloadHistory();
      if (localHistory.isNotEmpty) {
        return localHistory.take(10).toList();
      }
    } catch (e) {
      Logger.e('Error loading real recent videos: $e');
    }

    // 3. 兜底返回真实可访问的公开示例
    return _getRealSampleVideos();
  }

  /// 从 Bilibili 公开热门榜单接口获取实时热门视频
  Future<List<VideoModel>> _fetchBilibiliPopular() async {
    final uri = Uri.parse(
      'https://api.bilibili.com/x/web-interface/popular?ps=10&pn=1',
    );
    final res = await http
        .get(uri, headers: const {'User-Agent': 'Mozilla/5.0'})
        .timeout(const Duration(seconds: 6));

    if (res.statusCode != 200) return [];
    final decoded = jsonDecode(utf8.decode(res.bodyBytes));
    if (decoded is! Map<String, dynamic> || decoded['code'] != 0) return [];

    final list = decoded['data']?['list'];
    if (list is! List) return [];

    return list
        .whereType<Map<String, dynamic>>()
        .map((item) {
          final bvid = item['bvid']?.toString() ?? '';
          final title = item['title']?.toString() ?? '';
          final rawPic = item['pic']?.toString() ?? '';
          final pic = rawPic.startsWith('http://')
              ? rawPic.replaceFirst('http://', 'https://')
              : rawPic;
          final owner = item['owner'];
          final author =
              owner is Map ? owner['name']?.toString() : null;
          final duration = item['duration'] is int
              ? item['duration'] as int
              : int.tryParse(item['duration']?.toString() ?? '');
          return VideoModel(
            id: bvid.isNotEmpty ? bvid : (item['aid']?.toString() ?? ''),
            title: title,
            url: bvid.isNotEmpty ? 'https://www.bilibili.com/video/$bvid' : '',
            platform: 'Bilibili',
            thumbnail: pic,
            author: author,
            duration: duration,
            qualities: const [],
            formats: const [],
          );
        })
        .where((v) => v.url.isNotEmpty && v.title.isNotEmpty)
        .toList();
  }

  // 真实可访问的公开示例媒体（含直链 MP4 与真实 YouTube 示例）
  List<VideoModel> _getRealSampleVideos() {
    return [
      VideoModel(
        id: 'sample_bbb_mp4',
        title: 'Big Buck Bunny (MP4 直链示例)',
        url: 'https://www.w3schools.com/html/mov_bbb.mp4',
        platform: 'Direct',
        thumbnail: 'https://i.ytimg.com/vi/aqz-KE-bpKQ/hqdefault.jpg',
        author: 'Blender Foundation',
        duration: 10,
        qualities: [
          VideoQuality(
            label: '480P',
            width: 640,
            height: 360,
            bitrate: 800000,
            url: 'https://www.w3schools.com/html/mov_bbb.mp4',
          ),
        ],
        formats: [
          VideoFormat(
            label: 'MP4',
            mimeType: 'video/mp4',
            url: 'https://www.w3schools.com/html/mov_bbb.mp4',
          ),
        ],
      ),
      VideoModel(
        id: 'aqz-KE-bpKQ',
        title: 'Big Buck Bunny 60fps 4K (Blender Open Movie)',
        url: 'https://www.youtube.com/watch?v=aqz-KE-bpKQ',
        platform: 'YouTube',
        thumbnail: 'https://i.ytimg.com/vi/aqz-KE-bpKQ/hqdefault.jpg',
        author: 'Blender Foundation',
        duration: 634,
        qualities: [],
        formats: [],
      ),
      VideoModel(
        id: 'M7lc1UVf-VE',
        title: 'YouTube Developers Live: Embedded Player Demo',
        url: 'https://www.youtube.com/watch?v=M7lc1UVf-VE',
        platform: 'YouTube',
        thumbnail: 'https://i.ytimg.com/vi/M7lc1UVf-VE/hqdefault.jpg',
        author: 'Google for Developers',
        duration: 1353,
        qualities: [],
        formats: [],
      ),
      VideoModel(
        id: 'jNQXAC9IVRw',
        title: 'Me at the zoo',
        url: 'https://www.youtube.com/watch?v=jNQXAC9IVRw',
        platform: 'YouTube',
        thumbnail: 'https://i.ytimg.com/vi/jNQXAC9IVRw/hqdefault.jpg',
        author: 'jawed',
        duration: 19,
        qualities: [],
        formats: [],
      ),
    ];
  }
}
