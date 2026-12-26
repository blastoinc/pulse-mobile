import AuthenticationServices
import Flutter
import UIKit

final class BlastoAuth: NSObject, ASWebAuthenticationPresentationContextProviding {
  static let shared = BlastoAuth()
  static let channelName = "dev.blasto.pulse_mobile/auth"
  private var session: ASWebAuthenticationSession?
  private var channel: FlutterMethodChannel?

  static func register(_ messenger: FlutterBinaryMessenger) {
    shared.channel = FlutterMethodChannel(name: channelName, binaryMessenger: messenger)
    shared.channel?.setMethodCallHandler { call, result in
      guard call.method == "open", let raw = call.arguments as? String,
            let url = URL(string: raw) else {
        result(FlutterMethodNotImplemented)
        return
      }
      shared.open(url, result)
    }
  }

  private func open(_ url: URL, _ result: @escaping FlutterResult) {
    session?.cancel()
    let next = ASWebAuthenticationSession(
      url: url,
      callbackURLScheme: "blasto-pulse"
    ) { [weak self] callback, error in
      self?.session = nil
      if let callback {
        self?.channel?.invokeMethod("callback", arguments: callback.absoluteString)
        result(true)
        return
      }
      result(error == nil)
    }
    next.presentationContextProvider = self
    next.prefersEphemeralWebBrowserSession = false
    session = next
    if !next.start() {
      session = nil
      result(false)
    }
  }

  func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    return scenes.flatMap(\.windows).first { $0.isKeyWindow } ?? ASPresentationAnchor()
  }
}
