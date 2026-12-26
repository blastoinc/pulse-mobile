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
    PulseVoice.shared.register(engineBridge.applicationRegistrar.messenger())
    BlastoAccounts.register(engineBridge.applicationRegistrar.messenger())
    BlastoQr.register(engineBridge.applicationRegistrar.messenger())
    BlastoAuth.register(engineBridge.applicationRegistrar.messenger())
  }
}

import AVFoundation
import Speech

final class PulseVoice: NSObject, AVSpeechSynthesizerDelegate {
  static let shared = PulseVoice()
  private var channel: FlutterMethodChannel?
  var changed: (([String: Any]?) -> Void)?
  var recording: ((Bool) -> Void)?
  private let speaker = AVSpeechSynthesizer()
  private var utterance: AVSpeechUtterance?
  private var engine: AVAudioEngine?
  private var recognizer: SFSpeechRecognizer?
  private var task: SFSpeechRecognitionTask?
  private var pending: FlutterResult?
  private var session = UUID()

  func register(_ messenger: FlutterBinaryMessenger) {
    let bridge = FlutterMethodChannel(name: "dev.blasto.pulse_mobile/car_voice",
                                      binaryMessenger: messenger)
    channel = bridge
    speaker.delegate = self
    bridge.setMethodCallHandler { [weak self] call, result in
      guard let self = self else { result(nil); return }
      let args = call.arguments as? [String: Any]
      let language = args?["language"] as? String == "es" ? "es-ES" : "en-US"
      switch call.method {
      case "updateTemplate":
        self.changed?(args)
        result("CarPlay · Siri")
      case "stop":
        self.finish(self.session, nil)
        self.changed?(nil)
        result(nil)
      case "listen", "speak":
        self.finish(self.session, nil)
        let id = UUID()
        self.session = id
        self.pending = result
        DispatchQueue.main.asyncAfter(deadline: .now() + 30) { self.finish(id, nil) }
        if call.method == "listen" {
          self.authorize(id, language)
        } else {
          let speech = AVSpeechUtterance(string: args?["text"] as? String ?? "")
          speech.voice = AVSpeechSynthesisVoice(language: language)
          self.utterance = speech
          self.speaker.speak(speech)
        }
      default: result(FlutterMethodNotImplemented)
      }
    }
  }

  func request(_ method: String, source: String, command: String = "", topic: String = "",
               completion: @escaping (Any?) -> Void) {
    guard let channel = channel else { completion(nil); return }
    channel.invokeMethod(method, arguments: ["source": source, "command": command, "topic": topic],
                         result: completion)
  }

  private func authorize(_ id: UUID, _ language: String) {
    SFSpeechRecognizer.requestAuthorization { status in
      DispatchQueue.main.async {
        guard id == self.session else { return }
        guard status == .authorized else { self.finish(id, nil); return }
        let start: (Bool) -> Void = { allowed in
          DispatchQueue.main.async {
            guard id == self.session else { return }
            if allowed { self.listen(id, language) } else { self.finish(id, nil) }
          }
        }
        if #available(iOS 17, *) {
          AVAudioApplication.requestRecordPermission(completionHandler: start)
        } else {
          AVAudioSession.sharedInstance().requestRecordPermission(start)
        }
      }
    }
  }

  private func listen(_ id: UUID, _ language: String) {
    guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: language)),
          recognizer.isAvailable else { finish(id, nil); return }
    self.recognizer = recognizer
    let audio = AVAudioSession.sharedInstance()
    do {
      try audio.setCategory(.playAndRecord, mode: .measurement, options: [.duckOthers])
      try audio.setActive(true)
      let input = AVAudioEngine()
      let node = input.inputNode
      let format = node.outputFormat(forBus: 0)
      guard format.channelCount > 0, format.sampleRate > 0 else { finish(id, nil); return }
      let request = SFSpeechAudioBufferRecognitionRequest()
      request.shouldReportPartialResults = false
      node.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
        request.append(buffer)
      }
      engine = input
      task = recognizer.recognitionTask(with: request) { result, error in
        DispatchQueue.main.async {
          if let result = result, result.isFinal {
            self.finish(id, result.bestTranscription.formattedString)
          } else if error != nil { self.finish(id, nil) }
        }
      }
      try input.start()
      recording?(true)
      // End the utterance even on recognizers that wait for an explicit end.
      DispatchQueue.main.asyncAfter(deadline: .now() + 10) {
        guard self.session == id else { return }
        input.stop()
        request.endAudio()
      }
    } catch { finish(id, nil) }
  }

  private func finish(_ id: UUID, _ value: String?) {
    guard session == id, let callback = pending else { return }
    session = UUID()
    pending = nil
    if recognizer != nil {
      engine?.stop()
      engine?.inputNode.removeTap(onBus: 0)
      engine = nil
      task?.cancel()
      task = nil
      recognizer = nil
      try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
      recording?(false)
    }
    utterance = nil
    speaker.stopSpeaking(at: .immediate)
    callback(value)
  }

  func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish speech: AVSpeechUtterance) {
    if speech === utterance { finish(session, "ok") }
  }

  func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel speech: AVSpeechUtterance) {
    if speech === utterance { finish(session, nil) }
  }
}
