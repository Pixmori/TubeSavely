import 'package:flutter_test/flutter_test.dart';
import 'package:tubesavely/app/utils/system_proxy.dart';

void main() {
  group('SystemProxy.parseProxyString', () {
    test('parses plain host:port', () {
      expect(SystemProxy.parseProxyString('127.0.0.1:7890'), '127.0.0.1:7890');
    });

    test('parses http and https URLs', () {
      expect(SystemProxy.parseProxyString('http://127.0.0.1:7890/'),
          '127.0.0.1:7890');
      expect(SystemProxy.parseProxyString('https://10.0.0.2:8080'),
          '10.0.0.2:8080');
    });

    test('parses Windows multi-protocol ProxyServer string', () {
      expect(
        SystemProxy.parseProxyString(
            'http=127.0.0.1:7890;https=127.0.0.1:7890;socks=127.0.0.1:7891'),
        '127.0.0.1:7890',
      );
      expect(
        SystemProxy.parseProxyString('https=192.168.1.5:10809'),
        '192.168.1.5:10809',
      );
    });

    test('ignores socks-only or invalid proxy strings', () {
      expect(SystemProxy.parseProxyString('socks5://127.0.0.1:7891'), isNull);
      expect(SystemProxy.parseProxyString(''), isNull);
      expect(SystemProxy.parseProxyString('127.0.0.1'), isNull);
      expect(SystemProxy.parseProxyString('127.0.0.1:99999'), isNull);
    });
  });
}
