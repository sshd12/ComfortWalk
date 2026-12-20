import CoreLocation
import Foundation

@main
struct WalkChecks {
  static func main() async throws {
    let json = """
      {"id":"comfort","label":"Comfort","distanceMeters":200,"minutes":2.5,
       "totalAscentMeters":4,"maximumGradePercent":5,"averageGradePercent":2,
       "energyKJPerKg":0.5,"canopyDataAvailable":false,"treeCoverPercent":0,
       "crosswalkCount":2,"coordinates":[[0,0],[0.001,0],[0.002,0]],
       "crosswalks":[{"lat":0,"lon":0.0005},{"lat":0,"lon":0.001}],"elevationProfile":[],
       "maneuvers":[{"instruction":"Turn","modifier":"right","streetName":"A","cumulativeDistanceMeters":100},
                    {"instruction":"Arrive","modifier":"arrive","streetName":"","cumulativeDistanceMeters":200}]}
      """
    let route = try JSONDecoder().decode(WalkRoute.self, from: Data(json.utf8))
    precondition(route.shade == nil && route.path[1].longitude == 0.001)
    func project(_ longitude: Double, _ latitude: Double = 0) -> WalkProgress {
      .project(Point(.init(latitude: latitude, longitude: longitude)), on: route)
    }
    var wrist = WristGuidance(route: route)
    let first = wrist.update(project(0))
    precondition(first.kind == .crossing && first.alertID == nil)
    precondition(first.expired(at: first.timestamp.addingTimeInterval(46)))
    precondition(wrist.update(project(0.0003)).alertID != nil)
    precondition(wrist.update(project(0.00031)).alertID == nil)
    let right = wrist.update(project(0.0008))
    precondition(right.kind == .right && right.crossing && right.alertID != nil)
    let encoded = try JSONEncoder().encode(right)
    let decoded = try JSONDecoder().decode(WatchCue.self, from: encoded)
    precondition(decoded == right)
    precondition(wrist.update(project(0.0009)).alertID == nil)
    precondition(wrist.update(project(0.001, 0.001)).kind == .offRoute)
    precondition(wrist.update(project(0.001, 0.001)).alertID == nil)
    precondition(wrist.update(project(0.0012)).kind == .destination)
    precondition(wrist.update(project(0.002)).alertID != nil)
    precondition(wrist.update(project(0.002)).alertID == nil)
    let leftJSON = json.replacingOccurrences(of: "right", with: "left")
    var left = WristGuidance(
      route: try JSONDecoder().decode(WalkRoute.self, from: Data(leftJSON.utf8)))
    precondition(left.update(project(0.0008)).kind == .left)
    precondition(project(0.00095).next?.instruction == "Turn")
    precondition(abs(project(0.00095).untilTurn - 5) < 0.01)
    precondition(project(0.00101).next?.instruction == "Arrive")
    precondition(project(0.002).arrived && !project(0.002, 0.001).arrived)
    precondition(project(0.001, 0.001).offRoute)
    precondition(timeText(60) == "1 hr" && timeText(0.25) == "<1 min")
    let settings = Preferences(shade: 0.9, hills: 0.1, crossings: 0.75, accessible: true)
    let roundTrip = try JSONDecoder().decode(Preferences.self, from: JSONEncoder().encode(settings))
    precondition(roundTrip == settings && settings.penalty == 112.5)
    precondition(abs(settings.effort - 0.46) < 0.0001 && settings.discount == 0.45)
    print("Swift route, directions, units and preferences passed")
    if CommandLine.arguments.contains("--live") {
      let api = WalkAPI(base: URL(string: "https://comfort-walk-660334853781.us-west1.run.app")!)
      let start = Point(.init(latitude: 37.7936, longitude: -122.3965))
      let result = try await api.search("Union Square San Francisco", near: start)
      guard let place = result.first else { throw WalkError("No results") }
      print(place.name, try await api.address(at: start))
      let routes = try await api.routes(from: start, to: place.point, preferences: settings)
      precondition(Set(routes.map(\.id)) == Set(["shortest", "balanced", "comfort"]))
      for option in routes {
        print(option.label, option.crosswalkCount, "crossings", option.maneuvers.count, "maneuvers")
      }
    }
  }
}
