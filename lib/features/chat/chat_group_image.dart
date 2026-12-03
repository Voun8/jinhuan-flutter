import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/network/jinhuan_api_client.dart';

final chatGroupImagePickerProvider = Provider<Future<XFile?> Function()>(
  (_) =>
      () => ImagePicker().pickImage(
        source: ImageSource.gallery,
        requestFullMetadata: false,
      ),
);

typedef ChatGroupImage = ({Uint8List bytes, String filename});

String newGroupImageNonce() {
  final random = math.Random.secure();
  final hex = List.generate(
    32,
    (_) => random.nextInt(16).toRadixString(16),
  ).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-4${hex.substring(13, 16)}'
      '-a${hex.substring(17, 20)}-${hex.substring(20)}';
}

Future<ChatGroupImage> prepareGroupImage(
  XFile file, {
  bool square = false,
}) async {
  const limit = 5 * 1024 * 1024;
  const tooBig = JinhuanApiException(message: '图片不能超过 5 MiB');
  const unsupported = JinhuanApiException(
    message: '请选择 JPEG、PNG、GIF 或 WebP 图片',
  );
  if (await file.length() > limit) throw tooBig;
  final bytes = await file.readAsBytes();
  if (bytes.length > limit) throw tooBig;
  bool starts(List<int> magic, [int offset = 0]) =>
      bytes.length >= offset + magic.length &&
      magic.indexed.every((pair) => bytes[offset + pair.$1] == pair.$2);
  final extension = switch (bytes) {
    _ when starts(const [0xff, 0xd8, 0xff]) => 'jpg',
    _ when starts(const [137, 80, 78, 71, 13, 10, 26, 10]) => 'png',
    _ when starts('GIF87a'.codeUnits) || starts('GIF89a'.codeUnits) => 'gif',
    _ when starts('RIFF'.codeUnits) && starts('WEBP'.codeUnits, 8) => 'webp',
    _ => throw unsupported,
  };
  if (!square || extension == 'gif') {
    return (bytes: bytes, filename: 'avatar.$extension');
  }
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  ui.ImageDescriptor? descriptor;
  ui.Codec? codec;
  ui.Image? source;
  ui.Image? output;
  ui.Picture? picture;
  try {
    descriptor = await ui.ImageDescriptor.encoded(buffer);
    final longest = math.max(descriptor.width, descriptor.height);
    final shortest = math.min(descriptor.width, descriptor.height);
    final scale = math.min(1.0, math.min(256 / shortest, 2048 / longest));
    codec = await descriptor.instantiateCodec(
      targetWidth: math.max(1, (descriptor.width * scale).round()),
      targetHeight: math.max(1, (descriptor.height * scale).round()),
    );
    source = (await codec.getNextFrame()).image;
    final size = math.min(256, math.min(source.width, source.height));
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawImageRect(
      source,
      ui.Rect.fromLTWH(
        (source.width - size) / 2,
        (source.height - size) / 2,
        size.toDouble(),
        size.toDouble(),
      ),
      ui.Rect.fromLTWH(0, 0, size.toDouble(), size.toDouble()),
      ui.Paint()..filterQuality = ui.FilterQuality.medium,
    );
    picture = recorder.endRecording();
    output = await picture.toImage(size, size);
    final png = await output.toByteData(format: ui.ImageByteFormat.png);
    if (png == null) throw const JinhuanApiException(message: '无法处理头像图片');
    return (
      bytes: png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes),
      filename: 'avatar.png',
    );
  } on JinhuanApiException {
    rethrow;
  } on Exception {
    throw const JinhuanApiException(message: '图片读取失败，请换一张');
  } finally {
    output?.dispose();
    picture?.dispose();
    source?.dispose();
    codec?.dispose();
    descriptor?.dispose();
    buffer.dispose();
  }
}
