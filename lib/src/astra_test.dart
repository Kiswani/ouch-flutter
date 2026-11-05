import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'package:flutter/widgets.dart' as widgets show runApp;

import 'capture.dart';

const _cobalt = Color(0xFF2F55D4);
const _midnight = Color(0xFF0E1A3D);

class AstraTestOptions {
  const AstraTestOptions({this.appVersion, this.build, this.showButton, this.captureNetwork = true, this.captureLogs = true, this.host = 'https://astratest.dev'});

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

class AstraSentReport {
  const AstraSentReport(this.ref, this.url, this.title);
  final String ref;
  final String? url;
  final String? title;
}

/// Blacks out its child in report screenshots, for anything private. Password fields are always hidden.
class AstraPrivate extends StatelessWidget {
  const AstraPrivate({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => child;
}

class _Picked {
  _Picked(this.selector, this.text);
  final String selector;
  final String? text;
}

class AstraTest {
  /// This SDK's version (set by sdks/publish.sh).
  static const version = '0.1.1';

  AstraTest._();

  static String? _key;
  static AstraTestOptions _options = const AstraTestOptions();
  static Map<String, String> _reporter = {};
  static String? _testCase;
  static String? _screen;
  static bool _started = false;
  static final _shotKey = GlobalKey();
  static final _layerKey = GlobalKey<_LayerState>();

  /// Starts Astra Test and runs your app, so prints and uncaught errors are captured too.
  static void runApp(Widget app, {required String key, AstraTestOptions options = const AstraTestOptions()}) {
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

  /// Starts Astra Test. Use [runApp] instead to capture print() too. Then add [builder] to your MaterialApp.
  static void start({required String key, AstraTestOptions options = const AstraTestOptions()}) {
    if (_started) return;
    if (!RegExp(r'^pk_(test|live)_[0-9a-f]{24}$').hasMatch(key)) {
      debugPrint("[AstraTest] That isn't a project key. Copy it from SDK setup in Astra Test.");
      return;
    }
    _started = true;
    _key = key;
    _options = options;
    Capture.ownHost = Uri.parse(options.host).host;
    if (options.captureNetwork) HttpOverrides.global = AstraHttpOverrides(HttpOverrides.current);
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
    if (options.appVersion != null) {
      _post('/v1/builds', {'key': key, 'platform': _platform, 'version': options.appVersion, 'build': options.build ?? '', 'sdk': 'flutter', 'sdkVersion': AstraTest.version}).catchError((_) => <String, dynamic>{});
    }
  }

  /// Pass to MaterialApp/CupertinoApp `builder:`. Adds the Report button and the report sheet over your app.
  static Widget builder(BuildContext context, Widget? child) => _Layer(key: _layerKey, child: child ?? const SizedBox());

  /// Says who is testing, so reports show their name and they can be asked if a fix works.
  static void identify({String? id, String? email, String? name}) =>
      _reporter = {if (id != null) 'id': id, if (email != null) 'email': email, if (name != null) 'name': name};

  /// The test case being run, such as "UAT-02".
  static void setTestCase(String? ref) => _testCase = ref;

  /// The screen the user is on, such as "Checkout".
  static void setScreen(String? name) => _screen = name;

  /// Adds a line to the log attached to reports.
  static void log(String message, {String level = 'log'}) => Capture.log(level, message);

  /// Opens the report sheet.
  static void showReport() => _layerKey.currentState?.open();

  /// Sends a report without the sheet, for example from your own feedback form.
  static Future<AstraSentReport> send(String description) async => _send(description, null, await _layerKey.currentState?.capture());

  static String get _platform => kIsWeb ? 'web' : Platform.operatingSystem; // ios, android, macos, windows, linux

  static Future<AstraSentReport> _send(String description, _Picked? picked, Uint8List? png) async {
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
    return AstraSentReport(ref, j['url'] as String?, j['title'] as String?);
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

class _Layer extends StatefulWidget {
  const _Layer({super.key, required this.child});
  final Widget child;
  @override
  State<_Layer> createState() => _LayerState();
}

enum _Mode { idle, sheet, picking }

class _LayerState extends State<_Layer> {
  _Mode mode = _Mode.idle;
  Uint8List? shot;
  _Picked? picked;
  Rect? pickedRect;
  final text = TextEditingController();
  bool sending = false;
  String? error;
  AstraSentReport? sent;
  Offset? buttonPos;

  bool get _showButton => AstraTest._started && (AstraTest._options.showButton ?? (AstraTest._key?.startsWith('pk_test_') ?? false));

  Future<void> open() async {
    if (!AstraTest._started || mode != _Mode.idle) return;
    shot = await capture();
    setState(() {
      mode = _Mode.sheet;
      picked = null;
      pickedRect = null;
      sent = null;
      error = null;
      text.clear();
    });
  }

  void close() => setState(() => mode = _Mode.idle);

  Future<Uint8List?> capture() async {
    final b = AstraTest._shotKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (b == null || !b.hasSize) return null;
    const ratio = 1.5;
    final img = await b.toImage(pixelRatio: ratio);
    final masks = _privateRects(b);
    ui.Image out = img;
    if (masks.isNotEmpty) {
      final rec = ui.PictureRecorder();
      final c = Canvas(rec);
      c.drawImage(img, Offset.zero, Paint());
      final p = Paint()..color = Colors.black;
      for (final r in masks) {
        c.drawRect(Rect.fromLTWH(r.left * ratio, r.top * ratio, r.width * ratio, r.height * ratio), p);
      }
      out = await rec.endRecording().toImage(img.width, img.height);
    }
    final data = await out.toByteData(format: ui.ImageByteFormat.png);
    return data?.buffer.asUint8List();
  }

  List<Rect> _privateRects(RenderRepaintBoundary boundary) {
    final rects = <Rect>[];
    void visit(Element e) {
      final w = e.widget;
      final secret = w is AstraPrivate || (w is EditableText && w.obscureText);
      if (secret) {
        final ro = e.renderObject;
        if (ro is RenderBox && ro.hasSize && ro.attached) {
          rects.add(MatrixUtils.transformRect(ro.getTransformTo(boundary), Offset.zero & ro.size));
          return;
        }
      }
      e.visitChildren(visit);
    }

    AstraTest._shotKey.currentContext?.visitChildElements(visit);
    return rects;
  }

  void _pickAt(Offset global) {
    final boundary = AstraTest._shotKey.currentContext?.findRenderObject() as RenderBox?;
    Element? best;
    Rect? bestRect;
    void visit(Element e) {
      final ro = e.renderObject;
      if (ro is RenderBox && ro.hasSize && ro.attached && boundary != null) {
        final r = MatrixUtils.transformRect(ro.getTransformTo(boundary), Offset.zero & ro.size);
        if (!r.contains(boundary.globalToLocal(global))) return;
        if (_meaningful(e.widget)) {
          best = e;
          bestRect = r;
        }
      }
      e.visitChildren(visit);
    }

    AstraTest._shotKey.currentContext?.visitChildElements(visit);
    if (best != null) {
      final w = best!.widget;
      final k = w.key is ValueKey ? '#${(w.key as ValueKey).value}' : '';
      picked = _Picked('${w.runtimeType}$k', _textOf(best!));
      pickedRect = bestRect;
    }
    setState(() {});
    Future.delayed(const Duration(milliseconds: 450), () => setState(() => mode = _Mode.sheet));
  }

  static bool _meaningful(Widget w) =>
      w is Text || w is RichText || w is ButtonStyleButton || w is IconButton || w is Icon || w is Image || w is ListTile ||
      w is TextField || w is Checkbox || w is Switch || w is Card || w is Chip || w is InkWell || w is GestureDetector;

  static String? _textOf(Element e) {
    String? found;
    void v(Element x) {
      if (found != null) return;
      final w = x.widget;
      if (w is Text && (w.data ?? w.textSpan?.toPlainText() ?? '').isNotEmpty) {
        found = w.data ?? w.textSpan!.toPlainText();
        return;
      }
      x.visitChildren(v);
    }

    v(e);
    return found;
  }

  Future<void> _send() async {
    final t = text.text.trim();
    if (t.length < 3 || sending) return;
    setState(() {
      sending = true;
      error = null;
    });
    try {
      final s = await AstraTest._send(t, picked, shot);
      setState(() => sent = s);
    } catch (e) {
      setState(() => error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      setState(() => sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return Stack(children: [
      RepaintBoundary(key: AstraTest._shotKey, child: widget.child),
      if (_showButton && mode == _Mode.idle)
        Positioned(
          left: buttonPos?.dx,
          top: buttonPos?.dy,
          right: buttonPos == null ? 16 : null,
          bottom: buttonPos == null ? mq.padding.bottom + 24 : null,
          child: GestureDetector(
            onPanUpdate: (d) {
              final box = context.findRenderObject() as RenderBox;
              final p = (buttonPos ?? Offset(box.size.width - 120, box.size.height - mq.padding.bottom - 64)) + d.delta;
              setState(() => buttonPos = p);
            },
            child: Material(
              color: _midnight,
              shape: const StadiumBorder(),
              elevation: 6,
              child: InkWell(
                customBorder: const StadiumBorder(),
                onTap: open,
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  child: Text('✦  Report', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 14)),
                ),
              ),
            ),
          ),
        ),
      if (mode == _Mode.picking)
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) => _pickAt(d.globalPosition),
            child: Container(
              color: Colors.black12,
              child: Stack(children: [
                if (pickedRect != null)
                  Positioned.fromRect(rect: pickedRect!.inflate(3), child: DecoratedBox(decoration: BoxDecoration(border: Border.all(color: _cobalt, width: 2), borderRadius: BorderRadius.circular(6)))),
                Positioned(
                  top: mq.padding.top + 16,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(color: _cobalt, borderRadius: BorderRadius.circular(18)),
                      child: const Text("Tap what's wrong", style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 15, decoration: TextDecoration.none)),
                    ),
                  ),
                ),
              ]),
            ),
          ),
        ),
      if (mode == _Mode.sheet) Positioned.fill(child: Overlay(initialEntries: [OverlayEntry(builder: (_) => _sheet(context))])),
    ]);
  }

  Widget _sheet(BuildContext context) {
    final mq = MediaQuery.of(context);
    final ready = text.text.trim().length >= 3 && !sending;
    final nNet = Capture.network.all().length, nLog = Capture.logs.all().length;
    return Stack(children: [
      Positioned.fill(child: GestureDetector(onTap: close, child: const ColoredBox(color: Color(0x66000000)))),
      Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Material(
              color: Colors.white,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
              child: Padding(
                padding: EdgeInsets.fromLTRB(20, 18, 20, 20 + mq.padding.bottom),
                child: sent != null
                    ? Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('✓  Sent as ${sent!.ref}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: Color(0xFF0E7C66))),
                        const SizedBox(height: 6),
                        const Text("Thanks. We'll let you know when it's fixed.", style: TextStyle(color: Color(0xFF5B6270))),
                        const SizedBox(height: 14),
                        Align(alignment: Alignment.centerRight, child: TextButton(onPressed: close, child: const Text('Done'))),
                      ])
                    : Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          const Expanded(child: Text('Report an issue', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700))),
                          TextButton(onPressed: close, child: const Text('Cancel')),
                        ]),
                        const SizedBox(height: 8),
                        const Text("What's wrong? Point at it", style: TextStyle(fontSize: 12, color: Color(0xFF646B78))),
                        const SizedBox(height: 6),
                        InkWell(
                          onTap: () => setState(() => mode = _Mode.picking),
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            decoration: BoxDecoration(color: _cobalt.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(8)),
                            child: Text(picked == null ? 'Nothing selected · Point at it' : '${picked!.selector} · Change',
                                style: TextStyle(fontFamily: 'monospace', fontSize: 13, color: picked == null ? const Color(0xFF646B78) : _cobalt)),
                          ),
                        ),
                        const SizedBox(height: 12),
                        const Text('What happened?', style: TextStyle(fontSize: 12, color: Color(0xFF646B78))),
                        const SizedBox(height: 6),
                        TextField(
                          controller: text,
                          minLines: 3,
                          maxLines: 6,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(hintText: 'Say it in your own words', border: OutlineInputBorder()),
                        ),
                        const SizedBox(height: 10),
                        Text(['Attached:', if (shot != null) 'Screenshot ·', if (nNet > 0) '$nNet requests ·', if (nLog > 0) '$nLog log lines ·', 'device details'].join(' '),
                            style: const TextStyle(fontSize: 12, color: Color(0xFF646B78))),
                        if (error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(error!, style: const TextStyle(color: Color(0xFFB42318)))),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          height: 46,
                          child: FilledButton(
                            style: FilledButton.styleFrom(backgroundColor: _cobalt, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                            onPressed: ready ? _send : null,
                            child: Text(sending ? 'Sending…' : 'Send report'),
                          ),
                        ),
                      ]),
              ),
            ),
          ),
        ),
      ),
    ]);
  }
}
