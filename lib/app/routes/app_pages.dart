import 'package:get/get.dart';

import '../modules/api_test/views/api_test_view.dart';
import '../modules/developer/views/developer_view.dart';
import '../modules/feedback/views/feedback_view.dart';
import '../modules/task/views/task_view.dart';
import '../modules/history/views/history_view.dart';
import '../modules/home/views/home_view.dart';
import '../modules/login/views/login_view.dart';
import '../modules/main/views/main_view.dart';
import '../modules/more/views/more_view.dart';
import '../modules/profile/views/profile_view.dart';
import '../modules/settings/views/settings_view.dart';
import '../modules/splash/views/splash_view.dart';
import '../modules/tasks/views/tasks_view.dart';
import '../modules/video/convert/views/convert_view.dart';
import '../modules/video/compress/views/compress_view.dart';
import '../modules/video/detail/views/video_detail_view.dart';
import '../modules/video/player/views/video_player_view.dart';
import '../modules/desktop/views/desktop_home_view.dart';
import '../modules/favorites/views/favorites_view.dart';

part 'app_routes.dart';

class AppPages {
  AppPages._();

  static const INITIAL = '/splash';

  static final routes = [
    GetPage(
      name: _Paths.MAIN,
      page: () => const MainView(),
    ),
    GetPage(
      name: _Paths.FEEDBACK,
      page: () => const FeedbackView(),
    ),
    GetPage(
      name: _Paths.HOME,
      page: () => const HomeView(),
    ),
    GetPage(
      name: _Paths.SPLASH,
      page: () => const SplashView(),
    ),
    GetPage(
      name: _Paths.VIDEO_DETAIL,
      page: () => const VideoDetailView(),
    ),
    GetPage(
      name: _Paths.SETTINGS,
      page: () => const SettingsView(),
    ),
    GetPage(
      name: _Paths.HISTORY,
      page: () => const HistoryView(),
    ),
    GetPage(
      name: _Paths.TASKS,
      page: () => const TasksView(),
    ),
    GetPage(
      name: _Paths.VIDEO_PLAYER,
      page: () => const VideoPlayerView(),
    ),
    GetPage(
      name: _Paths.LOGIN,
      page: () => const LoginView(),
    ),
    GetPage(
      name: _Paths.PROFILE,
      page: () => const ProfileView(),
    ),
    GetPage(
      name: _Paths.CONVERT,
      page: () => const ConvertView(),
    ),
    GetPage(
      name: _Paths.MORE,
      page: () => const MoreView(),
    ),
    GetPage(
      name: _Paths.DEVELOPER,
      page: () => const DeveloperView(),
    ),
    GetPage(
      name: _Paths.API_TEST,
      page: () => const ApiTestView(),
    ),
    GetPage(
      name: _Paths.TASK,
      page: () => const TaskView(),
    ),
    GetPage(
      name: _Paths.COMPRESS,
      page: () => const CompressView(),
    ),
    GetPage(
      name: _Paths.DESKTOP_HOME,
      page: () => const DesktopHomeView(),
    ),
    GetPage(
      name: _Paths.FAVORITES,
      page: () => const FavoritesView(),
    ),
  ];
}
