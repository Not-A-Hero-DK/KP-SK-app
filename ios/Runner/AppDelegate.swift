import Flutter
import Security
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
    let channel = FlutterMethodChannel(
      name: "kp_sk/session", binaryMessenger: engineBridge.applicationRegistrar.messenger())
    channel.setMethodCallHandler { call, result in
      guard let arguments = call.arguments as? [String: Any],
        let origin = arguments["origin"] as? String
      else {
        result(FlutterError(code: "session_storage", message: "Missing backend origin.", details: nil))
        return
      }
      let query: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "kp_sk_session",
        kSecAttrAccount as String: origin,
      ]
      switch call.method {
      case "read":
        var readQuery = query
        readQuery[kSecReturnData as String] = true
        var item: CFTypeRef?
        let status = SecItemCopyMatching(readQuery as CFDictionary, &item)
        if status == errSecItemNotFound {
          result(nil)
        } else if status == errSecSuccess,
          let data = item as? Data,
          let cookie = String(data: data, encoding: .utf8)
        {
          result(cookie)
        } else {
          result(Self.sessionStorageError)
        }
      case "write":
        var status: OSStatus
        if let cookie = arguments["cookie"] as? String {
          let attributes = [
            kSecValueData as String: Data(cookie.utf8),
          ]
          status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
          if status == errSecItemNotFound {
            var entry = query
            entry[kSecValueData as String] = Data(cookie.utf8)
            entry[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            status = SecItemAdd(entry as CFDictionary, nil)
          }
        } else {
          status = SecItemDelete(query as CFDictionary)
          if status == errSecItemNotFound { status = errSecSuccess }
        }
        result(status == errSecSuccess ? nil : Self.sessionStorageError)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private static var sessionStorageError: FlutterError {
    FlutterError(code: "session_storage", message: "Could not access the saved session.", details: nil)
  }
}
