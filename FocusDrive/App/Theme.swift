import SwiftUI

enum Theme {
    /// Bernstein: Route, Ziel, Hauptaktionen.
    static let route = Palette.route
    /// Mintgrün: Start und aktueller Standort.
    static let start = Palette.start
    static let warning = Palette.warning
    static let panelStroke = Color.white.opacity(0.08)
    /// Hintergrund des hochgezogenen Blatts.
    static let sheet = Color(red: 0.075, green: 0.075, blue: 0.085)

    /// Ein Gelbton je Länder-Stufe: je höher, desto heller.
    static func level(_ level: CountryLevel) -> Color {
        switch level {
        case .visited: return Color(red: 0.72, green: 0.49, blue: 0.06)
        case .explorer: return Color(red: 1.0, green: 0.75, blue: 0.16)
        case .expert: return Color(red: 1.0, green: 0.93, blue: 0.50)
        }
    }
}

/// Gemeinsamer Kartenstil für die schwebenden Panels über der Karte.
struct PanelBackground: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(Theme.panelStroke))
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
    }
}

extension View {
    func panelStyle() -> some View {
        modifier(PanelBackground())
    }

    /// Karte in Listen und der Statistik.
    func cardStyle() -> some View {
        padding(16)
            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Theme.panelStroke))
    }
}

/// Höhe des schwebenden Panels, damit die Karte darunter Platz freihält.
struct PanelHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

/// Großer Wert mit Beschriftung darunter, z. B. "282 km / Strecke".
struct StatColumn: View {
    let value: String
    let title: String
    var id: String? = nil

    var body: some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.title3.weight(.bold).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .accessibilityIdentifier(id ?? title)
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}
