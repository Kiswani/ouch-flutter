part of 'ouch.dart';

/// Ouch's colours, light and dark, following the app's theme.
class _Ink {
  _Ink(this.dark);
  final bool dark;
  Color _p(int light, int night) => Color(dark ? night : light);
  Color get text => _p(0xFF0E0E12, 0xFFF5F5F9);
  Color get quiet => _p(0xFF5F5F6B, 0xFFA9A9B7);
  Color get sheet => _p(0xFFFFFFFF, 0xFF1B1B21);
  Color get well => _p(0xFFF1F1F5, 0xFF2B2B34);
  Color get field => _p(0xFFF6F6F9, 0xFF121217);
  Color get line => _p(0x241E1E46, 0x24FFFFFF);
  Color get link => _p(0xFF3A47E0, 0xFFA0A9FF);
  Color get ring => _p(0xFF4857FC, 0xFF7C88FF);
  Color get bad => _p(0xFFB3261E, 0xFFFF8F85);
  Color get onMain => _p(0xFFFFFFFF, 0xFF0E0E12);
  List<Color> get main => dark ? const [Colors.white, Color(0xFFDEDEE6)] : const [Color(0xFF34343E), Color(0xFF0E0E12)];
  List<Color> get plain => dark ? const [Color(0xFF383842), Color(0xFF2B2B36)] : const [Colors.white, Color(0xFFF4F4F8)];

  TextStyle display(double s) => TextStyle(fontFamily: 'packages/ouch/OuchDisplay', fontWeight: FontWeight.w800, fontSize: s, height: 1.06, letterSpacing: -s * .025, color: text, decoration: TextDecoration.none);
  TextStyle body(double s, [Color? c]) => TextStyle(fontFamily: 'packages/ouch/OuchSans', fontWeight: FontWeight.w400, fontSize: s, height: 1.3, letterSpacing: 0, color: c ?? text, decoration: TextDecoration.none);
  TextStyle semi(double s, [Color? c]) => body(s, c).copyWith(fontWeight: FontWeight.w600);
  TextStyle get serif => TextStyle(fontFamily: 'packages/ouch/OuchSerif', fontStyle: FontStyle.italic, fontWeight: FontWeight.w400, fontSize: 25, height: 1.12, letterSpacing: 0, color: text, decoration: TextDecoration.none);
}

const _hot = [Color(0xFFFF9A50), Color(0xFFF0709F), Color(0xFF5563FF)];

/// The gradient line around the picked thing.
void _paintRing(Canvas c, Rect r, double radius, double line, {bool halo = true}) {
  final rr = RRect.fromRectAndRadius(r, Radius.circular(radius.clamp(0, r.shortestSide / 2)));
  final p = Paint()..style = PaintingStyle.stroke;
  if (halo) c.drawRRect(rr, p..strokeWidth = line * 1.6..color = const Color(0xE6FFFFFF));
  c.drawRRect(
      rr,
      p
        ..strokeWidth = line
        ..color = Colors.black
        ..shader = ui.Gradient.linear(r.topLeft, r.bottomRight, _hot, const [0, .48, 1]));
}

class _Dim extends CustomPainter {
  _Dim(this.hole);
  final Rect? hole;
  @override
  void paint(Canvas c, Size s) {
    final all = Path()..addRect(Offset.zero & s);
    final h = hole?.inflate(6);
    if (h == null) {
      c.drawPath(all, Paint()..color = const Color(0x570E0E14));
      return;
    }
    final r = Path()..addRRect(RRect.fromRectAndRadius(h, Radius.circular(16.0.clamp(0, h.shortestSide / 2))));
    c.drawPath(Path.combine(PathOperation.difference, all, r), Paint()..color = const Color(0x6B0E0E14));
    _paintRing(c, h, 16, 4, halo: false);
  }

  @override
  bool shouldRepaint(_Dim old) => old.hole != hole;
}

/// The sheet's background: a little warmth in one corner, or the painted silk for an ending.
class _Backdrop extends CustomPainter {
  _Backdrop(this.ink, {this.silk = false});
  final _Ink ink;
  final bool silk;
  @override
  void paint(Canvas c, Size s) {
    final all = Offset.zero & s;
    c.drawRect(all, Paint()..color = ink.sheet);
    void glow(double x, double y, double r, int rgb, double a) {
      Color at(double k) => Color(0xFF000000 | rgb).withValues(alpha: a * k);
      c.drawRect(all, Paint()..shader = ui.Gradient.radial(Offset(x, y), r, [at(1), at(.42), at(0)], const [0, .5, 1]));
    }

    final w = s.width, h = s.height, m = w > h ? w : h;
    if (!silk) {
      glow(w * .96, -h * .04, w * .66, 0xFFB378, ink.dark ? .20 : .42);
      glow(w * 1.08, h * .24, w * .42, 0x707AFF, ink.dark ? .26 : .22);
    } else if (ink.dark) {
      glow(w * .98, h * .12, m * .62, 0xFF9A50, .58);
      glow(w * .86, h * .56, m * .52, 0xF0709F, .42);
      glow(w * 1.02, h * .98, m * .66, 0x5563FF, .66);
    }
  }

  @override
  bool shouldRepaint(_Backdrop old) => old.ink.dark != ink.dark || old.silk != silk;
}

class _Layer extends StatefulWidget {
  const _Layer({super.key, required this.child});
  final Widget child;
  @override
  State<_Layer> createState() => _LayerState();
}

enum _Mode { idle, sheet, picking }

enum _Page { write, contents, sent }

class _LayerState extends State<_Layer> {
  static const _quietFor = Duration(minutes: 5);
  static const _ratio = 1.5;
  static DateTime? _lastSent;

  _Mode mode = _Mode.idle;
  _Page page = _Page.write;
  bool opening = false;
  ui.Image? image;
  Uint8List? shot;
  Uint8List? marked;
  ui.Image? closeUp;
  _Picked? picked;
  Rect? pickedRect;
  Rect? hole;
  bool cardOnTop = false;
  final text = TextEditingController();
  final focus = FocusNode();
  bool sending = false;
  String? error;
  OuchSentReport? sent;
  String? banner;
  Timer? bannerTimer;
  Offset? buttonPos;

  bool get _showButton => Ouch._started && (Ouch._options.showButton ?? (Ouch._key?.startsWith('pk_test_') ?? false));
  bool get _branded => Ouch._branded;
  static String get _after => (Ouch._reporter['email'] ?? '').isEmpty ? 'It’s on the list.' : 'You’ll hear when it’s fixed.';

  @override
  void dispose() {
    bannerTimer?.cancel();
    text.dispose();
    focus.dispose();
    super.dispose();
  }

  Future<void> open() async {
    if (!Ouch._started || mode != _Mode.idle || opening) return;
    opening = true;
    setState(() => banner = null);
    try {
      image = await _photo();
      shot = image == null ? null : await _png(image!);
    } finally {
      opening = false;
    }
    picked = null;
    pickedRect = null;
    text.clear();
    await _mark();
    if (!mounted) return;
    setState(() {
      mode = _Mode.sheet;
      page = _Page.write;
      sent = null;
      error = null;
    });
    _type();
  }

  /// Puts the cursor in the field, once the sheet is there.
  void _type() => WidgetsBinding.instance.addPostFrameCallback((_) => mounted && mode == _Mode.sheet && page == _Page.write ? focus.requestFocus() : null);

  void close() {
    focus.unfocus();
    setState(() => mode = _Mode.idle);
  }

  Future<Uint8List?> capture() async {
    final i = await _photo();
    return i == null ? null : _png(i);
  }

  static Future<Uint8List?> _png(ui.Image i) async => (await i.toByteData(format: ui.ImageByteFormat.png))?.buffer.asUint8List();

  Future<ui.Image?> _photo() async {
    final b = Ouch._shotKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (b == null || !b.hasSize) return null;
    final img = await b.toImage(pixelRatio: _ratio);
    final masks = _privateRects(b);
    if (masks.isEmpty) return img;
    final rec = ui.PictureRecorder();
    final c = Canvas(rec)..drawImage(img, Offset.zero, Paint());
    for (final r in masks) {
      c.drawRect(Rect.fromLTWH(r.left * _ratio, r.top * _ratio, r.width * _ratio, r.height * _ratio), Paint()..color = Colors.black);
    }
    return rec.endRecording().toImage(img.width, img.height);
  }

  /// Circles the picked spot on the screenshot, and cuts a close-up of it for the sheet.
  Future<void> _mark() async {
    final img = image;
    marked = shot;
    closeUp = null;
    if (img == null) return;
    final size = Size(img.width.toDouble(), img.height.toDouble());
    Rect? r;
    if (pickedRect != null) {
      final p = pickedRect!.inflate(6).intersect((Offset.zero & (size / _ratio)).deflate(3));
      if (p.width > 4 && p.height > 4) r = Rect.fromLTRB(p.left * _ratio, p.top * _ratio, p.right * _ratio, p.bottom * _ratio);
    }
    final reach = r == null ? 0.0 : r.width.clamp(0, 420 * _ratio).toDouble();
    final side = r == null ? size.shortestSide : (reach + 36 * _ratio).clamp(150 * _ratio, size.shortestSide < 150 * _ratio ? 150 * _ratio : size.shortestSide).toDouble();
    double at(double v, double max) => v.clamp(0, max < 0 ? 0 : max).toDouble();
    final from = r == null ? Offset.zero : Offset(at(r.left + reach / 2 - side / 2, size.width - side), at(r.center.dy - side / 2, size.height - side));
    const out = 186.0;
    final f = out / side;
    final rec = ui.PictureRecorder();
    final c = Canvas(rec)..drawImageRect(img, from & Size.square(side), const Offset(0, 0) & const Size.square(out), Paint()..filterQuality = FilterQuality.medium);
    if (r != null) {
      final line = 4 * _ratio * f;
      _paintRing(c, Rect.fromLTRB((r.left - from.dx) * f, (r.top - from.dy) * f, (r.right - from.dx) * f, (r.bottom - from.dy) * f), 16 * _ratio * f, line < 7.2 ? 7.2 : line);
    }
    closeUp = await rec.endRecording().toImage(out.toInt(), out.toInt());
    if (r != null) {
      final rec = ui.PictureRecorder();
      final c = Canvas(rec)..drawImage(img, Offset.zero, Paint());
      _paintRing(c, r, 16 * _ratio, 4 * _ratio);
      marked = await _png(await rec.endRecording().toImage(img.width, img.height));
    }
  }

  List<Rect> _privateRects(RenderRepaintBoundary boundary) {
    final rects = <Rect>[];
    void visit(Element e) {
      final w = e.widget;
      final secret = w is OuchPrivate || (w is EditableText && w.obscureText);
      if (secret) {
        final ro = e.renderObject;
        if (ro is RenderBox && ro.hasSize && ro.attached) {
          rects.add(MatrixUtils.transformRect(ro.getTransformTo(boundary), Offset.zero & ro.size));
          return;
        }
      }
      e.visitChildren(visit);
    }

    Ouch._shotKey.currentContext?.visitChildElements(visit);
    return rects;
  }

  void _pickAt(Offset global) {
    if (hole != null) return;
    final boundary = Ouch._shotKey.currentContext?.findRenderObject() as RenderBox?;
    if (boundary == null) return;
    final at = boundary.globalToLocal(global);
    Element? best;
    Rect? bestRect;
    void visit(Element e) {
      final ro = e.renderObject;
      if (e.widget is Offstage && (e.widget as Offstage).offstage) return;
      if (ro is RenderBox && ro.hasSize && ro.attached) {
        final r = MatrixUtils.transformRect(ro.getTransformTo(boundary), Offset.zero & ro.size);
        // A screen underneath the one on show isn't what was tapped, and neither is something that fills the screen.
        if (r.contains(at) && _meaningful(e.widget) && r.width * r.height < boundary.size.width * boundary.size.height * .3) {
          best = e;
          bestRect = r;
        }
      }
      e.visitChildren(visit);
    }

    Ouch._shotKey.currentContext?.visitChildElements(visit);
    // A button is more useful than the words inside it.
    best?.visitAncestorElements((a) {
      final w = a.widget;
      if (w is ButtonStyleButton || w is IconButton || w is ListTile || w is Chip) {
        final ro = a.renderObject;
        if (ro is RenderBox && ro.hasSize) {
          best = a;
          bestRect = MatrixUtils.transformRect(ro.getTransformTo(boundary), Offset.zero & ro.size);
        }
        return false;
      }
      return true;
    });
    if (best != null) {
      final w = best!.widget;
      final k = w.key is ValueKey ? '#${(w.key as ValueKey).value}' : '';
      picked = _Picked('${w.runtimeType}$k', _textOf(best!));
      pickedRect = bestRect;
    } else {
      picked = _Picked('Screen', null);
      pickedRect = Rect.fromCenter(center: at, width: 132, height: 48);
    }
    setState(() => hole = pickedRect);
    Future.delayed(const Duration(milliseconds: 480), _back);
  }

  Future<void> _back() async {
    await _mark();
    if (mounted) {
      setState(() {
        hole = null;
        mode = _Mode.sheet;
      });
      _type();
    }
  }

  static bool _meaningful(Widget w) =>
      w is Text || w is RichText || w is ButtonStyleButton || w is IconButton || w is Icon || w is Image || w is ListTile || w is TextField || w is Checkbox || w is Switch || w is Card || w is Chip || w is InkWell || w is GestureDetector;

  /// The words on it. Labels only: what someone typed into a field stays out.
  static String? _textOf(Element e) {
    String? found;
    void v(Element x) {
      if (found != null) return;
      final w = x.widget;
      if (w is TextField) {
        found = w.decoration?.labelText ?? w.decoration?.hintText;
        return;
      }
      if (w is EditableText) return;
      if (w is Icon && (w.semanticLabel ?? '').isNotEmpty) found = w.semanticLabel;
      if (w is IconButton && (w.tooltip ?? '').isNotEmpty) found = w.tooltip;
      if (w is Text && (w.data ?? w.textSpan?.toPlainText() ?? '').isNotEmpty) found = w.data ?? w.textSpan!.toPlainText();
      if (found == null) x.visitChildren(v);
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
      final s = await Ouch._send(t, picked, marked);
      final now = DateTime.now(), again = _lastSent != null && now.difference(_lastSent!) < _quietFor;
      _lastSent = now;
      if (!mounted || mode != _Mode.sheet) return; // closed while it was on its way: it still arrived
      focus.unfocus();
      setState(() {
        sent = s;
        if (again) {
          mode = _Mode.idle;
          banner = s.ref;
        } else {
          page = _Page.sent;
        }
      });
      if (again) {
        bannerTimer?.cancel();
        bannerTimer = Timer(const Duration(milliseconds: 4300), () => mounted ? setState(() => banner = null) : null);
      }
    } catch (e) {
      final m = '$e'.replaceFirst('Exception: ', '');
      if (mounted) setState(() => error = e is SocketException || e is TimeoutException || m.contains('ouch.dev') ? 'That didn’t go through. Check your connection.' : m);
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  // ---------------------------------------------------------------- drawing

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final ink = _Ink(Theme.of(context).brightness == Brightness.dark);
    return Stack(children: [
      RepaintBoundary(key: Ouch._shotKey, child: widget.child),
      if (_showButton && mode == _Mode.idle) _button(context, mq, ink),
      if (mode == _Mode.picking) Positioned.fill(child: _picking(mq, ink)),
      // Its own localizations and overlay, so it also works in apps that aren't Material.
      if (mode == _Mode.sheet)
        Positioned.fill(
          child: Localizations(
            locale: const Locale('en'),
            delegates: const [DefaultMaterialLocalizations.delegate, DefaultWidgetsLocalizations.delegate],
            child: Overlay(initialEntries: [OverlayEntry(builder: (_) => _Rebuild(this, () => _sheet(ink)))]),
          ),
        ),
      Positioned(
        top: mq.padding.top + 6,
        left: 12,
        right: 12,
        child: IgnorePointer(
          child: AnimatedSwitcher(
            duration: mq.disableAnimations ? Duration.zero : const Duration(milliseconds: 420),
            reverseDuration: const Duration(milliseconds: 260),
            transitionBuilder: (c, a) => FadeTransition(opacity: a.drive(CurveTween(curve: const Interval(0, .4))), child: SlideTransition(position: a.drive(Tween(begin: const Offset(0, -1.2), end: Offset.zero).chain(CurveTween(curve: Curves.easeOutBack))), child: c)),
            child: banner == null ? const SizedBox(width: double.infinity) : Center(child: _banner(ink, banner!)),
          ),
        ),
      ),
    ]);
  }

  Widget _button(BuildContext context, MediaQueryData mq, _Ink ink) => Positioned(
        left: buttonPos?.dx,
        top: buttonPos?.dy,
        right: buttonPos == null ? 16 : null,
        bottom: buttonPos == null ? mq.padding.bottom + 24 : null,
        child: Semantics(
          button: true,
          label: 'Report a problem',
          child: GestureDetector(
            onTap: open,
            onPanUpdate: (d) {
              final box = context.findRenderObject() as RenderBox;
              setState(() => buttonPos = (buttonPos ?? Offset(box.size.width - 132, box.size.height - mq.padding.bottom - 70)) + d.delta);
            },
            child: Container(
              height: 46,
              padding: const EdgeInsets.fromLTRB(16, 0, 19, 0),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(23),
                gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF34343E), Color(0xFF0E0E12)]),
                border: Border.all(color: const Color(0x2EFFFFFF), width: .75),
                boxShadow: const [BoxShadow(color: Color(0x470E0E12), blurRadius: 24, offset: Offset(0, 10))],
              ),
              child: ExcludeSemantics(child: Row(mainAxisSize: MainAxisSize.min, children: [const CustomPaint(size: Size.square(18), painter: _Bandage()), const SizedBox(width: 8), Text('Report', style: ink.semi(15.5, Colors.white))])),
            ),
          ),
        ),
      );

  Widget _picking(MediaQueryData mq, _Ink ink) => Stack(children: [
        Positioned.fill(child: GestureDetector(behavior: HitTestBehavior.opaque, onTapUp: (d) => _pickAt(d.globalPosition), child: CustomPaint(painter: _Dim(hole)))),
        Positioned(
          left: 16,
          right: 16,
          top: cardOnTop ? mq.padding.top + 8 : null,
          bottom: cardOnTop ? null : mq.padding.bottom + 10,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: DecoratedBox(
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(26), boxShadow: const [BoxShadow(color: Color(0x59000000), blurRadius: 40, offset: Offset(0, 16))]),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(26),
                  child: CustomPaint(
                    painter: _Backdrop(ink),
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Row(children: [
                          Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(_branded ? 'Tap what hurts.' : 'Tap what’s wrong.', style: ink.display(25)))),
                          const SizedBox(width: 8),
                          _Round(ink, cardOnTop ? 'v' : '^', cardOnTop ? 'Move this to the bottom' : 'Move this to the top', () => setState(() => cardOnTop = !cardOnTop)),
                          const SizedBox(width: 8),
                          _Round(ink, 'x', 'Close', () {
                            setState(() => mode = _Mode.sheet);
                            _type();
                          }),
                        ]),
                        const SizedBox(height: 5),
                        Text('We’ll circle it for whoever fixes it.', style: ink.body(15.5, ink.quiet)),
                        const SizedBox(height: 14),
                        _Push(ink, 'It’s the whole screen', () {
                          picked = null;
                          pickedRect = null;
                          _back();
                        }, height: 48, size: 16, radius: 16),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ]);

  Widget _banner(_Ink ink, String ref) => Semantics(
        key: ValueKey(ref),
        liveRegion: true,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: DecoratedBox(
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(26), boxShadow: const [BoxShadow(color: Color(0x42141840), blurRadius: 40, offset: Offset(0, 14))]),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(26),
              child: Stack(children: [
                Positioned.fill(child: CustomPaint(painter: _Backdrop(ink, silk: true))),
                if (!ink.dark) Positioned.fill(child: Image.asset('assets/silk.webp', package: 'ouch', fit: BoxFit.cover)),
                if (_branded) Positioned(right: -40, top: -5, width: 158, height: 197.5, child: Image.asset('assets/philosopher.webp', package: 'ouch', excludeFromSemantics: true)),
                Container(
                  width: double.infinity,
                  padding: EdgeInsets.fromLTRB(19, 17, _branded ? 116 : 19, 17),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Noted.', style: ink.display(27)), const SizedBox(height: 5), _refLine(ink, ref, 15)]),
                ),
              ]),
            ),
          ),
        ),
      );

  Widget _refLine(_Ink ink, String ref, double size) => Text.rich(TextSpan(children: [TextSpan(text: '$ref.', style: ink.semi(size)), TextSpan(text: ' $_after', style: ink.body(size))]));

  Widget _brand(_Ink ink) => _branded
      ? Semantics(
          label: 'Ouch',
          child: ExcludeSemantics(
            child: Text.rich(TextSpan(style: ink.display(25), children: [
              const TextSpan(text: 'Ouch'),
              WidgetSpan(alignment: PlaceholderAlignment.aboveBaseline, baseline: TextBaseline.alphabetic, child: Padding(padding: const EdgeInsets.only(left: 2), child: Image.asset('assets/bang.png', package: 'ouch', height: 17.8))),
            ])),
          ),
        )
      : Text('Report a problem', style: ink.semi(16));

  Widget _sheet(_Ink ink) {
    final mq = MediaQuery.of(context);
    final view = switch (page) { _Page.write => _write(ink), _Page.contents => _contents(ink, mq), _Page.sent => _ending(ink) };
    return Material(
      type: MaterialType.transparency,
      child: Stack(children: [
        Positioned.fill(child: GestureDetector(onTap: close, child: const ColoredBox(color: Color(0x5C000000)))),
        Align(
          alignment: Alignment.bottomCenter,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 1, end: 0),
            duration: mq.disableAnimations ? Duration.zero : const Duration(milliseconds: 360),
            curve: Curves.easeOutCubic,
            builder: (_, v, c) => Transform.translate(offset: Offset(0, 420 * v), child: c),
            child: Padding(
              padding: EdgeInsets.only(top: mq.padding.top + 8),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: ClipRRect(
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
                  child: Stack(children: [
                    Positioned.fill(child: CustomPaint(painter: _Backdrop(ink, silk: page == _Page.sent))),
                    if (page == _Page.sent && !ink.dark) Positioned.fill(child: Image.asset('assets/silk.webp', package: 'ouch', fit: BoxFit.cover)),
                    Padding(padding: EdgeInsets.only(bottom: mq.viewInsets.bottom > 0 ? mq.viewInsets.bottom : mq.padding.bottom), child: view),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _write(_Ink ink) {
    final ready = text.text.trim().length >= 3 && !sending;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 16),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [_brand(ink), const Spacer(), _Round(ink, 'x', 'Close', close)]),
        const SizedBox(height: 13),
        FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(_branded ? 'Where does it hurt?' : 'What went wrong?', style: ink.display(35))),
        const SizedBox(height: 15),
        Container(
          constraints: const BoxConstraints(minHeight: 80),
          padding: const EdgeInsets.fromLTRB(9, 9, 10, 9),
          decoration: BoxDecoration(color: ink.well, borderRadius: BorderRadius.circular(20)),
          child: Row(children: [
            if (closeUp != null)
              Container(
                width: 62,
                height: 62,
                margin: const EdgeInsets.only(right: 13),
                foregroundDecoration: BoxDecoration(borderRadius: BorderRadius.circular(13), border: Border.all(color: ink.line)),
                child: ClipRRect(borderRadius: BorderRadius.circular(13), child: RawImage(image: closeUp, fit: BoxFit.cover)),
              )
            else
              const SizedBox(width: 7),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(picked == null ? 'The whole screen' : picked!.label ?? 'This spot', maxLines: 1, overflow: TextOverflow.ellipsis, style: ink.semi(17)),
                Text(Ouch._screen != null ? 'On ${Ouch._screen}' : 'In this app', maxLines: 1, overflow: TextOverflow.ellipsis, style: ink.body(14.5, ink.quiet)),
              ]),
            ),
            const SizedBox(width: 8),
            _Push(ink, picked == null ? 'Point at it' : 'Change', () {
              focus.unfocus();
              setState(() {
                hole = null;
                mode = _Mode.picking;
              });
            }, height: 38, size: 15, radius: 13),
          ]),
        ),
        const SizedBox(height: 12),
        ListenableBuilder(
          listenable: focus,
          builder: (_, __) => Container(
            height: 96,
            decoration: BoxDecoration(
              color: ink.field,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: focus.hasFocus ? ink.ring : ink.line, width: focus.hasFocus ? 2 : 1),
              boxShadow: focus.hasFocus ? [BoxShadow(color: ink.ring.withValues(alpha: .16), spreadRadius: 4)] : null,
            ),
            child: TextField(
              controller: text,
              focusNode: focus,
              autofocus: true,
              expands: true,
              maxLines: null,
              textAlignVertical: TextAlignVertical.top,
              textCapitalization: TextCapitalization.sentences,
              cursorColor: ink.ring,
              keyboardAppearance: ink.dark ? Brightness.dark : Brightness.light,
              style: ink.body(18),
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(hintText: 'Say it in your own words', hintStyle: ink.body(18, ink.quiet), contentPadding: const EdgeInsets.fromLTRB(16, 14, 16, 12), filled: false, border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none),
            ),
          ),
        ),
        const SizedBox(height: 14),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(shot == null ? 'With the logs. ' : 'With the screenshot and the logs. ', style: ink.body(14, ink.quiet)),
            GestureDetector(
              onTap: () {
                focus.unfocus();
                setState(() => page = _Page.contents);
              },
              child: Semantics(button: true, child: Text('See what’s sent', style: ink.semi(14, ink.link))),
            ),
          ]),
        ),
        if (error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Semantics(liveRegion: true, child: Text(error!, style: ink.body(14, ink.bad)))),
        const SizedBox(height: 13),
        _Push(ink, sending ? 'Sending' : (error == null ? 'Send it' : 'Try again'), ready ? _send : null, main: true, busy: sending),
      ]),
    );
  }

  /// Everything the report carries, in words anyone can follow.
  Widget _contents(_Ink ink, MediaQueryData mq) {
    final calls = Capture.network.all().reversed.take(60).map((n) {
      final j = n.toJson();
      return '${j['method']} ${j['url']}  ${j['status'] == 0 ? 'failed' : j['status']}';
    }).toList();
    final logs = Capture.logs.all().reversed.take(60).map((l) => '${l.toJson()['message']}').toList();
    Widget part(String t, String? note, Widget body) => Padding(
          padding: const EdgeInsets.only(bottom: 22),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(t, style: ink.semi(17)), if (note != null) Text(note, style: ink.body(14.5, ink.quiet)), const SizedBox(height: 8), body]),
        );
    Widget lines(List<String> l) => Container(
          width: double.infinity,
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(color: ink.well, borderRadius: BorderRadius.circular(16)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final t in l) Padding(padding: const EdgeInsets.symmetric(vertical: 2.5), child: Text(t, maxLines: 2, overflow: TextOverflow.ellipsis, style: ink.body(12).copyWith(fontFamily: 'monospace', fontFamilyFallback: const ['Menlo', 'Courier']))),
          ]),
        );
    return SizedBox(
      height: mq.size.height * .8,
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 14),
          child: Row(children: [_Round(ink, '<', 'Back', () {
                  setState(() => page = _Page.write);
                  _type();
                }), const SizedBox(width: 10), Text('What’s sent', style: ink.display(26))]),
        ),
        Expanded(
          child: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 8), children: [
            if (marked != null)
              part(
                'The screenshot',
                'Passwords and private parts are blacked out.',
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 300),
                  child: Container(
                    foregroundDecoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: ink.line)),
                    child: ClipRRect(borderRadius: BorderRadius.circular(16), child: Image.memory(marked!)),
                  ),
                ),
              ),
            part('This device', null, Text([_os, if (Ouch._options.appVersion != null) 'version ${Ouch._options.appVersion}${Ouch._options.build == null ? '' : ' (${Ouch._options.build})'}'].join(', '), style: ink.body(15))),
            if (calls.isNotEmpty) part(calls.length == 1 ? 'The last request' : 'The last ${calls.length} requests', 'The address, the result and how long it took. Never what was in it.', lines(calls)),
            if (logs.isNotEmpty) part(logs.length == 1 ? 'The last log line' : 'The last ${logs.length} log lines', 'What the app printed.', lines(logs)),
          ]),
        ),
      ]),
    );
  }

  static String get _os => kIsWeb ? 'Web' : '${const {'ios': 'iOS', 'android': 'Android', 'macos': 'macOS', 'windows': 'Windows', 'linux': 'Linux'}[Platform.operatingSystem] ?? Platform.operatingSystem} ${Platform.operatingSystemVersion}';

  /// The ending: he felt that one.
  Widget _ending(_Ink ink) => SizedBox(
        height: _branded ? 452 : 280,
        child: Stack(clipBehavior: Clip.none, children: [
          if (_branded)
            Positioned(
              right: -78,
              top: 28,
              width: 372,
              height: 465,
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 1, end: 0),
                duration: const Duration(milliseconds: 560),
                curve: Curves.easeOutCubic,
                builder: (_, v, c) => Opacity(opacity: 1 - v, child: Transform.translate(offset: Offset(46 * v, 0), child: c)),
                child: Image.asset('assets/philosopher.webp', package: 'ouch', excludeFromSemantics: true),
              ),
            ),
          if (_branded)
            Positioned(
              left: 0,
              right: 0,
              bottom: -60,
              height: 240,
              child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, stops: const [0, .2, .3], colors: [ink.sheet.withValues(alpha: 0), ink.sheet.withValues(alpha: .92), ink.sheet]))),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Align(alignment: Alignment.centerLeft, child: _brand(ink)),
              const SizedBox(height: 18),
              Text('Noted.', style: ink.display(50)),
              if (_branded) ...[const SizedBox(height: 6), Text('He felt\nthat one.', style: ink.serif)],
              const Spacer(),
              Semantics(liveRegion: true, child: _refLine(ink, sent?.ref ?? '', 16.5)),
              const SizedBox(height: 14),
              Row(children: [
                Expanded(
                    child: _Push(ink, 'Report another', () async {
                  close();
                  await WidgetsBinding.instance.endOfFrame;
                  open();
                }, size: 17)),
                const SizedBox(width: 10),
                Expanded(child: _Push(ink, 'Done', close, main: true, size: 17)),
              ]),
            ]),
          ),
        ]),
      );
}

/// Rebuilds the overlay's content whenever the layer changes (an OverlayEntry doesn't by itself).
class _Rebuild extends StatelessWidget {
  const _Rebuild(this.state, this.make);
  final _LayerState state;
  final Widget Function() make;
  @override
  Widget build(BuildContext context) => make();
}

class _Push extends StatelessWidget {
  const _Push(this.ink, this.label, this.onTap, {this.main = false, this.busy = false, this.height = 54, this.size = 18, this.radius = 18});
  final _Ink ink;
  final String label;
  final VoidCallback? onTap;
  final bool main, busy;
  final double height, size, radius;
  @override
  Widget build(BuildContext context) {
    final on = onTap != null || busy;
    return Semantics(
      button: true,
      enabled: onTap != null,
      child: GestureDetector(
        onTap: onTap,
        child: Opacity(
          opacity: on ? 1 : .35,
          child: Container(
            height: height,
            padding: const EdgeInsets.symmetric(horizontal: 15),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(radius),
              gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: main ? ink.main : ink.plain),
              border: main ? null : Border.all(color: ink.line, width: .75),
              boxShadow: on && !ink.dark ? [BoxShadow(color: Color(main ? 0x330E0E12 : 0x141E1E50), blurRadius: main ? 14 : 10, offset: const Offset(0, 5))] : null,
            ),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, mainAxisSize: MainAxisSize.min, children: [
              if (busy) Padding(padding: const EdgeInsets.only(right: 9), child: SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2, color: main ? ink.onMain : ink.text))),
              Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: ink.semi(size, main ? ink.onMain : ink.text))),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Round extends StatelessWidget {
  const _Round(this.ink, this.kind, this.label, this.onTap);
  final _Ink ink;
  final String kind, label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
      button: true,
      label: label,
      child: GestureDetector(onTap: onTap, child: Container(width: 36, height: 36, decoration: BoxDecoration(color: ink.well, shape: BoxShape.circle), child: CustomPaint(painter: _Glyph(kind, ink.text)))));
}

class _Glyph extends CustomPainter {
  const _Glyph(this.kind, this.color);
  final String kind;
  final Color color;
  @override
  void paint(Canvas c, Size z) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final m = z.width / 2;
    const s = 4.6;
    final path = Path();
    if (kind == 'x') {
      path
        ..moveTo(m - s, m - s)
        ..lineTo(m + s, m + s)
        ..moveTo(m + s, m - s)
        ..lineTo(m - s, m + s);
    } else if (kind == '<') {
      path
        ..moveTo(m + s * .5, m - s)
        ..lineTo(m - s * .6, m)
        ..lineTo(m + s * .5, m + s);
    } else {
      final t = kind == '^' ? -1.0 : 1.0;
      path
        ..moveTo(m, m - s * 1.1)
        ..lineTo(m, m + s * 1.1)
        ..moveTo(m - s, m + t * s * .15)
        ..lineTo(m, m + t * s * 1.15)
        ..lineTo(m + s, m + t * s * .15);
    }
    c.drawPath(path, p);
  }

  @override
  bool shouldRepaint(_Glyph old) => old.kind != kind || old.color != color;
}

/// The bandage on the Report button.
class _Bandage extends CustomPainter {
  const _Bandage();
  @override
  void paint(Canvas c, Size z) {
    c.translate(z.width / 2, z.height / 2);
    c.rotate(-.785398);
    c.scale(z.width / 20);
    c.translate(-10, -10);
    c.drawRRect(RRect.fromLTRBR(.6, 5.6, 19.4, 14.4, const Radius.circular(4.4)), Paint()..color = Colors.white);
    c.drawRect(const Rect.fromLTRB(6.4, 5.6, 13.6, 14.4), Paint()..color = const Color(0x290E0E12));
    for (final x in const [8.6, 11.4]) {
      for (final y in const [8.4, 11.6]) {
        c.drawCircle(Offset(x, y), .8, Paint()..color = const Color(0xFF0E0E12));
      }
    }
  }

  @override
  bool shouldRepaint(_Bandage old) => false;
}
