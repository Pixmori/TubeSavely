import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:tubesavely/app/data/models/video_model.dart';
import 'package:tubesavely/app/modules/video/convert/views/convert_view.dart';
import 'package:tubesavely/app/modules/video/detail/views/video_detail_view.dart';
import 'package:tubesavely/app/modules/video/player/views/video_player_view.dart';
import 'package:tubesavely/app/routes/app_router.dart';
import 'package:tubesavely/app/routes/app_routes.dart';

void main() {
  testWidgets('expired sessions keep splash and redirect from main', (
    tester,
  ) async {
    final router = GoRouter(
      initialLocation: Routes.SPLASH,
      routes: [
        for (final path in [Routes.SPLASH, Routes.MAIN, Routes.LOGIN])
          GoRoute(path: path, builder: (_, _) => Text(path)),
      ],
    );
    addTearDown(router.dispose);
    redirectExpiredSession(router);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();

    redirectExpiredSession(router);
    await tester.pumpAndSettle();
    expect(router.state.uri.path, Routes.SPLASH);

    router.go(Routes.MAIN);
    await tester.pumpAndSettle();
    redirectExpiredSession(router);
    await tester.pumpAndSettle();
    expect(router.state.uri.path, Routes.LOGIN);
  });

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

  test('route extra arguments map cleanly to detail, player and convert views', () {
    final video = VideoModel(
      id: 'v1',
      title: 'Test Video',
      url: 'https://example.com/v1',
    );
    final detailView = VideoDetailView(initialVideo: video);
    const playerView = VideoPlayerView(initialArguments: 'https://example.com/v1.mp4');
    const convertView = ConvertView(initialArguments: {'path': '/tmp/a.mp4'});

    expect(detailView.initialVideo?.id, 'v1');
    expect(playerView.initialArguments, 'https://example.com/v1.mp4');
    expect(convertView.initialArguments, {'path': '/tmp/a.mp4'});
  });
}
