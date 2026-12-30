import AVKit
import Flutter
import Photos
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

      let mediaChannel = FlutterMethodChannel(
        name: "jinhuan/media_save",
        binaryMessenger: registrar.messenger()
      )
      mediaChannel.setMethodCallHandler { call, result in
        switch call.method {
        case "playVideo":
          guard let args = call.arguments as? [String: Any],
                let urlStr = args["url"] as? String,
                let videoUrl = URL(string: urlStr) else {
            result(FlutterError(code: "INVALID_URL", message: "无效的视频地址", details: nil))
            return
          }
          DispatchQueue.main.async {
            let scenes = UIApplication.shared.connectedScenes
              .compactMap { $0 as? UIWindowScene }
              .sorted {
                ($0.activationState == .foregroundActive ? 0 : 1) <
                  ($1.activationState == .foregroundActive ? 0 : 1)
              }
            let windows = scenes.flatMap { $0.windows }.filter { !$0.isHidden }
            guard let rootVC = (
              windows.first(where: { $0.isKeyWindow && $0.rootViewController != nil })
              ?? windows.first(where: { $0.rootViewController != nil })
            )?.rootViewController else {
              result(FlutterError(code: "NO_VIEW", message: "无法打开播放器", details: nil))
              return
            }
            var topVC = rootVC
            while let presented = topVC.presentedViewController {
              topVC = presented
            }
            try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
            try? AVAudioSession.sharedInstance().setActive(true)
            let asset = AVURLAsset(
              url: videoUrl,
              options: ["AVURLAssetOutOfBandMIMETypeKey": "video/mp4"]
            )
            let item = AVPlayerItem(asset: asset)
            item.preferredForwardBufferDuration = 4.0
            let player = AVPlayer(playerItem: item)
            let playerVC = AVPlayerViewController()
            playerVC.player = player
            playerVC.allowsPictureInPicturePlayback = true
            topVC.present(playerVC, animated: true) {
              player.play()
              result(true)
            }
          }

        case "saveVideoFile":
          guard let args = call.arguments as? [String: Any],
                let path = args["path"] as? String else {
            result(FlutterError(code: "INVALID_ARGS", message: "视频文件路径为空", details: nil))
            return
          }
          guard FileManager.default.fileExists(atPath: path) else {
            result(FlutterError(code: "NOT_FOUND", message: "视频临时文件不存在", details: nil))
            return
          }
          let fileUrl = URL(fileURLWithPath: path)
          let saveBlock: () -> Void = {
            PHPhotoLibrary.shared().performChanges({
              if PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: fileUrl) == nil {
                let request = PHAssetCreationRequest.forAsset()
                request.addResource(with: .video, fileURL: fileUrl, options: nil)
              }
            }) { success, error in
              DispatchQueue.main.async {
                if success {
                  result(true)
                } else {
                  result(
                    FlutterError(
                      code: "SAVE_FAILED",
                      message: error?.localizedDescription ?? "保存视频失败",
                      details: nil
                    )
                  )
                }
              }
            }
          }
          if #available(iOS 14, *) {
            PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
              if status == .authorized || status == .limited {
                saveBlock()
              } else {
                DispatchQueue.main.async {
                  result(
                    FlutterError(
                      code: "PERMISSION_DENIED",
                      message: "请在系统设置中允许尽欢访问相册",
                      details: nil
                    )
                  )
                }
              }
            }
          } else {
            PHPhotoLibrary.requestAuthorization { status in
              if status == .authorized {
                saveBlock()
              } else {
                DispatchQueue.main.async {
                  result(
                    FlutterError(
                      code: "PERMISSION_DENIED",
                      message: "请在系统设置中允许尽欢访问相册",
                      details: nil
                    )
                  )
                }
              }
            }
          }

        case "saveImage":
          guard let args = call.arguments as? [String: Any],
                let typedData = args["bytes"] as? FlutterStandardTypedData else {
            result(FlutterError(code: "INVALID_ARGS", message: "图片数据为空", details: nil))
            return
          }
          let data = typedData.data
          let saveBlock: () -> Void = {
            PHPhotoLibrary.shared().performChanges({
              let request = PHAssetCreationRequest.forAsset()
              request.addResource(with: .photo, data: data, options: nil)
            }) { success, error in
              DispatchQueue.main.async {
                if success {
                  result(true)
                } else {
                  result(
                    FlutterError(
                      code: "SAVE_FAILED",
                      message: error?.localizedDescription ?? "保存失败",
                      details: nil
                    )
                  )
                }
              }
            }
          }
          if #available(iOS 14, *) {
            PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
              if status == .authorized || status == .limited {
                saveBlock()
              } else {
                DispatchQueue.main.async {
                  result(
                    FlutterError(
                      code: "PERMISSION_DENIED",
                      message: "请在系统设置中允许尽欢访问相册",
                      details: nil
                    )
                  )
                }
              }
            }
          } else {
            PHPhotoLibrary.requestAuthorization { status in
              if status == .authorized {
                saveBlock()
              } else {
                DispatchQueue.main.async {
                  result(
                    FlutterError(
                      code: "PERMISSION_DENIED",
                      message: "请在系统设置中允许尽欢访问相册",
                      details: nil
                    )
                  )
                }
              }
            }
          }

        default:
          result(FlutterMethodNotImplemented)
        }
      }

      let updaterChannel = FlutterMethodChannel(
        name: "jinhuan/app_updater",
        binaryMessenger: registrar.messenger()
      )
      updaterChannel.setMethodCallHandler { call, result in
        switch call.method {
        case "getAppInfo":
          let info = Bundle.main.infoDictionary ?? [:]
          let versionName = (info["CFBundleShortVersionString"] as? String) ?? "0.0.0"
          let buildStr = (info["CFBundleVersion"] as? String) ?? "0"
          let buildNumber = Int(buildStr) ?? 0
          let bundleId = Bundle.main.bundleIdentifier ?? ""
          DispatchQueue.main.async {
            let trollUrl = URL(string: "apple-magnifier://")
            let hasTrollStore = trollUrl.map { UIApplication.shared.canOpenURL($0) } ?? false
            result([
              "versionName": versionName,
              "buildNumber": buildNumber,
              "packageName": bundleId,
              "isTrollStoreAvailable": hasTrollStore,
            ])
          }

        default:
          result(FlutterMethodNotImplemented)
        }
      }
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

private final class JinhuanNativeTabBar: UITabBar {
  var onHeightChanged: ((CGFloat) -> Void)?
  private var lastHeight: CGFloat = 0

  override func layoutSubviews() {
    super.layoutSubviews()
    guard window != nil, bounds.width > 0 else { return }
    let height = ceil(sizeThatFits(bounds.size).height)
    guard height > 0, height != lastHeight else { return }
    lastHeight = height
    onHeightChanged?(height)
  }
}

private final class NativeLiquidGlassTabBarView: NSObject, FlutterPlatformView, UITabBarDelegate {
  private let container: UIView
  private let tabBar: JinhuanNativeTabBar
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

    self.tabBar = JinhuanNativeTabBar(frame: frame)
    self.channel = FlutterMethodChannel(
      name: "jinhuan/native_tab_bar_\(viewId)",
      binaryMessenger: messenger
    )
    super.init()

    self.tabBar.delegate = self
    self.tabBar.onHeightChanged = { [weak self] height in
      self?.channel.invokeMethod("heightChanged", arguments: Double(height))
    }

    // 在 iOS 26 (Xcode 26 / Swift 6.2+) 上为独立 UITabBar 显式启用原生液态玻璃悬浮材质与透明外观
    let glassHost = UIVisualEffectView()
    glassHost.translatesAutoresizingMaskIntoConstraints = false
    glassHost.clipsToBounds = true
    glassHost.layer.cornerCurve = .continuous
    #if compiler(>=6.2)
    if #available(iOS 26.0, *) {
      let glass = UIGlassEffect(style: .regular)
      glass.isInteractive = true
      glassHost.effect = glass
      glassHost.layer.cornerRadius = 31
      let appearance = UITabBarAppearance()
      appearance.configureWithTransparentBackground()
      appearance.backgroundEffect = nil
      appearance.shadowColor = .clear
      self.tabBar.standardAppearance = appearance
      self.tabBar.scrollEdgeAppearance = appearance
      self.tabBar.isTranslucent = true
    } else {
      glassHost.effect = UIBlurEffect(style: .systemUltraThinMaterial)
      glassHost.layer.cornerRadius = 26
    }
    #else
    glassHost.effect = UIBlurEffect(style: .systemUltraThinMaterial)
    glassHost.layer.cornerRadius = 26
    #endif

    self.container.addSubview(glassHost)
    self.tabBar.translatesAutoresizingMaskIntoConstraints = false
    self.container.addSubview(self.tabBar)

    NSLayoutConstraint.activate([
      glassHost.leadingAnchor.constraint(equalTo: self.container.leadingAnchor, constant: 16),
      glassHost.trailingAnchor.constraint(equalTo: self.container.trailingAnchor, constant: -16),
      glassHost.topAnchor.constraint(equalTo: self.container.topAnchor, constant: 2),
      glassHost.bottomAnchor.constraint(equalTo: self.container.bottomAnchor, constant: -8),
      self.tabBar.leadingAnchor.constraint(equalTo: glassHost.leadingAnchor),
      self.tabBar.trailingAnchor.constraint(equalTo: glassHost.trailingAnchor),
      self.tabBar.topAnchor.constraint(equalTo: glassHost.topAnchor),
      self.tabBar.bottomAnchor.constraint(equalTo: glassHost.bottomAnchor),
    ])

    applyConfig(args)

    self.channel.setMethodCallHandler { [weak self] call, result in
      guard let self else {
        result(nil)
        return
      }
      if call.method == "getHeight" {
        self.container.layoutIfNeeded()
        result(Double(ceil(self.tabBar.sizeThatFits(self.container.bounds.size).height)))
      } else if call.method == "update", let updateArgs = call.arguments as? [String: Any] {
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
