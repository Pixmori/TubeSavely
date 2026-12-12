import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:toastification/toastification.dart';
import 'package:tubesavely/app/core/providers/app_services_providers.dart';
import 'package:tubesavely/app/data/models/video_model.dart';
import 'package:tubesavely/app/data/providers/storage_provider.dart';
import 'package:tubesavely/app/data/repositories/feedback_repository.dart';
import 'package:tubesavely/app/modules/feedback/providers/feedback_provider.dart';
import 'package:tubesavely/app/modules/history/providers/history_provider.dart';

VideoModel _video(String id) =>
    VideoModel(id: id, title: id, url: 'https://example.com/$id');

class _DelayedFeedback extends FeedbackRepository {
  final result = Completer<bool>();

  @override
  Future<bool> submitFeedback(
    String content, {
    String? email,
    String? name,
    String type = 'bug',
  }) => result.future;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'deleting filtered history preserves hidden and concurrent entries',
    (tester) async {
      await tester.pumpWidget(
        const ToastificationWrapper(child: MaterialApp(home: Scaffold())),
      );
      await tester.runAsync(() async {
        SharedPreferences.setMockInitialValues({});
        final storage = StorageProvider();
        await storage.init();
        await Future.wait([
          storage.addToDownloadHistory(_video('match')),
          storage.addToDownloadHistory(_video('hidden')),
        ]);
        final container = ProviderContainer(
          overrides: [storageProvider.overrideWithValue(storage)],
        );
        addTearDown(container.dispose);
        container.listen(historyProvider, (_, _) {});
        final history = container.read(historyProvider.notifier);
        history.searchHistory('match');
        history.toggleEditMode();
        history.selectAll();

        await Future.wait([
          history.deleteSelected(),
          storage.addToDownloadHistory(_video('new')),
        ]);

        expect(storage.getDownloadHistory().map((video) => video.id), [
          'hidden',
          'new',
        ]);
        expect(container.read(historyProvider).searchKeyword, 'match');
        expect(container.read(historyProvider).historyList, isEmpty);
      });
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    },
  );

  test(
    'feedback success after disposal leaves the closed page alone',
    () async {
      final repository = _DelayedFeedback();
      final container = ProviderContainer(
        overrides: [feedbackRepositoryProvider.overrideWithValue(repository)],
      );
      addTearDown(container.dispose);
      final subscription = container.listen(feedbackProvider, (_, _) {});
      final notifier = container.read(feedbackProvider.notifier);
      notifier.contentController.text = 'Example feedback';
      final submit = notifier.submitFeedback();
      expect(container.read(feedbackProvider).isSubmitting, isTrue);

      subscription.close();
      await container.pump();
      repository.result.complete(true);
      expect(await submit, isFalse);

      expect(container.exists(feedbackProvider), isFalse);
    },
  );
}
