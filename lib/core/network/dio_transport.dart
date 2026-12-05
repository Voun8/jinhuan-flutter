import 'package:dio/dio.dart';

import 'dio_transport_stub.dart'
    if (dart.library.io) 'dio_transport_io.dart' as impl;

void configureKeepAliveDio(Dio dio) => impl.configureKeepAliveDio(dio);
