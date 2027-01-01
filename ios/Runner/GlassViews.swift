import Flutter
import UIKit

// iOS 26 리퀴드 글래스는 Flutter가 그릴 수 없어 시스템 컴포넌트를 네이티브 뷰로 얹는다.
// iOS 26 미만에서는 Dart(lib/home_tab_bar.dart)가 이 뷰를 만들지 않는다.
/// 유리의 그림자가 뷰 밖으로 나가면 Flutter 시트 위로 비친다. Dart의 _glassBleed만큼
/// 넓힌 뷰 안에 그리고 나머지는 잘라 낸다.
private let glassBleed: CGFloat = 24

final class GlassViewFactory: NSObject, FlutterPlatformViewFactory {
  private let make: (Int64, Any?) -> FlutterPlatformView

  init(make: @escaping (Int64, Any?) -> FlutterPlatformView) { self.make = make }

  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    FlutterStandardMessageCodec.sharedInstance()
  }

  func create(
    withFrame frame: CGRect, viewIdentifier viewId: Int64, arguments args: Any?
  ) -> FlutterPlatformView {
    make(viewId, args)
  }

  static func register(with registrar: FlutterApplicationRegistrar) {
    let messenger = registrar.messenger()
    registrar.register(
      GlassViewFactory { id, args in GlassTabBar(id: id, args: args, messenger: messenger) },
      withId: "yellowtown/glass_tab_bar")
    registrar.register(
      GlassViewFactory { _, _ in GlassSurface() }, withId: "yellowtown/glass_surface")
  }
}

/// 화면 끝이 아니라 Flutter가 정한 자리에 놓이므로 safe area만큼 줄어들지 않게 한다.
private final class FloatingTabBar: UITabBar {
  override var safeAreaInsets: UIEdgeInsets { .zero }
}

/// 탭 묶음은 UITabBar, 검색은 유리 버튼으로 나란히 둔다.
final class GlassTabBar: NSObject, FlutterPlatformView, UITabBarDelegate {
  private let container = UIView()
  private let tabBar = FloatingTabBar()
  /// 시스템이 유리 캡슐 좌우와 아래에 두는 여백. 뷰를 그만큼 넓혀 캡슐을 끝까지 채운다.
  private static let platterInset: CGFloat = 21
  private static let labelFont = UIFont.systemFont(ofSize: 11, weight: .semibold)
  private let search = UIButton(type: .system)
  private let channel: FlutterMethodChannel
  private var profileGlyph: UIImage?

  init(id: Int64, args: Any?, messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(
      name: "yellowtown/glass_tab_bar_\(id)", binaryMessenger: messenger)
    super.init()
    let args = args as? [String: Any] ?? [:]
    let labels = args["labels"] as? [String] ?? []
    let icons = args["icons"] as? [String] ?? []
    let ink = UIColor(red: 0x23 / 255, green: 0x2e / 255, blue: 0x3d / 255, alpha: 1)

    container.backgroundColor = .clear
    container.clipsToBounds = true
    let area = UILayoutGuide()
    container.addLayoutGuide(area)
    // 앱이 라이트 테마만 쓰므로 시스템 다크 모드를 따라가지 않게 한다.
    container.overrideUserInterfaceStyle = .light

    tabBar.items = zip(labels, icons).enumerated().map { index, tab in
      let item = UITabBarItem(title: tab.0, image: Self.icon(tab.1), tag: index)
      for state in [UIControl.State.normal, .selected] {
        item.setTitleTextAttributes([.font: Self.labelFont], for: state)
      }
      return item
    }
    profileGlyph = icons.last.flatMap(Self.icon)
    tabBar.tintColor = ink
    tabBar.delegate = self
    select(args["index"] as? Int ?? 0)

    if #available(iOS 26.0, *) {
      var config = UIButton.Configuration.glass()
      config.cornerStyle = .capsule
      config.image = Self.icon(args["searchIcon"] as? String ?? "")
      // 왼쪽 탭들과 같은 모양으로 아이콘 아래에 글자를 둔다.
      config.attributedTitle = AttributedString(
        "검색",
        attributes: AttributeContainer([.font: Self.labelFont]))
      config.imagePlacement = .top
      config.imagePadding = 2
      config.contentInsets = .zero
      config.baseForegroundColor = ink
      search.configuration = config
    }
    search.accessibilityLabel = "유치원 검색"
    search.addAction(
      UIAction { [weak self] _ in self?.channel.invokeMethod("search", arguments: nil) },
      for: .touchUpInside)

    for view in [tabBar, search] {
      view.translatesAutoresizingMaskIntoConstraints = false
      container.addSubview(view)
    }
    NSLayoutConstraint.activate([
      area.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: glassBleed),
      area.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -glassBleed),
      area.topAnchor.constraint(equalTo: container.topAnchor, constant: glassBleed),
      area.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -glassBleed),
      tabBar.leadingAnchor.constraint(
        equalTo: area.leadingAnchor, constant: -Self.platterInset),
      tabBar.topAnchor.constraint(equalTo: area.topAnchor),
      tabBar.bottomAnchor.constraint(
        equalTo: area.bottomAnchor, constant: Self.platterInset),
      tabBar.trailingAnchor.constraint(
        equalTo: search.leadingAnchor, constant: Self.platterInset - 8),
      search.trailingAnchor.constraint(equalTo: area.trailingAnchor),
      search.topAnchor.constraint(equalTo: area.topAnchor),
      search.bottomAnchor.constraint(equalTo: area.bottomAnchor),
      search.widthAnchor.constraint(equalTo: search.heightAnchor),
    ])

    channel.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "select":
        if let index = call.arguments as? Int { self?.select(index) }
      case "profileIcon":
        self?.setProfileIcon((call.arguments as? FlutterStandardTypedData)?.data)
      default:
        result(FlutterMethodNotImplemented)
        return
      }
      result(nil)
    }
  }

  deinit { channel.setMethodCallHandler(nil) }

  func view() -> UIView { container }

  /// Flutter 에셋의 3배 이미지를 탭 색으로 칠할 수 있게 읽는다.
  private static func icon(_ asset: String) -> UIImage? {
    let name = (asset as NSString).lastPathComponent
    let folder = (asset as NSString).deletingLastPathComponent
    let key = FlutterDartProject.lookupKey(forAsset: "\(folder)/3.0x/\(name)")
    guard let path = Bundle.main.path(forResource: key, ofType: nil),
      let data = FileManager.default.contents(atPath: path)
    else { return nil }
    return UIImage(data: data, scale: 3)?.withRenderingMode(.alwaysTemplate)
  }

  /// 마지막 탭(내 정보)의 아이콘을 프로필 사진으로 바꾼다. 사진이 없으면 되돌린다.
  private func setProfileIcon(_ data: Data?) {
    let photo = data.flatMap { UIImage(data: $0, scale: 3) }?
      .withRenderingMode(.alwaysOriginal)
    let image = photo ?? profileGlyph
    tabBar.items?.last?.image = image
    tabBar.items?.last?.selectedImage = image
  }

  private func select(_ index: Int) {
    guard let items = tabBar.items, items.indices.contains(index) else { return }
    if tabBar.selectedItem !== items[index] { tabBar.selectedItem = items[index] }
  }

  func tabBar(_ tabBar: UITabBar, didSelect item: UITabBarItem) {
    channel.invokeMethod("tab", arguments: item.tag)
  }
}

/// Flutter 위젯 뒤에 까는 캡슐 모양 유리.
final class GlassSurface: NSObject, FlutterPlatformView {
  private let container = UIView()
  private let effectView = UIVisualEffectView()

  override init() {
    super.init()
    container.overrideUserInterfaceStyle = .light
    container.isUserInteractionEnabled = false
    container.clipsToBounds = true
    container.addSubview(effectView)
    effectView.translatesAutoresizingMaskIntoConstraints = false
    NSLayoutConstraint.activate([
      effectView.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: glassBleed),
      effectView.trailingAnchor.constraint(
        equalTo: container.trailingAnchor, constant: -glassBleed),
      effectView.topAnchor.constraint(equalTo: container.topAnchor, constant: glassBleed),
      effectView.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -glassBleed),
    ])
    if #available(iOS 26.0, *) {
      effectView.effect = UIGlassEffect(style: .regular)
      effectView.cornerConfiguration = .capsule()
    }
  }

  func view() -> UIView { container }
}
