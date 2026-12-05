import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jinhuan_app/features/bili/bili_api_client.dart';
import 'package:jinhuan_app/features/bili/bili_stream_proxy.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockAdapter implements HttpClientAdapter {
  _MockAdapter(this.handler);

  final Future<ResponseBody> Function(RequestOptions options) handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) => handler(options);

  @override
  void close({bool force = false}) {}
}

void main() {
  group('JhBiliApiClient.resolveVideoStream & downloadVideoToTempFile', () {
    test('sends verified cookie to filebin.net and resolves signed S3 URL', () async {
      String? capturedCookie;
      const signedS3 =
          'https://storage.filebin.net/filebin/abc123?X-Amz-Signature=deadbeef';

      final dio = Dio();
      dio.httpClientAdapter = _MockAdapter((options) async {
        capturedCookie = options.headers['Cookie']?.toString();
        return ResponseBody.fromBytes(
          const [],
          302,
          headers: {
            'location': [signedS3],
          },
        );
      });

      final client = JhBiliApiClient(
        jinhuanOrigin: 'https://52dmeme.com',
        jinhuanSessionCookie: 'sid=test',
        userId: 1,
        dio: dio,
      );

      final resolved = await client.resolveVideoStream(
        'https://filebin.net/j3v3yadggjmhy10y/43800724867.mp4',
      );
      expect(capturedCookie, contains('verified=2024-05-24'));
      expect(resolved.url, signedS3);
      expect(resolved.isDirectMedia, isTrue);
    });

    test('absorbs rotated Set-Cookie when filebin returns HTML gate first', () async {
      var calls = 0;
      const signedS3 =
          'https://storage.filebin.net/filebin/xyz789?X-Amz-Signature=cafebabe';

      final dio = Dio();
      dio.httpClientAdapter = _MockAdapter((options) async {
        calls += 1;
        final cookie = options.headers['Cookie']?.toString() ?? '';
        if (!cookie.contains('verified=2027-01-01')) {
          return ResponseBody.fromString(
            '<!doctype html><html><title>Please read</title></html>',
            200,
            headers: {
              'content-type': ['text/html; charset=utf-8'],
              'set-cookie': ['verified=2027-01-01; Path=/; HttpOnly; Secure'],
            },
          );
        }
        return ResponseBody.fromBytes(
          const [],
          302,
          headers: {
            'location': [signedS3],
          },
        );
      });

      final client = JhBiliApiClient(
        jinhuanOrigin: 'https://52dmeme.com',
        jinhuanSessionCookie: 'sid=test',
        userId: 1,
        dio: dio,
      );

      final resolved = await client.resolveVideoStream(
        'https://filebin.net/bin1/video.mp4',
      );
      expect(calls, 2);
      expect(resolved.url, signedS3);
      expect(resolved.isDirectMedia, isTrue);
    });

    test('marks 403/HTML challenge host as non-direct browser link', () async {
      final dio = Dio();
      dio.httpClientAdapter = _MockAdapter((_) async {
        return ResponseBody.fromString(
          '<!DOCTYPE html><title>Just a moment...</title>',
          403,
          headers: {
            'content-type': ['text/html; charset=UTF-8'],
          },
        );
      });

      final client = JhBiliApiClient(
        jinhuanOrigin: 'https://52dmeme.com',
        jinhuanSessionCookie: 'sid=test',
        userId: 1,
        dio: dio,
      );

      final resolved = await client.resolveVideoStream(
        'https://storage.to/St82FeQtG',
      );
      expect(resolved.isDirectMedia, isFalse);
      await expectLater(
        () => client.downloadVideoToTempFile('https://storage.to/St82FeQtG'),
        throwsA(isA<JhBiliBrowserRequiredException>()),
      );
    });

    test('downloads valid MP4 stream and rejects HTML disguised as MP4', () async {
      // 1. Valid MP4 bytes (>= 1024 bytes starting with ftypisom box)
      final mp4Bytes = Uint8List(2048);
      final header = [0x00, 0x00, 0x00, 0x20, ...utf8.encode('ftypisom')];
      mp4Bytes.setRange(0, header.length, header);

      final okDio = Dio();
      okDio.httpClientAdapter = _MockAdapter((_) async {
        return ResponseBody.fromBytes(
          mp4Bytes,
          200,
          headers: {
            'content-type': ['video/mp4'],
          },
        );
      });

      final okClient = JhBiliApiClient(
        jinhuanOrigin: 'https://52dmeme.com',
        jinhuanSessionCookie: 'sid=test',
        userId: 1,
        dio: okDio,
      );

      final savedPath = await okClient.downloadVideoToTempFile(
        'https://storage.filebin.net/filebin/valid?X-Amz-Signature=111',
      );
      final file = File(savedPath);
      expect(file.existsSync(), isTrue);
      expect(file.lengthSync(), 2048);
      await file.delete();

      // 2. HTML disguised with wrong MIME
      final htmlPayload = Uint8List.fromList(
        utf8.encode('<!doctype html><html>${'x' * 2048}</html>'),
      );
      final badDio = Dio();
      badDio.httpClientAdapter = _MockAdapter((_) async {
        return ResponseBody.fromBytes(
          htmlPayload,
          200,
          headers: {
            'content-type': ['application/octet-stream'],
          },
        );
      });

      final badClient = JhBiliApiClient(
        jinhuanOrigin: 'https://52dmeme.com',
        jinhuanSessionCookie: 'sid=test',
        userId: 1,
        dio: badDio,
      );

      await expectLater(
        () => badClient.downloadVideoToTempFile(
          'https://storage.filebin.net/filebin/html?X-Amz-Signature=222',
        ),
        throwsA(isA<JhBiliException>()),
      );
    });

    test('BiliLocalStreamProxy translates HEAD to 1-byte GET and proxies Range GET', () async {
      final fakeData = Uint8List.fromList(List<int>.generate(4096, (i) => i % 256));
      final methodsSeen = <String>[];

      final upstream = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => upstream.close(force: true));
      addTearDown(() => BiliLocalStreamProxy.instance.dispose());

      upstream.listen((req) async {
        methodsSeen.add(req.method);
        // Simulate S3 GetObject rejecting HEAD with 403!
        if (req.method == 'HEAD') {
          req.response.statusCode = HttpStatus.forbidden;
          await req.response.close();
          return;
        }
        final range = req.headers.value(HttpHeaders.rangeHeader);
        if (range != null && range.startsWith('bytes=')) {
          final parts = range.substring(6).split('-');
          final start = int.parse(parts[0]);
          final end = parts[1].isEmpty
              ? fakeData.length - 1
              : int.parse(parts[1]).clamp(0, fakeData.length - 1);
          final slice = fakeData.sublist(start, end + 1);
          req.response.statusCode = HttpStatus.partialContent;
          req.response.headers.set(
            HttpHeaders.contentRangeHeader,
            'bytes $start-$end/${fakeData.length}',
          );
          req.response.headers.contentLength = slice.length;
          req.response.add(slice);
          await req.response.close();
          return;
        }
        req.response.statusCode = HttpStatus.ok;
        req.response.headers.contentLength = fakeData.length;
        req.response.add(fakeData);
        await req.response.close();
      });

      final upstreamUrl = 'http://127.0.0.1:${upstream.port}/filebin/raw_hash';
      final localUrl = await BiliLocalStreamProxy.instance.registerStream(
        rawUrl: upstreamUrl,
        directUrl: upstreamUrl,
        resolver: (u) async => (url: u, isDirectMedia: true),
      );
      expect(localUrl, endsWith('.mp4'));

      final client = HttpClient();
      addTearDown(() => client.close(force: true));

      // 1. HEAD must succeed with 200 + Content-Length without sending HEAD upstream!
      final headReq = await client.openUrl('HEAD', Uri.parse(localUrl));
      final headRes = await headReq.close();
      await headRes.drain<void>();
      expect(headRes.statusCode, HttpStatus.ok);
      expect(headRes.headers.contentLength, 4096);
      expect(methodsSeen, isNot(contains('HEAD')));

      // 2. Range GET must return 206 Partial Content with exact bytes
      final rangeReq = await client.getUrl(Uri.parse(localUrl));
      rangeReq.headers.set(HttpHeaders.rangeHeader, 'bytes=100-199');
      final rangeRes = await rangeReq.close();
      final body = await rangeRes.expand((c) => c).toList();
      expect(rangeRes.statusCode, HttpStatus.partialContent);
      expect(
        rangeRes.headers.value(HttpHeaders.contentRangeHeader),
        'bytes 100-199/4096',
      );
      expect(body, fakeData.sublist(100, 200));
    });

    test('normalizes hdslb cover URLs and backfills empty history thumbnails', () async {
      SharedPreferences.setMockInitialValues({
        'jh_bili_session_u1': '__Secure-better-auth.session_token=ok',
      });

      expect(
        normalizeBiliImageUrl('http://i0.hdslb.com/bfs/archive/abc.jpg', thumbnail: true),
        'https://i0.hdslb.com/bfs/archive/abc.jpg@960w.webp',
      );
      expect(
        normalizeBiliImageUrl('//i1.hdslb.com/bfs/archive/abc.jpg'),
        'https://i1.hdslb.com/bfs/archive/abc.jpg',
      );

      final dio = Dio();
      dio.httpClientAdapter = _MockAdapter((options) async {
        expect(options.path, endsWith('/api/video'));
        return ResponseBody.fromString(
          jsonEncode({
            'mode': 'single',
            'item': {
              'type': 'bvid',
              'id': 'BV1kSkszPER9',
              'title': '车展实拍',
              'thumbnail': 'http://i0.hdslb.com/bfs/archive/7a9ab544.jpg',
              'duration': 60,
            },
          }),
          200,
          headers: {
            'content-type': ['application/json'],
          },
        );
      });

      final client = JhBiliApiClient(
        jinhuanOrigin: 'https://52dmeme.com',
        jinhuanSessionCookie: 'sid=test',
        userId: 1,
        dio: dio,
      );

      final resolved = await client.fetchMissingThumbnails([
        const BiliJob(
          jobId: 'j1',
          mediaType: 'bvid',
          mediaId: 'BV1kSkszPER9',
          title: '车展实拍',
          thumbnail: '',
          status: 'completed',
        ),
      ]);
      expect(
        resolved['bvid:BV1kSkszPER9'],
        'https://i0.hdslb.com/bfs/archive/7a9ab544.jpg',
      );
    });
  });
}
