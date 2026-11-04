import 'dart:collection';
import 'dart:io';

class Ring<T> {
  Ring(this.cap);
  final int cap;
  final _q = ListQueue<T>();
  void push(T x) {
    _q.addLast(x);
    while (_q.length > cap) {
      _q.removeFirst();
    }
  }

  List<T> all() => _q.toList();
}

class LogLine {
  LogLine(this.level, this.message) : at = DateTime.now().millisecondsSinceEpoch;
  final String level;
  final String message;
  final int at;
  Map<String, Object> toJson() => {'level': level, 'message': message, 'at': at};
}

class NetCall {
  NetCall(this.method, this.url, this.status, this.durationMs) : at = DateTime.now().millisecondsSinceEpoch;
  final String method;
  final String url;
  final int status;
  final int durationMs;
  final int at;
  Map<String, Object> toJson() => {'method': method, 'url': url, 'status': status, 'durationMs': durationMs, 'at': at};
}

class Capture {
  static final logs = Ring<LogLine>(200);
  static final network = Ring<NetCall>(100);
  static String? ownHost;

  static void log(String level, String message) {
    final m = message.length > 2000 ? message.substring(0, 2000) : message;
    if (m.trim().isEmpty || m.startsWith('[AstraTest]')) return;
    final lower = m.toLowerCase();
    final lv = level != 'log' ? level : (lower.contains('error') || lower.contains('exception') ? 'error' : lower.contains('warn') ? 'warn' : 'log');
    logs.push(LogLine(lv, m));
  }

  static void record(String method, Uri url, int status, int durationMs) {
    if (url.host == ownHost) return;
    final clean = '${url.scheme}://${url.authority}${url.path}';
    network.push(NetCall(method, clean.length > 500 ? clean.substring(0, 500) : clean, status, durationMs));
  }
}

/// Records every request made through dart:io's HttpClient (package:http, Dio and most clients use it).
class AstraHttpOverrides extends HttpOverrides {
  AstraHttpOverrides(this.previous);
  final HttpOverrides? previous;
  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      _RecordingClient(previous?.createHttpClient(context) ?? super.createHttpClient(context));
}

class _RecordingClient implements HttpClient {
  _RecordingClient(this._c);
  final HttpClient _c;

  Future<HttpClientRequest> _watch(String method, Uri url, Future<HttpClientRequest> f) async {
    final t0 = DateTime.now();
    final req = await f;
    req.done.then((res) => Capture.record(method, url, res.statusCode, DateTime.now().difference(t0).inMilliseconds),
        onError: (_) => Capture.record(method, url, 0, DateTime.now().difference(t0).inMilliseconds));
    return req;
  }

  @override
  Future<HttpClientRequest> open(String method, String host, int port, String path) =>
      _watch(method.toUpperCase(), Uri(scheme: 'http', host: host, port: port, path: path), _c.open(method, host, port, path));
  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) => _watch(method.toUpperCase(), url, _c.openUrl(method, url));
  @override
  Future<HttpClientRequest> get(String host, int port, String path) => open('GET', host, port, path);
  @override
  Future<HttpClientRequest> getUrl(Uri url) => openUrl('GET', url);
  @override
  Future<HttpClientRequest> post(String host, int port, String path) => open('POST', host, port, path);
  @override
  Future<HttpClientRequest> postUrl(Uri url) => openUrl('POST', url);
  @override
  Future<HttpClientRequest> put(String host, int port, String path) => open('PUT', host, port, path);
  @override
  Future<HttpClientRequest> putUrl(Uri url) => openUrl('PUT', url);
  @override
  Future<HttpClientRequest> delete(String host, int port, String path) => open('DELETE', host, port, path);
  @override
  Future<HttpClientRequest> deleteUrl(Uri url) => openUrl('DELETE', url);
  @override
  Future<HttpClientRequest> patch(String host, int port, String path) => open('PATCH', host, port, path);
  @override
  Future<HttpClientRequest> patchUrl(Uri url) => openUrl('PATCH', url);
  @override
  Future<HttpClientRequest> head(String host, int port, String path) => open('HEAD', host, port, path);
  @override
  Future<HttpClientRequest> headUrl(Uri url) => openUrl('HEAD', url);

  @override
  bool get autoUncompress => _c.autoUncompress;
  @override
  set autoUncompress(bool v) => _c.autoUncompress = v;
  @override
  Duration? get connectionTimeout => _c.connectionTimeout;
  @override
  set connectionTimeout(Duration? v) => _c.connectionTimeout = v;
  @override
  Duration get idleTimeout => _c.idleTimeout;
  @override
  set idleTimeout(Duration v) => _c.idleTimeout = v;
  @override
  int? get maxConnectionsPerHost => _c.maxConnectionsPerHost;
  @override
  set maxConnectionsPerHost(int? v) => _c.maxConnectionsPerHost = v;
  @override
  String? get userAgent => _c.userAgent;
  @override
  set userAgent(String? v) => _c.userAgent = v;
  @override
  void addCredentials(Uri url, String realm, HttpClientCredentials credentials) => _c.addCredentials(url, realm, credentials);
  @override
  void addProxyCredentials(String host, int port, String realm, HttpClientCredentials credentials) =>
      _c.addProxyCredentials(host, port, realm, credentials);
  @override
  set authenticate(Future<bool> Function(Uri url, String scheme, String? realm)? f) => _c.authenticate = f;
  @override
  set authenticateProxy(Future<bool> Function(String host, int port, String scheme, String? realm)? f) => _c.authenticateProxy = f;
  @override
  set badCertificateCallback(bool Function(X509Certificate cert, String host, int port)? callback) => _c.badCertificateCallback = callback;
  @override
  set connectionFactory(Future<ConnectionTask<Socket>> Function(Uri url, String? proxyHost, int? proxyPort)? f) => _c.connectionFactory = f;
  @override
  set findProxy(String Function(Uri url)? f) => _c.findProxy = f;
  @override
  set keyLog(Function(String line)? callback) => _c.keyLog = callback;
  @override
  void close({bool force = false}) => _c.close(force: force);
}
