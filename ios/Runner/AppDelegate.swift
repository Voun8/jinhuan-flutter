import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "JinhuanNativeLiquidGlass")
    if let registrar {
      registrar.register(
        NativeLiquidGlassViewFactory(),
        withId: "jinhuan/native_glass"
      )
      registrar.register(
        NativeLiquidGlassTabBarFactory(messenger: registrar.messenger()),
        withId: "jinhuan/native_tab_bar"
      )
      registrar.register(
        NativeSegmentedControlFactory(messenger: registrar.messenger()),
        withId: "jinhuan/native_segmented"
      )
    }
  }
}

// MARK: - Helpers

private func jinhuanColor(fromArgb argb: Int?) -> UIColor? {
  guard let argb else { return nil }
  let a = CGFloat((argb >> 24) & 0xFF) / 255.0
  let r = CGFloat((argb >> 16) & 0xFF) / 255.0
  let g = CGFloat((argb >> 8) & 0xFF) / 255.0
  let b = CGFloat(argb & 0xFF) / 255.0
  return UIColor(red: r, green: g, blue: b, alpha: a)
}

private func jinhuanInterfaceStyle(from isDark: Bool?) -> UIUserInterfaceStyle {
  guard let isDark else { return .unspecified }
  return isDark ? .dark : .light
}

// MARK: - 1. Native iOS 26 UIGlassEffect Surface

private final class NativeLiquidGlassViewFactory: NSObject, FlutterPlatformViewFactory {
  func create(
    withFrame frame: CGRect,
    viewIdentifier viewId: Int64,
    arguments args: Any?
  ) -> FlutterPlatformView {
    return NativeLiquidGlassPlatformView(
      frame: frame,
      args: args as? [String: Any] ?? [:]
    )
  }

  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    return FlutterStandardMessageCodec.sharedInstance()
  }
}

private final class CapsuleGlassContainerView: UIView {
  let effectView: UIVisualEffectView
  let isCapsule: Bool
  let cornerRadius: CGFloat

  init(frame: CGRect, effect: UIVisualEffect, isCapsule: Bool, cornerRadius: CGFloat) {
    self.effectView = UIVisualEffectView(effect: effect)
    self.isCapsule = isCapsule
    self.cornerRadius = cornerRadius
    super.init(frame: frame)
    backgroundColor = .clear
    isOpaque = false
    isUserInteractionEnabled = false

    effectView.frame = bounds
    effectView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    effectView.clipsToBounds = true
    effectView.layer.cornerCurve = .continuous
    effectView.isUserInteractionEnabled = false
    addSubview(effectView)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    effectView.frame = bounds
    if isCapsule {
      effectView.layer.cornerRadius = min(bounds.width, bounds.height) * 0.5
    } else {
      effectView.layer.cornerRadius = cornerRadius
    }
  }
}

private final class NativeLiquidGlassPlatformView: NSObject, FlutterPlatformView {
  private let containerView: CapsuleGlassContainerView

  init(frame: CGRect, args: [String: Any]) {
    let isCapsule = (args["isCapsule"] as? Bool) ?? false
    let cornerRadius = CGFloat((args["cornerRadius"] as? Double) ?? 20.0)
    let isClear = (args["clear"] as? Bool) ?? false
    let isInteractive = (args["interactive"] as? Bool) ?? true
    let tintColor = jinhuanColor(fromArgb: args["tintArgb"] as? Int)
    let isDark = args["isDark"] as? Bool

    let visualEffect: UIVisualEffect
    #if compiler(>=6.2)
    if #available(iOS 26.0, *) {
      let glass = UIGlassEffect(style: isClear ? .clear : .regular)
      glass.isInteractive = isInteractive
      if let tintColor {
        glass.tintColor = tintColor
      }
      visualEffect = glass
    } else {
      visualEffect = UIBlurEffect(style: .systemUltraThinMaterial)
    }
    #else
    visualEffect = UIBlurEffect(style: .systemUltraThinMaterial)
    #endif

    self.containerView = CapsuleGlassContainerView(
      frame: frame,
      effect: visualEffect,
      isCapsule: isCapsule,
      cornerRadius: cornerRadius
    )
    self.containerView.overrideUserInterfaceStyle = jinhuanInterfaceStyle(from: isDark)
    super.init()
  }

  func view() -> UIView {
    return containerView
  }
}

// MARK: - 2. Native iOS 26 Liquid Glass UITabBar

private final class NativeLiquidGlassTabBarFactory: NSObject, FlutterPlatformViewFactory {
  private let messenger: FlutterBinaryMessenger

  init(messenger: FlutterBinaryMessenger) {
    self.messenger = messenger
    super.init()
  }

  func create(
    withFrame frame: CGRect,
    viewIdentifier viewId: Int64,
    arguments args: Any?
  ) -> FlutterPlatformView {
    return NativeLiquidGlassTabBarView(
      frame: frame,
      viewId: viewId,
      messenger: messenger,
      args: args as? [String: Any] ?? [:]
    )
  }

  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    return FlutterStandardMessageCodec.sharedInstance()
  }
}

private final class NativeLiquidGlassTabBarView: NSObject, FlutterPlatformView, UITabBarDelegate {
  private let container: UIView
  private let tabBar: UITabBar
  private let channel: FlutterMethodChannel

  init(
    frame: CGRect,
    viewId: Int64,
    messenger: FlutterBinaryMessenger,
    args: [String: Any]
  ) {
    self.container = UIView(frame: frame)
    self.container.backgroundColor = .clear
    self.container.isOpaque = false

    self.tabBar = UITabBar(frame: frame)
    self.channel = FlutterMethodChannel(
      name: "jinhuan/native_tab_bar_\(viewId)",
      binaryMessenger: messenger
    )
    super.init()

    self.tabBar.delegate = self
    self.tabBar.translatesAutoresizingMaskIntoConstraints = false
    self.container.addSubview(self.tabBar)

    NSLayoutConstraint.activate([
      self.tabBar.leadingAnchor.constraint(equalTo: self.container.leadingAnchor),
      self.tabBar.trailingAnchor.constraint(equalTo: self.container.trailingAnchor),
      self.tabBar.bottomAnchor.constraint(equalTo: self.container.bottomAnchor),
    ])

    applyConfig(args)

    self.channel.setMethodCallHandler { [weak self] call, result in
      guard let self else {
        result(nil)
        return
      }
      if call.method == "update", let updateArgs = call.arguments as? [String: Any] {
        self.applyConfig(updateArgs)
        result(nil)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private var didSetupItems = false
  private var lastTitles: [String] = []

  private func applyConfig(_ args: [String: Any]) {
    let isDark = args["isDark"] as? Bool
    let targetStyle = jinhuanInterfaceStyle(from: isDark)
    if container.overrideUserInterfaceStyle != targetStyle {
      container.overrideUserInterfaceStyle = targetStyle
    }

    if let tintColor = jinhuanColor(fromArgb: args["tintArgb"] as? Int),
       tabBar.tintColor != tintColor {
      tabBar.tintColor = tintColor
    }

    if let rawItems = args["items"] as? [[String: Any]] {
      let titles = rawItems.map { ($0["title"] as? String) ?? "" }
      if !didSetupItems || titles != lastTitles {
        let items: [UITabBarItem] = rawItems.enumerated().map { index, itemDict in
          let title = (itemDict["title"] as? String) ?? ""
          let sfSymbol = (itemDict["sfSymbol"] as? String) ?? "circle"
          let selectedSymbol = (itemDict["selectedSfSymbol"] as? String) ?? sfSymbol
          let badge = itemDict["badge"] as? String

          let config = UIImage.SymbolConfiguration(weight: .medium)
          let image = UIImage(systemName: sfSymbol, withConfiguration: config)
          let selectedImage = UIImage(systemName: selectedSymbol, withConfiguration: config)
          let item = UITabBarItem(title: title, image: image, selectedImage: selectedImage)
          item.tag = index
          item.badgeValue = (badge?.isEmpty == false) ? badge : nil
          return item
        }
        tabBar.setItems(items, animated: false)
        didSetupItems = true
        lastTitles = titles
      } else if let existingItems = tabBar.items {
        // Update badges in-place without recreating items so Apple's 120fps
        // Liquid Glass selection animation is never interrupted.
        for (index, itemDict) in rawItems.enumerated() where index < existingItems.count {
          let rawBadge = itemDict["badge"] as? String
          let nextBadge = (rawBadge?.isEmpty == false) ? rawBadge : nil
          if existingItems[index].badgeValue != nextBadge {
            existingItems[index].badgeValue = nextBadge
          }
        }
      }
    }

    if let selectedIndex = args["selectedIndex"] as? Int,
       let items = tabBar.items,
       selectedIndex >= 0,
       selectedIndex < items.count,
       tabBar.selectedItem?.tag != selectedIndex {
      tabBar.selectedItem = items[selectedIndex]
    }
  }

  func tabBar(_ tabBar: UITabBar, didSelect item: UITabBarItem) {
    channel.invokeMethod("onTabSelected", arguments: item.tag)
  }

  func view() -> UIView {
    return container
  }
}

// MARK: - 3. Native iOS 26 Liquid Glass UISegmentedControl

private final class NativeSegmentedControlFactory: NSObject, FlutterPlatformViewFactory {
  private let messenger: FlutterBinaryMessenger

  init(messenger: FlutterBinaryMessenger) {
    self.messenger = messenger
    super.init()
  }

  func create(
    withFrame frame: CGRect,
    viewIdentifier viewId: Int64,
    arguments args: Any?
  ) -> FlutterPlatformView {
    return NativeSegmentedControlPlatformView(
      frame: frame,
      viewId: viewId,
      messenger: messenger,
      args: args as? [String: Any] ?? [:]
    )
  }

  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    return FlutterStandardMessageCodec.sharedInstance()
  }
}

private final class NativeSegmentedControlPlatformView: NSObject, FlutterPlatformView {
  private let container: UIView
  private let segmented: UISegmentedControl
  private let channel: FlutterMethodChannel

  init(
    frame: CGRect,
    viewId: Int64,
    messenger: FlutterBinaryMessenger,
    args: [String: Any]
  ) {
    self.container = UIView(frame: frame)
    self.container.backgroundColor = .clear
    self.container.isOpaque = false

    let labels = (args["labels"] as? [String]) ?? []
    self.segmented = UISegmentedControl(items: labels)
    self.channel = FlutterMethodChannel(
      name: "jinhuan/native_segmented_\(viewId)",
      binaryMessenger: messenger
    )
    super.init()

    self.segmented.translatesAutoresizingMaskIntoConstraints = false
    self.container.addSubview(self.segmented)
    NSLayoutConstraint.activate([
      self.segmented.leadingAnchor.constraint(equalTo: self.container.leadingAnchor),
      self.segmented.trailingAnchor.constraint(equalTo: self.container.trailingAnchor),
      self.segmented.topAnchor.constraint(equalTo: self.container.topAnchor),
      self.segmented.bottomAnchor.constraint(equalTo: self.container.bottomAnchor),
    ])

    self.segmented.addTarget(self, action: #selector(handleValueChanged), for: .valueChanged)
    applyConfig(args)

    self.channel.setMethodCallHandler { [weak self] call, result in
      guard let self else {
        result(nil)
        return
      }
      if call.method == "update", let updateArgs = call.arguments as? [String: Any] {
        self.applyConfig(updateArgs)
        result(nil)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func applyConfig(_ args: [String: Any]) {
    let isDark = args["isDark"] as? Bool
    container.overrideUserInterfaceStyle = jinhuanInterfaceStyle(from: isDark)

    if let labels = args["labels"] as? [String] {
      if labels.count != segmented.numberOfSegments {
        segmented.removeAllSegments()
        for (idx, label) in labels.enumerated() {
          segmented.insertSegment(withTitle: label, at: idx, animated: false)
        }
      } else {
        for (idx, label) in labels.enumerated() {
          if segmented.titleForSegment(at: idx) != label {
            segmented.setTitle(label, forSegmentAt: idx)
          }
        }
      }
    }

    if let selectedIndex = args["selectedIndex"] as? Int,
       selectedIndex >= 0,
       selectedIndex < segmented.numberOfSegments,
       segmented.selectedSegmentIndex != selectedIndex {
      segmented.selectedSegmentIndex = selectedIndex
    }
  }

  @objc private func handleValueChanged() {
    channel.invokeMethod("onChanged", arguments: segmented.selectedSegmentIndex)
  }

  func view() -> UIView {
    return container
  }
}
