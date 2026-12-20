import CoreLocation
import Foundation

struct Point: Codable, Equatable {
  let lat, lon: Double
  init(_ c: CLLocationCoordinate2D) {
    lat = c.latitude
    lon = c.longitude
  }
  var coordinate: CLLocationCoordinate2D { .init(latitude: lat, longitude: lon) }
  var location: CLLocation { CLLocation(latitude: lat, longitude: lon) }
}

struct Place: Decodable, Identifiable {
  var id: String
  var name, address: String
  let latitude, longitude: Double
  var point: Point { Point(.init(latitude: latitude, longitude: longitude)) }
}

struct Preferences: Codable, Equatable {
  var shade = 0.5
  var hills = 0.5
  var crossings = 0.0
  var accessible = false
  var effort: Double { 0.4 + 0.6 * hills }
  var discount: Double { 0.5 * shade }
  var penalty: Double { 150 * crossings }
}

struct ProfileSample: Decodable {
  let distanceMeters, elevationMeters: Double
  let steep: Bool
  let coordinate: [Double]
}

struct Maneuver: Decodable {
  let instruction, modifier, streetName: String
  let cumulativeDistanceMeters: Double
}

struct WalkRoute: Decodable, Identifiable {
  let id, label: String
  let distanceMeters, minutes, totalAscentMeters, maximumGradePercent, averageGradePercent,
    energyKJPerKg: Double
  let crosswalkCount: Int
  let treeCoverPercent, steepThresholdPercent, steepOverLimitMeters: Double?
  let canopyDataAvailable, eased: Bool?
  let samePathAs, easedReason: String?
  let coordinates: [[Double]]
  let elevationProfile: [ProfileSample]
  let maneuvers: [Maneuver]
  let crosswalks: [Point]
  var shade: Double? { canopyDataAvailable == false ? nil : treeCoverPercent }
  var path: [CLLocationCoordinate2D] { coordinates.compactMap(Self.coordinate) }
  static func coordinate(_ pair: [Double]) -> CLLocationCoordinate2D? {
    guard pair.count >= 2 else { return nil }
    let c = CLLocationCoordinate2D(latitude: pair[1], longitude: pair[0])
    return CLLocationCoordinate2DIsValid(c) ? c : nil
  }
}

struct WalkError: LocalizedError {
  let errorDescription: String?
  init(_ text: String) { errorDescription = text }
}

struct WalkAPI {
  let base: URL
  init(base: URL? = nil) {
    self.base =
      base ?? URL(string: Bundle.main.object(forInfoDictionaryKey: "ComfortWalkAPI") as! String)!
  }

  private struct Failure: Decodable { let error: String }
  private struct Response: Decodable { let routes: [WalkRoute] }
  private struct Trip: Encodable {
    let start, end: Point
    let preferences: Preferences
  }
  private struct Addresses: Decodable {
    struct Feature: Decodable {
      struct Fields: Decodable {
        let name, housenumber, street, city, locality: String?
      }
      let properties: Fields
    }
    let features: [Feature]
  }

  private func request<T: Decodable>(_ url: URL, body: Data? = nil) async throws -> T {
    guard url.scheme == "https" else { throw WalkError("The server requires HTTPS.") }
    var request = URLRequest(url: url, timeoutInterval: body == nil ? 12 : 120)
    if let body {
      request.httpMethod = "POST"
      request.httpBody = body
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    }
    let (data, response) = try await URLSession.shared.data(for: request)
    try Task.checkCancellation()
    let decoder = JSONDecoder()
    guard let status = (response as? HTTPURLResponse)?.statusCode, (200..<300).contains(status)
    else {
      let failure = try? decoder.decode(Failure.self, from: data)
      throw WalkError(failure?.error ?? "The service is unavailable. Please try again.")
    }
    return try decoder.decode(T.self, from: data)
  }

  private func url(_ endpoint: URL, _ items: [String: String]) throws -> URL {
    var parts = URLComponents(url: endpoint, resolvingAgainstBaseURL: false)
    parts?.queryItems = items.map { URLQueryItem(name: $0.key, value: $0.value) }
    guard let url = parts?.url else { throw URLError(.badURL) }
    return url
  }

  func search(_ query: String, near: Point?) async throws -> [Place] {
    var items = ["q": query]
    if let near {
      items["lat"] = String(near.lat)
      items["lon"] = String(near.lon)
    }
    let places: [Place] = try await request(url(base.appendingPathComponent("api/search"), items))
    return places.filter { CLLocationCoordinate2DIsValid($0.point.coordinate) }
  }

  func address(at point: Point) async throws -> String {
    let endpoint = URL(string: "https://photon.komoot.io/reverse")!
    let data: Addresses = try await request(
      url(
        endpoint,
        [
          "lat": String(point.lat), "lon": String(point.lon), "lang": "en", "limit": "1",
        ]))
    guard let place = data.features.first?.properties else { return "Dropped pin" }
    let line: String?
    if let number = place.housenumber, let street = place.street {
      line = number + " " + street
    } else {
      line = place.name ?? place.street
    }
    let city = place.city ?? place.locality
    let label = [line, city == line ? nil : city].compactMap { $0 }.joined(separator: ", ")
    return label.isEmpty ? "Dropped pin" : label
  }

  func routes(from start: Point, to end: Point, preferences: Preferences) async throws
    -> [WalkRoute]
  {
    let trip = Trip(start: start, end: end, preferences: preferences)
    let response: Response = try await request(
      base.appendingPathComponent("api/route"), body: JSONEncoder().encode(trip))
    let routes = response.routes.filter { $0.path.count > 1 && $0.distanceMeters > 0 }
    guard !routes.isEmpty else {
      throw WalkError("Choose two distinct points on walkable streets.")
    }
    return routes
  }
}
