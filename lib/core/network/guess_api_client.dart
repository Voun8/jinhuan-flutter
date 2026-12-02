import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../data/models/guess_model.dart';
import '../storage/app_preferences.dart';
import 'jinhuan_api_client.dart';

class GuessPresenceConnection {
  GuessPresenceConnection._(this._channel, this._controller) {
    _sub = _channel.stream.listen(
      (dynamic event) {
        if (event is String) {
          try {
            final decoded = jsonDecode(event);
            if (decoded is Map<String, dynamic>) {
              _controller.add(decoded);
            }
          } catch (_) {
            // Ignore non-JSON frames.
          }
        }
      },
      onError: (_) {},
      onDone: () {
        _pingTimer?.cancel();
      },
    );

    // Spec requirement: send raw text `"ping"` every 25,000 ms (75s server TTL).
    _pingTimer = Timer.periodic(const Duration(seconds: 25), (_) {
      try {
        _channel.sink.add('ping');
      } catch (_) {
        _pingTimer?.cancel();
      }
    });
  }

  final WebSocketChannel _channel;
  final StreamController<Map<String, dynamic>> _controller;
  StreamSubscription<dynamic>? _sub;
  Timer? _pingTimer;
  int _rosterSeq = 0;

  Stream<Map<String, dynamic>> get events => _controller.stream;

  void requestRoster({int offset = 0}) {
    _rosterSeq += 1;
    _channel.sink.add(
      jsonEncode({
        'type': 'roster',
        'offset': offset.clamp(0, 4096),
        'request': _rosterSeq,
      }),
    );
  }

  Future<void> close() async {
    _pingTimer?.cancel();
    await _sub?.cancel();
    await _channel.sink.close();
    await _controller.close();
  }

  static GuessPresenceConnection connect({
    required String baseUrl,
    required String browserId,
  }) {
    final uri = Uri.parse(baseUrl);
    final wsScheme = uri.scheme == 'https' ? 'wss' : 'ws';
    final wsUri = uri.replace(
      scheme: wsScheme,
      path: '/api/game-presence',
      queryParameters: {'browser': browserId},
    );
    final channel = WebSocketChannel.connect(wsUri);
    return GuessPresenceConnection._(
      channel,
      StreamController<Map<String, dynamic>>.broadcast(),
    );
  }
}

class GuessApiClient {
  GuessApiClient({
    required this.baseUrl,
    this.sessionCookie,
    Dio? dio,
  }) : _dio = dio ?? Dio() {
    _dio.options = BaseOptions(
      baseUrl: baseUrl,
      connectTimeout: const Duration(seconds: 12),
      receiveTimeout: const Duration(seconds: 18),
      validateStatus: (status) => status != null && status < 500,
    );

    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final uri = Uri.tryParse(baseUrl);
          final origin = uri != null && uri.hasScheme && uri.hasAuthority
              ? '${uri.scheme}://${uri.authority}'
              : baseUrl;

          final cookie = sessionCookie;
          if (cookie != null && cookie.isNotEmpty) {
            options.headers['Cookie'] =
                cookie.contains('=') ? cookie : 'cc_local_sid=$cookie';
          }

          final method = options.method.toUpperCase();
          if (method != 'GET' && method != 'HEAD' && method != 'OPTIONS') {
            options.headers['Origin'] = origin;
            if (options.contentType == null &&
                options.headers['Content-Type'] == null) {
              options.headers['Content-Type'] = 'application/json';
            }
          }
          handler.next(options);
        },
      ),
    );
  }

  final String baseUrl;
  final String? sessionCookie;
  final Dio _dio;

  Future<String?> devLogin({
    required String key,
    required String username,
    int trustLevel = 2,
    bool isAdmin = false,
  }) async {
    final res = await _dio.post<dynamic>(
      '/auth/dev',
      data: {
        'key': key,
        'username': username,
        'tl': trustLevel.clamp(0, 4).toString(),
        if (isAdmin) 'admin': '1',
        'next': '/chat/1',
      },
      options: Options(
        contentType: Headers.formUrlEncodedContentType,
        followRedirects: false,
        validateStatus: (s) => s != null && s < 500,
      ),
    );
    if ((res.statusCode ?? 500) >= 400) {
      throw _errorFromResponse(res);
    }
    final setCookies = res.headers.map['set-cookie'];
    if (setCookies != null) {
      for (final h in setCookies) {
        final pair = h.split(';').first.trim();
        if (pair.startsWith('cc_local_sid=') ||
            pair.startsWith('__Host-cc_sid=') ||
            pair.startsWith('sid=')) {
          return pair;
        }
      }
    }
    return null;
  }

  Future<Map<String, dynamic>> getGuessRoom({
    int groupId = 1,
    String view = 'overview',
    int? messageId,
  }) async {
    return _getJson(
      '/api/chat/groups/$groupId/guess-room',
      queryParameters: {
        'view': view,
        'message_id': ?messageId,
      },
    );
  }

  Future<Map<String, dynamic>> getSidebarMessages({
    int? after,
    int? since,
  }) async {
    return _getJson(
      '/api/guess-sidebar/messages',
      queryParameters: {
        'after': ?after,
        'since': ?since,
      },
    );
  }

  Future<Map<String, dynamic>> sendSidebarMessage({
    required String body,
    required String nonce,
  }) async {
    return _postJson('/api/guess-sidebar/messages', {
      'body': body,
      'nonce': nonce,
    });
  }

  /// Submit guess (`!answer`), question (`?question`), or hint (`@欢欢 线索`).
  Future<Map<String, dynamic>> submitGuessRoomEntry({
    required int messageId,
    required String body,
    required String nonce,
  }) async {
    return _postJson('/api/chat/messages/$messageId/guess-room', {
      'body': body,
      'nonce': nonce,
    });
  }

  Future<Map<String, dynamic>> appendOwnerHint({
    required int messageId,
    required String text,
    required String nonce,
  }) async {
    return _postJson('/api/chat/messages/$messageId/guess-hints', {
      'text': text,
      'nonce': nonce,
    });
  }

  Future<Map<String, dynamic>> placePrediction({
    required int messageId,
    required int targetId,
    required String amount,
    required String nonce,
  }) async {
    return _postJson('/api/chat/messages/$messageId/prediction', {
      'target_id': targetId,
      'amount': amount,
      'nonce': nonce,
    });
  }

  /// Undercover Painter / GameRoom Durable Object API (compat with `drawing-engine.ts`).
  Future<Map<String, dynamic>> getGameRoom(String roomId) async {
    return _getJson('/api/game-rooms/$roomId');
  }

  Future<Map<String, dynamic>> sendDrawingStroke({
    required String roomId,
    required String nonce,
    required List<StrokePoint> points,
    required String colorHex,
    required int width,
  }) async {
    return _postJson('/api/game-rooms/$roomId', {
      'type': 'stroke',
      'nonce': nonce,
      'points': points.map((p) => p.toJson()).toList(),
      'color': colorHex,
      'width': width.clamp(1, 12),
    });
  }

  Future<Map<String, dynamic>> sendGameRoomAction({
    required String roomId,
    required String type,
    required String nonce,
    Map<String, dynamic> extra = const {},
  }) async {
    return _postJson('/api/game-rooms/$roomId', {
      'type': type,
      'nonce': nonce,
      ...extra,
    });
  }

  GuessPresenceConnection connectPresence(String browserId) {
    return GuessPresenceConnection.connect(
      baseUrl: baseUrl,
      browserId: browserId,
    );
  }

  Future<Map<String, dynamic>> _getJson(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    try {
      final res = await _dio.get<dynamic>(
        path,
        queryParameters: queryParameters,
      );
      return _unwrapJson(res);
    } on DioException catch (e) {
      throw _errorFromDio(e);
    }
  }

  Future<Map<String, dynamic>> _postJson(
    String path,
    Map<String, dynamic> body,
  ) async {
    try {
      final res = await _dio.post<dynamic>(path, data: body);
      return _unwrapJson(res);
    } on DioException catch (e) {
      throw _errorFromDio(e);
    }
  }

  Map<String, dynamic> _unwrapJson(Response<dynamic> res) {
    if ((res.statusCode ?? 500) >= 400) {
      throw _errorFromResponse(res);
    }
    return res.data is Map<String, dynamic>
        ? res.data as Map<String, dynamic>
        : const {};
  }

  JinhuanApiException _errorFromResponse(Response<dynamic> res) {
    final data = res.data is Map<String, dynamic>
        ? res.data as Map<String, dynamic>
        : const <String, dynamic>{};
    return JinhuanApiException(
      statusCode: res.statusCode,
      message: (data['error'] ?? '猜词服务请求失败 (${res.statusCode})').toString(),
      code: data['code']?.toString(),
    );
  }

  JinhuanApiException _errorFromDio(DioException e) {
    if (e.response != null) return _errorFromResponse(e.response!);
    return JinhuanApiException(
      message: '猜词服务连接失败：${e.message ?? '服务器暂不可达'}',
      code: 'network_error',
    );
  }
}

final guessApiClientProvider = Provider<GuessApiClient>((ref) {
  final prefs = ref.watch(appPreferencesProvider);
  return GuessApiClient(
    baseUrl: prefs.guessServerUrl,
    sessionCookie: prefs.guessSessionCookie ?? prefs.sessionCookie,
  );
});
