import 'dart:ui';

import 'package:flutter/foundation.dart'
    show TargetPlatform, ValueListenable, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/jinhuan_theme.dart';

bool get isNativeIosGlassSupported =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

/// Tracks how many pushed pages / dialogs / sheets / image viewers are active
/// above the base shell on the root [Navigator] so background `UiKitView`s
/// never bleed through or clip Flutter overlays (`z-index` collision).
class JinhuanRootRouteTracker extends NavigatorObserver {
  final ValueNotifier<int> _overlayDepth = ValueNotifier<int>(0);
  final Set<Route<dynamic>> _routes = <Route<dynamic>>{};
  Route<dynamic>? _baseRoute;

  ValueListenable<int> get depthListenable => _overlayDepth;
  bool get hasOverlay => _overlayDepth.value > 0;

  void _sync() {
    final overlay = _routes.any(
      (route) =>
          route != _baseRoute &&
          (route is PopupRoute ||
              route.settings.name != _baseRoute?.settings.name),
    )
        ? 1
        : 0;
    if (_overlayDepth.value != overlay) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _overlayDepth.value = overlay;
      });
    }
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.add(route);
    _baseRoute ??= route;
    _sync();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.remove(route);
    if (route == _baseRoute) {
      _baseRoute = _routes.isEmpty ? null : _routes.first;
    }
    _sync();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.remove(route);
    if (route == _baseRoute) {
      _baseRoute = _routes.isEmpty ? null : _routes.first;
    }
    _sync();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (oldRoute != null) _routes.remove(oldRoute);
    if (newRoute != null) _routes.add(newRoute);
    if (oldRoute == _baseRoute) _baseRoute = newRoute;
    _baseRoute ??= newRoute;
    _sync();
  }
}

final jinhuanRootRouteObserver = JinhuanRootRouteTracker();

/// Data descriptor for one item inside [NativeIosLiquidTabBar].
@immutable
class NativeLiquidTabItem {
  const NativeLiquidTabItem({
    required this.label,
    required this.sfSymbol,
    required this.selectedSfSymbol,
    required this.fallbackIcon,
    this.badgeCount = 0,
  });

  final String label;
  final String sfSymbol;
  final String selectedSfSymbol;
  final IconData fallbackIcon;
  final int badgeCount;
}

/// Native iOS 26 Liquid Glass `UITabBar` PlatformView on iOS, with a clean
/// minimalist translucent pill fallback on Android/Web/macOS.
class NativeIosLiquidTabBar extends StatefulWidget {
  const NativeIosLiquidTabBar({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
  });

  final List<NativeLiquidTabItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  State<NativeIosLiquidTabBar> createState() => _NativeIosLiquidTabBarState();
}

class _NativeIosLiquidTabBarState extends State<NativeIosLiquidTabBar> {
  MethodChannel? _channel;
  int? _lastSyncedIndex;
  bool? _lastSyncedDark;
  String? _lastSyncedBadges;
  int? _lastSyncedTintArgb;
  String? _lastSyncedItems;
  double? _nativeHeight;

  void _updateHeight(MethodChannel channel, Object? height) {
    if (!mounted ||
        channel != _channel ||
        height is! num ||
        !height.isFinite ||
        height <= 0 ||
        height == _nativeHeight) {
      return;
    }
    setState(() => _nativeHeight = height.toDouble());
  }

  void _onOverlayDepthChanged() {
    if (jinhuanRootRouteObserver.hasOverlay) {
      _channel?.setMethodCallHandler(null);
      _channel = null;
    }
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    if (isNativeIosGlassSupported) {
      jinhuanRootRouteObserver.depthListenable.addListener(
        _onOverlayDepthChanged,
      );
    }
  }

  String _itemsSignature(List<NativeLiquidTabItem> items) => items
      .map(
        (e) =>
            '${e.label}:${e.sfSymbol}:${e.selectedSfSymbol}:${e.badgeCount}',
      )
      .join('|');

  String _badgesSignature(List<NativeLiquidTabItem> items) =>
      items.map((e) => '${e.label}:${e.badgeCount}').join('|');

  Map<String, dynamic> _buildParams(BuildContext context) {
    final p = context.jinhuan;
    return <String, dynamic>{
      'isDark': p.isDark,
      'tintArgb': p.primary.toARGB32(),
      'selectedIndex': widget.selectedIndex,
      'items': widget.items
          .map(
            (e) => <String, dynamic>{
              'title': e.label,
              'sfSymbol': e.sfSymbol,
              'selectedSfSymbol': e.selectedSfSymbol,
              'badge': e.badgeCount > 0
                  ? (e.badgeCount > 99 ? '99+' : '${e.badgeCount}')
                  : '',
            },
          )
          .toList(growable: false),
    };
  }

  void _syncNativeIfChanged() {
    if (!mounted || _channel == null) return;
    final isDark = context.jinhuan.isDark;
    final badges = _badgesSignature(widget.items);
    final tintArgb = context.jinhuan.primary.toARGB32();
    final items = _itemsSignature(widget.items);
    if (_lastSyncedIndex == widget.selectedIndex &&
        _lastSyncedDark == isDark &&
        _lastSyncedBadges == badges &&
        _lastSyncedTintArgb == tintArgb &&
        _lastSyncedItems == items) {
      return;
    }
    _lastSyncedIndex = widget.selectedIndex;
    _lastSyncedDark = isDark;
    _lastSyncedBadges = badges;
    _lastSyncedTintArgb = tintArgb;
    _lastSyncedItems = items;
    _channel!.invokeMethod<void>('update', _buildParams(context));
  }

  @override
  void didUpdateWidget(covariant NativeIosLiquidTabBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (isNativeIosGlassSupported) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _syncNativeIfChanged(),
      );
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (isNativeIosGlassSupported) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _syncNativeIfChanged(),
      );
    }
  }

  @override
  void dispose() {
    jinhuanRootRouteObserver.depthListenable.removeListener(
      _onOverlayDepthChanged,
    );
    _channel?.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    final nativeHeight = _nativeHeight ?? 62 + bottomInset;
    if (isNativeIosGlassSupported && !jinhuanRootRouteObserver.hasOverlay) {
      return SizedBox(
        height: nativeHeight,
        width: double.infinity,
        child: UiKitView(
          viewType: 'jinhuan/native_tab_bar',
          creationParams: _buildParams(context),
          creationParamsCodec: const StandardMessageCodec(),
          onPlatformViewCreated: (int viewId) async {
            if (!mounted || jinhuanRootRouteObserver.hasOverlay) return;
            final channel = MethodChannel('jinhuan/native_tab_bar_$viewId');
            _channel = channel;
            _lastSyncedIndex = widget.selectedIndex;
            _lastSyncedDark = context.jinhuan.isDark;
            _lastSyncedBadges = _badgesSignature(widget.items);
            _lastSyncedTintArgb = context.jinhuan.primary.toARGB32();
            _lastSyncedItems = _itemsSignature(widget.items);
            channel.setMethodCallHandler((call) async {
              if (call.method == 'heightChanged') {
                _updateHeight(channel, call.arguments);
              } else if (call.method == 'onTabSelected' &&
                  call.arguments is int) {
                final idx = call.arguments as int;
                _lastSyncedIndex = idx;
                widget.onSelected(idx);
              }
            });
            // The first UIKit layout may precede registration of our handler.
            final height = await channel.invokeMethod<double>('getHeight');
            _updateHeight(channel, height);
          },
        ),
      );
    }

    // Minimalist Apple-inspired floating glass fallback for Android / Web / macOS
    // (and iOS while a root overlay route is presented).
    final bottomMargin = isNativeIosGlassSupported
        ? (nativeHeight - 62).clamp(0.0, nativeHeight)
        : bottomInset + 10.0;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, bottomMargin),
      child: SizedBox(
        height: isNativeIosGlassSupported ? nativeHeight - bottomMargin : 62,
        child: _FallbackLiquidTabBar(
          items: widget.items,
          selectedIndex: widget.selectedIndex,
          onSelected: widget.onSelected,
        ),
      ),
    );
  }
}

class _FallbackLiquidTabBar extends StatelessWidget {
  const _FallbackLiquidTabBar({
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
  });

  final List<NativeLiquidTabItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final dark = context.jinhuan.isDark;
    final highContrast = MediaQuery.highContrastOf(context);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final radius = BorderRadius.circular(999);
    final glassFill = dark
        ? const Color(0xFF141917).withValues(alpha: highContrast ? 0.94 : 0.56)
        : Colors.white.withValues(alpha: highContrast ? 0.94 : 0.68);
    final rimColor = Colors.white.withValues(alpha: dark ? 0.22 : 0.85);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? .28 : .10),
            blurRadius: 22,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 26, sigmaY: 26),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: radius,
              color: glassFill,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.white.withValues(alpha: dark ? 0.14 : 0.34),
                  Colors.transparent,
                ],
              ),
              border: Border.all(color: rimColor, width: .8),
            ),
            child: Padding(
              padding: const EdgeInsets.all(5),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  AnimatedAlign(
                    duration: reduceMotion
                        ? Duration.zero
                        : const Duration(milliseconds: 280),
                    curve: Curves.easeOutCubic,
                    alignment: AlignmentDirectional(
                      items.length == 1
                          ? 0
                          : 2 * selectedIndex / (items.length - 1) - 1,
                      0,
                    ),
                    child: FractionallySizedBox(
                      widthFactor: 1 / items.length,
                      heightFactor: 1,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: radius,
                          color: dark
                              ? Colors.white.withValues(alpha: 0.16)
                              : Colors.white.withValues(alpha: 0.78),
                          gradient: dark
                              ? LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Colors.white.withValues(alpha: 0.22),
                                    Colors.white.withValues(alpha: 0.08),
                                  ],
                                )
                              : null,
                          boxShadow: dark
                              ? null
                              : [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.06),
                                    blurRadius: 8,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                          border: Border.all(
                            color: Colors.white.withValues(
                              alpha: dark ? 0.28 : 0.92,
                            ),
                            width: 0.6,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < items.length; i++)
                        Expanded(
                          child: _FallbackTabItem(
                            item: items[i],
                            selected: i == selectedIndex,
                            onTap: () => onSelected(i),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FallbackTabItem extends StatelessWidget {
  const _FallbackTabItem({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final NativeLiquidTabItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final dark = p.isDark;
    final color = selected
        ? (dark ? const Color(0xFF72E3A6) : p.primary)
        : p.text.withValues(alpha: dark ? 0.72 : 0.62);
    return Semantics(
      selected: selected,
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Icon(item.fallbackIcon, size: 23, color: color),
                if (item.badgeCount > 0)
                  Positioned(
                    right: -10,
                    top: -5,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4.5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFF3B30),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        item.badgeCount > 99 ? '99+' : '${item.badgeCount}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                          height: 1.1,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 2),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: color,
                    height: 1.1,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Real native iOS 26 `UIGlassEffect` surface on iOS (`UiKitView`), with a
/// clean borderless Apple frosted glass fallback on Android/Web/macOS.
class LiquidGlassSurface extends StatefulWidget {
  const LiquidGlassSurface({
    super.key,
    required this.child,
    this.borderRadius,
    this.padding,
    this.margin,
    this.blurSigma = 24,
    this.tintColor,
    this.tintOpacity,
    this.elevation = 0.8,
    this.isInteractive = false,
    this.enableBlur = true,
    this.rimWidth = 0.5,
    this.isCapsule = false,
    this.clearStyle = false,
    this.onTap,
    this.onLongPress,
  });

  final Widget child;
  final BorderRadius? borderRadius;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double blurSigma;
  final Color? tintColor;
  final double? tintOpacity;
  final double elevation;
  final bool isInteractive;
  final bool enableBlur;
  final double rimWidth;
  final bool isCapsule;
  final bool clearStyle;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  State<LiquidGlassSurface> createState() => _LiquidGlassSurfaceState();
}

/// Returns true only when this widget is in a stationary root route with no
/// active push/pop transition on top — preventing UIKit `UiKitView` compositing
/// layers from clipping `CupertinoPageRoute` slide animations.
bool _shouldUseNativeSubviewGlass(BuildContext context) {
  if (!isNativeIosGlassSupported) return false;
  if (jinhuanRootRouteObserver.hasOverlay) return false;
  final route = ModalRoute.of(context);
  if (route == null) return true;
  if (route.canPop || !route.isCurrent) return false;
  final anim = route.animation;
  if (anim != null && anim.status != AnimationStatus.completed) return false;
  final sec = route.secondaryAnimation;
  if (sec != null && sec.status != AnimationStatus.dismissed) return false;
  return true;
}

class _LiquidGlassSurfaceState extends State<LiquidGlassSurface> {
  bool _pressed = false;
  Animation<double>? _routeAnim;
  Animation<double>? _secAnim;

  bool get _tappable => widget.onTap != null || widget.onLongPress != null;

  void _onRouteAnimStatus(AnimationStatus _) {
    if (mounted) setState(() {});
  }

  void _onOverlayDepthChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    if (isNativeIosGlassSupported && widget.enableBlur) {
      jinhuanRootRouteObserver.depthListenable.addListener(
        _onOverlayDepthChanged,
      );
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!isNativeIosGlassSupported || !widget.enableBlur) return;
    final route = ModalRoute.of(context);
    if (_routeAnim != route?.animation) {
      _routeAnim?.removeStatusListener(_onRouteAnimStatus);
      _routeAnim = route?.animation?..addStatusListener(_onRouteAnimStatus);
    }
    if (_secAnim != route?.secondaryAnimation) {
      _secAnim?.removeStatusListener(_onRouteAnimStatus);
      _secAnim =
          route?.secondaryAnimation?..addStatusListener(_onRouteAnimStatus);
    }
  }

  @override
  void dispose() {
    jinhuanRootRouteObserver.depthListenable.removeListener(
      _onOverlayDepthChanged,
    );
    _routeAnim?.removeStatusListener(_onRouteAnimStatus);
    _secAnim?.removeStatusListener(_onRouteAnimStatus);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final radius = widget.isCapsule
        ? BorderRadius.circular(999)
        : (widget.borderRadius ?? BorderRadius.circular(20));
    final content = widget.padding != null
        ? Padding(padding: widget.padding!, child: widget.child)
        : widget.child;

    final useNative =
        widget.enableBlur && _shouldUseNativeSubviewGlass(context);

    Widget surface;
    if (useNative) {
      final corner = widget.isCapsule ? 999.0 : radius.topLeft.x;
      final effectiveTint = widget.tintColor?.withValues(
        alpha: widget.tintOpacity ?? 0.22,
      );
      surface = ClipRRect(
        borderRadius: radius,
        child: Stack(
          fit: StackFit.passthrough,
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: UiKitView(
                  key: ValueKey<String>(
                    'ng_${p.isDark}_${widget.isCapsule}_${corner.toStringAsFixed(0)}_${effectiveTint?.toARGB32() ?? 0}_${widget.clearStyle}',
                  ),
                  viewType: 'jinhuan/native_glass',
                  creationParams: <String, dynamic>{
                    'isCapsule': widget.isCapsule,
                    'cornerRadius': corner,
                    'clear': widget.clearStyle,
                    'interactive': widget.isInteractive || _tappable,
                    'isDark': p.isDark,
                    if (effectiveTint != null)
                      'tintArgb': effectiveTint.toARGB32(),
                  },
                  creationParamsCodec: const StandardMessageCodec(),
                ),
              ),
            ),
            content,
          ],
        ),
      );
    } else {
      final baseFill = widget.tintColor != null
          ? widget.tintColor!.withValues(
              alpha: widget.tintOpacity ?? (p.isDark ? 0.72 : 0.78),
            )
          : (p.isDark
                ? const Color(0xCC1C1C1E)
                : const Color(0xD9FFFFFF));

      Widget inner = DecoratedBox(
        decoration: BoxDecoration(
          color: baseFill,
          borderRadius: radius,
          border: Border.all(
            color: p.isDark
                ? Colors.white.withValues(alpha: 0.12)
                : Colors.black.withValues(alpha: 0.06),
            width: 0.5,
          ),
        ),
        child: content,
      );

      if (widget.enableBlur && widget.blurSigma > 0) {
        inner = ClipRRect(
          borderRadius: radius,
          child: BackdropFilter(
            filter: ImageFilter.blur(
              sigmaX: widget.blurSigma,
              sigmaY: widget.blurSigma,
            ),
            child: inner,
          ),
        );
      }

      surface = DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: widget.elevation > 0
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(
                      alpha: (p.isDark ? 0.34 : 0.08) *
                          widget.elevation.clamp(0.0, 1.5),
                    ),
                    blurRadius: 20 * widget.elevation.clamp(0.5, 1.5),
                    offset: const Offset(0, 6),
                  ),
                ]
              : null,
        ),
        child: inner,
      );
    }

    if (widget.isInteractive || _tappable) {
      surface = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        child: AnimatedScale(
          scale: _pressed ? 0.96 : 1.0,
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOutCubic,
          child: surface,
        ),
      );
    }

    if (widget.margin != null) {
      surface = Padding(padding: widget.margin!, child: surface);
    }
    return surface;
  }
}

/// Pill-shaped Liquid Glass capsule (real iOS 26 `UIGlassEffect` on iOS).
class LiquidGlassCapsule extends StatelessWidget {
  const LiquidGlassCapsule({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
    this.margin,
    this.blurSigma = 24,
    this.tintColor,
    this.tintOpacity,
    this.elevation = 0.8,
    this.isInteractive = false,
    this.enableBlur = true,
    this.onTap,
    this.onLongPress,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double blurSigma;
  final Color? tintColor;
  final double? tintOpacity;
  final double elevation;
  final bool isInteractive;
  final bool enableBlur;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    return LiquidGlassSurface(
      isCapsule: true,
      padding: padding,
      margin: margin,
      blurSigma: blurSigma,
      tintColor: tintColor,
      tintOpacity: tintOpacity,
      elevation: elevation,
      isInteractive: isInteractive,
      enableBlur: enableBlur,
      onTap: onTap,
      onLongPress: onLongPress,
      child: child,
    );
  }
}

/// Circular floating Liquid Glass icon button (real iOS 26 `UIGlassEffect` on iOS).
class LiquidGlassIconButton extends StatelessWidget {
  const LiquidGlassIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.size = 40,
    this.iconSize = 19,
    this.iconColor,
    this.tintColor,
    this.tooltip,
    this.badgeCount = 0,
    this.showDot = false,
    this.blurSigma = 22,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final double size;
  final double iconSize;
  final Color? iconColor;
  final Color? tintColor;
  final String? tooltip;
  final int badgeCount;
  final bool showDot;
  final double blurSigma;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final fg = iconColor ?? p.text;

    Widget button = SizedBox(
      width: size,
      height: size,
      child: LiquidGlassCapsule(
        padding: EdgeInsets.zero,
        blurSigma: blurSigma,
        enableBlur: isNativeIosGlassSupported,
        tintColor: tintColor,
        elevation: 0.7,
        isInteractive: onPressed != null,
        onTap: onPressed,
        child: Center(child: Icon(icon, size: iconSize, color: fg)),
      ),
    );

    if (badgeCount > 0 || showDot) {
      button = Stack(
        clipBehavior: Clip.none,
        children: [
          button,
          Positioned(
            right: -2,
            top: -2,
            child: badgeCount > 0
                ? Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1.5,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFF3B30),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      badgeCount > 99 ? '99+' : '$badgeCount',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        height: 1.05,
                      ),
                    ),
                  )
                : Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: Color(0xFFFF3B30),
                      shape: BoxShape.circle,
                    ),
                  ),
          ),
        ],
      );
    }

    if (tooltip != null && tooltip!.isNotEmpty) {
      button = Tooltip(message: tooltip!, child: button);
    }
    return button;
  }
}

/// Floating Liquid Glass pill CTA button.
class LiquidGlassFab extends StatelessWidget {
  const LiquidGlassFab({
    super.key,
    required this.onPressed,
    required this.icon,
    this.label,
    this.tintColor,
    this.foregroundColor,
    this.tooltip,
    this.blurSigma = 24,
  });

  final VoidCallback? onPressed;
  final IconData icon;
  final String? label;
  final Color? tintColor;
  final Color? foregroundColor;
  final String? tooltip;
  final double blurSigma;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final tint = tintColor ?? p.primary;
    final fg = foregroundColor ?? Colors.white;
    final hasLabel = label != null && label!.trim().isNotEmpty;

    Widget fab = LiquidGlassCapsule(
      padding: hasLabel
          ? const EdgeInsets.symmetric(horizontal: 18, vertical: 13)
          : const EdgeInsets.all(15),
      blurSigma: blurSigma,
      tintColor: tint,
      tintOpacity: isNativeIosGlassSupported ? 0.72 : 0.90,
      elevation: 1.1,
      isInteractive: onPressed != null,
      onTap: onPressed,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 19, color: fg),
          if (hasLabel) ...[
            const SizedBox(width: 7),
            Text(
              label!,
              style: TextStyle(
                color: fg,
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.1,
              ),
            ),
          ],
        ],
      ),
    );

    if (tooltip != null && tooltip!.isNotEmpty) {
      fab = Tooltip(message: tooltip!, child: fab);
    }
    return fab;
  }
}

/// Segment descriptor for [LiquidGlassSegmentedControl].
@immutable
class LiquidGlassSegment<T> {
  const LiquidGlassSegment({
    required this.value,
    required this.label,
    this.icon,
    this.badgeCount = 0,
  });

  final T value;
  final String label;
  final IconData? icon;
  final int badgeCount;
}

/// Native iOS 26 `UISegmentedControl` on iOS, and a clean Apple-style sliding
/// segmented pill on Android / Web / macOS.
class LiquidGlassSegmentedControl<T> extends StatefulWidget {
  const LiquidGlassSegmentedControl({
    super.key,
    required this.segments,
    required this.selected,
    required this.onChanged,
    this.height = 36,
    this.blurSigma = 22,
    this.tintColor,
    this.compact = false,
    this.enableBlur = true,
  }) : assert(segments.length >= 2);

  final List<LiquidGlassSegment<T>> segments;
  final T selected;
  final ValueChanged<T> onChanged;
  final double height;
  final double blurSigma;
  final Color? tintColor;
  final bool compact;
  final bool enableBlur;

  @override
  State<LiquidGlassSegmentedControl<T>> createState() =>
      _LiquidGlassSegmentedControlState<T>();
}

class _LiquidGlassSegmentedControlState<T>
    extends State<LiquidGlassSegmentedControl<T>> {
  MethodChannel? _channel;
  Animation<double>? _routeAnim;
  Animation<double>? _secAnim;

  void _onRouteAnimStatus(AnimationStatus _) {
    if (mounted) setState(() {});
  }

  void _onOverlayDepthChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    if (isNativeIosGlassSupported && !widget.compact) {
      jinhuanRootRouteObserver.depthListenable.addListener(
        _onOverlayDepthChanged,
      );
    }
  }

  int get _selectedIndex {
    final idx = widget.segments.indexWhere((s) => s.value == widget.selected);
    return idx < 0 ? 0 : idx;
  }

  List<String> get _nativeLabels => widget.segments
      .map(
        (s) => s.badgeCount > 0
            ? '${s.label} (${s.badgeCount > 99 ? '99+' : s.badgeCount})'
            : s.label,
      )
      .toList(growable: false);

  Map<String, dynamic> _buildNativeParams(BuildContext context) {
    final p = context.jinhuan;
    return <String, dynamic>{
      'isDark': p.isDark,
      'labels': _nativeLabels,
      'selectedIndex': _selectedIndex,
    };
  }

  void _syncNative() {
    if (!mounted || _channel == null) return;
    _channel!.invokeMethod<void>('update', _buildNativeParams(context));
  }

  @override
  void didUpdateWidget(covariant LiquidGlassSegmentedControl<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_shouldUseNativeSubviewGlass(context) && !widget.compact) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _syncNative());
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (isNativeIosGlassSupported && !widget.compact) {
      final route = ModalRoute.of(context);
      if (_routeAnim != route?.animation) {
        _routeAnim?.removeStatusListener(_onRouteAnimStatus);
        _routeAnim = route?.animation?..addStatusListener(_onRouteAnimStatus);
      }
      if (_secAnim != route?.secondaryAnimation) {
        _secAnim?.removeStatusListener(_onRouteAnimStatus);
        _secAnim =
            route?.secondaryAnimation?..addStatusListener(_onRouteAnimStatus);
      }
      if (_shouldUseNativeSubviewGlass(context)) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _syncNative());
      }
    }
  }

  @override
  void dispose() {
    jinhuanRootRouteObserver.depthListenable.removeListener(
      _onOverlayDepthChanged,
    );
    _routeAnim?.removeStatusListener(_onRouteAnimStatus);
    _secAnim?.removeStatusListener(_onRouteAnimStatus);
    _channel?.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_shouldUseNativeSubviewGlass(context) && !widget.compact) {
      return SizedBox(
        height: widget.height.clamp(34.0, 44.0),
        width: double.infinity,
        child: UiKitView(
          viewType: 'jinhuan/native_segmented',
          creationParams: _buildNativeParams(context),
          creationParamsCodec: const StandardMessageCodec(),
          onPlatformViewCreated: (int viewId) {
            final channel = MethodChannel('jinhuan/native_segmented_$viewId');
            _channel = channel;
            channel.setMethodCallHandler((call) async {
              if (call.method == 'onChanged' && call.arguments is int) {
                final idx = call.arguments as int;
                if (idx >= 0 && idx < widget.segments.length) {
                  widget.onChanged(widget.segments[idx].value);
                }
              }
            });
          },
        ),
      );
    }

    final p = context.jinhuan;
    final activeIdx = _selectedIndex;
    final trackColor = p.isDark
        ? Colors.white.withValues(alpha: 0.10)
        : Colors.black.withValues(alpha: 0.06);
    final thumbColor = p.isDark ? const Color(0xFF3A3A3C) : Colors.white;

    return Container(
      height: widget.height,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: trackColor,
        borderRadius: BorderRadius.circular(999),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final count = widget.segments.length;
          final segWidth = constraints.maxWidth / count;
          return Stack(
            children: [
              AnimatedPositioned(
                duration: const Duration(milliseconds: 240),
                curve: Curves.easeOutCubic,
                left: activeIdx * segWidth,
                top: 0,
                bottom: 0,
                width: segWidth,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: thumbColor,
                    borderRadius: BorderRadius.circular(999),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(
                          alpha: p.isDark ? 0.30 : 0.08,
                        ),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                ),
              ),
              Row(
                children: [
                  for (var i = 0; i < count; i++)
                    Expanded(
                      child: _SegmentLabel(
                        segment: widget.segments[i],
                        selected: i == activeIdx,
                        compact: widget.compact,
                        onTap: () => widget.onChanged(widget.segments[i].value),
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _SegmentLabel<T> extends StatelessWidget {
  const _SegmentLabel({
    required this.segment,
    required this.selected,
    required this.compact,
    required this.onTap,
  });

  final LiquidGlassSegment<T> segment;
  final bool selected;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.jinhuan;
    final color = selected ? p.text : p.text2;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Center(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (segment.icon != null && !compact) ...[
                Icon(segment.icon, size: 14, color: selected ? p.primary : color),
                const SizedBox(width: 4),
              ],
              Flexible(
                child: Text(
                  segment.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: compact ? 12 : 13,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: color,
                  ),
                ),
              ),
              if (segment.badgeCount > 0) ...[
                const SizedBox(width: 4),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFF3B30),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    segment.badgeCount > 99 ? '99+' : '${segment.badgeCount}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      height: 1.05,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
