import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:jinhuan_app/core/network/jinhuan_api_client.dart';
import 'package:jinhuan_app/features/chat/chat_group_image.dart';

class _SummaryAdapter implements HttpClientAdapter {
  _SummaryAdapter(this.answer);
  final String answer;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    expect(options.method, 'POST');
    expect(options.path, '/api/ai/chat/12/summary');
    expect(options.data, {'mode': 'away', 'n': 500});
    final bytes = utf8.encode(answer);
    return ResponseBody(
      Stream.fromIterable([
        for (var i = 0; i < bytes.length; i += 7)
          Uint8List.fromList(bytes.skip(i).take(7).toList()),
      ]),
      200,
      headers: {
        Headers.contentTypeHeader: ['text/event-stream'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'away summary reads fragmented SSE text and enforces completion',
    () async {
      JinhuanApiClient withStream(String body) => JinhuanApiClient(
        baseUrl: 'https://test.invalid',
        dio: Dio()..httpClientAdapter = _SummaryAdapter(body),
      );
      const part =
          'event: meta\r\ndata: {"count":3}\r\n\r\n'
          'data: {"choices":[{"delta":{"content":"群聊速览"}}]}\n\n';
      final complete = withStream(
        '$part'
        'data: [DONE]\n\n',
      );
      expect(
        await complete
            .streamAwayChatSummary(12, cancelToken: CancelToken())
            .toList(),
        ['群聊速览'],
      );
      await expectLater(
        withStream(part).streamAwayChatSummary(12, cancelToken: CancelToken()),
        emitsInOrder([
          '群聊速览',
          emitsError(isA<JinhuanApiException>()),
          emitsDone,
        ]),
      );
    },
  );

  test(
    'avatar rejects foreign data and crops a real image to 256 square',
    () async {
      await expectLater(
        prepareGroupImage(XFile.fromData(Uint8List.fromList([1, 2, 3]))),
        throwsA(isA<JinhuanApiException>()),
      );
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder).drawRect(
        const ui.Rect.fromLTWH(0, 0, 480, 320),
        ui.Paint()..color = const ui.Color(0xff00aaff),
      );
      final picture = recorder.endRecording();
      final input = await picture.toImage(480, 320);
      final png = (await input.toByteData(format: ui.ImageByteFormat.png))!;
      final result = await prepareGroupImage(
        XFile.fromData(png.buffer.asUint8List()),
        square: true,
      );
      expect(result.filename, 'avatar.png');
      final pixels = await ui.ImmutableBuffer.fromUint8List(result.bytes);
      final descriptor = await ui.ImageDescriptor.encoded(pixels);
      expect((descriptor.width, descriptor.height), (256, 256));
      descriptor.dispose();
      pixels.dispose();
      input.dispose();
      picture.dispose();
    },
  );
}
