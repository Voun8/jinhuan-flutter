import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// 合法的 1x1 透明 PNG 图像字节（可供 Flutter 图像解码器真实解码）。
final Uint8List kTestPngBytes = Uint8List.fromList(const <int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, // PNG 文件头
  0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52, // IHDR 块
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, // 宽 1 高 1
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, // 8-bit RGBA + CRC
  0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41, // IDAT 块
  0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
  0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, // IEND 块
  0x42, 0x60, 0x82,
]);

/// 合法的 1x1 透明 GIF89a 图像字节（可供 Flutter 动图解码器真实解码）。
final Uint8List kTestGifBytes = Uint8List.fromList(const <int>[
  0x47, 0x49, 0x46, 0x38, 0x39, 0x61, // GIF89a 文件头
  0x01, 0x00, 0x01, 0x00, // 宽 1 高 1
  0x80, 0x00, 0x00, // 全局色表标志（2 色）
  0x00, 0x00, 0x00, // 颜色 0：黑
  0xFF, 0xFF, 0xFF, // 颜色 1：白
  0x21, 0xF9, 0x04, 0x01, 0x00, 0x00, 0x00, 0x00, // 图形控制扩展
  0x2C, 0x00, 0x00, 0x00, 0x00, 0x01, 0x00, 0x01, 0x00, 0x00, // 图像描述符
  0x02, 0x02, 0x44, 0x01, 0x00, // LZW 压缩数据
  0x3B, // 文件结束符
]);

/// 记录一次发往 Mock HTTP 客户端的请求快照，便于测试断言请求头与路径。
class MockRecordedRequest {
  const MockRecordedRequest({
    required this.method,
    required this.uri,
    required this.headers,
    required this.bodyBytes,
  });

  final String method;
  final Uri uri;
  final Map<String, List<String>> headers;
  final Uint8List bodyBytes;

  /// 按不区分大小写的方式读取首个请求头值。
  String? header(String name) {
    final target = name.toLowerCase();
    for (final entry in headers.entries) {
      if (entry.key.toLowerCase() == target && entry.value.isNotEmpty) {
        return entry.value.first;
      }
    }
    return null;
  }
}

/// 模拟 HTTP 响应数据模型。
class MockHttpResponse {
  MockHttpResponse({
    this.statusCode = HttpStatus.ok,
    this.reasonPhrase = 'OK',
    List<int>? bodyBytes,
    Map<String, String>? headers,
    this.delay,
  }) : bodyBytes = Uint8List.fromList(bodyBytes ?? const <int>[]),
       headers = Map<String, String>.from(headers ?? const <String, String>{});

  /// 构造 1x1 PNG 图像响应。
  factory MockHttpResponse.png({
    int statusCode = HttpStatus.ok,
    Map<String, String>? headers,
    Duration? delay,
  }) {
    return MockHttpResponse(
      statusCode: statusCode,
      bodyBytes: kTestPngBytes,
      headers: <String, String>{'content-type': 'image/png', ...?headers},
      delay: delay,
    );
  }

  /// 构造 1x1 GIF 图像响应。
  factory MockHttpResponse.gif({
    int statusCode = HttpStatus.ok,
    Map<String, String>? headers,
    Duration? delay,
  }) {
    return MockHttpResponse(
      statusCode: statusCode,
      bodyBytes: kTestGifBytes,
      headers: <String, String>{'content-type': 'image/gif', ...?headers},
      delay: delay,
    );
  }

  /// 构造 JSON 文本响应。
  factory MockHttpResponse.json(
    Object? data, {
    int statusCode = HttpStatus.ok,
    Map<String, String>? headers,
    Duration? delay,
  }) {
    return MockHttpResponse(
      statusCode: statusCode,
      bodyBytes: utf8.encode(jsonEncode(data)),
      headers: <String, String>{
        'content-type': 'application/json; charset=utf-8',
        ...?headers,
      },
      delay: delay,
    );
  }

  /// 构造纯文本响应。
  factory MockHttpResponse.text(
    String text, {
    int statusCode = HttpStatus.ok,
    String contentType = 'text/plain; charset=utf-8',
    Map<String, String>? headers,
    Duration? delay,
  }) {
    return MockHttpResponse(
      statusCode: statusCode,
      bodyBytes: utf8.encode(text),
      headers: <String, String>{'content-type': contentType, ...?headers},
      delay: delay,
    );
  }

  /// 构造错误状态码响应（默认 404）。
  factory MockHttpResponse.error({
    int statusCode = HttpStatus.notFound,
    String reasonPhrase = 'Not Found',
    String? body,
    Map<String, String>? headers,
  }) {
    return MockHttpResponse(
      statusCode: statusCode,
      reasonPhrase: reasonPhrase,
      bodyBytes: body == null ? const <int>[] : utf8.encode(body),
      headers: headers,
    );
  }

  final int statusCode;
  final String reasonPhrase;
  final Uint8List bodyBytes;
  final Map<String, String> headers;
  final Duration? delay;
}

/// 自定义请求处理器：返回 null 时回退到默认图像响应策略。
typedef MockHttpHandler =
    FutureOr<MockHttpResponse?> Function(MockRecordedRequest request);

/// 可复用的测试用 `HttpOverrides`：
/// 默认返回合法的 1x1 PNG/GIF 字节响应，可真实驱动 `Image.network`、
/// `ExtendedImage` 缩放/滑动/下拉关闭手势与自定义接口 Mock。
class MockHttpImageOverrides extends HttpOverrides {
  MockHttpImageOverrides({this.handler, this.fallbackImage = true});

  /// 按请求动态返回自定义响应；返回 null 时走默认图像回退。
  final MockHttpHandler? handler;

  /// 当 `handler` 未命中时，是否默认返回 1x1 PNG/GIF 图像（否则返回 404）。
  final bool fallbackImage;

  /// 记录所有发出的请求，便于测试断言。
  final List<MockRecordedRequest> recordedRequests = <MockRecordedRequest>[];

  /// 清空已记录请求。
  void clearRecordedRequests() => recordedRequests.clear();

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    return _MockHttpClient(this);
  }

  Future<MockHttpResponse> _resolve(MockRecordedRequest request) async {
    recordedRequests.add(request);
    if (handler != null) {
      final custom = await handler!(request);
      if (custom != null) {
        return custom;
      }
    }
    if (!fallbackImage) {
      return MockHttpResponse.error();
    }
    final lowerPath = request.uri.path.toLowerCase();
    if (lowerPath.endsWith('.gif')) {
      return MockHttpResponse.gif();
    }
    return MockHttpResponse.png();
  }
}

/// 在独立 Zone 中运行测试逻辑并注入 Mock HTTP 图像响应，结束自动恢复。
Future<T> withMockHttpImages<T>(
  Future<T> Function(MockHttpImageOverrides overrides) body, {
  MockHttpHandler? handler,
  bool fallbackImage = true,
}) {
  final overrides = MockHttpImageOverrides(
    handler: handler,
    fallbackImage: fallbackImage,
  );
  return HttpOverrides.runZoned(
    () => body(overrides),
    createHttpClient: overrides.createHttpClient,
  );
}

/// 临时替换全局 `HttpOverrides.global`，并返回用于 `addTearDown` 的恢复回调。
/// 返回元组：(Mock 实例, 恢复函数)。
(MockHttpImageOverrides, void Function()) installMockHttpImages({
  MockHttpHandler? handler,
  bool fallbackImage = true,
}) {
  final previous = HttpOverrides.current;
  final overrides = MockHttpImageOverrides(
    handler: handler,
    fallbackImage: fallbackImage,
  );
  HttpOverrides.global = overrides;
  return (overrides, () => HttpOverrides.global = previous);
}

class _MockHttpClient implements HttpClient {
  _MockHttpClient(this._overrides);

  final MockHttpImageOverrides _overrides;

  @override
  bool autoUncompress = true;

  @override
  Duration? connectionTimeout;

  @override
  Duration idleTimeout = const Duration(seconds: 15);

  @override
  int? maxConnectionsPerHost;

  @override
  String? userAgent;

  @override
  set authenticate(
    Future<bool> Function(Uri url, String scheme, String? realm)? f,
  ) {}

  @override
  set authenticateProxy(
    Future<bool> Function(String host, int port, String scheme, String? realm)?
    f,
  ) {}

  @override
  set badCertificateCallback(
    bool Function(X509Certificate cert, String host, int port)? callback,
  ) {}

  @override
  set connectionFactory(
    Future<ConnectionTask<Socket>> Function(
      Uri url,
      String? proxyHost,
      int? proxyPort,
    )?
    f,
  ) {}

  @override
  set findProxy(String Function(Uri url)? f) {}

  @override
  set keyLog(Function(String line)? callback) {}

  @override
  void addCredentials(
    Uri url,
    String realm,
    HttpClientCredentials credentials,
  ) {}

  @override
  void addProxyCredentials(
    String host,
    int port,
    String realm,
    HttpClientCredentials credentials,
  ) {}

  @override
  void close({bool force = false}) {}

  @override
  Future<HttpClientRequest> open(
    String method,
    String host,
    int port,
    String path,
  ) {
    final uri = Uri(scheme: 'http', host: host, port: port, path: path);
    return openUrl(method, uri);
  }

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async {
    return _MockHttpClientRequest(_overrides, method.toUpperCase(), url);
  }

  @override
  Future<HttpClientRequest> get(String host, int port, String path) =>
      open('GET', host, port, path);

  @override
  Future<HttpClientRequest> getUrl(Uri url) => openUrl('GET', url);

  @override
  Future<HttpClientRequest> post(String host, int port, String path) =>
      open('POST', host, port, path);

  @override
  Future<HttpClientRequest> postUrl(Uri url) => openUrl('POST', url);

  @override
  Future<HttpClientRequest> put(String host, int port, String path) =>
      open('PUT', host, port, path);

  @override
  Future<HttpClientRequest> putUrl(Uri url) => openUrl('PUT', url);

  @override
  Future<HttpClientRequest> delete(String host, int port, String path) =>
      open('DELETE', host, port, path);

  @override
  Future<HttpClientRequest> deleteUrl(Uri url) => openUrl('DELETE', url);

  @override
  Future<HttpClientRequest> head(String host, int port, String path) =>
      open('HEAD', host, port, path);

  @override
  Future<HttpClientRequest> headUrl(Uri url) => openUrl('HEAD', url);

  @override
  Future<HttpClientRequest> patch(String host, int port, String path) =>
      open('PATCH', host, port, path);

  @override
  Future<HttpClientRequest> patchUrl(Uri url) => openUrl('PATCH', url);
}

class _MockHttpClientRequest implements HttpClientRequest {
  _MockHttpClientRequest(this._overrides, this.method, this.uri);

  final MockHttpImageOverrides _overrides;
  final _MockHttpHeaders _headers = _MockHttpHeaders();
  final BytesBuilder _body = BytesBuilder(copy: false);
  final Completer<HttpClientResponse> _doneCompleter =
      Completer<HttpClientResponse>();

  @override
  final String method;

  @override
  final Uri uri;

  @override
  bool bufferOutput = true;

  @override
  int contentLength = -1;

  @override
  Encoding encoding = utf8;

  @override
  bool followRedirects = true;

  @override
  int maxRedirects = 5;

  @override
  bool persistentConnection = true;

  @override
  HttpConnectionInfo? get connectionInfo => null;

  @override
  List<Cookie> get cookies => <Cookie>[];

  @override
  HttpHeaders get headers => _headers;

  @override
  Future<HttpClientResponse> get done => _doneCompleter.future;

  @override
  void abort([Object? exception, StackTrace? stackTrace]) {
    if (!_doneCompleter.isCompleted) {
      _doneCompleter.completeError(
        exception ?? const HttpException('Mock request aborted'),
        stackTrace,
      );
    }
  }

  @override
  void add(List<int> data) {
    _body.add(data);
  }

  @override
  void addError(Object error, [StackTrace? stackTrace]) {
    abort(error, stackTrace);
  }

  @override
  Future<void> addStream(Stream<List<int>> stream) async {
    await for (final chunk in stream) {
      _body.add(chunk);
    }
  }

  @override
  Future<HttpClientResponse> close() async {
    final recorded = MockRecordedRequest(
      method: method,
      uri: uri,
      headers: _headers.snapshot(),
      bodyBytes: _body.takeBytes(),
    );
    final mockResponse = await _overrides._resolve(recorded);
    if (mockResponse.delay != null) {
      await Future<void>.delayed(mockResponse.delay!);
    }
    final response = _MockHttpClientResponse(mockResponse);
    if (!_doneCompleter.isCompleted) {
      _doneCompleter.complete(response);
    }
    return response;
  }

  @override
  Future<void> flush() async {}

  @override
  void write(Object? object) {
    if (object == null) return;
    _body.add(encoding.encode(object.toString()));
  }

  @override
  void writeAll(Iterable<Object?> objects, [String separator = '']) {
    final iterator = objects.iterator;
    if (!iterator.moveNext()) return;
    write(iterator.current);
    while (iterator.moveNext()) {
      if (separator.isNotEmpty) write(separator);
      write(iterator.current);
    }
  }

  @override
  void writeCharCode(int charCode) {
    _body.add(encoding.encode(String.fromCharCode(charCode)));
  }

  @override
  void writeln([Object? object = '']) {
    write(object);
    write('\n');
  }
}

class _MockHttpClientResponse extends Stream<List<int>>
    implements HttpClientResponse {
  _MockHttpClientResponse(this._response)
    : _headers = _MockHttpHeaders.fromMap(<String, String>{
        'content-length': _response.bodyBytes.length.toString(),
        ..._response.headers,
      });

  final MockHttpResponse _response;
  final _MockHttpHeaders _headers;

  @override
  X509Certificate? get certificate => null;

  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;

  @override
  HttpConnectionInfo? get connectionInfo => null;

  @override
  int get contentLength => _response.bodyBytes.length;

  @override
  List<Cookie> get cookies => <Cookie>[];

  @override
  Future<Socket> detachSocket() {
    throw UnsupportedError('MockHttpClientResponse 不支持 detachSocket');
  }

  @override
  HttpHeaders get headers => _headers;

  @override
  bool get isRedirect =>
      statusCode == HttpStatus.movedPermanently ||
      statusCode == HttpStatus.found ||
      statusCode == HttpStatus.seeOther ||
      statusCode == HttpStatus.temporaryRedirect ||
      statusCode == HttpStatus.permanentRedirect;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    final stream = _response.bodyBytes.isEmpty
        ? const Stream<List<int>>.empty()
        : Stream<List<int>>.fromIterable(<List<int>>[_response.bodyBytes]);
    return stream.listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }

  @override
  bool get persistentConnection => false;

  @override
  String get reasonPhrase => _response.reasonPhrase;

  @override
  Future<HttpClientResponse> redirect([
    String? method,
    Uri? url,
    bool? followLoops,
  ]) {
    throw UnsupportedError('MockHttpClientResponse 不支持自动 redirect');
  }

  @override
  List<RedirectInfo> get redirects => const <RedirectInfo>[];

  @override
  int get statusCode => _response.statusCode;
}

class _MockHttpHeaders implements HttpHeaders {
  _MockHttpHeaders();

  factory _MockHttpHeaders.fromMap(Map<String, String> source) {
    final headers = _MockHttpHeaders();
    source.forEach((key, value) => headers.set(key, value));
    return headers;
  }

  final Map<String, List<String>> _values = <String, List<String>>{};

  Map<String, List<String>> snapshot() => <String, List<String>>{
    for (final entry in _values.entries)
      entry.key: List<String>.unmodifiable(entry.value),
  };

  @override
  bool chunkedTransferEncoding = false;

  @override
  int contentLength = -1;

  @override
  ContentType? contentType;

  @override
  DateTime? date;

  @override
  DateTime? expires;

  @override
  String? host;

  @override
  DateTime? ifModifiedSince;

  @override
  bool persistentConnection = true;

  @override
  int? port;

  @override
  List<String>? operator [](String name) => _values[name.toLowerCase()];

  @override
  void add(String name, Object value, {bool preserveHeaderCase = false}) {
    final key = name.toLowerCase();
    final list = _values.putIfAbsent(key, () => <String>[]);
    final text = value.toString();
    list.add(text);
    _syncSpecialHeader(key, text);
  }

  @override
  void clear() {
    _values.clear();
    contentType = null;
    contentLength = -1;
  }

  @override
  void forEach(void Function(String name, List<String> values) action) {
    _values.forEach(action);
  }

  @override
  void noFolding(String name) {}

  @override
  void remove(String name, Object value) {
    final key = name.toLowerCase();
    _values[key]?.remove(value.toString());
    if (_values[key]?.isEmpty ?? false) {
      _values.remove(key);
    }
  }

  @override
  void removeAll(String name) {
    _values.remove(name.toLowerCase());
  }

  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {
    final key = name.toLowerCase();
    final text = value.toString();
    _values[key] = <String>[text];
    _syncSpecialHeader(key, text);
  }

  @override
  String? value(String name) {
    final list = _values[name.toLowerCase()];
    if (list == null || list.isEmpty) return null;
    if (list.length > 1) {
      throw HttpException('Header $name 包含多个值');
    }
    return list.first;
  }

  void _syncSpecialHeader(String lowerKey, String text) {
    if (lowerKey == HttpHeaders.contentTypeHeader) {
      try {
        contentType = ContentType.parse(text);
      } on FormatException {
        contentType = null;
      }
    } else if (lowerKey == HttpHeaders.contentLengthHeader) {
      contentLength = int.tryParse(text) ?? -1;
    }
  }
}
