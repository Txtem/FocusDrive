import Foundation

/// Packt Routenkoordinaten kompakt als Binärdaten (je Punkt 2 × Float64, little endian).
/// So muss die Gesamtkarte keine Route neu berechnen.
enum RouteCoding {
    static let bytesPerPoint = 16

    static func encode(_ coordinates: [Coordinate]) -> Data {
        var data = Data(capacity: coordinates.count * bytesPerPoint)
        for c in coordinates {
            withUnsafeBytes(of: c.latitude.bitPattern.littleEndian) { data.append(contentsOf: $0) }
            withUnsafeBytes(of: c.longitude.bitPattern.littleEndian) { data.append(contentsOf: $0) }
        }
        return data
    }

    static func decode(_ data: Data) -> [Coordinate] {
        let count = data.count / bytesPerPoint
        guard count > 0 else { return [] }
        var result: [Coordinate] = []
        result.reserveCapacity(count)
        data.withUnsafeBytes { raw in
            for i in 0..<count {
                let offset = i * bytesPerPoint
                let lat = UInt64(littleEndian: raw.loadUnaligned(fromByteOffset: offset, as: UInt64.self))
                let lon = UInt64(littleEndian: raw.loadUnaligned(fromByteOffset: offset + 8, as: UInt64.self))
                result.append(Coordinate(latitude: Double(bitPattern: lat), longitude: Double(bitPattern: lon)))
            }
        }
        return result
    }
}
