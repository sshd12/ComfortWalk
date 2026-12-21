import SwiftUI

struct TopCorners: Shape {
  func path(in rect: CGRect) -> Path {
    Path(
      UIBezierPath(
        roundedRect: rect, byRoundingCorners: [.topLeft, .topRight],
        cornerRadii: CGSize(width: 28, height: 28)
      ).cgPath)
  }
}

struct RoutePanel: View {
  static let headerHeight: CGFloat = 68
  @ObservedObject var store: WalkStore
  let stops: [CGFloat]
  @GestureState private var dragging = false
  @State private var dragHeight: CGFloat?
  private let settle = Animation.interactiveSpring(response: 0.30, dampingFraction: 1)
  #if DEBUG && targetEnvironment(simulator)
    @State private var settingsOpen = CommandLine.arguments.contains("-settings")
  #else
    @State private var settingsOpen = false
  #endif

  var body: some View {
    if let route = store.selected {
      let height = dragHeight ?? stops[store.sheetStop]
      // Leave room for the home gesture only at the collapsed end of the drag.
      let clearance = max(0, stops[0] - Self.headerHeight - (height - stops[0]))
      VStack(spacing: 0) {
        VStack(spacing: 2) {
          Capsule().fill(.secondary.opacity(0.45)).frame(width: 40, height: 5)
          HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 0) {
              Text(route.label).font(.headline)
              Text("\(timeText(route.minutes)) · \(distanceText(route.distanceMeters))").font(
                .caption)
            }.lineLimit(1).minimumScaleFactor(0.8)
            Spacer()
            Button {
              snap(to: store.sheetStop == 0 ? 1 : 0)
            } label: {
              Image(systemName: store.sheetStop == 0 ? "chevron.up" : "chevron.down")
                .frame(width: 40, height: 44)
            }.accessibilityLabel(store.sheetStop == 0 ? "Show routes" : "Hide routes")
            Button {
              store.navigate()
            } label: {
              Label("Start", systemImage: "location.fill").font(.headline)
            }.buttonStyle(.borderedProminent).buttonBorderShape(.capsule).disabled(store.loading)
          }
        }
        .padding(.horizontal, 18).frame(height: Self.headerHeight).contentShape(Rectangle())
        .simultaneousGesture(handleDrag)
        // Keep the scroll view mounted so crossing the collapsed stop never
        // rebuilds its content or discards the scroll position.
        ScrollView {
          VStack(spacing: 10) {
            Toggle(
              isOn: Binding(
                get: { store.preferences.accessible },
                set: { value in
                  store.adjust({ $0.accessible = value }, keepSelection: true)
                })
            ) {
              Label("Step-free mode", systemImage: "figure.roll").font(.subheadline.bold())
            }.padding(.horizontal, 14).padding(.vertical, 8).card(16)
            DisclosureGroup(isExpanded: $settingsOpen) {
              VStack(spacing: 8) {
                let p = store.preferences
                slider("Shade", \.shade, String(format: "%.1f%% max discount", p.discount * 100))
                slider("Hill effort", \.hills, String(format: "%.0f%% weight", p.effort * 100))
                slider(
                  "Avoid crossings", \.crossings, String(format: "%.1f m penalty", p.penalty))
                Toggle(
                  "Lock screen alerts",
                  isOn: Binding(get: { store.wristAlerts }, set: store.setWristAlerts))
                Text(
                  store.alertsDenied
                    ? "Allow notifications in iPhone Settings to enable alerts."
                    : "Keep GPS on during walks and send turn and crossing notifications when iPhone is locked. Open ComfortWalk on Apple Watch for live directions."
                )
                .font(.caption).foregroundStyle(.secondary)
                Button("Reset preferences") {
                  store.adjust { $0 = Preferences(accessible: $0.accessible) }
                }
                .font(.subheadline.bold())
              }.padding(.top, 12)
            } label: {
              HStack {
                Label("Comfort route settings", systemImage: "slider.horizontal.3").font(
                  .subheadline.bold())
                if store.loading { ProgressView().controlSize(.small) }
              }
            }.padding(14).card(16)
            HStack(alignment: .top, spacing: 6) {
              ForEach(store.routes) { option in
                routeButton(option)
              }
            }
            if store.routes.count > 1
              && store.routes.dropFirst().allSatisfy({ $0.samePathAs != nil })
            {
              Text("All three routes follow the same path.").font(.caption)
            } else if let base = store.routes.first(where: { $0.id == "shortest" }),
              base.id != route.id
            {
              Text(comparison(route, base)).font(.caption.weight(.medium))
            }
            if route.eased == true {
              Text("Preferences were adjusted to stay within the route limits.").font(.caption)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 12) {
              metric("Ascent", String(format: "%.0f m", route.totalAscentMeters))
              metric("Avg grade", String(format: "%.1f%%", route.averageGradePercent))
              metric("Max grade", String(format: "%.1f%%", route.maximumGradePercent))
              metric("Energy", String(format: "%.2f kJ/kg", route.energyKJPerKg))
              metric("Tree cover", route.shade.map { String(format: "%.0f%%", $0) } ?? "No data")
              metric("Crossings", String(route.crosswalkCount))
            }.padding(.vertical, 12).card(16)
            if store.preferences.accessible {
              Text(
                "Step-free uses mapped access information. "
                  + (route.steepOverLimitMeters.map {
                    String(format: "%.0f m exceed 8.3%% grade.", $0)
                  } ?? "Slope data unavailable.")
              ).font(.footnote)
            }
            ElevationView(route: route)
            Link(
              "© OpenStreetMap contributors",
              destination: URL(string: "https://www.openstreetmap.org/copyright")!
            )
            .font(.caption)
          }.padding(.horizontal, 10).padding(.bottom, 12)
        }
        .frame(maxHeight: .infinity)
        .padding(.bottom, clearance)
        .accessibilityHidden(store.sheetStop == 0)
      }
      .frame(height: height, alignment: .top)
      .clipped().crystal(TopCorners())
      .onChange(of: dragging) { active in
        // Interrupted gestures (for example a system gesture) skip onEnded.
        if !active && dragHeight != nil { snap(to: store.sheetStop) }
      }
    }
  }

  private var handleDrag: some Gesture {
    // The handle moves with the sheet, so translation must use screen coordinates.
    DragGesture(minimumDistance: 4, coordinateSpace: .global)
      .updating($dragging) { _, state, _ in state = true }
      .onChanged { value in
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
          let proposed = stops[store.sheetStop] - value.translation.height
          dragHeight = min(stops[2], max(stops[0], proposed))
        }
      }
      .onEnded { value in
        let target = stops[store.sheetStop] - value.predictedEndTranslation.height
        let nearest = stops.indices.min { abs(stops[$0] - target) < abs(stops[$1] - target) }
        snap(to: nearest ?? store.sheetStop)
      }
  }

  private func snap(to index: Int) {
    // Release the finger and commit the new stop in the same animation.
    withAnimation(settle) {
      dragHeight = nil
      store.sheetStop = index
    }
  }

  private func slider(_ title: String, _ key: WritableKeyPath<Preferences, Double>, _ value: String)
    -> some View
  {
    VStack(spacing: 2) {
      HStack {
        Text(title).font(.subheadline.bold())
        Spacer()
        Text(value).font(.caption.monospacedDigit())
      }
      Slider(
        value: Binding(
          get: { store.preferences[keyPath: key] },
          set: { newValue in
            store.adjust { $0[keyPath: key] = newValue }
          }), in: 0...1, step: 0.05
      ).accessibilityLabel(title).accessibilityValue(value)
    }
  }

  private func metric(_ title: String, _ value: String) -> some View {
    VStack {
      Text(value).font(.subheadline.bold()).lineLimit(1).minimumScaleFactor(0.7)
      Text(title).font(.caption).foregroundStyle(.secondary)
    }
  }

  private func routeButton(_ route: WalkRoute) -> some View {
    let color = Color(uiColor: route.tint)
    let active = store.selectedID == route.id
    return Button {
      store.select(route)
    } label: {
      VStack(alignment: .leading, spacing: 5) {
        Text(route.label).font(.subheadline.bold())
        Text(timeText(route.minutes)).font(.title3.bold()).foregroundColor(color)
        Text(distanceText(route.distanceMeters)).font(.caption)
        Text("\(route.crosswalkCount) crossings").font(.caption)
          .accessibilityLabel("\(route.crosswalkCount) crossings")
      }.lineLimit(1).minimumScaleFactor(0.68).frame(maxWidth: .infinity, alignment: .leading)
        .padding(10).background(color.opacity(active ? 0.14 : 0.04))
        .clipShape(RoundedRectangle(cornerRadius: 16)).card(16)
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(active ? color : .clear, lineWidth: 2))
    }.buttonStyle(.plain).accessibilityAddTraits(active ? .isSelected : [])
  }

  private func comparison(_ route: WalkRoute, _ base: WalkRoute) -> String {
    if route.samePathAs == "shortest" { return "Same path as Shortest" }
    var parts = [
      String(format: "%+.1f min", route.minutes - base.minutes),
      String(format: "%+.0f m climb", route.totalAscentMeters - base.totalAscentMeters),
      String(format: "%+d crossings", route.crosswalkCount - base.crosswalkCount),
    ]
    if let a = route.shade, let b = base.shade {
      parts.append(String(format: "%+.1f percentage points of tree cover", a - b))
    }
    return "Compared with Shortest\n" + parts.joined(separator: " · ")
  }
}

struct ElevationView: View {
  let route: WalkRoute
  var body: some View {
    let samples = route.elevationProfile
    if let low = samples.map(\.elevationMeters).min(),
      let high = samples.map(\.elevationMeters).max(),
      samples.count > 1
    {
      VStack(spacing: 10) {
        HStack {
          Text("Elevation profile").font(.subheadline.bold())
          Spacer()
          Capsule().fill(.orange).frame(width: 17, height: 4)
          Text(String(format: "≥ %.0f%% grade", route.steepThresholdPercent ?? 10)).font(.caption)
        }
        HStack {
          Text(String(format: "%.1f–%.1f m", low, high)).font(.caption.monospacedDigit())
          Spacer()
          Text(route.label).font(.caption)
        }.foregroundStyle(.secondary)
        Canvas { context, size in
          let span = max(5, high - low)
          func xy(_ item: ProfileSample) -> CGPoint {
            CGPoint(
              x: item.distanceMeters / route.distanceMeters * size.width,
              y: size.height * (0.5 - (item.elevationMeters - (low + high) / 2) / span) * 0.9 + size
                .height * 0.05)
          }
          var area = Path()
          area.move(to: .init(x: 0, y: size.height))
          for item in samples { area.addLine(to: xy(item)) }
          area.addLine(to: .init(x: size.width, y: size.height))
          area.closeSubpath()
          context.fill(
            area,
            with: .linearGradient(
              Gradient(colors: [.trail.opacity(0.48), .trail.opacity(0.02)]), startPoint: .zero,
              endPoint: .init(x: 0, y: size.height)))
          for (a, b) in zip(samples, samples.dropFirst()) {
            var segment = Path()
            segment.move(to: xy(a))
            segment.addLine(to: xy(b))
            context.stroke(
              segment, with: .color(b.steep ? .orange : .trail),
              style: StrokeStyle(lineWidth: 3, lineCap: .round))
          }
        }.frame(height: 88)
        HStack {
          Text("0 mi")
          Spacer()
          Text(distanceText(route.distanceMeters / 2))
          Spacer()
          Text(distanceText(route.distanceMeters))
        }.font(.caption)
      }.padding(14).card(18)
    }
  }
}

struct NavigationHUD: View {
  @ObservedObject var store: WalkStore
  let route: WalkRoute
  var body: some View {
    let p = store.progress
    let remaining = max(0, route.distanceMeters - p.meters)
    VStack {
      HStack(spacing: 16) {
        Image(systemName: symbol(p)).font(.largeTitle)
        VStack(alignment: .leading, spacing: 4) {
          Text(p.offRoute ? "Off route" : p.arrived ? "Arrived" : distanceText(p.untilTurn)).font(
            .title2.bold())
          Text(
            p.offRoute
              ? "Return to the highlighted route"
              : p.arrived ? "You reached your destination" : p.next?.instruction ?? "Continue")
          if store.gps == nil { Text("Preview only · GPS unavailable").font(.caption) }
        }
        Spacer()
      }.padding(18).card()
      Spacer()
      HStack {
        VStack(alignment: .leading) {
          Text(timeText(route.minutes * remaining / route.distanceMeters)).font(.title2.bold())
          Text("\(distanceText(remaining)) · \(route.label)").font(.subheadline)
        }
        Spacer()
        Button("End") { store.finish() }.buttonStyle(.borderedProminent).tint(.red)
          .buttonBorderShape(.capsule)
      }.padding(18).card()
    }.padding(.horizontal, 12).padding(.vertical, 6)
  }

  private func symbol(_ p: WalkProgress) -> String {
    if p.offRoute { return "exclamationmark.triangle" }
    if p.arrived || p.next?.modifier == "arrive" { return "flag.fill" }
    let modifier = p.next?.modifier ?? ""
    if modifier.contains("left") { return "arrow.turn.up.left" }
    if modifier.contains("right") { return "arrow.turn.up.right" }
    return "arrow.up"
  }
}
