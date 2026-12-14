import CoreLocation
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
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
