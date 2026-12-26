import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'package:flutter/widgets.dart' as widgets show runApp;

import 'capture.dart';

part 'window.dart';

class OuchOptions {
  const OuchOptions({this.appVersion, this.build, this.showButton, this.captureNetwork = true, this.captureLogs = true, this.host = 'https://ouch.dev'});

  /// Your app's version, such as "1.4.0". Shown on reports and used to tell which build a fix ships in.
  final String? appVersion;

  /// Your build number.
  final String? build;

  /// Show the floating Report button. Defaults to true for pk_test_ keys, false for pk_live_.
  final bool? showButton;

  /// Record requests made through dart:io's HttpClient (package:http, Dio…).
  final bool captureNetwork;

  /// Attach print, debugPrint and Flutter errors to reports.
  final bool captureLogs;

  /// Where reports are sent.
  final String host;
}

class OuchSentReport {
  const OuchSentReport(this.ref, this.url, this.title);
  final String ref;
  final String? url;
  final String? title;
}

/// Blacks out its child in report screenshots, for anything private. Password fields are always hidden.
class OuchPrivate extends StatelessWidget {
  const OuchPrivate({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => child;
}

class _Picked {
  _Picked(this.selector, this.text);
  /// The widget's type and key, for whoever fixes it. Never shown to the person reporting.
  final String selector;
  final String? text;

  /// The words on it, short enough for the sheet.
  String? get label {
    final t = (text ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();
    return t.isEmpty ? null : (t.length > 40 ? '${t.substring(0, 38).trim()}…' : t);
  }
}

class Ouch {
  /// This SDK's version (set by sdks/publish.sh).
  static const version = '0.4.0';

  Ouch._();

  static String? _key;
  static OuchOptions _options = const OuchOptions();
  static Map<String, String> _reporter = {};
  static String? _testCase;
  static String? _screen;
  static bool _started = false;

  /// False when the project's plan hides the Ouch name in the report window (Studio).
  static bool _branded = true;
  static final _shotKey = GlobalKey();
  static final _layerKey = GlobalKey<_LayerState>();

  /// Starts Ouch and runs your app, so prints and uncaught errors are captured too.
  static void runApp(Widget app, {required String key, OuchOptions options = const OuchOptions()}) {
    runZonedGuarded(() {
      WidgetsFlutterBinding.ensureInitialized();
      start(key: key, options: options);
      widgets.runApp(app);
    }, (e, s) {
      Capture.log('error', '$e');
      Zone.root.print('$e\n$s');
    }, zoneSpecification: ZoneSpecification(print: (self, parent, zone, line) {
      if (_options.captureLogs) Capture.log('log', line);
      parent.print(zone, line);
    }));
  }

  /// Starts Ouch. Use [runApp] instead to capture print() too. Then add [builder] to your MaterialApp.
  static void start({required String key, OuchOptions options = const OuchOptions()}) {
    if (_started) return;
    if (!RegExp(r'^pk_(test|live)_[0-9a-f]{24}$').hasMatch(key)) {
      debugPrint("[Ouch] That isn't a project key. Copy it from SDK setup in Ouch.");
      return;
    }
    _started = true;
    _key = key;
    _options = options;
    Capture.ownHost = Uri.parse(options.host).host;
    if (options.captureNetwork) HttpOverrides.global = OuchHttpOverrides(HttpOverrides.current);
    if (options.captureLogs) {
      final dp = debugPrint;
      debugPrint = (String? m, {int? wrapWidth}) {
        if (m != null) Capture.log('log', m);
        dp(m, wrapWidth: wrapWidth);
      };
      final fe = FlutterError.onError;
      FlutterError.onError = (d) {
        Capture.log('error', d.exceptionAsString());
        fe?.call(d);
      };
    }
    _readSettings();
    if (options.appVersion != null) {
      _post('/v1/builds', {'key': key, 'platform': _platform, 'version': options.appVersion, 'build': options.build ?? '', 'sdk': 'flutter', 'sdkVersion': Ouch.version}).catchError((_) => <String, dynamic>{});
    }
  }

  /// Pass to MaterialApp/CupertinoApp `builder:`. Adds the Report button and the report sheet over your app.
  static Widget builder(BuildContext context, Widget? child) => _Layer(key: _layerKey, child: child ?? const SizedBox());

  /// Says who is testing, so reports show their name and they can be asked if a fix works.
  static void identify({String? id, String? email, String? name}) =>
      _reporter = {if (id != null) 'id': id, if (email != null) 'email': email, if (name != null) 'name': name};

  /// The test case being run, such as "UOU-02".
  static void setTestCase(String? ref) => _testCase = ref;

  /// The screen the user is on, such as "Checkout".
  static void setScreen(String? name) => _screen = name;

  /// Adds a line to the log attached to reports.
  static void log(String message, {String level = 'log'}) => Capture.log(level, message);

  /// Opens the report sheet.
  static void showReport() => _layerKey.currentState?.open();

  /// Sends a report without the sheet, for example from your own feedback form.
  static Future<OuchSentReport> send(String description) async => _send(description, null, await _layerKey.currentState?.capture());

  static String get _platform => kIsWeb ? 'web' : Platform.operatingSystem; // ios, android, macos, windows, linux

  static Future<OuchSentReport> _send(String description, _Picked? picked, Uint8List? png) async {
    final view = ui.PlatformDispatcher.instance.implicitView;
    final size = view == null ? null : view.physicalSize / view.devicePixelRatio;
    final screen = _screen ?? 'App';
    final body = <String, Object?>{
      'key': _key,
      'description': description,
      'page': {'url': 'app://flutter/$screen', 'title': screen, if (picked != null) 'selector': picked.selector, if (picked?.text != null) 'selectorText': picked!.text},
      'device': {
        'platform': _platform,
        'os': kIsWeb ? 'Web' : '${Platform.operatingSystem} ${Platform.operatingSystemVersion}',
        'browser': 'Flutter',
        if (size != null) 'viewport': '${size.width.round()} × ${size.height.round()}',
        'locale': ui.PlatformDispatcher.instance.locale.toLanguageTag(),
        if (_options.appVersion != null) 'appVersion': _options.appVersion,
        if (_options.build != null) 'build': _options.build,
      },
      'console': Capture.logs.all().reversed.take(60).toList().reversed.map((l) => l.toJson()).toList(),
      'network': Capture.network.all().reversed.take(60).toList().reversed.map((n) => n.toJson()).toList(),
      if (_reporter.isNotEmpty) 'reporter': _reporter,
      if (_testCase != null) 'testCaseRef': _testCase,
      if (png != null) 'screenshot': 'data:image/png;base64,${base64Encode(png)}',
    };
    final j = await _post('/v1/reports', body);
    final ref = j['ref'] as String?;
    if (ref == null) throw Exception(j['error'] ?? "Couldn't send the report");
    return OuchSentReport(ref, j['url'] as String?, j['title'] as String?);
  }

  /// Asks Ouch whether this project's plan shows the Ouch name.
  static Future<void> _readSettings() async {
    final c = HttpClient();
    try {
      final res = await (await c.getUrl(Uri.parse('${_options.host}/v1/config?key=$_key'))).close().timeout(const Duration(seconds: 20));
      final j = jsonDecode(await res.transform(utf8.decoder).join());
      if (j is Map && j['badge'] is bool) _branded = j['badge'] as bool;
    } catch (_) {
      // Offline: keep what we have.
    } finally {
      c.close();
    }
  }

  static Future<Map<String, dynamic>> _post(String path, Map<String, Object?> body) async {
    final c = HttpClient();
    try {
      final req = await c.postUrl(Uri.parse('${_options.host}$path'));
      req.headers.contentType = ContentType.json;
      req.add(utf8.encode(jsonEncode(body)));
      final res = await req.close().timeout(const Duration(seconds: 60));
      final text = await res.transform(utf8.decoder).join();
      final j = (text.isEmpty ? <String, dynamic>{} : jsonDecode(text)) as Map<String, dynamic>;
      if (res.statusCode >= 300) throw Exception(j['error'] ?? "Couldn't send the report (${res.statusCode})");
      return j;
    } finally {
      c.close();
    }
  }
}
