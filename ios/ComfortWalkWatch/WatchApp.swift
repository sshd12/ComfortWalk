import SwiftUI
import WatchConnectivity
import WatchKit

@MainActor
final class WristReceiver: NSObject, ObservableObject, WCSessionDelegate {
  @Published var cue = WatchCue.idle
  private var lastTap: String?
  override init() {
    super.init()
    cue.timestamp = .distantPast
    #if DEBUG && targetEnvironment(simulator)
      if CommandLine.arguments.contains("-sampleTurn") {
        cue = WatchCue(kind: .left, text: "Left on Market St", meters: 18, crossing: true)
        return
      }
    #endif
    WCSession.default.delegate = self
    WCSession.default.activate()
  }

  nonisolated func session(
    _ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?
  ) {
    if state == .activated { receive(session.receivedApplicationContext, live: false) }
  }
  nonisolated func session(
    _ session: WCSession, didReceiveApplicationContext context: [String: Any]
  ) {
    receive(context, live: false)
  }
  nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
    receive(message, live: true)
  }
  nonisolated func session(
    _ session: WCSession, didReceiveMessage message: [String: Any],
    replyHandler: @escaping ([String: Any]) -> Void
  ) {
    receive(message, live: true, reply: replyHandler)
  }
  nonisolated private func receive(
    _ message: [String: Any], live: Bool, reply: (([String: Any]) -> Void)? = nil
  ) {
    guard let data = message["cue"] as? Data,
      let next = try? JSONDecoder().decode(WatchCue.self, from: data)
    else {
      reply?(["handled": false])
      return
    }
    Task { @MainActor in
      defer { reply?(["handled": lastTap == next.alertID]) }
      guard next.timestamp >= cue.timestamp else { return }
      cue = next
      guard live, let id = next.alertID, id != lastTap,
        abs(next.timestamp.timeIntervalSinceNow) < 8,
        WKApplication.shared().applicationState == .active
      else { return }
      lastTap = id
      let tap: WKHapticType
      switch next.kind {
      case .left: tap = .navigationLeftTurn
      case .right: tap = .navigationRightTurn
      case .arrival: tap = .success
      case .offRoute: tap = .retry
      default: tap = .navigationGenericManeuver
      }
      WKInterfaceDevice.current().play(tap)
    }
  }
}

@main
struct ComfortWalkWatchApp: App {
  @StateObject private var receiver = WristReceiver()
  var body: some Scene {
    WindowGroup {
      TimelineView(.periodic(from: .now, by: 5)) { clock in
        let cue = receiver.cue.expired(at: clock.date) ? WatchCue.waiting : receiver.cue
        ScrollView {
          VStack(spacing: 6) {
            HStack {
              Image(systemName: cue.kind.symbol)
                .foregroundStyle(
                  cue.kind == .crossing || cue.kind == .offRoute ? Color.orange : .cyan)
              if let distance = cue.distance { Text(distance).monospacedDigit() }
            }.font(.system(size: 36, weight: .bold, design: .rounded)).minimumScaleFactor(0.65)
              .lineLimit(1)
            Text(cue.text).font(.headline)
            if cue.crossing {
              VStack(spacing: 2) {
                if cue.kind != .crossing { Text("Crossing ahead").bold() }
                Text("Check traffic & signals")
              }.font(.footnote).foregroundStyle(.orange).padding(.vertical, 6)
                .frame(maxWidth: .infinity).background(
                  .orange.opacity(0.13), in: RoundedRectangle(cornerRadius: 14))
            }
            if cue.kind == .idle {
              Button("Test tap") { WKInterfaceDevice.current().play(.navigationGenericManeuver) }
            }
          }.multilineTextAlignment(.center).padding(.top, 5)
        }
      }
    }
  }
}
