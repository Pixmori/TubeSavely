import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tubesavely/app/core/providers/app_services_providers.dart';
import 'package:tubesavely/app/modules/login/providers/login_provider.dart';
import 'package:tubesavely/app/services/user_service.dart';

class _DelayedUserService extends UserService {
  final response = Completer<Map<String, dynamic>>();

  @override
  Future<Map<String, dynamic>> login(String email, String password) =>
      response.future;
}

void main() {
  for (final success in [true, false]) {
    test('ignores a login result after disposal (success: $success)', () async {
      final service = _DelayedUserService();
      final container = ProviderContainer(
        overrides: [userServiceProvider.overrideWithValue(service)],
      );
      addTearDown(container.dispose);
      final subscription = container.listen(loginProvider, (_, _) {});
      final notifier = container.read(loginProvider.notifier);
      notifier.emailController.text = 'user@example.com';
      notifier.passwordController.text = 'password';
      final login = notifier.login();
      expect(container.read(loginProvider).isLoading, isTrue);

      subscription.close();
      await container.pump();
      service.response.complete({'success': success});
      await login;

      expect(container.exists(loginProvider), isFalse);
    });
  }
}
