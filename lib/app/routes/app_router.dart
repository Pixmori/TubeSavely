import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/navigation/app_navigator.dart';
import '../core/platform/app_platform.dart';
import '../data/models/video_model.dart';
import '../modules/api_test/views/api_test_view.dart';
import '../modules/desktop/views/desktop_home_view.dart';
import '../modules/developer/views/developer_view.dart';
import '../modules/favorites/views/favorites_view.dart';
import '../modules/feedback/views/feedback_view.dart';
import '../modules/history/views/history_view.dart';
import '../modules/home/views/home_view.dart';
import '../modules/login/views/login_view.dart';
import '../modules/main/views/main_view.dart';
import '../modules/more/views/more_view.dart';
import '../modules/profile/views/profile_view.dart';
import '../modules/settings/views/settings_view.dart';
import '../modules/splash/views/splash_view.dart';
import '../modules/task/views/task_view.dart';
import '../modules/tasks/views/tasks_view.dart';
import '../modules/video/compress/views/compress_view.dart';
import '../modules/video/convert/views/convert_view.dart';
import '../modules/video/detail/views/video_detail_view.dart';
import '../modules/video/player/views/video_player_view.dart';
import 'app_routes.dart';

CustomTransitionPage<void> _fadePage(GoRouterState state, Widget child) {
  final duration = AppPlatform.isMobile
      ? const Duration(milliseconds: 300)
      : const Duration(milliseconds: 200);
  return CustomTransitionPage<void>(
    key: state.pageKey,
    name: state.name ?? state.matchedLocation,
    arguments: state.extra,
    transitionDuration: duration,
    reverseTransitionDuration: duration,
    child: child,
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      return FadeTransition(opacity: animation, child: child);
    },
  );
}

final GoRouter appRouter = createAppRouter();

void redirectExpiredSession(GoRouter router) {
  final delegate = router.routerDelegate;
  if (delegate.navigatorKey.currentState == null ||
      router.state.uri.path == Routes.SPLASH) {
    return;
  }
  router.go(Routes.LOGIN);
}

GoRouter createAppRouter({String initialLocation = Routes.SPLASH}) {
  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: initialLocation,
    routes: [
      GoRoute(
        path: Routes.SPLASH,
        name: Routes.SPLASH,
        pageBuilder: (context, state) => _fadePage(state, const SplashView()),
      ),
      GoRoute(
        path: Routes.MAIN,
        name: Routes.MAIN,
        pageBuilder: (context, state) => _fadePage(state, const MainView()),
      ),
      GoRoute(
        path: Routes.HOME,
        name: Routes.HOME,
        pageBuilder: (context, state) => _fadePage(state, const HomeView()),
      ),
      GoRoute(
        path: Routes.VIDEO_DETAIL,
        name: Routes.VIDEO_DETAIL,
        pageBuilder: (context, state) => _fadePage(
          state,
          VideoDetailView(
            initialVideo: state.extra is VideoModel
                ? state.extra as VideoModel
                : null,
          ),
        ),
      ),
      GoRoute(
        path: Routes.SETTINGS,
        name: Routes.SETTINGS,
        pageBuilder: (context, state) =>
            _fadePage(state, const SettingsView()),
      ),
      GoRoute(
        path: Routes.HISTORY,
        name: Routes.HISTORY,
        pageBuilder: (context, state) => _fadePage(state, const HistoryView()),
      ),
      GoRoute(
        path: Routes.TASKS,
        name: Routes.TASKS,
        pageBuilder: (context, state) => _fadePage(state, const TasksView()),
      ),
      GoRoute(
        path: Routes.VIDEO_PLAYER,
        name: Routes.VIDEO_PLAYER,
        pageBuilder: (context, state) => _fadePage(
          state,
          VideoPlayerView(initialArguments: state.extra),
        ),
      ),
      GoRoute(
        path: Routes.LOGIN,
        name: Routes.LOGIN,
        pageBuilder: (context, state) => _fadePage(state, const LoginView()),
      ),
      GoRoute(
        path: Routes.PROFILE,
        name: Routes.PROFILE,
        pageBuilder: (context, state) => _fadePage(state, const ProfileView()),
      ),
      GoRoute(
        path: Routes.CONVERT,
        name: Routes.CONVERT,
        pageBuilder: (context, state) => _fadePage(
          state,
          ConvertView(initialArguments: state.extra),
        ),
      ),
      GoRoute(
        path: Routes.MORE,
        name: Routes.MORE,
        pageBuilder: (context, state) => _fadePage(state, const MoreView()),
      ),
      GoRoute(
        path: Routes.DEVELOPER,
        name: Routes.DEVELOPER,
        pageBuilder: (context, state) =>
            _fadePage(state, const DeveloperView()),
      ),
      GoRoute(
        path: Routes.FEEDBACK,
        name: Routes.FEEDBACK,
        pageBuilder: (context, state) =>
            _fadePage(state, const FeedbackView()),
      ),
      GoRoute(
        path: Routes.API_TEST,
        name: Routes.API_TEST,
        pageBuilder: (context, state) =>
            _fadePage(state, const ApiTestView()),
      ),
      GoRoute(
        path: Routes.TASK,
        name: Routes.TASK,
        pageBuilder: (context, state) => _fadePage(state, const TaskView()),
      ),
      GoRoute(
        path: Routes.COMPRESS,
        name: Routes.COMPRESS,
        pageBuilder: (context, state) =>
            _fadePage(state, const CompressView()),
      ),
      GoRoute(
        path: Routes.DESKTOP_HOME,
        name: Routes.DESKTOP_HOME,
        pageBuilder: (context, state) =>
            _fadePage(state, const DesktopHomeView()),
      ),
      GoRoute(
        path: Routes.FAVORITES,
        name: Routes.FAVORITES,
        pageBuilder: (context, state) =>
            _fadePage(state, const FavoritesView()),
      ),
    ],
  );
}
