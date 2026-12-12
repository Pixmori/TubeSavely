import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tubesavely/app/modules/splash/views/splash_view.dart';

void main() {
  testWidgets(
    'storage timeout exposes retry and still gates business services',
    (tester) async {
      final initialStorage = Completer<void>();
      final retryStorage = Completer<void>();
      var attempts = 0;
      var businessStarts = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: SplashView(
            prepareStorage: () =>
                attempts++ == 0 ? initialStorage.future : retryStorage.future,
            prepareServices: () async {
              businessStarts++;
            },
          ),
        ),
      );

      await tester.pump(const Duration(seconds: 10));
      expect(find.byType(FilledButton), findsOneWidget);
      expect(businessStarts, 0);

      await tester.tap(find.byType(FilledButton));
      await tester.pump();
      expect(find.byType(FilledButton), findsNothing);
      initialStorage.complete();
      await tester.pump(const Duration(seconds: 1));
      expect(businessStarts, 0);

      retryStorage.complete();
      await tester.pump();
      expect(attempts, 2);
      expect(businessStarts, 1);
    },
  );
}
