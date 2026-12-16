import Foundation

/// Ein Land oder Gebiet mit seinen Grenzen (aus `countries.bin`, erzeugt mit `Tools/make_countries.js`).
struct Country: Identifiable, Sendable {
    struct Polygon: Sendable {
        /// Erster Ring außen, weitere Ringe sind Löcher. Koordinaten in 0,0001° als (Länge, Breite).
        let rings: [[SIMD2<Int32>]]
        let low: SIMD2<Int32>
        let high: SIMD2<Int32>

        init(rings: [[SIMD2<Int32>]]) {
            self.rings = rings
            var low = SIMD2<Int32>(repeating: .max)
            var high = SIMD2<Int32>(repeating: .min)
            for point in rings.first ?? [] {
                low = pointwiseMin(low, point)
                high = pointwiseMax(high, point)
            }
            self.low = low
            self.high = high
        }

        /// Größe des umgebenden Rechtecks, zum Sortieren nach Wichtigkeit.
        var extent: Double {
            Double(high.x - low.x) * Double(high.y - low.y)
        }

        func contains(_ p: SIMD2<Int32>) -> Bool {
            guard p.x >= low.x, p.x <= high.x, p.y >= low.y, p.y <= high.y else { return false }
            let x = Double(p.x), y = Double(p.y)
            var inside = false
            for ring in rings {
                guard var previous = ring.last else { continue }
                for point in ring {
                    if (point.y > p.y) != (previous.y > p.y) {
                        let t = (y - Double(point.y)) / (Double(previous.y) - Double(point.y))
                        if x < Double(point.x) + t * (Double(previous.x) - Double(point.x)) {
                            inside.toggle()
                        }
                    }
                    previous = point
                }
            }
            return inside
        }
    }

    static let scale = 10_000.0

    /// ISO-Code, z. B. "DE".
    let code: String
    let name: String
    /// Guter Platz für eine Beschriftung.
    let center: Coordinate
    /// Größte Fläche zuerst.
    let polygons: [Polygon]

    var id: String { code }

    var flag: String {
        String(String.UnicodeScalarView(code.unicodeScalars.compactMap { UnicodeScalar(0x1F1E6 + $0.value - 65) }))
    }

    /// Kleinstaaten wie Monaco oder Liechtenstein.
    var isTiny: Bool {
        guard let main = polygons.first, polygons.count < 5 else { return false }
        return max(main.high.x - main.low.x, main.high.y - main.low.y) < 4_000
    }

    /// Ecken der Hauptfläche, zum Heranzoomen.
    var corners: [Coordinate] {
        guard let main = polygons.first else { return [center] }
        return [Self.coordinate(main.low), Self.coordinate(main.high)]
    }

    static func coordinate(_ p: SIMD2<Int32>) -> Coordinate {
        Coordinate(latitude: Double(p.y) / scale, longitude: Double(p.x) / scale)
    }

    static func point(_ c: Coordinate) -> SIMD2<Int32> {
        SIMD2(Int32((c.longitude * scale).rounded()), Int32((c.latitude * scale).rounded()))
    }

    func contains(_ point: SIMD2<Int32>) -> Bool {
        polygons.contains { $0.contains(point) }
    }
}

/// Alle Länder, offline. Beantwortet, in welchem Land ein Ort liegt und wie viele Kilometer
/// einer Route auf welches Land entfallen.
struct CountryAtlas: Sendable {
    let countries: [Country]
    private let indexByCode: [String: Int]

    /// Wird beim ersten Zugriff geladen. Am besten außerhalb des Hauptthreads anstoßen.
    static let shared: CountryAtlas = {
        guard let url = Bundle.main.url(forResource: "countries", withExtension: "bin"),
              let data = try? Data(contentsOf: url) else { return CountryAtlas(countries: []) }
        return CountryAtlas(data: data)
    }()

    /// Abtastung der Route in Metern.
    private static let sampleLength = 500.0
    /// Kürzere Stücke in einem Land sind meist Ungenauigkeiten der Grenze, etwa bei Straßen am Grenzfluss.
    static let minimumStretch = 2_000.0

    init(countries: [Country]) {
        self.countries = countries
        indexByCode = Dictionary(uniqueKeysWithValues: countries.enumerated().map { ($1.code, $0) })
    }

    init(data: Data) {
        var reader = ByteReader(bytes: [UInt8](data))
        let count = reader.unsigned()
        var countries: [Country] = []
        countries.reserveCapacity(count)
        for _ in 0..<count {
            let code = reader.text(length: 2)
            let name = reader.text(length: reader.unsigned())
            let latitude = Double(reader.signed()) / Country.scale
            let longitude = Double(reader.signed()) / Country.scale
            let polygons = (0..<reader.unsigned()).map { _ in
                Country.Polygon(rings: (0..<reader.unsigned()).map { _ in
                    var point = SIMD2<Int32>(0, 0)
                    return (0..<reader.unsigned()).map { _ in
                        point.x += Int32(reader.signed())
                        point.y += Int32(reader.signed())
                        return point
                    }
                })
            }
            countries.append(Country(
                code: code,
                name: name,
                center: Coordinate(latitude: latitude, longitude: longitude),
                polygons: polygons.sorted { $0.extent > $1.extent }
            ))
        }
        self.init(countries: countries)
    }

    subscript(code: String) -> Country? {
        indexByCode[code].map { countries[$0] }
    }

    func country(at coordinate: Coordinate) -> Country? {
        index(at: coordinate, hint: nil).map { countries[$0] }
    }

    /// Gefahrene Meter je Land (ISO-Code).
    func distances(along route: [Coordinate]) -> [String: Double] {
        let geometry = RouteGeometry(route)
        guard geometry.length > 0, !countries.isEmpty else { return [:] }
        let steps = max(1, Int((geometry.length / Self.sampleLength).rounded(.up)))
        let step = geometry.length / Double(steps)

        var stretches: [(index: Int, length: Double)] = []
        var leading = 0.0
        for i in 0..<steps {
            let coordinate = geometry.position(atDistance: (Double(i) + 0.5) * step).coordinate
            if let index = index(at: coordinate, hint: stretches.last?.index) {
                if stretches.last?.index == index {
                    stretches[stretches.count - 1].length += step
                } else {
                    stretches.append((index, step))
                }
            } else if stretches.isEmpty {
                leading += step
            } else {
                // Brücke, Tunnel oder Fähre: zählt zum letzten Land.
                stretches[stretches.count - 1].length += step
            }
        }
        guard !stretches.isEmpty else { return [:] }
        stretches[0].length += leading

        var result: [String: Double] = [:]
        for stretch in mergingShort(stretches) {
            result[countries[stretch.index].code, default: 0] += stretch.length
        }
        return result
    }

    /// Schlägt sehr kurze Stücke dem längeren Nachbarstück zu, außer in Kleinstaaten.
    private func mergingShort(_ input: [(index: Int, length: Double)]) -> [(index: Int, length: Double)] {
        var stretches = input
        while stretches.count > 1 {
            let candidates = stretches.indices.filter {
                stretches[$0].length < Self.minimumStretch && !countries[stretches[$0].index].isTiny
            }
            guard let i = candidates.min(by: { stretches[$0].length < stretches[$1].length }) else { break }
            let before = i > 0 ? stretches[i - 1].length : -1
            let after = i + 1 < stretches.count ? stretches[i + 1].length : -1
            let target = before >= after ? i - 1 : i + 1
            stretches[target].length += stretches[i].length
            stretches.remove(at: i)
            if i > 0, i < stretches.count, stretches[i - 1].index == stretches[i].index {
                stretches[i - 1].length += stretches[i].length
                stretches.remove(at: i)
            }
        }
        return stretches
    }

    private func index(at coordinate: Coordinate, hint: Int?) -> Int? {
        let point = Country.point(coordinate)
        if let hint, countries[hint].contains(point) { return hint }
        return countries.firstIndex { $0.contains(point) }
    }
}

/// Liest die kompakten Zahlen (Varint, vorzeichenbehaftete im Zickzack-Format).
private struct ByteReader {
    let bytes: [UInt8]
    var position = 0

    mutating func unsigned() -> Int {
        var value = 0
        var shift = 0
        while position < bytes.count {
            let byte = bytes[position]
            position += 1
            value |= Int(byte & 127) << shift
            if byte < 128 { break }
            shift += 7
        }
        return value
    }

    mutating func signed() -> Int {
        let value = unsigned()
        return value & 1 == 1 ? -(value >> 1) - 1 : value >> 1
    }

    mutating func text(length: Int) -> String {
        let end = min(position + length, bytes.count)
        defer { position = end }
        return String(decoding: bytes[position..<end], as: UTF8.self)
    }
}

/// Die drei Stufen je Land.
enum CountryLevel: Int, CaseIterable, Comparable {
    case visited = 1
    case explorer
    case expert

    /// Nötige Strecke in Metern. Für die erste Stufe genügt es, dort gewesen zu sein.
    var requiredDistance: Double {
        switch self {
        case .visited: return 0
        case .explorer: return 500_000
        case .expert: return 2_000_000
        }
    }

    var title: String {
        switch self {
        case .visited: return "Dort gewesen"
        case .explorer: return "500 km gefahren"
        case .expert: return "2.000 km gefahren"
        }
    }

    static func < (a: CountryLevel, b: CountryLevel) -> Bool { a.rawValue < b.rawValue }
}

/// Fortschritt in einem Land. `distance` ist nil, solange man nie dort war.
struct CountryProgress: Equatable {
    var distance: Double?

    var level: CountryLevel? {
        guard let distance else { return nil }
        return CountryLevel.allCases.last { distance >= $0.requiredDistance }
    }

    /// Füllstand des Ring-Abschnitts einer Stufe, 0…1.
    func fill(of level: CountryLevel) -> Double {
        guard let distance else { return 0 }
        guard let previous = CountryLevel(rawValue: level.rawValue - 1) else { return 1 }
        let span = level.requiredDistance - previous.requiredDistance
        return min(max((distance - previous.requiredDistance) / span, 0), 1)
    }

    var nextLevel: CountryLevel? {
        CountryLevel.allCases.first { fill(of: $0) < 1 }
    }
}
