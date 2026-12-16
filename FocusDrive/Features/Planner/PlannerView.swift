import MapKit
import SwiftData
import SwiftUI

struct PlannerView: View {
    @Query(sort: \Trip.startedAt) private var trips: [Trip]
    @State private var model = PlannerModel()
    @State private var camera: MapCameraPosition = .region(MapGeometry.defaultRegion)
    @State private var searchTarget: PlaceTarget?
    @State private var pinDropCount = 0
    @State private var panelHeight: CGFloat = 0
    @State private var showSettings = false
    @Environment(TripCoordinator.self) private var coordinator
    @Environment(RouteLibrary.self) private var library

    private var records: [TripRecord] { trips.map(\.record) }
    private var arrived: [Trip] { trips.filter { $0.status == .arrived } }
    /// Route der letzten Fahrt, solange noch kein neues Ziel gewählt ist.
    private var lastLine: [CLLocationCoordinate2D] {
        guard model.destination == nil, let last = arrived.last else { return [] }
        return library.lines[last.id] ?? []
    }
    private var canChooseStart: Bool { LocationRule.isStartSelectable(trips: records) }
    private var start: Place? { LocationRule.startForNewTrip(trips: records, chosen: model.chosenStart) }

    private var routeKey: RouteRequestKey {
        RouteRequestKey(start: start?.coordinate, destination: model.destination?.coordinate, attempt: model.attempt)
    }

    private var frameKey: [Coordinate] {
        var key: [Coordinate] = []
        if let start { key.append(start.coordinate) }
        if let destination = model.destination { key.append(destination.coordinate) }
        if let route = model.route, let first = route.coordinates.first, let last = route.coordinates.last {
            key.append(contentsOf: [first, last, Coordinate(latitude: Double(route.coordinates.count), longitude: 0)])
        }
        if let first = lastLine.first { key.append(Coordinate(first)) }
        return key
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            map
                // Die Karte hält Platz für das Panel frei, ignoriert aber die Tastatur,
                // damit der Ausschnitt beim Tippen nicht springt.
                .safeAreaPadding(.bottom, panelHeight)
                .ignoresSafeArea(.keyboard)
            panel
                .background {
                    GeometryReader { geometry in
                        Color.clear.preference(key: PanelHeightKey.self, value: geometry.size.height)
                    }
                }
        }
        .onPreferenceChange(PanelHeightKey.self) { panelHeight = $0 }
        .overlay(alignment: .topTrailing) {
            Button {
                showSettings = true
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .frame(width: 46, height: 46)
                    .background(.regularMaterial, in: Circle())
                    .overlay(Circle().strokeBorder(Theme.panelStroke))
            }
            .accessibilityLabel("Einstellungen")
            .accessibilityIdentifier("settingsButton")
            .padding(.trailing, 16)
            .padding(.top, 8)
        }
        .sheet(isPresented: $showSettings) {
            SettingsView()
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: pinDropCount)
        .sheet(item: $searchTarget) { target in
            SearchSheet(target: target, near: start?.coordinate) { place in
                select(place, for: target)
            }
        }
        .task(id: routeKey) {
            await model.loadRoute(from: start, to: model.destination)
        }
        .task(id: arrived.map(\.id)) {
            await library.loadLines(of: arrived)
        }
        .onChange(of: frameKey, initial: true) {
            frameContent()
        }
        .onAppear(perform: applyDemoIfNeeded)
    }

    private var map: some View {
        MapReader { proxy in
            Map(position: $camera, interactionModes: [.pan, .zoom]) {
                // Frühere Fahrten, zurückhaltend im Hintergrund.
                ForEach(arrived, id: \.id) { trip in
                    if let line = library.lines[trip.id] {
                        MapPolyline(coordinates: line)
                            .stroke(Theme.route.opacity(0.4), style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round))
                    }
                }
                if !model.routeLine.isEmpty {
                    MapPolyline(coordinates: model.routeLine)
                        .stroke(Theme.route, style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))
                }
                if let start {
                    Marker(start.name, systemImage: "house.fill", coordinate: start.coordinate.cl)
                        .tint(Theme.start)
                }
                if let destination = model.destination {
                    Marker(destination.name, systemImage: "flag.checkered", coordinate: destination.coordinate.cl)
                        .tint(Theme.route)
                }
            }
            .mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll))
            .mapControls {
                MapScaleView()
            }
            .simultaneousGesture(pinDropGesture(proxy: proxy))
        }
    }

    // MARK: - Panel

    private var panel: some View {
        VStack(alignment: .leading, spacing: 14) {
            startRow
            if start != nil {
                Divider()
                destinationRow
                routeSection
            }
        }
        .panelStyle()
    }

    @ViewBuilder
    private var startRow: some View {
        if let start {
            HStack(spacing: 12) {
                PlaceIcon(systemImage: "house.fill", color: Theme.start)
                VStack(alignment: .leading, spacing: 2) {
                    Text(canChooseStart ? "Start" : "Dein Standort")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(start.name)
                        .font(.headline)
                        .lineLimit(1)
                        .accessibilityIdentifier("startName")
                }
                Spacer()
                if canChooseStart {
                    Button("Ändern") { searchTarget = .start }
                        .font(.subheadline.weight(.semibold))
                        .accessibilityIdentifier("changeStartButton")
                } else {
                    Image(systemName: "lock.fill")
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("Start ist festgelegt")
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 12) {
                Text("Wo startest du?")
                    .font(.title3.weight(.bold))
                Text("Nur bei deiner ersten Fahrt ist der Start frei wählbar. Danach startest du immer dort, wo du zuletzt angekommen bist.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    searchTarget = .start
                } label: {
                    Label("Startpunkt suchen", systemImage: "magnifyingglass")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .accessibilityIdentifier("searchStartButton")
                Text("Oder halte lange auf die Karte.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var destinationRow: some View {
        HStack(spacing: 12) {
            Button {
                searchTarget = .destination
            } label: {
                HStack(spacing: 12) {
                    PlaceIcon(systemImage: "flag.checkered", color: Theme.route)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Ziel")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(model.destination?.name ?? "Wohin geht's?")
                            .font(.headline)
                            .foregroundStyle(model.destination == nil ? .secondary : .primary)
                            .lineLimit(1)
                    }
                    Spacer()
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("searchDestinationButton")

            if model.destination != nil {
                Button {
                    model.clearDestination()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Ziel entfernen")
            }
        }
    }

    @ViewBuilder
    private var routeSection: some View {
        if model.destination == nil {
            Text("Suche ein Ziel oder halte lange auf die Karte.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        } else {
            switch model.routeState {
            case .idle, .loading:
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Route wird berechnet …")
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("routeLoading")
            case .failed(let message):
                VStack(alignment: .leading, spacing: 12) {
                    Label(message, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(Theme.warning)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("routeError")
                    Button {
                        model.retry()
                    } label: {
                        Label("Erneut versuchen", systemImage: "arrow.clockwise")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    .accessibilityIdentifier("retryButton")
                }
            case .ready(let route):
                RoutePreview(route: route, task: $model.task) {
                    startTrip(route)
                }
            }
        }
    }

    // MARK: - Aktionen

    private func select(_ place: Place, for target: PlaceTarget) {
        switch target {
        case .start:
            guard canChooseStart else { return }
            model.chosenStart = place
        case .destination:
            model.destination = place
        }
    }

    private func pinDropGesture(proxy: MapProxy) -> some Gesture {
        LongPressGesture(minimumDuration: 0.45)
            .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .local))
            .onEnded { value in
                guard case .second(true, let drag?) = value,
                      let location = proxy.convert(drag.location, from: .local) else { return }
                dropPin(at: Coordinate(location))
            }
    }

    private func dropPin(at coordinate: Coordinate) {
        let target: PlaceTarget = start == nil ? .start : .destination
        select(Place(name: "Markierter Ort", coordinate: coordinate), for: target)
        pinDropCount += 1
        Task {
            let name = await PlaceSearch.name(for: coordinate)
            model.rename(target, at: coordinate, to: name)
        }
    }

    private func frameContent() {
        var coordinates = model.route?.coordinates ?? []
        if let start { coordinates.append(start.coordinate) }
        if let destination = model.destination { coordinates.append(destination.coordinate) }
        coordinates.append(contentsOf: lastLine.map { Coordinate($0) })
        guard let rect = MapGeometry.rect(for: coordinates) else { return }
        withAnimation(.easeInOut(duration: 0.7)) {
            camera = .rect(rect)
        }
    }

    private func startTrip(_ route: PlannedRoute) {
        guard let start, let destination = model.destination else { return }
        coordinator.start(from: start, to: destination, route: route, task: model.task)
        model.reset()
    }

    private func applyDemoIfNeeded() {
        guard LaunchOptions.demoRoute, trips.isEmpty, model.destination == nil else { return }
        model.chosenStart = Place(name: "Berlin", latitude: 52.5251, longitude: 13.3694)
        model.destination = Place(name: "Hamburg", latitude: 53.5530, longitude: 10.0069)
    }
}

struct PlaceIcon: View {
    let systemImage: String
    let color: Color

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.black)
            .frame(width: 34, height: 34)
            .background(color, in: Circle())
    }
}
