import 'dart:io';

import 'package:astra_test/astra_test.dart';
import 'package:flutter_test/flutter_test.dart';

/// Sends a real report when ASTRA_E2E_KEY is set (to a demo project), so the server checks the payload.
void main() {
  final key = Platform.environment['ASTRA_E2E_KEY'];
  TestWidgetsFlutterBinding.ensureInitialized();
  test('sends a real report', () async {
    HttpOverrides.global = null; // flutter_test blocks real requests by default
    AstraTest.start(key: key!, options: const AstraTestOptions(appVersion: '9.9.0', build: '1', captureNetwork: false, captureLogs: false));
    AstraTest.identify(email: 'sdk-e2e@astratest.dev', name: 'Flutter SDK e2e');
    AstraTest.setScreen('Flutter self-test');
    AstraTest.log('Checkout failed: promo returned percent', level: 'error');
    final s = await AstraTest.send('Flutter SDK end-to-end check: promo code shows applied but the total does not change.');
    expect(s.ref, startsWith('AT-'));
    // ignore: avoid_print
    print('SENT ${s.ref}');
  }, skip: key == null ? 'Set ASTRA_E2E_KEY to run' : false, timeout: const Timeout(Duration(seconds: 90)));
}
