import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jinhuan_app/core/network/jinhuan_api_client.dart';
import 'package:jinhuan_app/core/storage/app_preferences.dart';
import 'package:jinhuan_app/data/repositories/session_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('equipping a chat skin preserves the authenticated session', () async {
    SharedPreferences.setMockInitialValues({'jh_session_cookie': 'sid=sample'});
    final hydrated = Completer<void>();
    final requestPaths = <String>[];
    final dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            requestPaths.add(options.path);
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: options.path == '/api/me'
                    ? {
                        'user': {'id': 9, 'username': 'member', 'name': '群友'},
                      }
                    : <String, dynamic>{},
              ),
            );
          },
        ),
      );
    final api = JinhuanApiClient(baseUrl: 'https://52dmeme.com', dio: dio);
    final container = ProviderContainer(
      overrides: [jinhuanApiClientProvider.overrideWithValue(api)],
    );
    addTearDown(container.dispose);
    addTearDown(dio.close);
    container.listen(sessionProvider, (_, next) {
      if (next.isLoggedIn && !hydrated.isCompleted) hydrated.complete();
    });
    await hydrated.future.timeout(const Duration(seconds: 5));

    await container.read(sessionProvider.notifier).equipSkin('pine');
    final session = container.read(sessionProvider);
    expect(session.isLoggedIn, isTrue);
    expect(session.currentUser.id, 9);
    expect(session.currentUser.deco.bubbleSkin, 'pine');
    expect(container.read(appPreferencesProvider).sessionCookie, 'sid=sample');
    expect(requestPaths.where((path) => path == '/api/me'), hasLength(1));
  });
}
