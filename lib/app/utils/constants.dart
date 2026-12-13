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
  static const String WEB_URL = 'https://tubesavely.com/';
  static const String PRIVACY_URL = 'https://tubesavely.com/privacy';
  static const String TERMS_URL = 'https://tubesavely.com/terms';
  static const String GITHUB_URL = 'https://github.com/Pixmori/TubeSavely';
  static const String GITHUB_RELEASES_URL =
      'https://github.com/Pixmori/TubeSavely/releases';
  static const String GITHUB_RELEASES_API_URL =
      'https://api.github.com/repos/Pixmori/TubeSavely/releases';
  static const String GITHUB_RELEASES_ATOM_URL =
      'https://github.com/Pixmori/TubeSavely/releases.atom';
  static const String APPLE_SIGNIN_CLIENT_ID = 'com.xhx.tubesavely.service';
  static const String APPLE_SIGNIN_REDIRECT_URL =
      'https://tubesavely-app.firebaseapp.com/__/auth/handler';
  static const String SUPPORT_EMAIL = 'support@tubesavely.com';
  static const String DEVELOPER_NAME = 'TubeSavely Team';
  static const int API_TIMEOUT = 15000; // 15秒
  static const int API_RETRY_COUNT = 2;

  // 第三方API密钥（通过 --dart-define=YOUTUBE_API_KEY=... 或 --dart-define-from-file=.env 注入）
  static const String YOUTUBE_API_KEY = String.fromEnvironment(
    'YOUTUBE_API_KEY',
    defaultValue: '',
  );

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
      'name': '优酷 Youku',
      'key': 'youku',
      'color': 0xFF00A0E9,
      'regex': r'youku\.com'
    },
    {
      'name': '爱奇艺 iQIYI',
      'key': 'iqiyi',
      'color': 0xFF00BE06,
      'regex': r'iqiyi\.com'
    },
    {
      'name': '微博 Weibo',
      'key': 'weibo',
      'color': 0xFFE6162D,
      'regex': r'(weibo\.com|weibo\.cn)'
    },
    {
      'name': '知乎 Zhihu',
      'key': 'zhihu',
      'color': 0xFF0066FF,
      'regex': r'zhihu\.com'
    },
    {
      'name': '微信 WeChat',
      'key': 'wechat',
      'color': 0xFF07C160,
      'regex': r'mp\.weixin\.qq\.com'
    },
    {
      'name': 'Dailymotion',
      'key': 'dailymotion',
      'color': 0xFF0066DC,
      'regex': r'(dailymotion\.com|dai\.ly)'
    },
    {
      'name': 'Niconico',
      'key': 'niconico',
      'color': 0xFF252525,
      'regex': r'nicovideo\.jp'
    },
    {
      'name': 'Rutube',
      'key': 'rutube',
      'color': 0xFF00A8E6,
      'regex': r'rutube\.ru'
    },
    {
      'name': 'Vevo',
      'key': 'vevo',
      'color': 0xFFFF0033,
      'regex': r'vevo\.com'
    },
    {
      'name': 'Reddit',
      'key': 'reddit',
      'color': 0xFFFF4500,
      'regex': r'(reddit\.com|redd\.it)'
    },
    {
      'name': 'LinkedIn',
      'key': 'linkedin',
      'color': 0xFF0A66C2,
      'regex': r'linkedin\.com'
    },
    {
      'name': 'Pinterest',
      'key': 'pinterest',
      'color': 0xFFE60023,
      'regex': r'(pinterest\.com|pin\.it)'
    },
    {
      'name': 'Tumblr',
      'key': 'tumblr',
      'color': 0xFF36465D,
      'regex': r'tumblr\.com'
    },
    {
      'name': 'VK',
      'key': 'vk',
      'color': 0xFF0077FF,
      'regex': r'(vk\.com|vk\.ru)'
    },
    {
      'name': 'SoundCloud',
      'key': 'soundcloud',
      'color': 0xFFFF5500,
      'regex': r'soundcloud\.com'
    },
    {
      'name': 'Spotify',
      'key': 'spotify',
      'color': 0xFF1DB954,
      'regex': r'spotify\.com'
    },
    {
      'name': 'Bandcamp',
      'key': 'bandcamp',
      'color': 0xFF629AA9,
      'regex': r'bandcamp\.com'
    },
    {
      'name': 'QQ音乐',
      'key': 'qqmusic',
      'color': 0xFF31C27C,
      'regex': r'y\.qq\.com'
    },
    {
      'name': '网易云音乐',
      'key': 'netease',
      'color': 0xFFC20C0C,
      'regex': r'music\.163\.com'
    },
    {
      'name': '虎牙 Huya',
      'key': 'huya',
      'color': 0xFFFF8800,
      'regex': r'huya\.com'
    },
    {
      'name': '斗鱼 Douyu',
      'key': 'douyu',
      'color': 0xFFFF5D23,
      'regex': r'douyu\.com'
    },
    {
      'name': '直链 MP4/M3U8',
      'key': 'direct',
      'color': 0xFF6366F1,
      'regex': r'\.(mp4|webm|mkv|mov|m3u8)(\?|$)'
    },
  ];
}
