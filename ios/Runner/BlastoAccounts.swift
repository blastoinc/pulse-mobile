import Flutter
import Foundation
import Security

enum BlastoAccounts {
  static let channelName = "dev.blasto.pulse_mobile/accounts"
  static let accessGroup = "4A65AJT797.dev.blasto.shared"
  static let service = "dev.blasto.shared.accounts"
  static let account = "blasto_accounts_v1"

  static func register(_ messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: channelName, binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "load":
        result(read())
      case "save":
        write(call.arguments as? String ?? "")
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private static func query() -> [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrAccount as String: account,
      kSecAttrAccessGroup as String: accessGroup,
    ]
  }

  static func read() -> String {
    var item: CFTypeRef?
    var lookup = query()
    lookup[kSecReturnData as String] = true
    lookup[kSecMatchLimit as String] = kSecMatchLimitOne
    let status = SecItemCopyMatching(lookup as CFDictionary, &item)
    guard status == errSecSuccess, let data = item as? Data else { return "" }
    return String(data: data, encoding: .utf8) ?? ""
  }

  static func write(_ value: String) {
    let data = Data(value.utf8)
    let status = SecItemCopyMatching(query() as CFDictionary, nil)
    if status == errSecSuccess {
      SecItemUpdate(query() as CFDictionary, [kSecValueData as String: data] as CFDictionary)
      return
    }
    var add = query()
    add[kSecValueData as String] = data
    add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
    SecItemAdd(add as CFDictionary, nil)
  }
}
