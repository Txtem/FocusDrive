import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    #if DEBUG
    @AppStorage(DebugSettings.timeLapseKey) private var timeLapse = false
    #endif

    var body: some View {
        NavigationStack {
            Form {
                Section("So funktioniert's") {
                    rule("Die Fahrzeit der echten Route ist deine Fokuszeit.", systemImage: "timer")
                    rule("Nur wenn du ankommst, wechselt dein Standort.", systemImage: "mappin.and.ellipse")
                    rule("Keine Pause. Abbrechen geht jederzeit, dann bleibst du am Start.", systemImage: "xmark.octagon")
                    rule("Sperren, andere Apps, App schließen: Die Fahrt läuft immer weiter.", systemImage: "lock.iphone")
                }

                #if DEBUG
                Section {
                    Toggle("Zeitraffer 60×", isOn: $timeLapse)
                        .accessibilityIdentifier("timeLapseToggle")
                } header: {
                    Text("Entwickler")
                } footer: {
                    Text("Nur in Debug-Builds. Gilt für Fahrten, die du danach startest.")
                }
                #endif
            }
            .navigationTitle("Einstellungen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") { dismiss() }
                }
            }
        }
    }

    private func rule(_ text: String, systemImage: String) -> some View {
        Label {
            Text(text)
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: systemImage)
                .foregroundStyle(Theme.route)
        }
    }
}
