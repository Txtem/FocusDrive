import Combine
import MapKit
import SwiftUI

/// Die laufende Fahrt: Das Auto fährt die gespeicherte Route ab.
/// Jede Sekunde wird alles aus den Zeitstempeln neu berechnet; die Bewegung dazwischen animiert SwiftUI.
struct DriveView: View {
    let trip: Trip

    @Environment(TripCoordinator.self) private var coordinator
    @State private var geometry: RouteGeometry
    @State private var now = Date.now
    @State private var follow = true
    @State private var camera: MapCameraPosition = .automatic
    @State private var followDistance: Double = 2_500
    @State private var carHeading: Double = 0
    @State private var panelHeight: CGFloat = 0
    @State private var confirmAbort = false

    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    init(trip: Trip) {
        self.trip = trip
        _geometry = State(initialValue: RouteGeometry(trip.routeCoordinates))
        // Im Zeitraffer weiter herauszoomen, damit die Karte beim schnellen Fahren nachladen kann.
        _followDistance = State(initialValue: 2_500 * max(1, trip.timeScale).squareRoot())
    }

    private var clock: TripClock { trip.clock }
    private var progress: Double { clock.fraction(at: now) }

    var body: some View {
        let split = geometry.split(atFraction: progress)
        let position = geometry.position(atFraction: progress)

        ZStack(alignment: .bottom) {
            Map(position: $camera, interactionModes: [.pan, .zoom]) {
                MapPolyline(coordinates: split.remaining.map(\.cl))
                    .stroke(Theme.route, style: StrokeStyle(lineWidth: 7, lineCap: .round, lineJoin: .round))
                if split.traveled.count >= 2 {
                    MapPolyline(coordinates: split.traveled.map(\.cl))
                        .stroke(Color.white.opacity(0.35), style: StrokeStyle(lineWidth: 7, lineCap: .round, lineJoin: .round))
                }
                Marker(trip.destinationName, systemImage: "flag.checkered", coordinate: trip.destination.coordinate.cl)
                    .tint(Theme.route)
                Annotation("", coordinate: position.coordinate.cl, anchor: .center) {
                    CarMarker()
                        .rotationEffect(.degrees(carHeading))
                        .accessibilityIdentifier("car")
                }
            }
            .mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll))
            .onMapCameraChange(frequency: .onEnd) { context in
                if follow {
                    followDistance = min(max(context.camera.distance, 600), 150_000)
                }
            }
            .safeAreaPadding(.bottom, panelHeight)
            .ignoresSafeArea(.keyboard)

            panel
                .background {
                    GeometryReader { proxy in
                        Color.clear.preference(key: PanelHeightKey.self, value: proxy.size.height)
                    }
                }
        }
        .onPreferenceChange(PanelHeightKey.self) { panelHeight = $0 }
        .overlay(alignment: .topTrailing) { cameraToggle }
        .onAppear {
            now = .now
            carHeading = geometry.position(atFraction: clock.fraction(at: now)).heading
            updateCamera(animated: false)
        }
        .onReceive(ticker) { date in
            tick(date)
        }
        .confirmationDialog("Fahrt abbrechen?", isPresented: $confirmAbort, titleVisibility: .visible) {
            Button("Abbrechen und in \(trip.startName) bleiben", role: .destructive) {
                coordinator.abort()
            }
            Button("Weiterfahren", role: .cancel) {}
        } message: {
            Text("Die Fahrt wird als abgebrochen gespeichert. Du bleibst in \(trip.startName).")
        }
    }

    // MARK: - Panel

    private var panel: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Unterwegs nach")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(trip.destinationName)
                        .font(.headline)
                        .lineLimit(1)
                }
                Spacer()
                if trip.timeScale > 1 {
                    Text("Zeitraffer \(Int(trip.timeScale))×")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Theme.warning)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Theme.warning.opacity(0.18), in: Capsule())
                }
            }

            if let task = trip.task {
                Label(task, systemImage: "text.book.closed.fill")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            Text(Format.countdown(clock.remainingTime(at: now)))
                .font(.system(size: 56, weight: .bold, design: .rounded).monospacedDigit())
                .contentTransition(.numericText(countsDown: true))
                .transaction { $0.animation = .snappy(duration: 0.3) }
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("remainingTime")

            ProgressView(value: progress)
                .tint(Theme.route)

            HStack(spacing: 0) {
                StatColumn(value: Format.distance(clock.remainingDistance(at: now)), title: "Restkilometer", id: "remainingDistance")
                Divider().frame(height: 36)
                StatColumn(value: Format.clock(clock.plannedArrival), title: "Ankunft", id: "arrivalTime")
                Divider().frame(height: 36)
                StatColumn(value: "\(Int((progress * 100).rounded(.down))) %", title: "Geschafft", id: "progressPercent")
            }
            // Zahlen springen ohne Überblendung, sonst verschwimmen sie bei der Sekunden-Animation.
            .transaction { $0.animation = nil }

            Button(role: .destructive) {
                confirmAbort = true
            } label: {
                Text("Fahrt abbrechen")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .accessibilityIdentifier("abortTripButton")

            Text("Sperren ist erlaubt. Wechselst du die App, wird die Fahrt nach 30 Sekunden abgebrochen.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .panelStyle()
    }

    private var cameraToggle: some View {
        Button {
            follow.toggle()
            updateCamera(animated: true)
        } label: {
            Image(systemName: follow ? "map.fill" : "location.north.line.fill")
                .font(.title3.weight(.semibold))
                .foregroundStyle(Theme.route)
                .frame(width: 50, height: 50)
                .background(.regularMaterial, in: Circle())
                .overlay(Circle().strokeBorder(Theme.panelStroke))
        }
        .accessibilityLabel(follow ? "Gesamtansicht" : "Auto folgen")
        .accessibilityIdentifier("cameraToggle")
        .padding(.trailing, 16)
        .padding(.top, 8)
    }

    // MARK: - Ablauf

    private func tick(_ date: Date) {
        coordinator.refresh(now: date)
        guard trip.status == .driving else { return }
        let target = geometry.position(atFraction: clock.fraction(at: date))
        withAnimation(.linear(duration: 1)) {
            now = date
            carHeading = Geo.unwrappedAngle(target.heading, near: carHeading)
            if follow {
                camera = followCamera(at: target.coordinate)
            }
        }
    }

    private func updateCamera(animated: Bool) {
        let position: MapCameraPosition
        if follow {
            position = followCamera(at: geometry.position(atFraction: progress).coordinate)
        } else if let rect = MapGeometry.rect(for: geometry.coordinates, padding: 0.12, minimumMeters: 2_000) {
            position = .rect(rect)
        } else {
            return
        }
        if animated {
            withAnimation(.easeInOut(duration: 0.8)) { camera = position }
        } else {
            camera = position
        }
    }

    private func followCamera(at coordinate: Coordinate) -> MapCameraPosition {
        .camera(MapCamera(centerCoordinate: coordinate.cl, distance: followDistance, heading: 0, pitch: 0))
    }
}

/// Auto von oben, Front zeigt nach Norden (0°).
struct CarMarker: View {
    var body: some View {
        ZStack {
            Circle()
                .fill(Theme.route.opacity(0.18))
                .frame(width: 58, height: 58)
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Theme.route)
                .frame(width: 20, height: 36)
                .shadow(color: .black.opacity(0.5), radius: 3, y: 1)
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(Color.black.opacity(0.75))
                .frame(width: 14, height: 8)
                .offset(y: -6)
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(Color.black.opacity(0.55))
                .frame(width: 14, height: 5)
                .offset(y: 11)
            HStack(spacing: 8) {
                Capsule().fill(Color.white).frame(width: 4, height: 2)
                Capsule().fill(Color.white).frame(width: 4, height: 2)
            }
            .offset(y: -17)
        }
        .frame(width: 58, height: 58)
    }
}
