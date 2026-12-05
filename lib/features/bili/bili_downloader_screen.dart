import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/jinhuan_theme.dart';
import '../../core/widgets/jinhuan_avatar.dart';
import '../../core/widgets/jinhuan_cached_image.dart';
import '../../core/widgets/jinhuan_image_viewer.dart';
import '../../core/widgets/jinhuan_ui_kit.dart';
import '../../data/models/gallery_model.dart';
import '../../data/repositories/session_repository.dart';
import '../profile/auth_sheet.dart';
import 'bili_api_client.dart';
import 'bili_stream_proxy.dart';

const _biliPink = Color(0xFFFB7299);
const _biliBlue = Color(0xFF00AEEC);
const _mediaChannel = MethodChannel('jinhuan/media_save');

enum _BiliTab {
  download('视频下载'),
  history('下载记录');

  const _BiliTab(this.label);
  final String label;
}

class BiliDownloaderScreen extends ConsumerStatefulWidget {
  const BiliDownloaderScreen({super.key});

  static Future<void> open(BuildContext context) =>
      Navigator.of(context, rootNavigator: true).push<void>(
        CupertinoPageRoute<void>(builder: (_) => const BiliDownloaderScreen()),
      );

  @override
  ConsumerState<BiliDownloaderScreen> createState() =>
      _BiliDownloaderScreenState();
}

class _BiliDownloaderScreenState extends ConsumerState<BiliDownloaderScreen> {
  final _urlController = TextEditingController();
  final _episodeSearchController = TextEditingController();

  _BiliTab _tab = _BiliTab.download;

  bool _lookingUp = false;
  String? _lookupError;
  BiliLookupResult? _lookupResult;
  BiliMediaItem? _selectedEpisode;

  bool _submittingJob = false;
  String? _jobError;
  BiliJob? _activeJob;
  Timer? _pollTimer;
  Timer? _clockTimer;
  DateTime _now = DateTime.now();

  // Direct preview & album-save state (keyed by jobId)
  String? _previewingJobId;
  String? _downloadingJobId;
  double? _downloadProgress;
  CancelToken? _downloadCancelToken;

  // Recent 10 (me) & full history tab state
  List<BiliHistoryEntry> _recentItems = const [];
  bool _loadingRecent = false;
  String? _recentError;

  String _historyScope = 'me';
  int _historyPage = 1;
  BiliHistoryPage? _historyData;
  bool _loadingHistory = false;
  String? _historyError;

  @override
  void initState() {
    super.initState();
    _clockTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ref.read(sessionProvider).isLoggedIn) {
        _loadRecentHistory(initializeActive: true);
      }
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _clockTimer?.cancel();
    _downloadCancelToken?.cancel();
    _urlController.dispose();
    _episodeSearchController.dispose();
    super.dispose();
  }

  Future<void> _loadRecentHistory({bool initializeActive = false}) async {
    if (_loadingRecent || !ref.read(sessionProvider).isLoggedIn) return;
    setState(() {
      _loadingRecent = true;
      _recentError = null;
    });
    try {
      final page = await ref
          .read(jhBiliApiClientProvider)
          .getHistory(scope: 'me', page: 1, pageSize: 10);
      if (!mounted) return;
      setState(() {
        _recentItems = page.items;
        _loadingRecent = false;
      });
      if (initializeActive && _activeJob == null) {
        final running = page.items
            .map((e) => e.job)
            .where((j) => j.isActive)
            .firstOrNull;
        if (running != null) {
          _watchJob(running);
        }
      }
      unawaited(_backfillMissingThumbnails(page.items.map((e) => e.job)));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingRecent = false;
        _recentError = e.toString();
      });
    }
  }

  Future<void> _loadFullHistory({int? page, String? scope}) async {
    if (!ref.read(sessionProvider).isLoggedIn) return;
    final nextScope = scope ?? _historyScope;
    final nextPage = page ?? _historyPage;
    setState(() {
      _historyScope = nextScope;
      _historyPage = nextPage;
      _loadingHistory = true;
      _historyError = null;
    });
    try {
      final data = await ref
          .read(jhBiliApiClientProvider)
          .getHistory(scope: nextScope, page: nextPage, pageSize: 12);
      if (!mounted) return;
      setState(() {
        _historyData = data;
        _loadingHistory = false;
      });
      unawaited(_backfillMissingThumbnails(data.items.map((e) => e.job)));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingHistory = false;
        _historyError = e.toString();
      });
    }
  }

  Future<void> _backfillMissingThumbnails(Iterable<BiliJob> jobs) async {
    final missing = jobs.where((j) => j.thumbnail.trim().isEmpty).toList();
    if (missing.isEmpty) return;
    final resolved = await ref
        .read(jhBiliApiClientProvider)
        .fetchMissingThumbnails(missing);
    if (!mounted || resolved.isEmpty) return;

    setState(() {
      _recentItems = _recentItems.map((entry) {
        if (entry.job.thumbnail.trim().isNotEmpty) return entry;
        final found = resolved['${entry.job.mediaType}:${entry.job.mediaId}'];
        return found != null
            ? entry.copyWith(job: entry.job.copyWith(thumbnail: found))
            : entry;
      }).toList();

      final hist = _historyData;
      if (hist != null) {
        _historyData = BiliHistoryPage(
          scope: hist.scope,
          items: hist.items.map((entry) {
            if (entry.job.thumbnail.trim().isNotEmpty) return entry;
            final found =
                resolved['${entry.job.mediaType}:${entry.job.mediaId}'];
            return found != null
                ? entry.copyWith(job: entry.job.copyWith(thumbnail: found))
                : entry;
          }).toList(),
          page: hist.page,
          pageSize: hist.pageSize,
          total: hist.total,
          totalPages: hist.totalPages,
        );
      }

      final active = _activeJob;
      if (active != null && active.thumbnail.trim().isEmpty) {
        final found = resolved['${active.mediaType}:${active.mediaId}'];
        if (found != null) {
          _activeJob = active.copyWith(thumbnail: found);
        }
      }
    });
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (text.isEmpty || !mounted) return;
    HapticFeedback.selectionClick();
    setState(() {
      _urlController.text = text;
      _lookupError = null;
    });
  }

  Future<void> _handleLookup() async {
    final parsed = BiliInputTarget.parse(_urlController.text);
    final target = parsed.target;
    if (target == null || _lookingUp) return;

    FocusScope.of(context).unfocus();
    HapticFeedback.lightImpact();
    setState(() {
      _lookingUp = true;
      _lookupError = null;
      _jobError = null;
      _lookupResult = null;
      _selectedEpisode = null;
      _episodeSearchController.clear();
    });

    try {
      final res = await ref
          .read(jhBiliApiClientProvider)
          .lookupVideo(type: target.type, id: target.id);
      if (!mounted) return;
      setState(() {
        _lookupResult = res;
        if (res.isMulti && res.episodes.isNotEmpty) {
          _selectedEpisode = res.episodes.first;
        }
        _lookingUp = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _lookingUp = false;
        _lookupError = e.toString();
      });
    }
  }

  Future<void> _submitDownload(BiliMediaItem item) async {
    if (_submittingJob) return;
    HapticFeedback.mediumImpact();
    setState(() {
      _submittingJob = true;
      _jobError = null;
    });
    try {
      final job = await ref.read(jhBiliApiClientProvider).createJob(item);
      if (!mounted) return;
      setState(() => _submittingJob = false);
      _watchJob(job);
      unawaited(_loadRecentHistory());
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submittingJob = false;
        _jobError = e.toString();
      });
    }
  }

  void _watchJob(BiliJob job) {
    _pollTimer?.cancel();
    setState(() {
      _activeJob = job;
      _now = DateTime.now();
    });
    if (!job.isActive || job.jobId.isEmpty) return;

    _pollTimer = Timer.periodic(
      const Duration(milliseconds: 1500),
      (timer) async {
        if (!mounted) {
          timer.cancel();
          return;
        }
        try {
          final fresh = await ref
              .read(jhBiliApiClientProvider)
              .getJob(job.jobId);
          if (!mounted) return;
          setState(() {
            _activeJob = fresh;
            _now = DateTime.now();
          });
          if (!fresh.isActive) {
            timer.cancel();
            unawaited(_loadRecentHistory());
          }
        } catch (_) {}
      },
    );
  }

  /// Resolves the direct S3 MP4 stream URL (bypassing `filebin.net` interstitial)
  /// and opens the native in-app video player (`AVPlayerViewController` on iOS,
  /// fullscreen `VideoView` dialog on Android).
  Future<void> _previewVideo(BiliJob job) async {
    final rawUrl = job.url;
    if (rawUrl == null || rawUrl.isEmpty || _previewingJobId != null) return;
    HapticFeedback.lightImpact();
    setState(() => _previewingJobId = job.jobId);
    try {
      final client = ref.read(jhBiliApiClientProvider);
      final resolved = await client.resolveVideoStream(rawUrl);
      if (!mounted) return;
      if (kIsWeb || !resolved.isDirectMedia) {
        if (!kIsWeb && mounted) {
          JinhuanToast.show(context, '该链接由备用网盘托管，需在浏览器验证后查看');
        }
        await launchUrl(
          Uri.parse(resolved.url),
          mode: LaunchMode.externalApplication,
        );
      } else {
        final localStreamUrl = await BiliLocalStreamProxy.instance
            .registerStream(
              rawUrl: rawUrl,
              directUrl: resolved.url,
              resolver: client.resolveVideoStream,
            );
        if (!mounted) return;
        await _mediaChannel.invokeMethod<bool>('playVideo', {
          'url': localStreamUrl,
        });
      }
    } on JhBiliException catch (e) {
      if (mounted) {
        JinhuanToast.show(context, e.message, type: JinhuanToastType.error);
      }
    } on PlatformException catch (e) {
      if (mounted) {
        JinhuanToast.show(
          context,
          e.message ?? '无法启动内置播放器',
          type: JinhuanToastType.error,
        );
      }
    } catch (e) {
      if (mounted) {
        JinhuanToast.show(context, '视频流解析失败：$e', type: JinhuanToastType.error);
      }
    } finally {
      if (mounted) setState(() => _previewingJobId = null);
    }
  }

  /// Resolves the direct S3 MP4 stream URL (zero `filebin.net` web page!),
  /// downloads the `.mp4` directly with a live progress bar, and saves it
  /// straight into System Photos (iOS) / System Gallery Movies (Android).
  Future<void> _downloadAndSaveVideo(BiliJob job) async {
    final rawUrl = job.url;
    if (rawUrl == null || rawUrl.isEmpty) return;
    if (_downloadingJobId == job.jobId) {
      _downloadCancelToken?.cancel('用户已取消下载');
      return;
    }
    if (_downloadingJobId != null) {
      JinhuanToast.show(context, '当前已有视频正在保存中，请稍候');
      return;
    }
    if (kIsWeb) {
      await launchUrl(Uri.parse(rawUrl), mode: LaunchMode.externalApplication);
      return;
    }

    HapticFeedback.mediumImpact();
    final cancel = CancelToken();
    setState(() {
      _downloadingJobId = job.jobId;
      _downloadProgress = 0;
      _downloadCancelToken = cancel;
    });

    String? tempPath;
    try {
      tempPath = await ref
          .read(jhBiliApiClientProvider)
          .downloadVideoToTempFile(
            rawUrl,
            cancelToken: cancel,
            onProgress: (received, total) {
              if (!mounted) return;
              final effectiveTotal = total > 0 ? total : (job.totalBytes ?? 0);
              if (effectiveTotal > 0) {
                setState(() {
                  _downloadProgress = (received / effectiveTotal).clamp(
                    0.0,
                    1.0,
                  );
                });
              }
            },
          );
      if (!mounted) return;
      final safeId = job.mediaId.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '');
      await _mediaChannel.invokeMethod<bool>('saveVideoFile', {
        'path': tempPath,
        'filename':
            'jinhuan_${safeId.isEmpty ? 'video' : safeId}_${DateTime.now().millisecondsSinceEpoch}.mp4',
      });
      if (mounted) {
        HapticFeedback.mediumImpact();
        JinhuanToast.show(
          context,
          '视频已直接保存到系统相册 🎉',
          type: JinhuanToastType.success,
        );
      }
    } on JhBiliBrowserRequiredException catch (e) {
      if (mounted) {
        JinhuanToast.show(context, e.message);
      }
      await launchUrl(
        Uri.parse(e.browserUrl),
        mode: LaunchMode.externalApplication,
      );
    } on JhBiliException catch (e) {
      if (mounted) {
        JinhuanToast.show(context, e.message, type: JinhuanToastType.error);
      }
    } on DioException catch (e) {
      if (!CancelToken.isCancel(e) && mounted) {
        JinhuanToast.show(
          context,
          '视频下载失败，请检查网络后重试',
          type: JinhuanToastType.error,
        );
      }
    } on PlatformException catch (e) {
      if (mounted) {
        JinhuanToast.show(
          context,
          e.message ?? '保存到相册失败，请检查相册权限',
          type: JinhuanToastType.error,
        );
      }
    } catch (e) {
      if (mounted) {
        JinhuanToast.show(
          context,
          '视频保存失败：$e',
          type: JinhuanToastType.error,
        );
      }
    } finally {
      if (tempPath != null) {
        unawaited(File(tempPath).delete().catchError((_) => File(tempPath!)));
      }
      if (mounted) {
        setState(() {
          _downloadingJobId = null;
          _downloadProgress = null;
          _downloadCancelToken = null;
        });
      }
    }
  }

  Future<void> _copyDirectLink(String rawUrl) async {
    HapticFeedback.selectionClick();
    final direct = await ref
        .read(jhBiliApiClientProvider)
        .resolveDirectVideoUrl(rawUrl);
    await Clipboard.setData(ClipboardData(text: direct));
    if (mounted) {
      JinhuanToast.show(
        context,
        '已复制视频直链',
        type: JinhuanToastType.success,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final session = ref.watch(sessionProvider);

    return Scaffold(
      backgroundColor: p.bg,
      appBar: AppBar(
        backgroundColor: p.bg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        title: Text(
          'B站视频下载',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: p.text,
          ),
        ),
        actions: [
          if (session.isLoggedIn)
            IconButton(
              tooltip: '刷新记录',
              icon: Icon(LucideIcons.refreshCw, size: 18, color: p.text2),
              onPressed: () {
                if (_tab == _BiliTab.download) {
                  _loadRecentHistory();
                } else {
                  _loadFullHistory();
                }
              },
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: !session.isLoggedIn
          ? _buildSignInPrompt(context)
          : SafeArea(
              top: false,
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                        child: LiquidGlassSegmentedControl<_BiliTab>(
                          selected: _tab,
                          onChanged: (next) {
                            setState(() => _tab = next);
                            if (next == _BiliTab.history &&
                                _historyData == null &&
                                !_loadingHistory) {
                              _loadFullHistory(page: 1);
                            }
                          },
                          segments: [
                            for (final t in _BiliTab.values)
                              LiquidGlassSegment(value: t, label: t.label),
                          ],
                        ),
                      ),
                      Expanded(
                        child: _tab == _BiliTab.download
                            ? _buildWorkspaceTab(context)
                            : _buildFullHistoryTab(context),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }

  Widget _buildSignInPrompt(BuildContext context) {
    final p = context.jinhuan;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    _biliPink.withValues(alpha: 0.20),
                    _biliBlue.withValues(alpha: 0.16),
                  ],
                ),
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Icon(
                LucideIcons.tvMinimalPlay,
                size: 30,
                color: _biliPink,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              '登录尽欢即可免费解析下载',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: p.text,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '自动同步当前尽欢账号免密授权，支持 BV 视频与课程单集在线预览和一键存入相册。',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13.5, height: 1.45, color: p.text2),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () => showJinhuanAuthSheet(context),
              style: FilledButton.styleFrom(
                backgroundColor: _biliPink,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: const Text(
                '前往登录尽欢',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWorkspaceTab(BuildContext context) {
    final p = context.jinhuan;
    final parsed = BiliInputTarget.parse(_urlController.text);
    final rawEmpty = _urlController.text.trim().isEmpty;

    return RefreshIndicator(
      color: _biliPink,
      onRefresh: _loadRecentHistory,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 2, 16, 32),
        children: [
          // 1. Clean Hero Input Card
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [_biliPink, Color(0xFFFF8EB3)],
                        ),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: const Icon(
                        LucideIcons.tvMinimalPlay,
                        size: 18,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Bilibili 视频与课程解析',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: p.text,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            '支持分享口令、b23.tv、BV 号及 ep / ss 课程',
                            style: TextStyle(fontSize: 12, color: p.text3),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  decoration: BoxDecoration(
                    color: p.surface2.withValues(alpha: p.isDark ? 0.9 : 0.72),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  padding: const EdgeInsets.fromLTRB(14, 4, 8, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _urlController,
                          minLines: 1,
                          maxLines: 3,
                          textInputAction: TextInputAction.search,
                          onChanged: (_) => setState(() {
                            if (_lookupError != null) _lookupError = null;
                          }),
                          onSubmitted: (_) => _handleLookup(),
                          decoration: InputDecoration(
                            hintText: '粘贴 B站分享文本或 BV / ep 链接…',
                            hintStyle: TextStyle(color: p.text3, fontSize: 14),
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            contentPadding: const EdgeInsets.symmetric(
                              vertical: 10,
                            ),
                          ),
                          style: TextStyle(fontSize: 14.5, color: p.text),
                        ),
                      ),
                      const SizedBox(width: 6),
                      GestureDetector(
                        onTap: rawEmpty
                            ? _pasteFromClipboard
                            : () => setState(() {
                                _urlController.clear();
                                _lookupError = null;
                              }),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: rawEmpty
                                ? _biliBlue.withValues(alpha: 0.14)
                                : p.surface,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            rawEmpty ? '粘贴' : '清空',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: rawEmpty ? _biliBlue : p.text2,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (parsed.target != null) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      const Icon(
                        LucideIcons.circleCheck,
                        size: 14,
                        color: _biliBlue,
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          '已识别：${parsed.target!.label}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: _biliBlue,
                          ),
                        ),
                      ),
                      if (parsed.target!.isSeason) ...[
                        const SizedBox(width: 8),
                        Text(
                          '查询后选单集下载',
                          style: TextStyle(fontSize: 11.5, color: p.warn),
                        ),
                      ],
                    ],
                  ),
                ] else if (parsed.error != null) ...[
                  const SizedBox(height: 9),
                  Text(
                    parsed.error!,
                    style: TextStyle(fontSize: 12, color: p.warn),
                  ),
                ],
                if (_lookupError != null) ...[
                  const SizedBox(height: 10),
                  _ErrorBanner(message: _lookupError!),
                ],
                const SizedBox(height: 14),
                SizedBox(
                  height: 46,
                  child: FilledButton.icon(
                    onPressed: parsed.target == null || _lookingUp
                        ? null
                        : _handleLookup,
                    style: FilledButton.styleFrom(
                      backgroundColor: _biliPink,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: p.surface2,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: _lookingUp
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(LucideIcons.sparkles, size: 16),
                    label: Text(
                      _lookingUp ? '正在解析视频信息…' : '解析视频',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // 2. Active / Ready Job Card (put above or right below lookup so user sees progress immediately)
          if (_activeJob != null) ...[
            const SizedBox(height: 14),
            _buildActiveJobCard(context, _activeJob!),
          ],

          // 3. Lookup Result & Episode Picker
          if (_lookupResult != null) ...[
            const SizedBox(height: 14),
            _buildLookupResultCard(context, _lookupResult!),
          ],

          // 4. Recent Downloads Section
          const SizedBox(height: 22),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Row(
              children: [
                Text(
                  '近期解析与下载',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: p.text,
                  ),
                ),
                const Spacer(),
                GestureDetector(
                  onTap: () {
                    setState(() => _tab = _BiliTab.history);
                    if (_historyData == null && !_loadingHistory) {
                      _loadFullHistory(page: 1);
                    }
                  },
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '全部记录',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: _biliBlue,
                        ),
                      ),
                      SizedBox(width: 2),
                      Icon(LucideIcons.chevronRight, size: 15, color: _biliBlue),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          if (_loadingRecent && _recentItems.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(child: CupertinoActivityIndicator()),
            )
          else if (_recentError != null && _recentItems.isEmpty)
            _ErrorBanner(message: _recentError!)
          else if (_recentItems.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 34, horizontal: 16),
              decoration: BoxDecoration(
                color: p.surface,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                children: [
                  Icon(LucideIcons.inbox, size: 28, color: p.text3),
                  const SizedBox(height: 8),
                  Text(
                    '还没有下载记录，粘贴一个 B站链接试试吧',
                    style: TextStyle(fontSize: 13, color: p.text3),
                  ),
                ],
              ),
            )
          else
            Column(
              children: [
                for (final entry in _recentItems)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _BiliHistoryTile(
                      entry: entry,
                      now: _now,
                      showDownloader: false,
                      isPreviewing: _previewingJobId == entry.job.jobId,
                      isDownloading: _downloadingJobId == entry.job.jobId,
                      downloadProgress: _downloadingJobId == entry.job.jobId
                          ? _downloadProgress
                          : null,
                      onInspectActive: entry.job.isActive
                          ? () => _watchJob(entry.job)
                          : null,
                      onPreview: entry.job.url != null
                          ? () => _previewVideo(entry.job)
                          : null,
                      onDownload: entry.job.url != null
                          ? () => _downloadAndSaveVideo(entry.job)
                          : null,
                      onCopyUrl: entry.job.url != null
                          ? () => _copyDirectLink(entry.job.url!)
                          : null,
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildLookupResultCard(BuildContext context, BiliLookupResult result) {
    final p = context.jinhuan;
    if (!result.isMulti) {
      final item = result.singleItem;
      if (item == null) return const SizedBox.shrink();
      return Container(
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(20),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AspectRatio(
              aspectRatio: 16 / 9,
              child: _BiliCoverThumb(
                url: item.formattedThumbnail,
                fallbackUrl: item.originalThumbnail,
                duration: item.duration,
                borderRadius: BorderRadius.zero,
                enableViewer: true,
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      _SmallTag(
                        label: '${item.type.toUpperCase()} · ${item.id}',
                        color: _biliPink,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    item.title,
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                      height: 1.32,
                      color: p.text,
                    ),
                  ),
                  if (_jobError != null) ...[
                    const SizedBox(height: 10),
                    _ErrorBanner(message: _jobError!),
                  ],
                  const SizedBox(height: 14),
                  SizedBox(
                    height: 44,
                    child: FilledButton.icon(
                      onPressed: _submittingJob
                          ? null
                          : () => _submitDownload(item),
                      style: FilledButton.styleFrom(
                        backgroundColor: _biliBlue,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(13),
                        ),
                      ),
                      icon: _submittingJob
                          ? const SizedBox(
                              width: 15,
                              height: 15,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(LucideIcons.cloudDownload, size: 17),
                      label: Text(
                        _submittingJob ? '正在创建云端解析任务…' : '获取视频直链 / 下载',
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    // Multi mode (ss... course episodes)
    final filter = _episodeSearchController.text.trim().toLowerCase();
    final filteredEpisodes = filter.isEmpty
        ? result.episodes
        : result.episodes.where((ep) {
            return ep.title.toLowerCase().contains(filter) ||
                ep.id.toLowerCase().contains(filter);
          }).toList();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (result.course != null) ...[
            Text(
              result.course!.title,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: p.text,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '共 ${result.episodes.length} 集 · 请选择要获取的单集 (ep)',
              style: TextStyle(fontSize: 12.5, color: p.text2),
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: _episodeSearchController,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: '搜索集数标题或 ep 编号…',
              prefixIcon: const Icon(LucideIcons.search, size: 16),
              isDense: true,
              filled: true,
              fillColor: p.surface2,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 10),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 270),
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: filteredEpisodes.length,
              separatorBuilder: (_, _) => const SizedBox(height: 6),
              itemBuilder: (context, idx) {
                final ep = filteredEpisodes[idx];
                final selected = _selectedEpisode?.id == ep.id;
                return InkWell(
                  onTap: () => setState(() => _selectedEpisode = ep),
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: selected
                          ? _biliPink.withValues(alpha: 0.12)
                          : p.surface2.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: selected ? _biliPink : Colors.transparent,
                        width: 1.4,
                      ),
                    ),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 88,
                          height: 52,
                          child: _BiliCoverThumb(
                            url: ep.formattedThumbnail,
                            fallbackUrl: ep.thumbnail,
                            duration: ep.duration,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                ep.id,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: _biliPink,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                ep.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: p.text,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          if (_jobError != null) ...[
            const SizedBox(height: 10),
            _ErrorBanner(message: _jobError!),
          ],
          const SizedBox(height: 12),
          SizedBox(
            height: 44,
            child: FilledButton.icon(
              onPressed: _selectedEpisode == null || _submittingJob
                  ? null
                  : () => _submitDownload(_selectedEpisode!),
              style: FilledButton.styleFrom(
                backgroundColor: _biliBlue,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(13),
                ),
              ),
              icon: const Icon(LucideIcons.cloudDownload, size: 16),
              label: Text(
                _selectedEpisode == null
                    ? '请先选择单集'
                    : (_submittingJob
                          ? '正在提交…'
                          : '获取单集 ${_selectedEpisode!.id}'),
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActiveJobCard(BuildContext context, BiliJob job) {
    final p = context.jinhuan;
    final expired = job.isExpiredAt(_now);
    final pct = job.progressPercent;
    final isPreviewing = _previewingJobId == job.jobId;
    final isSaving = _downloadingJobId == job.jobId;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: job.isCompleted
              ? const Color(0xFF22C55E).withValues(alpha: 0.42)
              : job.isFailed
              ? p.err.withValues(alpha: 0.42)
              : _biliBlue.withValues(alpha: 0.42),
          width: 1.2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _SmallTag(
                label: job.statusLabel,
                color: job.isCompleted
                    ? const Color(0xFF16A34A)
                    : job.isFailed
                    ? p.err
                    : _biliBlue,
              ),
              if (job.cached) ...[
                const SizedBox(width: 6),
                _SmallTag(label: '秒开缓存复用', color: p.primary),
              ] else if (job.deduplicated) ...[
                const SizedBox(width: 6),
                _SmallTag(label: '合并进行中', color: _biliBlue),
              ],
              const Spacer(),
              if (job.totalBytes != null && job.totalBytes! > 0)
                Text(
                  _formatBytes(job.totalBytes!),
                  style: JinhuanTheme.tabular(
                    TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: p.text2,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 11),
          Row(
            children: [
              SizedBox(
                width: 96,
                height: 58,
                child: _BiliCoverThumb(
                  url: BiliMediaItem(
                    type: job.mediaType,
                    id: job.mediaId,
                    title: job.title,
                    thumbnail: job.thumbnail,
                  ).formattedThumbnail,
                  fallbackUrl: normalizeBiliImageUrl(job.thumbnail),
                  duration: job.duration,
                  enableViewer: true,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${job.mediaType.toUpperCase()} · ${job.mediaId}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: p.text3,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      job.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        height: 1.3,
                        color: p.text,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 13),

          if (job.status == 'queued')
            Row(
              children: [
                const CupertinoActivityIndicator(radius: 8),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '云端排队处理中，前方还有 ${job.jobsAhead} 个任务…',
                    style: TextStyle(fontSize: 12.5, color: p.text2),
                  ),
                ),
              ],
            )
          else if (job.isActive) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  _formatBytePair(job.processedBytes, job.totalBytes),
                  style: JinhuanTheme.tabular(
                    TextStyle(fontSize: 12, color: p.text2),
                  ),
                ),
                Text(
                  pct != null ? '${pct.toStringAsFixed(1)}%' : '云端处理中…',
                  style: JinhuanTheme.tabular(
                    const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: _biliBlue,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: pct != null ? (pct / 100).clamp(0.0, 1.0) : null,
                minHeight: 7,
                backgroundColor: p.surface2,
                color: _biliBlue,
              ),
            ),
          ] else if (job.isCompleted && job.url != null && !expired) ...[
            if (isSaving && _downloadProgress != null) ...[
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: _downloadProgress!.clamp(0.0, 1.0),
                    minHeight: 6,
                    backgroundColor: p.surface2,
                    color: _biliPink,
                  ),
                ),
              ),
            ],
            Row(
              children: [
                if (!job.isWebGateHost) ...[
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: isPreviewing ? null : () => _previewVideo(job),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _biliBlue,
                        side: BorderSide(color: _biliBlue.withValues(alpha: 0.45)),
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: isPreviewing
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: _biliBlue,
                              ),
                            )
                          : const Icon(LucideIcons.play, size: 15),
                      label: Text(
                        isPreviewing ? '加载中…' : '在线预览',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => _downloadAndSaveVideo(job),
                    style: FilledButton.styleFrom(
                      backgroundColor: _biliPink,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: isSaving
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Icon(
                            job.isWebGateHost
                                ? LucideIcons.externalLink
                                : LucideIcons.download,
                            size: 15,
                          ),
                    label: Text(
                      job.isWebGateHost
                          ? '浏览器验证下载'
                          : (isSaving
                                ? (_downloadProgress != null &&
                                          _downloadProgress! > 0
                                      ? '保存中 ${(_downloadProgress! * 100).round()}%'
                                      : '取消下载')
                                : '下载保存'),
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  tooltip: '复制直链',
                  onPressed: () => _copyDirectLink(job.url!),
                  style: IconButton.styleFrom(
                    backgroundColor: p.surface2,
                    foregroundColor: p.text2,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(LucideIcons.copy, size: 16),
                ),
              ],
            ),
            if (job.expiresAt != null) ...[
              const SizedBox(height: 8),
              Text(
                '直链有效期剩余 ${_formatRemaining(job.expiresAt!, _now)} · 下载将直接存入系统相册',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11.5, color: p.text3),
              ),
            ],
          ] else if (job.isFailed) ...[
            _ErrorBanner(message: job.error ?? '下载任务未能完成'),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _submittingJob
                  ? null
                  : () => _submitDownload(
                      BiliMediaItem(
                        type: job.mediaType,
                        id: job.mediaId,
                        title: job.title,
                        thumbnail: job.thumbnail,
                        duration: job.duration,
                      ),
                    ),
              icon: const Icon(LucideIcons.rotateCcw, size: 14),
              label: const Text('重新提交'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildFullHistoryTab(BuildContext context) {
    final p = context.jinhuan;
    final data = _historyData;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: Row(
            children: [
              SizedBox(
                width: 148,
                child: LiquidGlassSegmentedControl<String>(
                  compact: true,
                  height: 32,
                  selected: _historyScope,
                  onChanged: (scope) => _loadFullHistory(scope: scope, page: 1),
                  segments: const [
                    LiquidGlassSegment(value: 'me', label: '我的'),
                    LiquidGlassSegment(value: 'all', label: '全站'),
                  ],
                ),
              ),
              const Spacer(),
              if (data != null)
                Text(
                  '共 ${data.total} 条 · 第 ${data.page}/${data.totalPages} 页',
                  style: TextStyle(fontSize: 12, color: p.text3),
                ),
            ],
          ),
        ),
        Expanded(
          child: _loadingHistory && data == null
              ? const Center(child: CupertinoActivityIndicator())
              : _historyError != null && data == null
              ? Padding(
                  padding: const EdgeInsets.all(20),
                  child: Center(child: _ErrorBanner(message: _historyError!)),
                )
              : (data == null || data.items.isEmpty)
              ? Center(
                  child: Text(
                    '暂无下载记录',
                    style: TextStyle(color: p.text3, fontSize: 14),
                  ),
                )
              : RefreshIndicator(
                  color: _biliPink,
                  onRefresh: () => _loadFullHistory(),
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                    itemCount: data.items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, idx) {
                      final entry = data.items[idx];
                      return _BiliHistoryTile(
                        entry: entry,
                        now: _now,
                        showDownloader: _historyScope == 'all',
                        isPreviewing: _previewingJobId == entry.job.jobId,
                        isDownloading: _downloadingJobId == entry.job.jobId,
                        downloadProgress: _downloadingJobId == entry.job.jobId
                            ? _downloadProgress
                            : null,
                        onInspectActive: entry.job.isActive
                            ? () {
                                _watchJob(entry.job);
                                setState(() => _tab = _BiliTab.download);
                              }
                            : null,
                        onPreview: entry.job.url != null
                            ? () => _previewVideo(entry.job)
                            : null,
                        onDownload: entry.job.url != null
                            ? () => _downloadAndSaveVideo(entry.job)
                            : null,
                        onCopyUrl: entry.job.url != null
                            ? () => _copyDirectLink(entry.job.url!)
                            : null,
                      );
                    },
                  ),
                ),
        ),
        if (data != null && data.totalPages > 1)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                OutlinedButton(
                  onPressed: !_loadingHistory && data.page > 1
                      ? () => _loadFullHistory(page: data.page - 1)
                      : null,
                  child: const Text('上一页'),
                ),
                const SizedBox(width: 14),
                Text(
                  '${data.page} / ${data.totalPages}',
                  style: JinhuanTheme.tabular(
                    TextStyle(fontWeight: FontWeight.w700, color: p.text),
                  ),
                ),
                const SizedBox(width: 14),
                OutlinedButton(
                  onPressed: !_loadingHistory && data.page < data.totalPages
                      ? () => _loadFullHistory(page: data.page + 1)
                      : null,
                  child: const Text('下一页'),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _BiliHistoryTile extends StatelessWidget {
  const _BiliHistoryTile({
    required this.entry,
    required this.now,
    required this.showDownloader,
    this.isPreviewing = false,
    this.isDownloading = false,
    this.downloadProgress,
    this.onInspectActive,
    this.onPreview,
    this.onDownload,
    this.onCopyUrl,
  });

  final BiliHistoryEntry entry;
  final DateTime now;
  final bool showDownloader;
  final bool isPreviewing;
  final bool isDownloading;
  final double? downloadProgress;
  final VoidCallback? onInspectActive;
  final VoidCallback? onPreview;
  final VoidCallback? onDownload;
  final VoidCallback? onCopyUrl;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final job = entry.job;
    final expired = job.isExpiredAt(now);
    final canAct = job.isCompleted && job.url != null && !expired;

    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 98,
                height: 58,
                child: _BiliCoverThumb(
                  url: BiliMediaItem(
                    type: job.mediaType,
                    id: job.mediaId,
                    title: job.title,
                    thumbnail: job.thumbnail,
                  ).formattedThumbnail,
                  fallbackUrl: normalizeBiliImageUrl(job.thumbnail),
                  duration: job.duration,
                  enableViewer: true,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 5,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          '${job.mediaType.toUpperCase()} · ${job.mediaId}',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: p.text3,
                          ),
                        ),
                        if (entry.reusedCache)
                          _SmallTag(label: '缓存复用', color: p.primary),
                        if (job.isWebGateHost)
                          _SmallTag(label: '网页验证节点', color: p.warn),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      job.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        height: 1.3,
                        color: p.text,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (isDownloading && downloadProgress != null) ...[
            const SizedBox(height: 9),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: downloadProgress!.clamp(0.0, 1.0),
                minHeight: 5,
                backgroundColor: p.surface2,
                color: _biliPink,
              ),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              if (showDownloader) ...[
                JinhuanAvatar(
                  name: entry.downloaderName,
                  imageUrl: entry.downloaderImage,
                  size: 18,
                ),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    entry.downloaderName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11.5, color: p.text2),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              if (job.expiresAt != null && !expired)
                Text(
                  '剩余 ${_formatRemaining(job.expiresAt!, now)}',
                  style: TextStyle(fontSize: 11.5, color: p.text3),
                )
              else if (expired)
                Text(
                  '链接已过期',
                  style: TextStyle(fontSize: 11.5, color: p.text3),
                )
              else
                Text(
                  job.statusLabel,
                  style: TextStyle(fontSize: 11.5, color: p.text2),
                ),
              const Spacer(),
              if (job.isActive && onInspectActive != null)
                TextButton(
                  onPressed: onInspectActive,
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  child: const Text('查看进度'),
                )
              else if (canAct) ...[
                InkWell(
                  onTap: onCopyUrl,
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: Icon(LucideIcons.copy, size: 15, color: p.text3),
                  ),
                ),
                const SizedBox(width: 4),
                if (!job.isWebGateHost) ...[
                  FilledButton.tonalIcon(
                    onPressed: isPreviewing ? null : onPreview,
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      backgroundColor: _biliBlue.withValues(alpha: 0.13),
                      foregroundColor: _biliBlue,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    icon: isPreviewing
                        ? const SizedBox(
                            width: 12,
                            height: 12,
                            child: CircularProgressIndicator(
                              strokeWidth: 1.8,
                              color: _biliBlue,
                            ),
                          )
                        : const Icon(LucideIcons.play, size: 13),
                    label: const Text(
                      '预览',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                FilledButton.tonalIcon(
                  onPressed: onDownload,
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    backgroundColor: _biliPink.withValues(alpha: 0.15),
                    foregroundColor: _biliPink,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  icon: isDownloading
                      ? const SizedBox(
                          width: 12,
                          height: 12,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.8,
                            color: _biliPink,
                          ),
                        )
                      : Icon(
                          job.isWebGateHost
                              ? LucideIcons.externalLink
                              : LucideIcons.download,
                          size: 13,
                        ),
                  label: Text(
                    job.isWebGateHost
                        ? '浏览器下载'
                        : (isDownloading &&
                                  downloadProgress != null &&
                                  downloadProgress! > 0
                              ? '${(downloadProgress! * 100).round()}%'
                              : '下载'),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _BiliCoverThumb extends StatelessWidget {
  const _BiliCoverThumb({
    required this.url,
    required this.fallbackUrl,
    this.duration,
    this.borderRadius,
    this.enableViewer = false,
  });

  final String url;
  final String fallbackUrl;
  final int? duration;
  final BorderRadius? borderRadius;
  final bool enableViewer;

  static const _biliHeaders = {'Referer': 'https://www.bilibili.com/'};

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final cleanPrimary = normalizeBiliImageUrl(url);
    final cleanFallback = normalizeBiliImageUrl(fallbackUrl);
    final viewerUrl = cleanFallback.isNotEmpty ? cleanFallback : cleanPrimary;

    Widget placeholder() => Center(
      child: Icon(
        LucideIcons.film,
        size: 20,
        color: _biliPink.withValues(alpha: 0.72),
      ),
    );

    final content = ClipRRect(
      borderRadius: borderRadius ?? BorderRadius.circular(10),
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: p.surface2),
          if (cleanPrimary.isNotEmpty)
            Image(
              image: jinhuanCachedProvider(
                cleanPrimary,
                headers: _biliHeaders,
              ),
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) =>
                  cleanFallback.isNotEmpty && cleanFallback != cleanPrimary
                  ? Image(
                      image: jinhuanCachedProvider(
                        cleanFallback,
                        headers: _biliHeaders,
                      ),
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => placeholder(),
                    )
                  : placeholder(),
            )
          else
            placeholder(),
          if (duration != null && duration! > 0)
            Positioned(
              right: 6,
              bottom: 5,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.68),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  _formatDuration(duration!),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
        ],
      ),
    );

    if (!enableViewer || viewerUrl.isEmpty) {
      return content;
    }

    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        showJinhuanImageViewer(
          context,
          images: [
            MemeMediaItem(
              url: viewerUrl,
              thumbnail: cleanPrimary.isNotEmpty ? cleanPrimary : viewerUrl,
              original: viewerUrl,
            ),
          ],
        );
      },
      child: content,
    );
  }
}

class _SmallTag extends StatelessWidget {
  const _SmallTag({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: p.errSoft,
        borderRadius: BorderRadius.circular(11),
      ),
      child: Row(
        children: [
          Icon(LucideIcons.circleAlert, size: 15, color: p.err),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: p.err,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String _formatDuration(int seconds) {
  final h = seconds ~/ 3600;
  final m = (seconds % 3600) ~/ 60;
  final s = (seconds % 60).toString().padLeft(2, '0');
  if (h > 0) {
    return '$h:${m.toString().padLeft(2, '0')}:$s';
  }
  return '$m:$s';
}

String _formatBytes(int bytes) {
  if (bytes >= 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

String _formatBytePair(int? processed, int? total) {
  if (processed == null && total == null) return '准备数据流…';
  if (processed != null && total != null && total > 0) {
    return '${_formatBytes(processed)} / ${_formatBytes(total)}';
  }
  if (processed != null) return '已处理 ${_formatBytes(processed)}';
  return '总大小 ${_formatBytes(total!)}';
}

String _formatRemaining(DateTime expiresAt, DateTime now) {
  final diff = expiresAt.difference(now);
  if (diff.isNegative) return '已过期';
  if (diff.inDays > 0) {
    return '${diff.inDays}天 ${diff.inHours % 24}小时';
  }
  if (diff.inHours > 0) {
    return '${diff.inHours}小时 ${diff.inMinutes % 60}分';
  }
  return '${diff.inMinutes.clamp(1, 59)}分钟';
}
