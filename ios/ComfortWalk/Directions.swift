import CoreLocation
import Foundation

struct WalkProgress {
  var meters = 0.0
  var offset = 0.0
  var next: Maneuver?
  var arrived = false
  var offRoute: Bool { offset > 40 }
  var untilTurn: Double { max(0, (next?.cumulativeDistanceMeters ?? meters) - meters) }

  static func project(_ location: Point, on route: WalkRoute) -> Self {
    let path = route.path
    var best = Double.infinity
    var along = 0.0
    var total = 0.0
    let scale = 111_320 * cos(location.lat * .pi / 180)
    for (a, b) in zip(path, path.dropFirst()) {
      let x = (a.longitude - location.lon) * scale
      let y = (a.latitude - location.lat) * 111_320
      let dx = (b.longitude - a.longitude) * scale
      let dy = (b.latitude - a.latitude) * 111_320
      let length = hypot(dx, dy)
      guard length > 0 else { continue }
      let t = min(1, max(0, -(x * dx + y * dy) / (length * length)))
      let distance = hypot(x + dx * t, y + dy * t)
      if distance < best {
        best = distance
        along = total + length * t
      }
      total += length
    }
    let progress = total > 0 ? route.distanceMeters * along / total : 0
    let next =
      route.maneuvers.first { $0.cumulativeDistanceMeters > progress } ?? route.maneuvers.last
    return Self(
      meters: progress, offset: best, next: next,
      arrived: best <= 12 && route.distanceMeters - progress <= 8)
  }
}

func distanceText(_ meters: Double) -> String {
  if meters < 160 { return String(format: "%.0f ft", meters * 3.28084) }
  return String(format: "%.2f mi", meters / 1609.344)
}

func timeText(_ minutes: Double) -> String {
  if minutes > 0 && minutes < 0.5 { return "<1 min" }
  let count = Int(minutes.rounded())
  if count < 60 { return "\(count) min" }
  return "\(count/60) hr" + (count % 60 == 0 ? "" : " \(count % 60) min")
}

// Build once per walk. Crossings come from route vertices, but the API sends
// coordinates rather than along-route distances.
struct WristGuidance {
  struct Event {
    let meters: Double
    let kind: WatchCue.Kind
    let text: String
    var crossing = false
  }
  private let walkID = UUID().uuidString
  private var events: [Event] = []
  private var alerted: Set<Int> = []
  private var wasOffRoute = false
  private var arrived = false

  init(route: WalkRoute) {
    for turn in route.maneuvers where turn.cumulativeDistanceMeters > 0 {
      let kind: WatchCue.Kind
      if turn.modifier.contains("left") {
        kind = .left
      } else if turn.modifier.contains("right") {
        kind = .right
      } else {
        continue
      }
      events.append(
        Event(meters: turn.cumulativeDistanceMeters, kind: kind, text: turn.instruction))
    }

    for point in route.crosswalks {
      let hit = WalkProgress.project(point, on: route)
      guard hit.offset < 15, hit.meters < route.distanceMeters - 8 else { continue }
      // At a shared intersection show both cues, with one directional tap.
      if let i = events.indices.min(by: {
        abs(events[$0].meters - hit.meters) < abs(events[$1].meters - hit.meters)
      }), abs(events[i].meters - hit.meters) <= 10 {
        events[i].crossing = true
      } else {
        events.append(
          Event(meters: hit.meters, kind: .crossing, text: "Crossing ahead", crossing: true))
      }
    }
    events.append(
      Event(meters: route.distanceMeters, kind: .destination, text: "Destination ahead"))
    events.sort { $0.meters < $1.meters }
  }

  mutating func update(_ progress: WalkProgress) -> WatchCue {
    if progress.arrived || arrived {
      defer { arrived = true }
      return WatchCue(
        kind: .arrival, text: "You’ve arrived", alertID: arrived ? nil : walkID + "-end")
    }
    if progress.offRoute {
      defer { wasOffRoute = true }
      return WatchCue(
        kind: .offRoute, text: "Off route · Check iPhone",
        alertID: wasOffRoute ? nil : UUID().uuidString)
    }
    wasOffRoute = false
    guard let index = events.firstIndex(where: { $0.meters >= progress.meters }) else {
      return .waiting
    }
    let event = events[index]
    let distance = event.meters - progress.meters
    let alert = event.kind != .destination && distance <= 25 && alerted.insert(index).inserted
    return WatchCue(
      kind: event.kind, text: event.text, meters: distance, crossing: event.crossing,
      alertID: alert ? "\(walkID)-\(index)" : nil)
  }
}
