import SwiftUI

enum Theme {
    /// Bernstein: Route, Ziel, Hauptaktionen.
    static let route = Color(red: 1.0, green: 0.69, blue: 0.125)
    /// Mintgrün: Start und aktueller Standort.
    static let start = Color(red: 0.30, green: 0.85, blue: 0.62)
    static let warning = Color(red: 1.0, green: 0.45, blue: 0.35)
    static let panelStroke = Color.white.opacity(0.08)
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
}
