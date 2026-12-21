import CoreLocation
import SwiftUI
import UserNotifications

enum Endpoint: String { case start, destination }
enum CameraGoal {
  case point(Point)
  case route
  case follow(Point)
}

@MainActor
final class WalkStore: NSObject, ObservableObject, CLLocationManagerDelegate {
  @Published var startText = ""
  @Published var endText = ""
  @Published private(set) var start: Point?
  @Published private(set) var end: Point?
  @Published private(set) var gps: Point?
  @Published var picking: Endpoint?
  @Published var suggestions: [Place] = []
  @Published var searching = false
  @Published var loading = false
  @Published var issue: String?
  @Published var locationHint: String?
  @Published private(set) var routes: [WalkRoute] = []
  @Published private(set) var selectedID = "shortest"
  @Published private(set) var preferences: Preferences
  @Published private(set) var navigating = false
  @Published private(set) var progress = WalkProgress()
  @Published private(set) var cameraVersion = 0
  @Published private(set) var routeVersion = 0
  @Published var showHelp: Bool
  @Published var sheetStop = 1

  private(set) var camera: CameraGoal?
  var selected: WalkRoute? { routes.first { $0.id == selectedID } ?? routes.first }
  var origin: Point? { start ?? (startText.isEmpty ? gps : nil) }
  var hasTrip: Bool { end != nil && origin != nil }
  private let api = WalkAPI()
  private let watch = WatchLink()
  private var guidance: WristGuidance?
  private var watchFix: Date?
  @Published private(set) var wristAlerts = UserDefaults.standard.bool(forKey: "wristAlerts")
  @Published private(set) var alertsDenied = false

  func setWristAlerts(_ enabled: Bool) {
    Task {
      var granted = false
      if enabled {
        granted =
          (try? await UNUserNotificationCenter.current().requestAuthorization(options: [
            .alert, .sound,
          ])) == true
      }
      alertsDenied = enabled && !granted
      wristAlerts = granted
      UserDefaults.standard.set(granted, forKey: "wristAlerts")
      updateBackgroundGPS()
    }
  }

  private func updateBackgroundGPS() {
    let authorized =
      manager.authorizationStatus == .authorizedAlways
      || manager.authorizationStatus == .authorizedWhenInUse
    manager.allowsBackgroundLocationUpdates =
      authorized && navigating && wristAlerts && guidance != nil
  }

  private func updateWatch() {
    guard guidance != nil else { return }
    guard let watchFix, abs(watchFix.timeIntervalSinceNow) < 15,
      let cue = guidance?.update(progress)
    else {
      watch.publish(.waiting)
      return
    }
    watch.publish(cue, fallback: wristAlerts)
    if cue.kind == .arrival {
      guidance = nil
      updateBackgroundGPS()
    }
  }

  private let manager = CLLocationManager()
  private var queryTask: Task<Void, Never>?
  private var routeTask: Task<Void, Never>?
  private var labels: [Endpoint: Task<Void, Never>] = [:]
  private var searchField: Endpoint?
  private var centered = false
  private var waitingForGPS = false
  private var desiredID = "shortest"

  override init() {
    let defaults = UserDefaults.standard
    preferences =
      defaults.data(forKey: "native.preferences").flatMap {
        try? JSONDecoder().decode(Preferences.self, from: $0)
      } ?? Preferences()
    showHelp = !defaults.bool(forKey: "native.intro")
    super.init()
    manager.desiredAccuracy = kCLLocationAccuracyBest
    manager.distanceFilter = 4
    manager.showsBackgroundLocationIndicator = true
    #if DEBUG && targetEnvironment(simulator)
      // Reproducible visual check without changing the simulator's GPS permissions.
      if ProcessInfo.processInfo.arguments.contains("-sampleWalk") {
        showHelp = false
        setPoint(
          Point(.init(latitude: 37.7936, longitude: -122.3965)), label: "California Street",
          field: .start)
        setPoint(
          Point(.init(latitude: 37.788, longitude: -122.407)), label: "Union Square",
          field: .destination)
        if ProcessInfo.processInfo.arguments.contains("-expanded") { sheetStop = 2 }
        return
      }
    #endif
    manager.delegate = self
  }

  func closeHelp() {
    showHelp = false
    UserDefaults.standard.set(true, forKey: "native.intro")
    locate()
  }

  func locate() {
    updateBackgroundGPS()
    switch manager.authorizationStatus {
    case .notDetermined:
      if !showHelp { manager.requestWhenInUseAuthorization() }
    case .authorizedAlways, .authorizedWhenInUse:
      manager.startUpdatingLocation()
    default:
      manager.stopUpdatingLocation()
      gps = nil
      watchFix = nil
      updateWatch()
      locationHint = "Location is off. Enter a start or pick it on the map."
    }
  }

  nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
    Task { @MainActor in self.locate() }
  }

  nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
    Task { @MainActor in
      self.watchFix = nil
      self.updateWatch()
      if self.gps == nil { self.locationHint = "GPS unavailable. Choose a starting point." }
    }
  }

  nonisolated func locationManager(
    _ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]
  ) {
    guard let fix = locations.last, fix.horizontalAccuracy >= 0,
      abs(fix.timestamp.timeIntervalSinceNow) < 60
    else { return }
    let point = Point(fix.coordinate)
    let timestamp = fix.horizontalAccuracy <= 25 ? fix.timestamp : nil
    Task { @MainActor in
      self.watchFix = timestamp
      self.receive(point)
    }
  }

  private func receive(_ point: Point) {
    gps = point
    locationHint = nil
    if navigating, let selected {
      progress = .project(point, on: selected)
      updateWatch()
      move(.follow(point))
    } else if waitingForGPS && start == nil && startText.isEmpty && end != nil {
      calculate()
    } else if !centered && picking == nil && start == nil && end == nil {
      move(.point(point))
    }
  }

  func move(_ target: CameraGoal) {
    centered = true
    camera = target
    cameraVersion += 1
  }

  func focus(_ field: Endpoint) {
    if field != searchField { dismissSearch() }
  }

  func dismissSearch() {
    queryTask?.cancel()
    suggestions = []
    searching = false
    searchField = nil
  }

  private func invalidate() {
    routeTask?.cancel()
    waitingForGPS = false
    issue = nil
    loading = false
    routes = []
    routeVersion += 1
    sheetStop = 1
  }

  func edit(_ field: Endpoint, _ text: String) {
    invalidate()
    dismissSearch()
    labels[field]?.cancel()
    if field == .start {
      start = nil
      startText = text
    } else {
      end = nil
      endText = text
    }
    if text.isEmpty {
      if field == .start && end != nil { calculate() }
      return
    }
    let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard query.count >= 3 else { return }
    searchField = field
    searching = true
    queryTask = Task {
      defer { if !Task.isCancelled { searching = false } }
      do {
        try await Task.sleep(nanoseconds: 300_000_000)
        let results = try await api.search(query, near: start ?? gps)
        try Task.checkCancellation()
        suggestions = results
        if results.isEmpty { issue = "No matches. Try another address or pick a point." }
      } catch {
        if !Task.isCancelled { issue = error.localizedDescription }
      }
    }
  }

  func choose(_ place: Place) {
    guard let field = searchField else { return }
    setPoint(place.point, label: place.name, field: field)
  }

  func beginPick(_ field: Endpoint) {
    dismissSearch()
    picking = field
  }

  func pick(_ point: Point) {
    guard let field = picking else { return }
    picking = nil
    setPoint(point, label: "Finding address…", field: field)
    labels[field] = Task {
      let label = (try? await api.address(at: point)) ?? "Dropped pin"
      guard !Task.isCancelled else { return }
      if field == .start { startText = label } else { endText = label }
    }
  }

  private func setPoint(_ point: Point, label: String, field: Endpoint) {
    dismissSearch()
    invalidate()
    labels[field]?.cancel()
    if field == .start {
      start = point
      startText = label
    } else {
      end = point
      endText = label
    }
    if end != nil { calculate() }
    if !hasTrip { move(.point(point)) }
  }

  func adjust(_ change: (inout Preferences) -> Void, keepSelection: Bool = false) {
    var value = preferences
    change(&value)
    guard value != preferences else { return }
    preferences = value
    UserDefaults.standard.set(try? JSONEncoder().encode(value), forKey: "native.preferences")
    if hasTrip { calculate(debounce: true, prefer: keepSelection ? selectedID : "comfort") }
  }

  func calculate(debounce: Bool = false, prefer: String = "shortest") {
    guard let end else { return }
    guard let origin else {
      waitingForGPS = startText.isEmpty
      issue =
        waitingForGPS
        ? "Waiting for location. You can also pick a start." : "Select a starting point."
      return
    }
    routeTask?.cancel()
    waitingForGPS = false
    desiredID = prefer
    issue = nil
    loading = true
    let settings = preferences
    routeTask = Task {
      defer { if !Task.isCancelled { loading = false } }
      do {
        if debounce { try await Task.sleep(nanoseconds: 550_000_000) }
        let values = try await api.routes(from: origin, to: end, preferences: settings)
        try Task.checkCancellation()
        routes = values
        selectedID = values.first { $0.id == desiredID }?.id ?? values[0].id
        routeVersion += 1
        if picking == nil && !debounce { move(.route) }
        #if DEBUG && targetEnvironment(simulator)
          if CommandLine.arguments.contains("-sampleWalk") && CommandLine.arguments.contains("-directions") {
            loading = false
            navigate()
          }
        #endif
      } catch {
        guard !Task.isCancelled else { return }
        routes = []
        routeVersion += 1
        issue = error.localizedDescription
      }
    }
  }

  func select(_ route: WalkRoute) {
    desiredID = route.id
    selectedID = route.id
    routeVersion += 1
    move(.route)
  }

  func navigate() {
    guard let selected, !loading, let point = gps ?? origin else { return }
    navigating = true
    guidance = WristGuidance(route: selected)
    updateBackgroundGPS()
    progress = .project(point, on: selected)
    updateWatch()
    routeVersion += 1
    move(.follow(point))
  }

  func finish() {
    navigating = false
    guidance = nil
    updateBackgroundGPS()
    watch.publish(.idle)
    sheetStop = 1
    routeVersion += 1
    move(.route)
  }
}
