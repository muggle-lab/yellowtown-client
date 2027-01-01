import CoreLocation
import Flutter
import UIKit
import UserNotifications

// A cold launch delivers the tapped notification in the scene connection options.
// Save only the routing fields until the Flutter engine requests them.
@objc(YellowTownSceneDelegate)
class YellowTownSceneDelegate: FlutterSceneDelegate {
  private static var initialData: [String: String]?

  static func takeInitialData() -> [String: String]? {
    defer { initialData = nil }
    return initialData
  }

  override func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    if let response = connectionOptions.notificationResponse,
       response.actionIdentifier == UNNotificationDefaultActionIdentifier {
      let info = response.notification.request.content.userInfo
      let fields = ["event_id", "environment", "kind", "post_id", "comment_id", "generation"]
      var data = [String: String]()
      for field in fields { data[field] = info[field] as? String }
      if data.count == fields.count { Self.initialData = data }
    }
    super.scene(scene, willConnectTo: session, options: connectionOptions)
  }
}

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    GlassViewFactory.register(with: engineBridge.applicationRegistrar)
    let push = FlutterMethodChannel(
      name: "yellowtown/push", binaryMessenger: engineBridge.applicationRegistrar.messenger())
    push.setMethodCallHandler { call, result in
      guard call.method == "initialData" else {
        result(FlutterMethodNotImplemented)
        return
      }
      result(YellowTownSceneDelegate.takeInitialData())
    }
    let channel = FlutterMethodChannel(
      name: "yellowtown/settings", binaryMessenger: engineBridge.applicationRegistrar.messenger())
    channel.setMethodCallHandler { call, result in
      let status = CLLocationManager().authorizationStatus
      if call.method == "locationUndetermined" {
        result(status == .notDetermined)
        return
      }
      guard call.method == "hasLocationPermission" else {
        result(FlutterMethodNotImplemented)
        return
      }
      result(status == .authorizedAlways || status == .authorizedWhenInUse)
    }
  }
}
