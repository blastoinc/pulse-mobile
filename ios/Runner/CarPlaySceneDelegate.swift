#if canImport(CarPlay)
import CarPlay

class CarPlaySceneDelegate: UIResponder, CPTemplateApplicationSceneDelegate {
  private var controller: CPInterfaceController?
  private var listening = "Listening"

  func templateApplicationScene(_ scene: CPTemplateApplicationScene,
                                didConnect interfaceController: CPInterfaceController) {
    controller = interfaceController
    let voice = PulseVoice.shared
    voice.changed = { [weak self] data in self?.show(data) }
    voice.recording = { [weak self] active in self?.recording(active) }
    voice.request("template", source: "carPlay") { [weak self] data in
      self?.show(data as? [String: Any])
    }
  }

  func templateApplicationScene(_ scene: CPTemplateApplicationScene,
                                didDisconnectInterfaceController interfaceController: CPInterfaceController) {
    controller = nil
    PulseVoice.shared.changed = nil
    PulseVoice.shared.recording = nil
  }

  private func show(_ data: [String: Any]?, reply: String? = nil) {
    listening = data?["listening"] as? String ?? listening
    let items = data?["items"] as? [[String: String]] ?? []
    var rows = items.prefix(5).compactMap { item -> CPListItem? in
      guard let id = item["id"], let title = item["label"] else { return nil }
      let row = CPListItem(text: title, detailText: id == "listen" ? reply : nil)
      row.handler = { [weak self] _, done in
        done()
        PulseVoice.shared.request("command", source: "carPlay", command: id) { result in
          guard let text = result as? String, !text.isEmpty else { return }
          self?.show(data, reply: String(text.prefix(80)))
        }
      }
      return row
    }
    if rows.isEmpty {
      let row = CPListItem(text: String(localized: "Open Blasto Pulse on your phone"), detailText: nil)
      row.isEnabled = false
      rows.append(row)
    }
    let list = CPListTemplate(title: "Blasto Pulse", sections: [CPListSection(items: rows)])
    controller?.setRootTemplate(list, animated: false, completion: nil)
  }

  private func recording(_ active: Bool) {
    guard let controller = controller else { return }
    if active {
      let state = CPVoiceControlState(identifier: "listen", titleVariants: [listening],
                                      image: UIImage(systemName: "mic.fill"), repeats: false)
      let template = CPVoiceControlTemplate(voiceControlStates: [state])
      controller.presentTemplate(template, animated: false) { success, _ in
        if success { template.activateVoiceControlState(withIdentifier: "listen") }
      }
    } else if controller.presentedTemplate is CPVoiceControlTemplate {
      controller.dismissTemplate(animated: false, completion: nil)
    }
  }
}
#endif
