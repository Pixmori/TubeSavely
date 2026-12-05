class Constants {
  Constants._();

  // API
  static const String API_BASE_URL = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://api.tubesavely.com',
  );
  static const String PARSE_API_BASE_URL = String.fromEnvironment(
    'PARSE_API_BASE_URL',
    defaultValue: API_BASE_URL,
  );
  static const String WEB_URL = 'https://tubesavely.vercel.app/';
  static const String PRIVACY_URL = 'https://tubesavely.vercel.app/privacy';
  static const String TERMS_URL = 'https://tubesavely.vercel.app/terms';
  static const int API_TIMEOUT = 15000; // 15秒
  static const int API_RETRY_COUNT = 2;

  // 第三方API密钥
  static const String YOUTUBE_API_KEY =
      'AIzaSyADR-Ta0hTEBjcaOlbzY3ZYIagqaXj9n9c'; // 需要替换为实际的YouTube API密钥

  // 存储键
  static const String STORAGE_THEME_KEY = 'theme_mode';
  static const String STORAGE_LOCALE_KEY = 'locale';
  static const String STORAGE_USER_TOKEN = 'user_token';
  static const String STORAGE_USER_INFO = 'user_info';
  static const String STORAGE_DOWNLOAD_HISTORY = 'download_history';
  static const String STORAGE_DOWNLOAD_TASKS = 'download_tasks';
  static const String STORAGE_CONVERSION_TASKS = 'conversion_tasks';
  static const String STORAGE_SETTINGS = 'settings';

  // 默认设置
  static const int DEFAULT_VIDEO_QUALITY = 1080; // 默认视频质量
  static const String DEFAULT_VIDEO_FORMAT = 'mp4'; // 默认视频格式
  static const String DEFAULT_DOWNLOAD_PATH = ''; // 默认下载路径，空表示使用系统默认路径
  static const bool DEFAULT_AUTO_DOWNLOAD = false; // 默认是否自动下载
  static const bool DEFAULT_WIFI_ONLY = true; // 默认是否仅在WiFi下下载
  static const bool DEFAULT_NOTIFICATION = true; // 默认是否显示通知

  // 会员等级
  static const int USER_LEVEL_FREE = 0; // 免费用户
  static const int USER_LEVEL_PREMIUM = 1; // 高级会员
  static const int USER_LEVEL_PRO = 2; // 专业会员

  // 支持的平台
  static const List<Map<String, dynamic>> SUPPORTED_PLATFORMS = [
    {
      'name': 'YouTube',
      'key': 'youtube',
      'color': 0xFFFF0000,
      'regex': r'(youtube\.com|youtu\.be)'
    },
    {
      'name': 'Bilibili',
      'key': 'bilibili',
      'color': 0xFFFB7299,
      'regex': r'(bilibili\.com|b23\.tv)'
    },
    {
      'name': 'TikTok',
      'key': 'tiktok',
      'color': 0xFF00C2B8,
      'regex': r'tiktok\.com'
    },
    {
      'name': '抖音',
      'key': 'douyin',
      'color': 0xFFFE2C55,
      'regex': r'douyin\.com'
    },
    {
      'name': 'Instagram',
      'key': 'instagram',
      'color': 0xFFE1306C,
      'regex': r'instagram\.com'
    },
    {
      'name': 'X / Twitter',
      'key': 'twitter',
      'color': 0xFF1DA1F2,
      'regex': r'(twitter\.com|x\.com)'
    },
    {
      'name': '小红书',
      'key': 'xiaohongshu',
      'color': 0xFFFF2442,
      'regex': r'(xiaohongshu\.com|xhslink\.com)'
    },
    {
      'name': '快手',
      'key': 'kuaishou',
      'color': 0xFFFF4906,
      'regex': r'kuaishou\.com'
    },
    {
      'name': 'Facebook',
      'key': 'facebook',
      'color': 0xFF1877F2,
      'regex': r'(facebook\.com|fb\.watch)'
    },
    {
      'name': 'Vimeo',
      'key': 'vimeo',
      'color': 0xFF1AB7EA,
      'regex': r'vimeo\.com'
    },
    {
      'name': 'Twitch',
      'key': 'twitch',
      'color': 0xFF9146FF,
      'regex': r'twitch\.tv'
    },
    {
      'name': '直链 MP4/M3U8',
      'key': 'direct',
      'color': 0xFF6366F1,
      'regex': r'\.(mp4|webm|mkv|mov|m3u8)(\?|$)'
    },
  ];
}
