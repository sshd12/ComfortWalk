import Foundation

// Shared wire format. Only the current instruction goes to the watch.
struct WatchCue: Codable, Equatable {
  enum Kind: String, Codable {
    case idle, waiting, left, right, straight, crossing, offRoute, arrival, destination

    var symbol: String {
      switch self {
      case .left: return "arrow.turn.up.left"
      case .right: return "arrow.turn.up.right"
      case .straight: return "arrow.up"
      case .crossing: return "figure.walk"
      case .offRoute: return "exclamationmark.triangle.fill"
      case .arrival: return "checkmark.circle.fill"
      case .destination: return "flag.fill"
      case .waiting: return "location.slash"
      case .idle: return "figure.walk"
      }
    }
  }

  var kind: Kind
  var text: String
  var meters: Double?
  var crossing = false
  var alertID: String?
  var timestamp = Date()

  static var idle: Self { WatchCue(kind: .idle, text: "Start a walk on iPhone") }
  static var waiting: Self { WatchCue(kind: .waiting, text: "Waiting for GPS") }

  var distance: String? {
    guard let meters else { return nil }
    return meters < 160
      ? String(format: "%.0f ft", meters * 3.28084)
      : String(format: "%.2f mi", meters / 1609.344)
  }

  func expired(at now: Date) -> Bool {
    kind != .idle && kind != .arrival && now.timeIntervalSince(timestamp) > 45
  }
}
