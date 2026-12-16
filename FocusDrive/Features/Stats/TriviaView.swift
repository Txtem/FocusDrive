import SwiftUI

/// Liste aller Länder mit je einem Ring aus drei Stufen. Besuchte Länder stehen oben.
struct TriviaContent: View {
    let countries: [Country]
    /// Gefahrene Meter je besuchtem Land.
    let distances: [String: Double]
    let onSelect: (Country) -> Void

    private var visited: [Country] {
        countries
            .filter { distances[$0.code] != nil }
            .sorted { (distances[$0.code] ?? 0) > (distances[$1.code] ?? 0) }
    }

    private var unvisited: [Country] {
        countries.filter { distances[$0.code] == nil }
    }

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 10) {
            levelCard
                .padding(.bottom, 8)

            if !visited.isEmpty {
                sectionTitle("Deine Länder")
                ForEach(visited) { row($0) }
            }
            sectionTitle(visited.isEmpty ? "Alle Länder" : "Noch nicht besucht")
                .padding(.top, visited.isEmpty ? 0 : 12)
            ForEach(unvisited) { row($0) }

            Text("Grenzen: Natural Earth, vereinfacht. Kilometer je Land sind aus deinen Routen berechnet.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .padding(.top, 8)
        }
        .padding(16)
    }

    /// Erklärt die Stufen und zählt die Länder, die sie erreicht haben.
    private var levelCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Drei Stufen je Land")
                .font(.headline)
            ForEach(CountryLevel.allCases, id: \.self) { level in
                let count = distances.values.filter { $0 >= level.requiredDistance }.count
                HStack(spacing: 12) {
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(Theme.level(level))
                        .frame(width: 20, height: 20)
                    Text(level.title)
                    Spacer()
                    Text("\(count) \(count == 1 ? "Land" : "Länder")")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                .font(.subheadline)
                .accessibilityElement(children: .combine)
            }
        }
        .cardStyle()
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
            .accessibilityAddTraits(.isHeader)
    }

    private func row(_ country: Country) -> some View {
        let progress = CountryProgress(distance: distances[country.code])
        return Button {
            onSelect(country)
        } label: {
            HStack(spacing: 14) {
                CountryRing(flag: country.flag, progress: progress, size: 50)
                VStack(alignment: .leading, spacing: 3) {
                    Text(country.name)
                        .font(.headline)
                        .foregroundStyle(progress.level == nil ? .secondary : .primary)
                    Text(progress.summary)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .multilineTextAlignment(.leading)
            .contentShape(Rectangle())
            .cardStyle()
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(country.name), \(progress.summary)")
        .accessibilityIdentifier("country-\(country.code)")
    }
}

extension CountryProgress {
    /// "812 km · noch 1.188 km bis Stufe 3"
    var summary: String {
        guard let distance else { return "Noch nicht besucht" }
        guard let next = nextLevel else { return "\(Format.distance(distance)) · alle Stufen erreicht" }
        return "\(Format.distance(distance)) · noch \(Format.distance(next.requiredDistance - distance)) bis Stufe \(next.rawValue)"
    }
}

/// Drei Abschnitte, einer je Stufe. Sie füllen sich nacheinander im Uhrzeigersinn.
struct CountryRing: View {
    let flag: String
    let progress: CountryProgress
    let size: CGFloat

    private static let gap = 0.035

    var body: some View {
        ZStack {
            Text(flag)
                .font(.system(size: size * 0.46))
                .opacity(progress.level == nil ? 0.45 : 1)
            ZStack {
                ForEach(CountryLevel.allCases, id: \.self) { level in
                    segment(level)
                }
            }
            .rotationEffect(.degrees(-90))
            .padding(size * 0.05)
        }
        .frame(width: size, height: size)
    }

    @ViewBuilder
    private func segment(_ level: CountryLevel) -> some View {
        let start = Double(level.rawValue - 1) / 3 + Self.gap / 2
        let length = 1.0 / 3 - Self.gap
        let fill = progress.fill(of: level)
        Circle()
            .trim(from: start, to: start + length)
            .stroke(Color.white.opacity(0.16), lineWidth: size * 0.1)
        if fill > 0, let reached = progress.level {
            Circle()
                .trim(from: start, to: start + length * max(fill, 0.04))
                .stroke(Theme.level(reached), lineWidth: size * 0.1)
        }
    }
}

/// Ring auf der Weltkarte, mit dunklem Grund, damit er sich vom Land abhebt.
struct CountryMapRing: View {
    let country: Country
    let progress: CountryProgress
    let isSelected: Bool

    private var size: CGFloat {
        if isSelected { return 56 }
        return progress.level == nil ? 34 : 46
    }

    var body: some View {
        CountryRing(flag: country.flag, progress: progress, size: size)
            .padding(4)
            .background(Theme.sheet.opacity(0.85), in: Circle())
            .overlay(Circle().strokeBorder(Color.white.opacity(isSelected ? 0.7 : 0), lineWidth: 1.5))
    }
}

/// Fortschritt des angetippten Landes.
struct CountryDetailCard: View {
    let country: Country
    let progress: CountryProgress
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 14) {
                CountryRing(flag: country.flag, progress: progress, size: 62)
                VStack(alignment: .leading, spacing: 2) {
                    Text(country.name)
                        .font(.headline)
                        .lineLimit(2)
                        .accessibilityIdentifier("countryTitle")
                    Text(progress.distance.map { "\(Format.distance($0)) gefahren" } ?? "Noch nicht besucht")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("countryDistance")
                }
                Spacer(minLength: 0)
                Button(action: onClose) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Schließen")
            }
            ForEach(CountryLevel.allCases, id: \.self) { level in
                levelRow(level)
            }
        }
    }

    private func levelRow(_ level: CountryLevel) -> some View {
        let reached = progress.fill(of: level) >= 1
        return HStack(spacing: 10) {
            Image(systemName: reached ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(reached ? Theme.level(level) : Color.secondary)
            Text(level.title)
                .foregroundStyle(reached ? Color.primary : Color.secondary)
            Spacer()
            if !reached, level == progress.nextLevel, let distance = progress.distance {
                Text("noch \(Format.distance(level.requiredDistance - distance))")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
        .font(.subheadline)
    }
}
