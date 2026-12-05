import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme/jinhuan_theme.dart';
import 'app_update_service.dart';

bool _startupCheckTriggered = false;

/// Runs once after app launch on real devices/emulators (skipped in widget
/// tests) to check both server full-package updates and Shorebird hot patches.
void scheduleStartupUpdateCheck(BuildContext context, WidgetRef ref) {
  if (_startupCheckTriggered || kIsWeb) return;
  if (WidgetsBinding.instance is! WidgetsFlutterBinding) return;
  _startupCheckTriggered = true;

  Future<void>.delayed(const Duration(milliseconds: 1800), () async {
    if (!context.mounted) return;
    final service = ref.read(appUpdateServiceProvider);

    // 1. Trigger silent Shorebird Dart patch check/download in parallel.
    unawaited(
      service.checkAndDownloadShorebirdPatch().then((patchRes) {
        if (!context.mounted) return;
        if (patchRes.outcome == ShorebirdPatchOutcome.downloadedNeedsRestart) {
          ref.invalidate(appRuntimeInfoProvider);
          final label = patchRes.patchNumber != null
              ? '热更新补丁 #${patchRes.patchNumber} 已就绪，下次重启应用即生效'
              : '热更新补丁已下载完成，下次重启应用即生效';
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
            SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text(label),
            ),
          );
        }
      }),
    );

    // 2. Check server version manifest (`https://52dmeme.com/app/version.json`).
    final runtime = await service.getRuntimeInfo();
    final manifest = await service.fetchServerManifest();
    if (!context.mounted || manifest == null) return;
    if (!manifest.isNewerThan(runtime)) return;

    final isForce = manifest.isForceFor(runtime);
    if (!isForce && await service.isBuildIgnored(manifest.buildNumber)) {
      return;
    }
    if (!context.mounted) return;
    await showAppUpdateDialog(
      context,
      runtime: runtime,
      manifest: manifest,
      service: service,
    );
  });
}

/// Triggered manually when tapping 「检查更新」 in ProfileScreen.
Future<void> runManualUpdateCheck(BuildContext context, WidgetRef ref) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final service = ref.read(appUpdateServiceProvider);

  showDialog<void>(
    context: context,
    barrierDismissible: false,
    useRootNavigator: true,
    builder: (ctx) {
      final p = ctx.jinhuan;
      return Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CupertinoActivityIndicator(radius: 13),
              const SizedBox(height: 12),
              Text(
                '正在检查新版本与热更补丁…',
                style: TextStyle(
                  fontSize: 13.5,
                  color: p.text,
                  decoration: TextDecoration.none,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      );
    },
  );

  late final AppRuntimeInfo runtime;
  ServerReleaseManifest? manifest;
  late final ShorebirdCheckResult patchRes;
  try {
    final results = await Future.wait<Object?>([
      service.getRuntimeInfo(),
      service.fetchServerManifest(),
      service.checkAndDownloadShorebirdPatch(),
    ]);
    runtime = results[0] as AppRuntimeInfo;
    manifest = results[1] as ServerReleaseManifest?;
    patchRes = results[2] as ShorebirdCheckResult;
  } finally {
    if (context.mounted) {
      Navigator.of(context, rootNavigator: true).pop();
    }
  }

  ref.invalidate(appRuntimeInfoProvider);
  if (!context.mounted) return;

  if (manifest != null && manifest.isNewerThan(runtime)) {
    await showAppUpdateDialog(
      context,
      runtime: runtime,
      manifest: manifest,
      service: service,
    );
    return;
  }

  if (patchRes.outcome == ShorebirdPatchOutcome.downloadedNeedsRestart) {
    final patchTag = patchRes.patchNumber != null
        ? ' #${patchRes.patchNumber}'
        : '';
    await showCupertinoDialog<void>(
      context: context,
      useRootNavigator: true,
      builder: (ctx) => CupertinoAlertDialog(
        title: const Text('热更新补丁已就绪'),
        content: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text('已下载最新热更补丁$patchTag，完全关闭并重新打开尽欢即可生效。'),
        ),
        actions: [
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('知道了'),
          ),
        ],
      ),
    );
    return;
  }

  messenger
    ?..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text('当前已是最新版本（${runtime.displayLabel}）'),
      ),
    );
}

Future<void> showAppUpdateDialog(
  BuildContext context, {
  required AppRuntimeInfo runtime,
  required ServerReleaseManifest manifest,
  required AppUpdateService service,
}) {
  final isForce = manifest.isForceFor(runtime);
  return showDialog<void>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: !isForce,
    builder: (_) => _AppUpdateModal(
      runtime: runtime,
      manifest: manifest,
      service: service,
      isForce: isForce,
    ),
  );
}

class _AppUpdateModal extends StatefulWidget {
  const _AppUpdateModal({
    required this.runtime,
    required this.manifest,
    required this.service,
    required this.isForce,
  });

  final AppRuntimeInfo runtime;
  final ServerReleaseManifest manifest;
  final AppUpdateService service;
  final bool isForce;

  @override
  State<_AppUpdateModal> createState() => _AppUpdateModalState();
}

class _AppUpdateModalState extends State<_AppUpdateModal> {
  bool _downloading = false;
  int _receivedBytes = 0;
  int _totalBytes = 0;
  String? _downloadedApkPath;
  bool _waitingInstallPermission = false;
  String? _errorText;
  CancelToken? _cancelToken;

  bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  bool get _isIos => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  @override
  void dispose() {
    _cancelToken?.cancel('dialog_closed');
    super.dispose();
  }

  String _formatMb(int bytes) => (bytes / (1024 * 1024)).toStringAsFixed(1);

  Future<void> _startAndroidDownloadAndInstall() async {
    final apkUrl = widget.manifest.androidApkUrl;
    if (apkUrl == null || apkUrl.isEmpty) return;

    // If already downloaded in this session, jump straight to system installer!
    if (_downloadedApkPath != null) {
      await _triggerAndroidInstall(_downloadedApkPath!);
      return;
    }

    final token = CancelToken();
    setState(() {
      _cancelToken = token;
      _downloading = true;
      _errorText = null;
      _waitingInstallPermission = false;
      _receivedBytes = 0;
      _totalBytes = 0;
    });

    try {
      final path = await widget.service.downloadAndroidApk(
        url: apkUrl,
        versionName: widget.manifest.versionName,
        buildNumber: widget.manifest.buildNumber,
        cancelToken: token,
        onProgress: (received, total) {
          if (!mounted) return;
          setState(() {
            _receivedBytes = received;
            _totalBytes = total;
          });
        },
      );
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _downloadedApkPath = path;
      });
      await _triggerAndroidInstall(path);
    } on DioException catch (e) {
      if (!mounted) return;
      if (CancelToken.isCancel(e)) {
        setState(() {
          _downloading = false;
          _errorText = '已取消下载';
        });
      } else {
        setState(() {
          _downloading = false;
          _errorText = '下载失败：${e.message ?? "网络异常"}';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _errorText = e.toString().replaceFirst('Bad state: ', '');
      });
    }
  }

  Future<void> _triggerAndroidInstall(String path) async {
    try {
      final status = await widget.service.installAndroidApk(path);
      if (!mounted) return;
      if (status == ApkInstallStatus.needPermission) {
        setState(() {
          _waitingInstallPermission = true;
          _errorText = '请在系统设置中开启「允许安装未知应用」，返回后点击下方按钮即可直接安装。';
        });
      } else if (!widget.isForce) {
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorText = '拉起安装器失败：$e';
      });
    }
  }

  Future<void> _launchTrollStore(String ipaUrl) async {
    final trollUri = Uri.parse(
      'apple-magnifier://install?url=${Uri.encodeComponent(ipaUrl)}',
    );
    final ok = await launchUrl(trollUri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      setState(() {
        _errorText = '未检测到巨魔 (TrollStore)，请使用下方浏览器下载 IPA 后通过自签工具或巨魔导入。';
      });
    }
  }

  Future<void> _launchExternalUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      setState(() => _errorText = '无法打开下载链接，请点击复制链接后在浏览器打开');
    }
  }

  Future<void> _copyLink(String url) async {
    await Clipboard.setData(ClipboardData(text: url));
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      const SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text('已复制安装包直链，可粘贴至巨魔 / Feather / 自签工具'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final manifest = widget.manifest;
    final progress = _totalBytes > 0
        ? (_receivedBytes / _totalBytes).clamp(0.0, 1.0)
        : null;

    return PopScope<void>(
      canPop: !widget.isForce && !_downloading,
      child: Dialog(
        backgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: p.primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: Icon(
                        CupertinoIcons.arrow_down_circle_fill,
                        color: p.primary,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            manifest.title,
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: p.text,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'v${widget.runtime.versionName} (${widget.runtime.buildNumber}) → '
                            'v${manifest.versionName} (${manifest.buildNumber})',
                            style: TextStyle(
                              fontSize: 12,
                              color: p.text2,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 210),
                  child: Container(
                    padding: const EdgeInsets.all(13),
                    decoration: BoxDecoration(
                      color: p.bg,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: SingleChildScrollView(
                      child: Text(
                        manifest.changelog,
                        style: TextStyle(
                          fontSize: 13.5,
                          height: 1.55,
                          color: p.text,
                        ),
                      ),
                    ),
                  ),
                ),
                if (_downloading) ...[
                  const SizedBox(height: 16),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 7,
                      color: p.primary,
                      backgroundColor: p.primary.withValues(alpha: 0.14),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        progress != null
                            ? '正在下载 ${(progress * 100).toStringAsFixed(0)}%'
                            : '正在连接下载源…',
                        style: TextStyle(fontSize: 12, color: p.text2),
                      ),
                      Text(
                        _totalBytes > 0
                            ? '${_formatMb(_receivedBytes)} / ${_formatMb(_totalBytes)} MB'
                            : '${_formatMb(_receivedBytes)} MB',
                        style: JinhuanTheme.tabular(
                          TextStyle(fontSize: 12, color: p.text2),
                        ),
                      ),
                    ],
                  ),
                ],
                if (_errorText != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _errorText!,
                    style: const TextStyle(
                      fontSize: 12.5,
                      height: 1.4,
                      color: Color(0xFFE5484D),
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                ..._buildPlatformActions(p),
                if (!widget.isForce && !_downloading) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      if (manifest.buildNumber > 0)
                        Expanded(
                          child: TextButton(
                            onPressed: () async {
                              await widget.service.ignoreBuild(
                                manifest.buildNumber,
                              );
                              if (context.mounted) Navigator.of(context).pop();
                            },
                            child: Text(
                              '忽略此版本',
                              style: TextStyle(fontSize: 13, color: p.text3),
                            ),
                          ),
                        ),
                      Expanded(
                        child: TextButton(
                          onPressed: () => Navigator.of(context).pop(),
                          child: Text(
                            '稍后更新',
                            style: TextStyle(fontSize: 13, color: p.text2),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                if (_downloading) ...[
                  const SizedBox(height: 6),
                  TextButton(
                    onPressed: () => _cancelToken?.cancel('user_cancelled'),
                    child: Text(
                      '取消下载',
                      style: TextStyle(fontSize: 13, color: p.text2),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildPlatformActions(JinhuanPalette p) {
    final manifest = widget.manifest;

    // 1. Android in-app APK downloader & system installer
    if (_isAndroid && manifest.androidApkUrl != null) {
      final apkUrl = manifest.androidApkUrl!;
      final btnLabel = _downloading
          ? '下载中…'
          : _waitingInstallPermission
          ? '授权完成 · 点击继续安装'
          : _downloadedApkPath != null
          ? '立即安装 APK'
          : '立即下载并安装';
      return [
        FilledButton(
          onPressed: _downloading ? null : _startAndroidDownloadAndInstall,
          style: FilledButton.styleFrom(
            backgroundColor: p.primary,
            foregroundColor: Colors.white,
            minimumSize: const Size.fromHeight(46),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(13),
            ),
          ),
          child: Text(
            btnLabel,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
        ),
        if (!_downloading) ...[
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () => _launchExternalUrl(apkUrl),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(40),
              side: BorderSide(color: p.line),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(
              '使用系统浏览器下载 APK',
              style: TextStyle(fontSize: 13, color: p.text2),
            ),
          ),
        ],
      ];
    }

    // 2. iOS TrollStore (`apple-magnifier://`) + Direct IPA browser download + Copy link
    if (_isIos && manifest.primaryIosUrl != null) {
      final ipaUrl = manifest.iosIpaUrl;
      final fallbackUrl = manifest.primaryIosUrl!;
      final trollFirst = widget.runtime.isTrollStoreAvailable && ipaUrl != null;

      return [
        if (ipaUrl != null) ...[
          if (trollFirst) ...[
            FilledButton.icon(
              onPressed: () => _launchTrollStore(ipaUrl),
              icon: const Icon(CupertinoIcons.bolt_fill, size: 17),
              label: const Text(
                '巨魔 (TrollStore) 一键安装',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: p.primary,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(46),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(13),
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
          FilledButton.icon(
            onPressed: () => _launchExternalUrl(ipaUrl),
            icon: const Icon(CupertinoIcons.compass, size: 17),
            label: Text(
              trollFirst ? '浏览器下载 IPA 安装包' : '下载最新 IPA 安装包',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
            style: FilledButton.styleFrom(
              backgroundColor: trollFirst ? p.bg : p.primary,
              foregroundColor: trollFirst ? p.text : Colors.white,
              minimumSize: const Size.fromHeight(45),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(13),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              if (!trollFirst) ...[
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _launchTrollStore(ipaUrl),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(40),
                      side: BorderSide(color: p.line),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(
                      '巨魔直装',
                      style: TextStyle(fontSize: 12.5, color: p.text),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _copyLink(ipaUrl),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(40),
                    side: BorderSide(color: p.line),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(
                    '复制 IPA 链接（自签用）',
                    style: TextStyle(fontSize: 12.5, color: p.text),
                  ),
                ),
              ),
            ],
          ),
        ] else
          FilledButton(
            onPressed: () => _launchExternalUrl(fallbackUrl),
            style: FilledButton.styleFrom(
              backgroundColor: p.primary,
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(46),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(13),
              ),
            ),
            child: const Text(
              '前往下载更新',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
          ),
      ];
    }

    // Generic fallback
    final anyUrl = manifest.androidApkUrl ?? manifest.primaryIosUrl;
    if (anyUrl != null) {
      return [
        FilledButton(
          onPressed: () => _launchExternalUrl(anyUrl),
          style: FilledButton.styleFrom(
            backgroundColor: p.primary,
            foregroundColor: Colors.white,
            minimumSize: const Size.fromHeight(46),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(13),
            ),
          ),
          child: const Text('前往下载新版本'),
        ),
      ];
    }

    return [
      Text(
        '暂未配置当前平台的安装包地址',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 13, color: p.text2),
      ),
    ];
  }
}
