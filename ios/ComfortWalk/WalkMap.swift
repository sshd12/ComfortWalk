import MapKit
import SwiftUI

extension UIColor {
  static let comfortRoute = UIColor { traits in
    traits.userInterfaceStyle == .dark
      ? UIColor(red: 0.35, green: 0.83, blue: 0.46, alpha: 1)
      : UIColor(red: 0.06, green: 0.48, blue: 0.23, alpha: 1)
  }

  static let trail = UIColor { traits in
    traits.userInterfaceStyle == .dark
      ? UIColor(red: 0.51, green: 0.70, blue: 1.0, alpha: 1)
      : UIColor(red: 0.12, green: 0.29, blue: 0.78, alpha: 1)
  }
}

extension Color {
  static let trail = Color(uiColor: .trail)
}

extension WalkRoute {
  var tint: UIColor {
    switch id {
    case "comfort": return .comfortRoute
    case "balanced": return .systemPurple
    default: return .systemBlue
    }
  }
}

struct WalkMap: UIViewRepresentable {
  @ObservedObject var store: WalkStore
  var topInset: CGFloat
  var panelHeight: CGFloat
  var panelWidth: CGFloat

  func makeCoordinator() -> Coordinator { Coordinator(store) }

  func makeUIView(context: Context) -> MKMapView {
    let map = MKMapView()
    map.mapType = .mutedStandard
    map.isPitchEnabled = false
    map.isRotateEnabled = true
    map.showsCompass = true
    map.delegate = context.coordinator
    map.setRegion(
      MKCoordinateRegion(
        center: .init(latitude: 37.7749, longitude: -122.4194),
        latitudinalMeters: 5200, longitudinalMeters: 5200), animated: false)
    let tap = UITapGestureRecognizer(
      target: context.coordinator, action: #selector(Coordinator.tap(_:)))
    tap.cancelsTouchesInView = false
    map.addGestureRecognizer(tap)
    return map
  }

  func updateUIView(_ map: MKMapView, context: Context) {
    let coordinator = context.coordinator
    if map.showsUserLocation != (store.gps != nil) { map.showsUserLocation = store.gps != nil }
    if coordinator.version != store.routeVersion {
      coordinator.version = store.routeVersion
      coordinator.draw(map)
    }
    let picking = store.picking != nil
    let bottom = picking ? 0 : panelHeight
    let left = picking ? 0 : panelWidth
    let top = store.navigating ? 110 : (picking ? 44 : 128)
    let margins = UIEdgeInsets(
      top: topInset + CGFloat(top), left: left + 6,
      bottom: store.navigating ? 98 : bottom, right: 6)
    let resized = coordinator.margins != margins || coordinator.size != map.bounds.size
    if coordinator.margins != margins {
      map.layoutMargins = margins
      coordinator.margins = margins
    }
    guard !picking, let target = store.camera,
      coordinator.camera != store.cameraVersion || (resized && store.selected != nil)
    else { return }
    let alreadyFollowing = coordinator.following
    coordinator.following = store.navigating
    coordinator.size = map.bounds.size
    coordinator.camera = store.cameraVersion
    switch target {
    case .point(let p), .follow(let p):
      // Follow GPS without undoing a two-finger rotation or pinch.
      if store.navigating && alreadyFollowing {
        map.setCenter(p.coordinate, animated: true)
      } else {
        let camera = MKMapCamera(
          lookingAtCenter: p.coordinate,
          fromDistance: store.navigating ? 380 : 1600,
          pitch: 0, heading: map.camera.heading)
        map.setCamera(camera, animated: true)
      }
    case .route:
      guard let route = store.selected else { return }
      let rect = MKPolyline(coordinates: route.path, count: route.path.count).boundingMapRect
      // MapKit already accounts for layoutMargins. Only add room for the pin heads.
      let padding = UIEdgeInsets(top: 52, left: 32, bottom: 34, right: 32)
      map.setVisibleMapRect(rect.insetBy(dx: -60, dy: -60), edgePadding: padding, animated: true)
    }
  }

  @MainActor final class Coordinator: NSObject, MKMapViewDelegate {
    let store: WalkStore
    var version = -1
    var camera = -1
    var following = false
    var size: CGSize = .zero
    var margins: UIEdgeInsets = .zero
    init(_ store: WalkStore) { self.store = store }

    @objc func tap(_ gesture: UITapGestureRecognizer) {
      guard let map = gesture.view as? MKMapView else { return }
      if store.picking != nil {
        store.pick(Point(map.convert(gesture.location(in: map), toCoordinateFrom: map)))
      } else {
        map.window?.endEditing(true)
        store.dismissSearch()
      }
    }

    func draw(_ map: MKMapView) {
      map.removeOverlays(map.overlays)
      map.removeAnnotations(map.annotations.filter { !($0 is MKUserLocation) })
      func pin(_ point: Point?, _ title: String) {
        guard let point else { return }
        let item = MKPointAnnotation()
        item.coordinate = point.coordinate
        item.title = title
        map.addAnnotation(item)
      }
      pin(store.start, "Start")
      pin(store.end, "Destination")
      guard let route = store.selected else { return }
      func line(_ coords: [CLLocationCoordinate2D], _ kind: String) {
        guard coords.count > 1 else { return }
        let poly = MKPolyline(coordinates: coords, count: coords.count)
        poly.title = kind
        map.addOverlay(poly, level: .aboveRoads)
      }
      if !store.navigating {
        for alternative in store.routes where alternative.id != route.id {
          line(alternative.path, "alternate")
        }
      }
      line(route.path, "outline")
      line(route.path, "walk")
      for (a, b) in zip(route.elevationProfile, route.elevationProfile.dropFirst()) where b.steep {
        line([a.coordinate, b.coordinate].compactMap(WalkRoute.coordinate), "steep")
      }
      for point in route.crosswalks { pin(point, "Crossing") }
    }

    func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
      guard let line = overlay as? MKPolyline else { return MKOverlayRenderer(overlay: overlay) }
      let renderer = MKPolylineRenderer(polyline: line)
      renderer.lineCap = .round
      renderer.lineJoin = .round
      renderer.lineWidth = 6
      switch line.title {
      case "outline":
        renderer.strokeColor = .white
        renderer.lineWidth = 10
      case "alternate":
        renderer.strokeColor = .systemGray
        renderer.lineWidth = 4
      case "steep": renderer.strokeColor = .systemOrange
      default: renderer.strokeColor = store.selected?.tint
      }
      return renderer
    }

    func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
      guard let pin = annotation as? MKPointAnnotation else { return nil }
      if pin.title == "Crossing" {
        let dot = MKAnnotationView(annotation: annotation, reuseIdentifier: nil)
        dot.frame.size = CGSize(width: 10, height: 10)
        dot.backgroundColor = .systemPink
        dot.layer.cornerRadius = 5
        dot.layer.borderWidth = 1.5
        dot.layer.borderColor = UIColor.white.cgColor
        dot.isEnabled = false
        dot.displayPriority = .defaultLow
        return dot
      }
      let marker = MKMarkerAnnotationView(annotation: annotation, reuseIdentifier: nil)
      marker.markerTintColor = pin.title == "Start" ? .trail : .systemRed
      marker.glyphImage = UIImage(systemName: pin.title == "Start" ? "figure.walk" : "flag.fill")
      marker.displayPriority = .required
      return marker
    }
  }
}
