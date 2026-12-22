#if canImport(AppIntents)
import AppIntents
import Foundation

@available(iOS 16.0, *)
@MainActor
private func pulseDialog(_ command: String, topic: String = "") async -> IntentDialog {
  let reply: String = await withCheckedContinuation { continuation in
    PulseVoice.shared.request("command", source: "siri", command: command, topic: topic) { value in
      let message = value as? String ?? ""
      continuation.resume(returning: message.isEmpty
        ? String(localized: "Open Blasto Pulse on your phone") : message)
    }
  }
  return "\(reply)"
}

@available(iOS 16.0, *)
struct CheckPulse: AppIntent {
  static var title: LocalizedStringResource = "Check opportunities"
  func perform() async throws -> some IntentResult & ProvidesDialog {
    .result(dialog: await pulseDialog("top"))
  }
}

@available(iOS 16.0, *)
struct ResearchPulse: AppIntent {
  static var title: LocalizedStringResource = "Run market research"
  @Parameter(title: "Research topic") var topic: String
  func perform() async throws -> some IntentResult & ProvidesDialog {
    .result(dialog: await pulseDialog("research", topic: topic))
  }
}

@available(iOS 16.0, *)
struct PulseRisks: AppIntent {
  static var title: LocalizedStringResource = "Read risks"
  @Parameter(title: "Opportunity") var opportunity: String
  func perform() async throws -> some IntentResult & ProvidesDialog {
    .result(dialog: await pulseDialog("risk", topic: opportunity))
  }
}

@available(iOS 16.0, *)
struct SendPulse: AppIntent {
  static var title: LocalizedStringResource = "Send to Blasto Vibe"
  static var authenticationPolicy: IntentAuthenticationPolicy { .requiresAuthentication }
  func perform() async throws -> some IntentResult & ProvidesDialog {
    .result(dialog: await pulseDialog("send"))
  }
}

@available(iOS 16.0, *)
struct BlastoAppShortcuts: AppShortcutsProvider {
  static var appShortcuts: [AppShortcut] {
    AppShortcut(intent: CheckPulse(), phrases: ["Check \(.applicationName)"],
                shortTitle: "Check opportunities", systemImageName: "chart.bar")
    AppShortcut(intent: ResearchPulse(), phrases: ["Run \(.applicationName) research"],
                shortTitle: "Run market research", systemImageName: "magnifyingglass")
    AppShortcut(intent: PulseRisks(), phrases: ["Read \(.applicationName) risks"],
                shortTitle: "Read risks", systemImageName: "exclamationmark.triangle")
    AppShortcut(intent: SendPulse(), phrases: ["Send top \(.applicationName) opportunity to Blasto Vibe"],
                shortTitle: "Send to Blasto Vibe", systemImageName: "paperplane")
  }
}
#endif
