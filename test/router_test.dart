import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:tubesavely/app/routes/app_router.dart';
import 'package:tubesavely/app/routes/app_routes.dart';

void main() {
  test('createAppRouter registers all expected routes', () {
    final router = createAppRouter(initialLocation: Routes.SETTINGS);
    final paths = router.configuration.routes
        .whereType<GoRoute>()
        .map((r) => r.path)
        .toSet();

    expect(paths, containsAll(<String>[
      Routes.SPLASH,
      Routes.MAIN,
      Routes.HOME,
      Routes.VIDEO_DETAIL,
      Routes.SETTINGS,
      Routes.HISTORY,
      Routes.TASKS,
      Routes.VIDEO_PLAYER,
      Routes.LOGIN,
      Routes.PROFILE,
      Routes.CONVERT,
      Routes.MORE,
      Routes.DEVELOPER,
      Routes.FEEDBACK,
      Routes.API_TEST,
      Routes.TASK,
      Routes.COMPRESS,
      Routes.DESKTOP_HOME,
      Routes.FAVORITES,
    ]));
    expect(paths.length, 19);
  });
}
