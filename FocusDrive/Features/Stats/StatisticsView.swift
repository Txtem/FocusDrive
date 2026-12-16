import MapKit
import SwiftData
import SwiftUI

/// Alle angekommenen Fahrten auf einer Karte, darüber das hochziehbare Blatt mit Zahlen und Trivia.
/// Die Routen kommen aus den gespeicherten Koordinaten; hier wird nichts neu berechnet.
struct StatisticsView: View {
    @Query(sort: \Trip.startedAt) private var trips: [Trip]
    @Environment(RouteLibrary.self) private var library

    @State private var page: Page = .overview
    @State private var detent: SheetDetent = .collapsed
    @State private var sheetHeight: CGFloat = 0
    @State private var selectedTripID: UUID?
    @State private var selectedCountryCode: String?
    @State private var camera: MapCameraPosition = .region(MapGeometry.defaultRegion)
    @State private var visibleRegion: MKCoordinateRegion?
    @State private var framedPage: Page?
    @State private var showList = false

    enum Page: String, CaseIterable, Identifiable {
        case overview = "Übersicht"
        case trivia = "Trivia"

        var id: String { rawValue }
    }

    /// So nah (in Bildschirmpunkten) muss ein Tipp an einer Route liegen.
    private static let tapTolerance: CGFloat = 24

    private var arrived: [Trip] { trips.filter { $0.status == .arrived } }
    private var arrivedIDs: [UUID] { arrived.map(\.id) }
    private var current: Place? { LocationRule.currentPlace(trips: trips.map(\.record)) }
    private var selectedTrip: Trip? { arrived.first { $0.id == selectedTripID } }
    private var selectedCountry: Country? { selectedCountryCode.flatMap { library.atlas?[$0] } }

    var body: some View {
        let distances = library.distances(of: arrived)

        GeometryReader { proxy in
            ZStack {
                map(distances: distances)
                    .safeAreaPadding(.bottom, mapInset(available: proxy.size.height))
                    .overlay(alignment: .topTrailing) { listButton }

                BottomSheet(detent: $detent, collapsedHeight: $sheetHeight, contentID: page) {
                    header(distances: distances)
                } content: {
                    sheetContent(distances: distances)
                }
            }
        }
        .toolbarBackground(.visible, for: .tabBar)
        .sheet(isPresented: $showList) {
            TripListSheet(trips: Array(arrived.reversed())) { id in
                show(tripID: id)
            }
        }
        .task(id: arrivedIDs) {
            await library.loadLines(of: arrived)
            frameIfNeeded()
            await library.loadCountries(of: arrived)
            frameIfNeeded()
        }
        .onChange(of: page) {
            selectedTripID = nil
            selectedCountryCode = nil
            framedPage = nil
            frameIfNeeded()
        }
        .onChange(of: detent) {
            if detent == .full {
                selectedTripID = nil
                selectedCountryCode = nil
            }
        }
    }

    @ViewBuilder
    private func sheetContent(distances: [String: Double]) -> some View {
        switch page {
        case .overview:
            StatsContent(records: trips.map(\.record))
        case .trivia:
            TriviaContent(countries: library.atlas?.countries ?? [], distances: distances) { country in
                show(country)
            }
        }
    }

    /// Platz, den die Karte unten freihält. Ist das Blatt ganz oben, sieht man sie nicht.
    private func mapInset(available: CGFloat) -> CGFloat {
        (detent == .full ? SheetDetent.half : detent).height(collapsed: sheetHeight, available: available)
    }

    // MARK: - Karte

    private func map(distances: [String: Double]) -> some View {
        MapReader { proxy in
            Map(position: $camera, interactionModes: [.pan, .zoom]) {
                if page == .overview {
                    routeContent
                } else {
                    countryContent(distances: distances)
                }
            }
            .mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll))
            .mapControls {
                MapScaleView()
            }
            .onMapCameraChange(frequency: .onEnd) { context in
                visibleRegion = context.region
            }
            .onTapGesture(coordinateSpace: .local) { point in
                if page == .overview {
                    selectRoute(at: point, proxy: proxy)
                } else {
                    selectCountry(at: point, proxy: proxy)
                }
            }
        }
    }

    @MapContentBuilder
    private var routeContent: some MapContent {
        ForEach(arrived, id: \.id) { trip in
            if let line = library.lines[trip.id] {
                MapPolyline(coordinates: line)
                    .stroke(
                        selectedTripID == nil || selectedTripID == trip.id ? Theme.route : Theme.route.opacity(0.3),
                        style: StrokeStyle(lineWidth: trip.id == selectedTripID ? 7 : 4, lineCap: .round, lineJoin: .round)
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

    /// Besuchte Länder in Gelb, je nach Stufe heller. Beim Heranzoomen erscheinen die Ringe.
    @MapContentBuilder
    private func countryContent(distances: [String: Double]) -> some MapContent {
        ForEach(drawnShapes(distances: distances)) { shape in
            MapPolygon(shape.polygon)
                .foregroundStyle(fillColor(of: shape.code, distances: distances))
                .stroke(
                    strokeColor(of: shape.code, distances: distances),
                    lineWidth: shape.code == selectedCountryCode ? 2.5 : 1
                )
                .mapOverlayLevel(level: .aboveRoads)
        }
        ForEach(ringCountries(distances: distances)) { country in
            Annotation(country.name, coordinate: country.center.cl, anchor: .center) {
                ring(of: country, distances: distances)
            }
            .annotationTitles(.hidden)
        }
    }

    private func ring(of country: Country, distances: [String: Double]) -> some View {
        Button {
            withAnimation(.snappy) { selectedCountryCode = country.code }
        } label: {
            CountryMapRing(
                country: country,
                progress: CountryProgress(distance: distances[country.code]),
                isSelected: country.code == selectedCountryCode
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(country.name)
        .accessibilityIdentifier("ring-\(country.code)")
    }

    private func fillColor(of code: String, distances: [String: Double]) -> Color {
        guard let level = CountryProgress(distance: distances[code]).level else { return Color.white.opacity(0.1) }
        return Theme.level(level).opacity(0.6)
    }

    private func strokeColor(of code: String, distances: [String: Double]) -> Color {
        guard let level = CountryProgress(distance: distances[code]).level else { return Color.white.opacity(0.6) }
        return Theme.level(level)
    }

    private func drawnShapes(distances: [String: Double]) -> [CountryShape] {
        var codes = distances.keys.sorted()
        if let selectedCountryCode, distances[selectedCountryCode] == nil {
            codes.append(selectedCountryCode)
        }
        return codes.flatMap { library.shapes(of: $0) }
    }

    /// Besuchte Länder zeigen ihren Ring schon auf Kontinent-Ebene, die übrigen erst näher dran.
    private func ringCountries(distances: [String: Double]) -> [Country] {
        guard let atlas = library.atlas, let region = visibleRegion else { return [] }
        let span = region.span.longitudeDelta
        return atlas.countries.filter { country in
            if country.code == selectedCountryCode { return true }
            let visited = distances[country.code] != nil
            let limit: Double
            if country.isTiny {
                limit = visited ? 12 : 3
            } else {
                limit = visited ? 60 : 25
            }
            return span < limit
                && abs(country.center.latitude - region.center.latitude) < region.span.latitudeDelta * 0.6
                && abs(country.center.longitude - region.center.longitude) < span * 0.6
        }
    }

    @ViewBuilder
    private var listButton: some View {
        if page == .overview, !arrived.isEmpty {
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

    // MARK: - Kopf des Blatts

    private func header(distances: [String: Double]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Picker("Ansicht", selection: $page) {
                ForEach(Page.allCases) { page in
                    Text(page.rawValue).tag(page)
                }
            }
            .pickerStyle(.segmented)

            if let selectedTrip {
                TripDetailCard(trip: selectedTrip) {
                    withAnimation(.snappy) { selectedTripID = nil }
                }
            } else if let selectedCountry {
                CountryDetailCard(
                    country: selectedCountry,
                    progress: CountryProgress(distance: distances[selectedCountry.code])
                ) {
                    withAnimation(.snappy) { selectedCountryCode = nil }
                }
            } else if page == .trivia {
                summary(
                    "\(distances.count) \(distances.count == 1 ? "Land" : "Länder") besucht",
                    hint: "Tippe auf ein Land oder zieh die Liste hoch.",
                    id: "triviaSummary"
                )
            } else if arrived.isEmpty {
                summary(
                    "Noch keine Fahrten",
                    hint: "Jede Fahrt, bei der du ankommst, erscheint hier als Route.",
                    id: "overviewSummary"
                )
            } else {
                summary(
                    "\(arrived.count) \(arrived.count == 1 ? "Fahrt" : "Fahrten") · \(Format.distance(arrived.reduce(0) { $0 + $1.distance }))",
                    hint: "Tippe auf eine Route oder zieh die Statistik hoch.",
                    id: "overviewSummary"
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func summary(_ title: String, hint: String, id: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.headline)
                .accessibilityIdentifier(id)
            Text(detent == .full ? "Zieh nach unten, um die Karte zu sehen." : hint)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: - Ausschnitt und Auswahl

    /// Richtet die Karte einmal je Ansicht aus, sobald die Daten da sind.
    private func frameIfNeeded() {
        guard framedPage != page else { return }
        var coordinates: [Coordinate]
        var minimumMeters = 20_000.0
        switch page {
        case .overview:
            coordinates = arrived.compactMap { library.lines[$0.id] }.flatMap { $0 }.map { Coordinate($0) }
            if coordinates.isEmpty, !arrived.isEmpty { return }
            if let current { coordinates.append(current.coordinate) }
        case .trivia:
            guard let atlas = library.atlas else { return }
            let distances = library.distances(of: arrived)
            if distances.isEmpty, !arrived.isEmpty { return }
            coordinates = distances.keys.compactMap { atlas[$0] }.flatMap { $0.corners }
            minimumMeters = 900_000
        }
        framedPage = page
        guard let rect = MapGeometry.rect(for: coordinates, padding: 0.15, minimumMeters: minimumMeters) else { return }
        move(to: rect)
    }

    private func move(to rect: MKMapRect) {
        withAnimation(.easeInOut(duration: 0.8)) {
            camera = .rect(rect)
        }
    }

    private func selectRoute(at point: CGPoint, proxy: MapProxy) {
        var bestID: UUID?
        var bestDistance = CGFloat.infinity
        for id in arrivedIDs {
            var previous: CGPoint?
            for coordinate in library.lines[id] ?? [] {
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
            selectedTripID = bestDistance <= Self.tapTolerance ? bestID : nil
        }
    }

    private func selectCountry(at point: CGPoint, proxy: MapProxy) {
        guard let atlas = library.atlas, let coordinate = proxy.convert(point, from: .local) else { return }
        let country = atlas.country(at: Coordinate(coordinate))
        withAnimation(.snappy) { selectedCountryCode = country?.code }
    }

    /// Aus der Liste gewählt: Blatt einklappen und das Land auf der Karte zeigen.
    private func show(_ country: Country) {
        withAnimation(.snappy) {
            selectedCountryCode = country.code
            detent = .collapsed
        }
        guard let rect = MapGeometry.rect(for: country.corners, padding: 0.15, minimumMeters: 30_000) else { return }
        move(to: rect)
    }

    private func show(tripID: UUID) {
        withAnimation(.snappy) {
            selectedTripID = tripID
            detent = .collapsed
        }
        guard let line = library.lines[tripID],
              let rect = MapGeometry.rect(for: line.map { Coordinate($0) }, padding: 0.2, minimumMeters: 5_000) else { return }
        move(to: rect)
    }
}
