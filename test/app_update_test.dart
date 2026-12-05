import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jinhuan_app/core/theme/jinhuan_theme.dart';
import 'package:jinhuan_app/core/update/app_update_dialog.dart';
import 'package:jinhuan_app/core/update/app_update_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('ServerReleaseManifest compares build numbers and semver accurately', () {
    const current = AppRuntimeInfo(
      versionName: '0.2.13',
      buildNumber: 15,
      packageName: 'com.jinhuan.app',
      cacheDir: '',
      canInstallApk: true,
      isTrollStoreAvailable: true,
      isShorebirdAvailable: false,
    );

    final same = ServerReleaseManifest.fromJson(const {
      'latest_version': '0.2.13',
      'build_number': 15,
    });
    expect(same.isNewerThan(current), isFalse);

    final newer = ServerReleaseManifest.fromJson(const {
      'latest_version': '0.2.14',
      'build_number': 16,
      'min_supported_build': 16,
      'changelog': ['1. 新增抽卡演出', '2. 支持应用内更新'],
      'android_apk_url': 'https://52dmeme.com/app/jinhuan-0.2.14.apk',
      'ios_ipa_url': 'https://52dmeme.com/app/jinhuan-0.2.14.ipa',
    });
    expect(newer.isNewerThan(current), isTrue);
    expect(newer.isForceFor(current), isTrue);
    expect(newer.changelog, contains('新增抽卡演出'));
    expect(
      kPrimaryVounUpdateManifestUrl,
      'https://voun.top/jinhuan/version.json',
    );
  });

  testWidgets(
    'iOS update dialog renders TrollStore and IPA actions',
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    (tester) async {
      SharedPreferences.setMockInitialValues(const {});

    final service = AppUpdateService(baseUrl: 'https://52dmeme.com', dio: Dio());
    const runtime = AppRuntimeInfo(
      versionName: '0.2.13',
      buildNumber: 15,
      packageName: 'com.jinhuan.jinhuanApp',
      cacheDir: '',
      canInstallApk: false,
      isTrollStoreAvailable: true,
      isShorebirdAvailable: false,
    );
    final manifest = ServerReleaseManifest.fromJson(const {
      'latest_version': '0.2.14',
      'build_number': 16,
      'changelog': '支持巨魔一键安装与 IPA 下载',
      'ios_ipa_url': 'https://52dmeme.com/app/jinhuan-0.2.14.ipa',
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: JinhuanTheme.warmPaper,
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () => showAppUpdateDialog(
                context,
                runtime: runtime,
                manifest: manifest,
                service: service,
              ),
              child: const Text('弹出更新'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('弹出更新'));
    await tester.pumpAndSettle();

    expect(find.text('发现新版本 v0.2.14'), findsOneWidget);
    expect(find.text('巨魔 (TrollStore) 一键安装'), findsOneWidget);
    expect(find.text('浏览器下载 IPA 安装包'), findsOneWidget);
    expect(find.text('复制 IPA 链接（自签用）'), findsOneWidget);

    await tester.tap(find.text('忽略此版本'));
    await tester.pumpAndSettle();
    expect(await service.isBuildIgnored(16), isTrue);
  });
}
