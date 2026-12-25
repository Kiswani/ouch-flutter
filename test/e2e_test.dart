import 'dart:io';

import 'package:ouch/ouch.dart';
import 'package:flutter_test/flutter_test.dart';

/// Sends a real report when OUCH_E2E_KEY is set (to a demo project), so the server checks the payload.
void main() {
  final key = Platform.environment['OUCH_E2E_KEY'];
  TestWidgetsFlutterBinding.ensureInitialized();
  test('sends a real report', () async {
    HttpOverrides.global = null; // flutter_test blocks real requests by default
    Ouch.start(key: key!, options: const OuchOptions(appVersion: '9.9.0', build: '1', captureNetwork: false, captureLogs: false));
    Ouch.identify(email: 'sdk-e2e@ouch.dev', name: 'Flutter SDK e2e');
    Ouch.setScreen('Flutter self-test');
    Ouch.log('Checkout failed: promo returned percent', level: 'error');
    final s = await Ouch.send('Flutter SDK end-to-end check: promo code shows applied but the total does not change.');
    expect(s.ref, startsWith('OU-'));
    // ignore: avoid_print
    print('SENT ${s.ref}');
  }, skip: key == null ? 'Set OUCH_E2E_KEY to run' : false, timeout: const Timeout(Duration(seconds: 90)));
}
