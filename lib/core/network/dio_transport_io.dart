import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';

final HttpClient _sharedApiHttpClient = HttpClient()
  ..maxConnectionsPerHost = 16
  ..idleTimeout = const Duration(seconds: 60)
  ..connectionTimeout = const Duration(seconds: 10);

void configureKeepAliveDio(Dio dio) {
  dio.httpClientAdapter = IOHttpClientAdapter(
    createHttpClient: () => _sharedApiHttpClient,
  );
}
