import Flutter
import Security
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)
    if let registrar = self.registrar(forPlugin: "SalguriDevice") {
      SalguriDevice.register(messenger: registrar.messenger())
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}

/// An id of this iPhone that stays the same when the app is deleted and
/// installed again: it is kept in the Keychain, which iOS doesn't clear on
/// uninstall. Active Sessions then shows one entry per phone
/// (salguri_core device.dart).
enum SalguriDevice {
  private static let service = "salguri.device"
  private static let account = "id"

  static func register(messenger: FlutterBinaryMessenger) {
    FlutterMethodChannel(name: "salguri/device", binaryMessenger: messenger).setMethodCallHandler { call, result in
      if call.method == "stableId" {
        result(stableId())
      } else {
        result(FlutterMethodNotImplemented)
      }
    }
  }

  static func stableId() -> String? {
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrAccount as String: account,
      kSecReturnData as String: true,
      kSecMatchLimit as String: kSecMatchLimitOne,
    ]
    var item: CFTypeRef?
    if SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
       let data = item as? Data, let id = String(data: data, encoding: .utf8), !id.isEmpty {
      return id
    }
    let id = UUID().uuidString
    let add: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrAccount as String: account,
      kSecValueData as String: Data(id.utf8),
      kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
    ]
    return SecItemAdd(add as CFDictionary, nil) == errSecSuccess ? id : nil
  }
}
