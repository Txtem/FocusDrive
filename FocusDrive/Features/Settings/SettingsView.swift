import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    #if DEBUG
    @AppStorage(DebugSettings.timeLapseKey) private var timeLapse = false
    #endif

    private let hasPasscode = DeviceSecurity.hasPasscode

    var body: some View {
        NavigationStack {
            Form {
                Section("So funktioniert's") {
                    rule("Die Fahrzeit der echten Route ist deine Fokuszeit.", systemImage: "timer")
                    rule("Nur wenn du ankommst, wechselt dein Standort.", systemImage: "mappin.and.ellipse")
                    rule("Keine Pause. Abbrechen geht jederzeit, dann bleibst du am Start.", systemImage: "xmark.octagon")
                    rule("Sperren ist erlaubt. 30 Sekunden in einer anderen App brechen die Fahrt ab.", systemImage: "lock.iphone")
                }

                Section {
                    HStack {
                        Label("Gerätecode", systemImage: hasPasscode ? "lock.fill" : "lock.open")
                        Spacer()
                        Text(hasPasscode ? "Gesetzt" : "Nicht gesetzt")
                            .foregroundStyle(hasPasscode ? Theme.start : Theme.warning)
                    }
                } header: {
                    Text("Sperr-Erkennung")
                } footer: {
                    Text(hasPasscode
                         ? "iOS meldet das Sperren über den Datenschutz, etwa 10 Sekunden danach. Deshalb kommt eine Warnung manchmal erst nach einigen Sekunden."
                         : "Ohne Gerätecode meldet iOS das Sperren nicht. FocusDrive kann Sperren und App-Wechsel dann nur schätzen und kann sich irren.")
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
