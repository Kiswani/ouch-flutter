import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ouch/ouch.dart';
import 'package:ouch/src/capture.dart';

/// Goes through the whole report window against a stand-in server. Set OUCH_SHOTS=folder to keep a picture of every step.
void main() {
  final folder = Platform.environment['OUCH_SHOTS'];
  final frame = GlobalKey();
  late HttpServer server;
  Map<String, dynamic>? last;
  var badge = true, fail = false, n = 130;

  Future<void> fonts() async {
    for (final (family, files) in [
      ('packages/ouch/OuchDisplay', ['FunnelDisplay-ExtraBold']),
      ('packages/ouch/OuchSans', ['FunnelSans-Regular', 'FunnelSans-SemiBold']),
      ('packages/ouch/OuchSerif', ['InstrumentSerif-Italic']),
    ]) {
      final l = FontLoader(family);
      for (final f in files) {
        l.addFont(Future.value(ByteData.sublistView(File('fonts/$f.ttf').readAsBytesSync())));
      }
      await l.load();
    }
  }

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 12; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> shot(WidgetTester t, String name) async {
    if (folder == null) return;
    await t.runAsync(() async {
      final b = frame.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final d = await (await b.toImage(pixelRatio: 1.25)).toByteData(format: ui.ImageByteFormat.png);
      File('$folder/$name.png').writeAsBytesSync(d!.buffer.asUint8List());
    });
  }

  Widget app({bool dark = false}) => RepaintBoundary(
        key: frame,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData(brightness: dark ? Brightness.dark : Brightness.light, fontFamily: 'packages/ouch/OuchSans'),
          builder: Ouch.builder,
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const SizedBox(height: 40),
                const Text('SABLE', style: TextStyle(fontSize: 24)),
                const SizedBox(height: 20),
                const TextField(obscureText: true, decoration: InputDecoration(labelText: 'Password')),
                const SizedBox(height: 20),
                FilledButton(onPressed: () {}, child: const Text('Pay AED 304.80')),
              ]),
            ),
          ),
        ),
      );

  setUpAll(() async {
    HttpOverrides.global = null;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((q) async {
      final body = await utf8.decoder.bind(q).join();
      q.response.headers.contentType = ContentType.json;
      if (q.uri.path == '/v1/config') {
        q.response.write(jsonEncode({'badge': badge}));
      } else if (q.uri.path == '/v1/reports' && fail) {
        q.response.statusCode = 500;
        q.response.write(jsonEncode({'error': 'That did not go through.'}));
      } else {
        if (q.uri.path == '/v1/reports') last = jsonDecode(body) as Map<String, dynamic>;
        q.response.write(jsonEncode({'ref': 'OU-${n++}', 'url': 'https://ouch.dev', 'title': 'x'}));
      }
      await q.response.close();
    });
    await fonts();
    Ouch.start(key: 'pk_test_0123456789abcdef01234567', options: OuchOptions(host: 'http://127.0.0.1:${server.port}', captureNetwork: false, captureLogs: false, appVersion: '1.4.0', build: '214'));
    Ouch.identify(email: 'a@b.c');
    Ouch.setScreen('Checkout');
    Ouch.log('Cart total recalculated: 304.80');
    Capture.record('GET', Uri.parse('https://api.sable.shop/v1/cart?id=1'), 200, 48);
  });
  tearDownAll(() => server.close(force: true));

  Future<void> walk(WidgetTester t, String k, {required bool dark}) async {
    t.view.physicalSize = const Size(1206, 2622);
    t.view.devicePixelRatio = 3;
    t.view.padding = const FakeViewPadding(top: 177, bottom: 102);
    addTearDown(t.view.reset);
    await t.pumpWidget(app(dark: dark));
    await t.runAsync(() async {
      for (final f in ['philosopher.webp', 'silk.webp', 'bang.png']) {
        await precacheImage(AssetImage('assets/$f', package: 'ouch'), frame.currentContext!);
      }
    });
    await settle(t);
    await shot(t, '${k}0app');
    await t.tap(find.text('Report'));
    await settle(t);
    expect(find.text('Where does it hurt?'), findsOneWidget);
    expect(find.text('The whole screen'), findsOneWidget);
    expect(t.widget<TextField>(find.byType(TextField).last).focusNode!.hasFocus, isTrue, reason: 'ready to type');
    await shot(t, '${k}1write');

    await t.tap(find.text('Point at it'));
    await settle(t);
    expect(find.text('Tap what hurts.'), findsOneWidget);
    await shot(t, '${k}2pick');
    await t.tapAt(t.getCenter(find.widgetWithText(FilledButton, 'Pay AED 304.80')));
    await t.pump(const Duration(milliseconds: 200));
    await shot(t, '${k}3ring');
    await settle(t);
    expect(find.text('Change'), findsOneWidget);
    expect(find.text('Pay AED 304.80'), findsNWidgets(2), reason: "the sheet shows the button's own words");
    await t.enterText(find.byType(TextField).last, 'I tapped it twice and nothing happened.');
    await settle(t);
    await shot(t, '${k}4picked');

    await t.tap(find.text('See what’s sent'));
    await settle(t);
    expect(find.text('The last request'), findsOneWidget);
    await shot(t, '${k}5contents');
    await t.tap(find.bySemanticsLabel('Back'));
    await settle(t);

    fail = true;
    await t.tap(find.text('Send it'));
    await settle(t);
    expect(find.text('Try again'), findsOneWidget);
    await shot(t, '${k}6error');
    fail = false;
    await t.tap(find.text('Try again'));
    await settle(t);
    final page = last!['page'] as Map;
    expect(page['selectorText'], 'Pay AED 304.80');
    expect(last!['screenshot'], startsWith('data:image/png;base64,'));
  }

  testWidgets('from pointing to noted, then the short banner', (t) async {
    await walk(t, 'l', dark: false);
    expect(find.text('Noted.'), findsOneWidget);
    expect(find.text('He felt\nthat one.'), findsOneWidget);
    await shot(t, 'l7sent');
    await t.tap(find.text('Report another'));
    await settle(t);
    await t.enterText(find.byType(TextField).last, 'A second one');
    await settle(t);
    await t.tap(find.text('Send it'));
    await settle(t);
    expect(find.text('Noted.'), findsOneWidget);
    expect(find.text('Done'), findsNothing);
    await shot(t, 'l8banner');
    await t.pump(const Duration(seconds: 5));
    await settle(t);
    expect(find.text('Noted.'), findsNothing);
  });

  testWidgets('dark, and a password is never read out', (t) async {
    await walk(t, 'd', dark: true);
    await shot(t, 'd8banner');
    await t.pump(const Duration(seconds: 5));
    await settle(t);
    await t.enterText(find.byType(TextField), 'secret-password');
    await t.tap(find.text('Report'));
    await settle(t);
    await t.tap(find.text('Point at it'));
    await settle(t);
    await t.tapAt(t.getCenter(find.byType(TextField)));
    await settle(t);
    expect(find.text('Password'), findsWidgets);
    await t.enterText(find.byType(TextField).last, 'Wrong field');
    await settle(t);
    await t.tap(find.text('Send it'));
    await settle(t);
    expect(jsonEncode({...last!, 'screenshot': ''}), isNot(contains('secret-password')));
    await t.pump(const Duration(seconds: 5));
    await settle(t);
  });
}
