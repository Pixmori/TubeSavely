import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toastification/toastification.dart';
import 'package:tubesavely/app/core/i18n/app_strings.dart';
import 'package:tubesavely/app/core/providers/app_services_providers.dart';
import 'package:tubesavely/app/modules/desktop/views/desktop_about_dialog.dart';
import 'package:tubesavely/app/modules/desktop/views/desktop_auth_dialog.dart';
import 'package:tubesavely/app/modules/desktop/views/desktop_licenses_dialog.dart';
import 'package:tubesavely/app/services/user_service.dart';

class _DelayedAuth extends UserService {
  final response = Completer<Map<String, dynamic>>();
  bool? registering;

  @override
  Future<Map<String, dynamic>> login(String email, String password) {
    registering = false;
    return response.future;
  }

  @override
  Future<Map<String, dynamic>> register(
    String email,
    String password,
    String name,
  ) {
    registering = true;
    return response.future;
  }
}

void main() {
  for (final register in [false, true]) {
    testWidgets(
      'late auth response leaves the page below (register: $register)',
      (tester) async {
        final service = _DelayedAuth();
        final container = ProviderContainer(
          overrides: [userServiceProvider.overrideWithValue(service)],
        );
        addTearDown(container.dispose);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: ToastificationWrapper(
              child: MaterialApp(
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: const TextScaler.linear(0.6)),
                  child: child!,
                ),
                home: Builder(
                  builder: (context) => TextButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (context) => Scaffold(
                          body: TextButton(
                            onPressed: () => DesktopAuthDialog.show(context),
                            child: const Text('Open auth'),
                          ),
                        ),
                      ),
                    ),
                    child: const Text('First page'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('First page'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Open auth'));
        await tester.pumpAndSettle();

        final fields = find.byType(TextField);
        if (register) {
          await tester.tap(find.text(AppStrings.tr('register_now')));
          await tester.pump();
          await tester.enterText(fields.at(0), 'Test User');
        }
        await tester.enterText(fields.at(register ? 1 : 0), 'user@example.com');
        await tester.enterText(fields.last, 'password');
        await tester.tap(find.byType(ElevatedButton));
        await tester.pump();
        expect(service.registering, register);

        await tester.tap(find.byTooltip('Close'));
        await tester.pump(const Duration(milliseconds: 20));
        expect(find.byType(DesktopAuthDialog), findsOneWidget);
        service.response.complete({'success': true});
        await tester.pumpAndSettle();

        expect(find.byType(DesktopAuthDialog), findsNothing);
        expect(find.text('Open auth'), findsOneWidget);
      },
    );
  }

  testWidgets('desktop about and licenses omit an unavailable version', (
    tester,
  ) async {
    const channel = MethodChannel('dev.fluttercommunity.plus/package_info');
    final response = Completer<Object?>();
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (_) => response.future);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [DesktopAboutDialog(), DesktopLicensesDialog()],
            ),
          ),
        ),
      ),
    );

    expect(find.textContaining('1.1.0'), findsNothing);
    response.completeError(PlatformException(code: 'unavailable'));
    await tester.pumpAndSettle();
    expect(find.textContaining('1.1.0'), findsNothing);
    expect(find.textContaining('TubeSavely ·'), findsOneWidget);
  });
}
