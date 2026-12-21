import SwiftUI

@main
struct ComfortWalkApp: App {
  @StateObject private var store = WalkStore()
  var body: some Scene {
    WindowGroup {
      Planner(store: store).tint(.trail)
    }
  }
}

extension View {
  @ViewBuilder func crystal<S: Shape>(_ shape: S) -> some View {
    if #available(iOS 26.0, *) {
      self.glassEffect(.regular, in: shape)
    } else {
      self.background(.ultraThinMaterial, in: shape)
        .overlay(shape.stroke(.white.opacity(0.45), lineWidth: 1))
    }
  }

  func card(_ radius: CGFloat = 22) -> some View {
    crystal(RoundedRectangle(cornerRadius: radius, style: .continuous))
  }
}

struct Planner: View {
  @ObservedObject var store: WalkStore
  @FocusState private var focus: Endpoint?

  var body: some View {
    GeometryReader { geo in
      let wide = geo.size.width >= 720
      let full = geo.size.height + geo.safeAreaInsets.bottom
      let collapsed = RoutePanel.headerHeight + max(34, geo.safeAreaInsets.bottom) + 8
      let stops: [CGFloat] = [collapsed, max(150, full * 0.48), full - 4]
      let hasPanel = !store.routes.isEmpty && !store.navigating && store.picking == nil
      ZStack(alignment: .top) {
        WalkMap(
          store: store, topInset: geo.safeAreaInsets.top,
          panelHeight: hasPanel && !wide ? min(stops[1], stops[store.sheetStop]) : 0,
          panelWidth: hasPanel && wide && store.sheetStop != 0 ? 390 : 0
        )
        .ignoresSafeArea()
        if let field = store.picking {
          HStack {
            Text("Tap to set your \(field.rawValue)").font(.subheadline.weight(.medium))
            Button("Cancel") { store.picking = nil }.frame(height: 44)
          }.padding(.horizontal, 16).crystal(Capsule())
        } else if store.navigating, let route = store.selected {
          NavigationHUD(store: store, route: route)
        } else {
          VStack(spacing: 8) {
            searchBox
            if !store.suggestions.isEmpty {
              ScrollView {
                ForEach(store.suggestions) { place in
                  Button {
                    focus = nil
                    store.choose(place)
                  } label: {
                    HStack {
                      Image(systemName: "mappin.circle.fill").foregroundColor(.trail)
                      VStack(alignment: .leading, spacing: 3) {
                        Text(place.name).font(.headline)
                        Text(place.address).font(.caption).foregroundStyle(.secondary)
                      }
                      Spacer()
                      if let origin = store.origin {
                        Text(distanceText(origin.location.distance(from: place.point.location)))
                          .font(.caption).foregroundStyle(.secondary)
                      }
                    }.lineLimit(1).padding(12).contentShape(Rectangle())
                  }.buttonStyle(.plain)
                  Divider()
                }
              }.frame(maxHeight: 340).card()
            } else if store.searching {
              ProgressView().padding(12).card()
            } else if store.loading {
              HStack {
                ProgressView()
                Text("Finding walks…")
              }.padding(12).card()
            } else if let message = store.issue
              ?? (store.startText.isEmpty ? store.locationHint : nil)
            {
              VStack {
                Text(message).font(.subheadline)
                if store.hasTrip {
                  HStack {
                    Button("Try again") { store.calculate() }
                    if store.preferences.accessible {
                      Button("Turn off step-free") { store.adjust { $0.accessible = false } }
                    }
                  }.font(.subheadline.bold())
                }
              }.padding(12).card()
            }
            HStack {
              Button {
                focus = nil
                store.showHelp = true
              } label: {
                Image(systemName: "questionmark").font(.headline).frame(width: 44, height: 44)
              }.crystal(Circle()).accessibilityLabel("About Comfort Walk")
              Spacer()
              if let point = store.gps {
                Button {
                  store.move(.point(point))
                } label: {
                  Image(systemName: "location.fill").frame(width: 44, height: 44)
                }.crystal(Circle()).accessibilityLabel("Center on my location")
              }
            }
          }
          .frame(maxWidth: wide && hasPanel ? min(520, geo.size.width - 420) : 520).padding(
            .horizontal, 12
          ).padding(.top, 4)
          .frame(maxWidth: .infinity, alignment: wide ? .topTrailing : .top)
          if hasPanel && focus == nil {
            RoutePanel(store: store, stops: stops)
              .frame(maxWidth: wide ? 390 : .infinity)
              .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
              .ignoresSafeArea(edges: .bottom)
          }
        }
      }
      .frame(width: geo.size.width, height: geo.size.height)
    }
    .onChange(of: focus) { field in
      if let field { store.focus(field) }
    }
    .sheet(isPresented: $store.showHelp, onDismiss: store.closeHelp) {
      Guide(store: store)
    }
  }

  private var searchBox: some View {
    VStack(spacing: 0) {
      field(.start)
      Divider().padding(.leading, 46)
      field(.destination)
    }.padding(.horizontal, 8).padding(.vertical, 3).card(26)
  }

  private func field(_ field: Endpoint) -> some View {
    let first = field == .start
    let text = Binding(
      get: { first ? store.startText : store.endText }, set: { store.edit(field, $0) })
    return HStack(spacing: 3) {
      Image(systemName: first ? "circle.inset.filled" : "mappin")
        .foregroundColor(first ? .trail : .orange).frame(width: 36)
      TextField(first ? "From: My location" : "Search for a destination", text: text)
        .focused($focus, equals: field).submitLabel(.search).disableAutocorrection(true)
        .onSubmit {
          if let result = store.suggestions.first { store.choose(result) }
          focus = nil
        }
      if !text.wrappedValue.isEmpty {
        Button {
          store.edit(field, "")
        } label: {
          Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary).frame(
            width: 32, height: 44)
        }.accessibilityLabel(first ? "Use my location" : "Clear destination")
      }
      Button {
        focus = nil
        store.beginPick(field)
      } label: {
        Image(systemName: "scope").font(.title3).frame(width: 44, height: 46)
      }.accessibilityLabel("Choose \(field.rawValue) on map")
    }
  }
}

struct Guide: View {
  @ObservedObject var store: WalkStore
  @State private var page = 0
  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      Image("Park").resizable().scaledToFill().frame(maxWidth: .infinity).frame(height: 125)
        .clipped()
      VStack(alignment: .leading, spacing: 16) {
        Text("Comfort Walk").font(.largeTitle.bold())
        Picker("Guide", selection: $page) {
          Text("Overview").tag(0)
          Text("How it works").tag(1)
          Text("About").tag(2)
        }.pickerStyle(.segmented)
        ScrollView {
          VStack(alignment: .leading, spacing: 20) {
            if page == 0 {
              entry(
                "scope", "Pick your walk",
                "Search for a place or tap the crosshair to choose it on the map. You can plan without GPS. Search terms and route endpoints go to online services."
              )
              entry(
                "slider.horizontal.3", "Set your preferences",
                "Adjust shade, hill effort and crossings. Step-free mode excludes stairs without a mapped ramp."
              )
              entry(
                "figure.walk", "Compare routes",
                "Choose a route and check its elevation. Tap Start for directions with the app open."
              )
            } else if page == 1 {
              entry(
                "point.topleft.down.curvedto.point.bottomright.up", "Shortest and Balanced",
                "Shortest minimizes distance. Balanced gives distance and walking effort equal weight."
              )
              entry(
                "leaf", "Comfort",
                "The planner combines distance and hill effort, discounts shaded segments and adds a cost for crossings. It may soften your preferences to avoid a large detour or climb."
              )
              let p = store.preferences
              Text(
                String(
                  format: "Effort %.0f%%  ·  Shade discount up to %.1f%%  ·  %.1f m per crossing",
                  p.effort * 100, p.discount * 100, p.penalty)
              ).font(.subheadline.bold())
            } else {
              Text("ComfortWalk helps you compare walking routes. The app uses GPS for directions. Lock screen alerts keep GPS active during your walk until arrival or End.")
                .font(.subheadline)
              Link("© OpenStreetMap contributors", destination: URL(string: "https://www.openstreetmap.org/copyright")!)
              entry(
                "map", "Map and paths",
                "Apple Maps displays routes calculated from OpenStreetMap contributors’ data. Search and address labels use Photon."
              )
              entry(
                "mountain.2", "Terrain and trees",
                "Elevation is estimated from terrain tiles. San Francisco canopy coverage is an estimate of trees, not real-time shade."
              )
              entry(
                "info.circle", "Coverage limits",
                "Missing steps, curbs and construction may affect accessibility. Step-free mode cannot guarantee access."
              )
            }
          }.frame(maxWidth: .infinity, alignment: .leading)
        }
        HStack {
          Link("Privacy policy", destination: URL(string: "https://sshd12.github.io/ComfortWalk/privacy.html")!)
          Spacer()
          Link("Help & support", destination: URL(string: "https://sshd12.github.io/ComfortWalk/")!)
        }.font(.subheadline.weight(.medium))
        Button {
          store.showHelp = false
        } label: {
          Text("Plan a walk  →").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 8)
        }.buttonStyle(.borderedProminent).buttonBorderShape(.capsule)
      }.padding(.horizontal, 22)
    }.padding(.bottom, 16).tint(.trail)
  }
  private func entry(_ icon: String, _ title: String, _ detail: String) -> some View {
    HStack(alignment: .top, spacing: 12) {
      Image(systemName: icon).foregroundColor(.trail).frame(width: 32)
      VStack(alignment: .leading, spacing: 5) {
        Text(title).font(.headline)
        Text(detail).font(.subheadline).foregroundStyle(.secondary)
      }
    }
  }
}
