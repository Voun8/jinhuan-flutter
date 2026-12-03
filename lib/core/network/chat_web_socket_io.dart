import 'package:web_socket_channel/io.dart';

IOWebSocketChannel openChatSocket(Uri uri, Map<String, String> headers) =>
    IOWebSocketChannel.connect(
      uri,
      headers: headers,
      connectTimeout: const Duration(seconds: 10),
      pingInterval: const Duration(seconds: 25),
    );
