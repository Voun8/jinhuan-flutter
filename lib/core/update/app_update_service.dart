import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shorebird_code_push/shorebird_code_push.dart';

import '../network/jinhuan_api_client.dart';

const _updaterChannel = MethodChannel('jinhuan/app_updater');
const _ignoredBuildPrefsKey = 'jinhuan.ignored_update_build';

/// Primary update manifest URL hosted on Tencent Cloud (`voun.top`), with
/// fallback paths on the main API host (`52dmeme.com`).
const String kPrimaryVounUpdateManifestUrl =
    'https://voun.top/jinhuan/version.json';

const List<String> kFallbackUpdateManifestPaths = <String>[
  '/app/version.json',
  '/api/app/version',
];

@immutable
class AppRuntimeInfo {
  const AppRuntimeInfo({
    required this.versionName,
    required this.buildNumber,
    required this.packageName,
    required this.cacheDir,
    required this.canInstallApk,
    required this.isTrollStoreAvailable,
    required this.isShorebirdAvailable,
    this.currentPatchNumber,
    this.nextPatchNumber,
  });

  final String versionName;
  final int buildNumber;
  final String packageName;
  final String cacheDir;
  final bool canInstallApk;
  final bool isTrollStoreAvailable;
  final bool isShorebirdAvailable;
  final int? currentPatchNumber;
  final int? nextPatchNumber;

  String get displayLabel {
    final base = 'v$versionName ($buildNumber)';
    if (currentPatchNumber != null) {
      return '$base · 补丁 #$currentPatchNumber';
    }
    return base;
  }
}

@immutable
class ServerReleaseManifest {
  const ServerReleaseManifest({
    required this.versionName,
    required this.buildNumber,
    required this.minSupportedBuild,
    required this.force,
    required this.title,
    required this.changelog,
    this.androidApkUrl,
    this.iosIpaUrl,
    this.iosWebUrl,
    this.publishedAt,
  });

  factory ServerReleaseManifest.fromJson(Map<String, dynamic> json) {
    String readStr(List<String> keys) {
      for (final k in keys) {
        final v = json[k];
        if (v is String && v.trim().isNotEmpty) return v.trim();
      }
      return '';
    }

    int readInt(List<String> keys) {
      for (final k in keys) {
        final v = json[k];
        if (v is num) return v.toInt();
        if (v is String) {
          final parsed = int.tryParse(v.trim());
          if (parsed != null) return parsed;
        }
      }
      return 0;
    }

    String parseChangelog() {
      final raw = json['changelog'] ?? json['notes'] ?? json['release_notes'];
      if (raw is List) {
        return raw
            .map((e) => e.toString().trim())
            .where((s) => s.isNotEmpty)
            .join('\n');
      }
      if (raw is String && raw.trim().isNotEmpty) return raw.trim();
      return '优化体验并修复已知问题。';
    }

    final version = readStr(const ['latest_version', 'version', 'version_name']);
    final build = readInt(const ['build_number', 'version_code', 'build']);
    final minBuild = readInt(const [
      'min_supported_build',
      'min_build',
      'min_version_code',
    ]);
    final forceFlag = json['force'] == true || json['force_update'] == true;
    final customTitle = readStr(const ['title']);
    final apkUrl = readStr(const ['android_apk_url', 'apk_url', 'android_url']);
    final ipaUrl = readStr(const ['ios_ipa_url', 'ipa_url']);
    final iosWeb = readStr(const ['ios_url', 'ios_download_url']);

    return ServerReleaseManifest(
      versionName: version.isEmpty ? '0.0.0' : version,
      buildNumber: build,
      minSupportedBuild: minBuild,
      force: forceFlag,
      title: customTitle.isNotEmpty
          ? customTitle
          : '发现新版本 ${version.isNotEmpty ? "v$version" : ""}'.trim(),
      changelog: parseChangelog(),
      androidApkUrl: apkUrl.isEmpty ? null : apkUrl,
      iosIpaUrl: ipaUrl.isEmpty ? null : ipaUrl,
      iosWebUrl: iosWeb.isEmpty ? null : iosWeb,
      publishedAt: readStr(const ['published_at', 'date']),
    );
  }

  final String versionName;
  final int buildNumber;
  final int minSupportedBuild;
  final bool force;
  final String title;
  final String changelog;
  final String? androidApkUrl;
  final String? iosIpaUrl;
  final String? iosWebUrl;
  final String? publishedAt;

  /// Primary iOS download link (prefers direct `.ipa` URL, falls back to web URL).
  String? get primaryIosUrl => iosIpaUrl ?? iosWebUrl;

  bool isForceFor(AppRuntimeInfo current) =>
      force ||
      (minSupportedBuild > 0 && current.buildNumber < minSupportedBuild);

  bool isNewerThan(AppRuntimeInfo current) {
    if (buildNumber > 0 && current.buildNumber > 0) {
      if (buildNumber != current.buildNumber) {
        return buildNumber > current.buildNumber;
      }
      return _compareSemver(versionName, current.versionName) > 0;
    }
    return _compareSemver(versionName, current.versionName) > 0;
  }

  static int _compareSemver(String a, String b) {
    List<int> parse(String s) => s
        .split('+').first
        .split('-').first
        .split('.')
        .map((part) => int.tryParse(part.trim()) ?? 0)
        .toList();
    final pa = parse(a);
    final pb = parse(b);
    final len = pa.length > pb.length ? pa.length : pb.length;
    for (var i = 0; i < len; i++) {
      final va = i < pa.length ? pa[i] : 0;
      final vb = i < pb.length ? pb[i] : 0;
      if (va != vb) return va.compareTo(vb);
    }
    return 0;
  }
}

enum ShorebirdPatchOutcome {
  unavailable,
  upToDate,
  downloadedNeedsRestart,
  failed,
}

@immutable
class ShorebirdCheckResult {
  const ShorebirdCheckResult({
    required this.outcome,
    this.patchNumber,
    this.errorMessage,
  });

  final ShorebirdPatchOutcome outcome;
  final int? patchNumber;
  final String? errorMessage;
}

enum ApkInstallStatus {
  launched,
  needPermission,
}

class AppUpdateService {
  AppUpdateService({
    required this.baseUrl,
    Dio? dio,
    ShorebirdUpdater? shorebird,
  }) : _dio =
           dio ??
           Dio(
             BaseOptions(
               connectTimeout: const Duration(seconds: 10),
               receiveTimeout: const Duration(minutes: 10),
             ),
           ),
       _customShorebird = shorebird;

  final String baseUrl;
  final Dio _dio;
  final ShorebirdUpdater? _customShorebird;
  late final ShorebirdUpdater _shorebird =
      _customShorebird ?? ShorebirdUpdater();

  bool get _canQueryShorebird => !kIsWeb && (_customShorebird != null || kReleaseMode);

  Future<AppRuntimeInfo> getRuntimeInfo() async {
    var versionName = '0.2.15';
    var buildNumber = 17;
    var packageName = 'com.jinhuan.app';
    var cacheDir = '';
    var canInstallApk = true;
    var isTrollStoreAvailable = false;

    if (!kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS)) {
      try {
        final raw = await _updaterChannel.invokeMapMethod<String, dynamic>(
          'getAppInfo',
        );
        if (raw != null) {
          versionName = (raw['versionName'] as String?) ?? versionName;
          buildNumber = (raw['buildNumber'] as num?)?.toInt() ?? buildNumber;
          packageName = (raw['packageName'] as String?) ?? packageName;
          cacheDir = (raw['cacheDir'] as String?) ?? '';
          canInstallApk = (raw['canInstallApk'] as bool?) ?? true;
          isTrollStoreAvailable =
              (raw['isTrollStoreAvailable'] as bool?) ?? false;
        }
      } on MissingPluginException {
        // Fallback defaults in widget tests or desktop preview.
      } on PlatformException {
        // Keep safe defaults.
      }
    }

    int? currentPatch;
    int? nextPatch;
    final shorebirdAvailable = _canQueryShorebird && _shorebird.isAvailable;
    if (shorebirdAvailable) {
      try {
        currentPatch = (await _shorebird.readCurrentPatch())?.number;
        nextPatch = (await _shorebird.readNextPatch())?.number;
      } catch (_) {
        // Ignore patch metadata read errors.
      }
    }

    return AppRuntimeInfo(
      versionName: versionName,
      buildNumber: buildNumber,
      packageName: packageName,
      cacheDir: cacheDir,
      canInstallApk: canInstallApk,
      isTrollStoreAvailable: isTrollStoreAvailable,
      isShorebirdAvailable: shorebirdAvailable,
      currentPatchNumber: currentPatch,
      nextPatchNumber: nextPatch,
    );
  }

  /// Queries `https://voun.top/jinhuan/version.json` first (hosted on Tencent
  /// Cloud OpenResty), falling back to `52dmeme.com/app/version.json`.
  /// Returns `null` if unreachable or if the response is an SPA HTML fallback.
  Future<ServerReleaseManifest?> fetchServerManifest({
    List<String>? customManifestUrls,
  }) async {
    final trimmedBase = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;

    final candidateUrls = customManifestUrls ?? <String>[
      kPrimaryVounUpdateManifestUrl,
      for (final path in kFallbackUpdateManifestPaths) '$trimmedBase$path',
    ];

    for (final url in candidateUrls) {
      try {
        final resp = await _dio.get<dynamic>(
          url,
          queryParameters: <String, dynamic>{
            '_t': DateTime.now().millisecondsSinceEpoch ~/ 60000,
          },
          options: Options(
            responseType: ResponseType.json,
            headers: const {'Accept': 'application/json'},
            validateStatus: (code) => code != null && code >= 200 && code < 300,
          ),
        );
        final contentType = resp.headers.value('content-type') ?? '';
        if (contentType.contains('text/html')) {
          continue;
        }
        final data = resp.data;
        if (data is Map<String, dynamic>) {
          final payload = data['data'] is Map<String, dynamic>
              ? data['data'] as Map<String, dynamic>
              : data;
          final manifest = ServerReleaseManifest.fromJson(payload);
          if (manifest.buildNumber > 0 || manifest.versionName != '0.0.0') {
            return manifest;
          }
        }
      } on DioException {
        continue;
      } catch (_) {
        continue;
      }
    }
    return null;
  }

  Future<bool> isBuildIgnored(int buildNumber) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_ignoredBuildPrefsKey) == buildNumber;
  }

  Future<void> ignoreBuild(int buildNumber) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_ignoredBuildPrefsKey, buildNumber);
  }

  /// Checks Shorebird OTA code-push servers when running a Shorebird release
  /// binary, downloading any available Dart patch in the background.
  Future<ShorebirdCheckResult> checkAndDownloadShorebirdPatch() async {
    if (!_canQueryShorebird || !_shorebird.isAvailable) {
      return const ShorebirdCheckResult(
        outcome: ShorebirdPatchOutcome.unavailable,
      );
    }
    try {
      final status = await _shorebird.checkForUpdate();
      switch (status) {
        case UpdateStatus.outdated:
          await _shorebird.update();
          final next = await _shorebird.readNextPatch();
          return ShorebirdCheckResult(
            outcome: ShorebirdPatchOutcome.downloadedNeedsRestart,
            patchNumber: next?.number,
          );
        case UpdateStatus.restartRequired:
          final next = await _shorebird.readNextPatch();
          return ShorebirdCheckResult(
            outcome: ShorebirdPatchOutcome.downloadedNeedsRestart,
            patchNumber: next?.number,
          );
        case UpdateStatus.upToDate:
          final cur = await _shorebird.readCurrentPatch();
          return ShorebirdCheckResult(
            outcome: ShorebirdPatchOutcome.upToDate,
            patchNumber: cur?.number,
          );
        case UpdateStatus.unavailable:
          return const ShorebirdCheckResult(
            outcome: ShorebirdPatchOutcome.unavailable,
          );
      }
    } catch (e) {
      return ShorebirdCheckResult(
        outcome: ShorebirdPatchOutcome.failed,
        errorMessage: e.toString(),
      );
    }
  }

  /// Streams the Android `.apk` package into `<cacheDir>/updates/` for
  /// `FileProvider` installation.
  Future<String> downloadAndroidApk({
    required String url,
    required String versionName,
    required int buildNumber,
    required void Function(int received, int total) onProgress,
    CancelToken? cancelToken,
  }) async {
    final info = await getRuntimeInfo();
    final rootDir = info.cacheDir.isNotEmpty
        ? Directory('${info.cacheDir}/updates')
        : Directory('${Directory.systemTemp.path}/updates');
    if (!rootDir.existsSync()) {
      await rootDir.create(recursive: true);
    }

    final safeVersion = versionName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final targetPath = '${rootDir.path}/jinhuan_${safeVersion}_$buildNumber.apk';
    final tempPath = '$targetPath.part';

    final existing = File(targetPath);
    if (existing.existsSync() && existing.lengthSync() > 1024 * 1024) {
      final len = existing.lengthSync();
      onProgress(len, len);
      return targetPath;
    }

    final tempFile = File(tempPath);
    if (tempFile.existsSync()) {
      await tempFile.delete();
    }

    final response = await _dio.download(
      url,
      tempPath,
      cancelToken: cancelToken,
      onReceiveProgress: onProgress,
      options: Options(
        headers: const {
          'Accept': 'application/vnd.android.package-archive, */*',
        },
        followRedirects: true,
        maxRedirects: 5,
      ),
    );

    final contentType = response.headers.value('content-type') ?? '';
    if (contentType.contains('text/html')) {
      if (tempFile.existsSync()) await tempFile.delete();
      throw StateError('下载链接返回了网页而非 APK 文件，请检查服务器配置');
    }

    if (!tempFile.existsSync() || tempFile.lengthSync() < 64 * 1024) {
      if (tempFile.existsSync()) await tempFile.delete();
      throw StateError('下载的 APK 文件不完整');
    }

    if (existing.existsSync()) {
      await existing.delete();
    }
    await tempFile.rename(targetPath);
    return targetPath;
  }

  /// Invokes Android's system package installer via native `FileProvider`.
  Future<ApkInstallStatus> installAndroidApk(String filePath) async {
    final status = await _updaterChannel.invokeMethod<String>(
      'installApk',
      <String, dynamic>{'path': filePath},
    );
    if (status == 'NEED_PERMISSION') {
      return ApkInstallStatus.needPermission;
    }
    return ApkInstallStatus.launched;
  }
}

final appUpdateServiceProvider = Provider<AppUpdateService>((ref) {
  final api = ref.watch(jinhuanApiClientProvider);
  return AppUpdateService(baseUrl: api.baseUrl);
});

final appRuntimeInfoProvider = FutureProvider<AppRuntimeInfo>((ref) {
  return ref.watch(appUpdateServiceProvider).getRuntimeInfo();
});
