import Combine
import SwiftUI

/// Die laufende Fahrt. Die Karte zeichnet `DriveMap` Bild für Bild, das Panel aktualisiert sich jede Sekunde.
struct DriveView: View {
    let trip: Trip

    @Environment(TripCoordinator.self) private var coordinator
    @Environment(\.scenePhase) private var scenePhase
    @State private var geometry: RouteGeometry
    @State private var now = Date.now
    @State private var camera = DriveCamera.follow
    @State private var panelHeight: CGFloat = 0
    @State private var confirmAbort = false

    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    init(trip: Trip) {
        self.trip = trip
        _geometry = State(initialValue: RouteGeometry(trip.routeCoordinates))
    }

    private var clock: TripClock { trip.clock }
    private var progress: Double { clock.fraction(at: now) }

    var body: some View {
        ZStack(alignment: .bottom) {
            DriveMap(
                geometry: geometry,
                clock: clock,
                destination: trip.destination,
                camera: $camera,
                bottomInset: panelHeight
            )
            .ignoresSafeArea()

            panel
                .background {
                    GeometryReader { proxy in
                        Color.clear.preference(key: PanelHeightKey.self, value: proxy.size.height)
                    }
                }
        }
        .onPreferenceChange(PanelHeightKey.self) { panelHeight = $0 }
        .overlay(alignment: .top) { cameraButtons }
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

            Text("Du kannst das iPhone sperren oder andere Apps nutzen. Die Fahrt läuft weiter.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .panelStyle()
    }

    private var cameraButtons: some View {
        ZStack {
            if camera != .follow {
                Button {
                    camera = .follow
                } label: {
                    Label("Zurück zum Auto", systemImage: "car.fill")
                        .font(.headline)
                        .foregroundStyle(.black)
                        .padding(.horizontal, 18)
                        .frame(height: 50)
                        .background(Theme.route, in: Capsule())
                        .shadow(color: .black.opacity(0.35), radius: 8, y: 2)
                }
                .accessibilityIdentifier("returnToCarButton")
                .transition(.move(edge: .top).combined(with: .opacity))
            }
            if camera != .overview {
                Button {
                    camera = .overview
                } label: {
                    Image(systemName: "map.fill")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(Theme.route)
                        .frame(width: 50, height: 50)
                        .background(.regularMaterial, in: Circle())
                        .overlay(Circle().strokeBorder(Theme.panelStroke))
                }
                .accessibilityLabel("Ganze Route")
                .accessibilityIdentifier("overviewButton")
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .frame(maxWidth: .infinity)
        .animation(.snappy, value: camera)
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    // MARK: - Ablauf

    private func tick(_ date: Date) {
        // Im Hintergrund nichts beenden: Dort zeigt die Live Activity die Ankunft an.
        guard scenePhase != .background else { return }
        coordinator.refresh(now: date)
        withAnimation(.linear(duration: 1)) { now = date }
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
