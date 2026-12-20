import UserNotifications
import WatchConnectivity

@MainActor
final class WatchLink: NSObject, WCSessionDelegate {
  private let session = WCSession.isSupported() ? WCSession.default : nil
  private var latest = WatchCue.idle
  private let notificationID = "walk.next"

  override init() {
    super.init()
    session?.delegate = self
    session?.activate()
  }

  func publish(_ cue: WatchCue, fallback: Bool = false) {
    latest = cue
    if cue.kind == .idle {
      UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [
        notificationID
      ])
    }
    if !send(cue, fallback: fallback), fallback { notify(cue) }
  }

  private func notify(_ cue: WatchCue) {
    guard cue.alertID != nil, abs(cue.timestamp.timeIntervalSinceNow) < 8,
      latest.kind == cue.kind, latest.text == cue.text
    else { return }
    let content = UNMutableNotificationContent()
    content.title = cue.text
    content.body = [
      cue.distance, cue.crossing ? "Crossing ahead. Check traffic and signals." : nil,
    ]
    .compactMap { $0 }.joined(separator: " · ")
    content.sound = .default
    content.threadIdentifier = notificationID
    UNUserNotificationCenter.current().add(
      UNNotificationRequest(identifier: notificationID, content: content, trigger: nil),
      withCompletionHandler: nil)
  }

  @discardableResult private func send(_ cue: WatchCue, fallback: Bool = false) -> Bool {
    guard let session, session.activationState == .activated, session.isPaired,
      session.isWatchAppInstalled, let data = try? JSONEncoder().encode(cue)
    else { return false }
    let payload = ["cue": data]
    // Replace rather than queue instructions. A delayed turn is misleading.
    try? session.updateApplicationContext(payload)
    guard session.isReachable else { return false }
    if fallback && cue.alertID != nil {
      session.sendMessage(
        payload,
        replyHandler: { reply in
          if reply["handled"] as? Bool != true { Task { @MainActor in self.notify(cue) } }
        }, errorHandler: { _ in Task { @MainActor in self.notify(cue) } })
    } else {
      session.sendMessage(payload, replyHandler: nil, errorHandler: nil)
    }
    return true
  }

  private func refresh() {
    var snapshot = latest
    snapshot.alertID = nil
    send(snapshot)
  }

  nonisolated func session(
    _ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?
  ) {
    if state == .activated { Task { @MainActor in self.refresh() } }
  }
  nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
    if session.isReachable { Task { @MainActor in self.refresh() } }
  }
  nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
    Task { @MainActor in self.refresh() }
  }
  nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}
  nonisolated func sessionDidDeactivate(_ session: WCSession) { session.activate() }
}
