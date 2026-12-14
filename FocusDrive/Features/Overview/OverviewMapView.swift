import MapKit
import SwiftData
import SwiftUI

/// Alle angekommenen Fahrten als echte Routen auf einer Karte. Die Routen kommen aus den
/// gespeicherten Koordinaten; hier wird nichts neu berechnet.
struct OverviewMapView: View {
    @Query(sort: \Trip.startedAt) private var trips: [Trip]
    @State private var lines: [UUID: [CLLocationCoordinate2D]] = [:]
    @State private var selectedID: UUID?
    @State private var camera: MapCameraPosition = .region(MapGeometry.defaultRegion)
    @State private var framed = false
    @State private var showList = false

    /// Toleranz für die vereinfachte Darstellung in Metern.
    private static let drawingTolerance: Double = 40
    /// So nah (in Bildschirmpunkten) muss ein Tipp an einer Route liegen.
    private static let tapTolerance: CGFloat = 24

    private var arrived: [Trip] { trips.filter { $0.status == .arrived } }
    private var arrivedIDs: [UUID] { arrived.map(\.id) }
    private var current: Place? { LocationRule.currentPlace(trips: trips.map(\.record)) }
    private var selected: Trip? { arrived.first { $0.id == selectedID } }

    var body: some View {
        MapReader { proxy in
            Map(position: $camera, interactionModes: [.pan, .zoom]) {
                ForEach(arrived, id: \.id) { trip in
                    if let line = lines[trip.id] {
                        MapPolyline(coordinates: line)
                            .stroke(
                                color(for: trip.id),
                                style: StrokeStyle(lineWidth: trip.id == selectedID ? 7 : 4, lineCap: .round, lineJoin: .round)
                            )
                    }
                }
                if let current {
                    Annotation(current.name, coordinate: current.coordinate.cl, anchor: .center) {
                        CurrentLocationDot()
                            .accessibilityIdentifier("currentLocation")
                    }
                }
            }
            .mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll))
            .mapControls {
                MapScaleView()
            }
            .onTapGesture(coordinateSpace: .local) { point in
                selectRoute(at: point, proxy: proxy)
            }
        }
        .safeAreaInset(edge: .bottom) {
            bottomPanel
        }
        .overlay(alignment: .topTrailing) {
            if !arrived.isEmpty {
                Button {
                    showList = true
                } label: {
                    Image(systemName: "list.bullet")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(Theme.route)
                        .frame(width: 46, height: 46)
                        .background(.regularMaterial, in: Circle())
                        .overlay(Circle().strokeBorder(Theme.panelStroke))
                }
                .accessibilityLabel("Alle Fahrten")
                .accessibilityIdentifier("tripListButton")
                .padding(.trailing, 16)
                .padding(.top, 8)
            }
        }
        .sheet(isPresented: $showList) {
            TripListSheet(trips: Array(arrived.reversed())) { id in
                select(id)
            }
        }
        .task(id: arrivedIDs) {
            await loadLines()
        }
    }

    // MARK: - Panel

    @ViewBuilder
    private var bottomPanel: some View {
        if let selected {
            TripDetailCard(trip: selected) {
                withAnimation(.snappy) { selectedID = nil }
            }
            .panelStyle()
        } else if arrived.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text("Noch keine Fahrten")
                    .font(.headline)
                Text("Jede Fahrt, bei der du ankommst, erscheint hier als Route.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .panelStyle()
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Text("\(arrived.count) \(arrived.count == 1 ? "Fahrt" : "Fahrten") · \(Format.distance(arrived.reduce(0) { $0 + $1.distance }))")
                    .font(.headline)
                    .accessibilityIdentifier("overviewSummary")
                Text("Tippe auf eine Route, um Details zu sehen.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .panelStyle()
        }
    }

    // MARK: - Routen

    private func color(for id: UUID) -> Color {
        selectedID == nil || selectedID == id ? Theme.route : Theme.route.opacity(0.3)
    }

    private func loadLines() async {
        let pending = arrived
            .filter { lines[$0.id] == nil }
            .map { (id: $0.id, coordinates: $0.routeCoordinates) }
        if !pending.isEmpty {
            let tolerance = Self.drawingTolerance
            let simplified = await Task.detached(priority: .userInitiated) {
                pending.map { (id: $0.id, coordinates: PolylineSimplifier.simplify($0.coordinates, tolerance: tolerance)) }
            }.value
            for entry in simplified {
                lines[entry.id] = entry.coordinates.map(\.cl)
            }
        }
        frameAllIfNeeded()
    }

    private func frameAllIfNeeded() {
        guard !framed else { return }
        var coordinates = lines.values.flatMap { $0 }.map { Coordinate($0) }
        if let current { coordinates.append(current.coordinate) }
        guard let rect = MapGeometry.rect(for: coordinates, padding: 0.15, minimumMeters: 20_000) else { return }
        camera = .rect(rect)
        framed = !lines.isEmpty || arrived.isEmpty
    }

    private func selectRoute(at point: CGPoint, proxy: MapProxy) {
        var bestID: UUID?
        var bestDistance = CGFloat.infinity
        for (id, line) in lines {
            var previous: CGPoint?
            for coordinate in line {
                guard let screenPoint = proxy.convert(coordinate, to: .local) else {
                    previous = nil
                    continue
                }
                if let previous {
                    let distance = ScreenGeometry.distance(from: point, toSegment: previous, screenPoint)
                    if distance < bestDistance {
                        bestDistance = distance
                        bestID = id
                    }
                }
                previous = screenPoint
            }
        }
        withAnimation(.snappy) {
            selectedID = bestDistance <= Self.tapTolerance ? bestID : nil
        }
    }

    private func select(_ id: UUID) {
        withAnimation(.snappy) { selectedID = id }
        guard let line = lines[id],
              let rect = MapGeometry.rect(for: line.map { Coordinate($0) }, padding: 0.2, minimumMeters: 5_000) else { return }
        withAnimation(.easeInOut(duration: 0.8)) {
            camera = .rect(rect)
        }
    }
}

/// Details zu einer angetippten Route.
struct TripDetailCard: View {
    let trip: Trip
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(trip.startName) → \(trip.destinationName)")
                        .font(.headline)
                        .lineLimit(2)
                        .accessibilityIdentifier("detailTitle")
                    Text(Format.date(trip.endedAt ?? trip.startedAt))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Schließen")
            }
            HStack(spacing: 0) {
                StatColumn(value: Format.distance(trip.distance), title: "Strecke", id: "detailDistance")
                Divider().frame(height: 36)
                StatColumn(value: Format.duration(trip.plannedDuration), title: "Fokuszeit", id: "detailDuration")
            }
            Label(trip.task ?? "Keine Aufgabe notiert", systemImage: "text.book.closed.fill")
                .font(.subheadline)
                .foregroundStyle(trip.task == nil ? .tertiary : .secondary)
        }
    }
}

struct TripListSheet: View {
    let trips: [Trip]
    let onSelect: (UUID) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List(trips, id: \.id) { trip in
                Button {
                    onSelect(trip.id)
                    dismiss()
                } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("\(trip.startName) → \(trip.destinationName)")
                            .foregroundStyle(.primary)
                        Text("\(Format.date(trip.endedAt ?? trip.startedAt)) · \(Format.distance(trip.distance)) · \(Format.duration(trip.plannedDuration))")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .accessibilityIdentifier("tripRow")
            }
            .listStyle(.plain)
            .navigationTitle("Deine Fahrten")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

struct CurrentLocationDot: View {
    var body: some View {
        ZStack {
            Circle()
                .fill(Theme.start.opacity(0.25))
                .frame(width: 34, height: 34)
            Circle()
                .fill(Theme.start)
                .frame(width: 16, height: 16)
                .overlay(Circle().strokeBorder(Color.white, lineWidth: 3))
        }
        .accessibilityLabel("Dein Standort")
    }
}
