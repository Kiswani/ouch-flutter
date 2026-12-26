import 'package:ouch/ouch.dart';
import 'package:ouch/src/capture.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ring keeps the newest', () {
    final r = Ring<int>(3);
    for (var i = 1; i <= 5; i++) {
      r.push(i);
    }
    expect(r.all(), [3, 4, 5]);
  });

  test('records without the query string', () {
    Capture.record('POST', Uri.parse('https://api.example.com/v1/cart?token=secret#x'), 500, 12);
    final last = Capture.network.all().last;
    expect(last.url, 'https://api.example.com/v1/cart');
    expect(last.status, 500);
  });

  testWidgets('shows the Report button and opens the sheet', (t) async {
    Ouch.start(key: 'pk_test_0123456789abcdef01234567', options: const OuchOptions(captureNetwork: false, captureLogs: false));
    await t.pumpWidget(const MaterialApp(builder: Ouch.builder, home: Scaffold(body: Center(child: Text('Checkout')))));
    expect(find.text('Report'), findsOneWidget);
    await t.runAsync(() async => Ouch.showReport());
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Where does it hurt?'), findsOneWidget);
    expect(find.text('Send it'), findsOneWidget);
  });
}
