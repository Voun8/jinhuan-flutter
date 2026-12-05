import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jinhuan_app/features/bili/bili_api_client.dart';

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
  });
}
