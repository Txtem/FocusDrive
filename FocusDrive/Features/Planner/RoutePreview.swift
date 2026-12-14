import SwiftUI

/// Vorschau vor dem Losfahren: Strecke, Fokuszeit, Ankunft und die optionale Aufgabe.
struct RoutePreview: View {
    let route: PlannedRoute
    @Binding var task: String
    let onStart: () -> Void
    @FocusState private var taskFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 0) {
                StatColumn(value: Format.distance(route.distance), title: "Strecke", id: "routeDistance")
                Divider().frame(height: 36)
                StatColumn(value: Format.duration(route.expectedTravelTime), title: "Fokuszeit", id: "routeDuration")
                Divider().frame(height: 36)
                TimelineView(.periodic(from: .now, by: 30)) { context in
                    StatColumn(
                        value: Format.clock(context.date.addingTimeInterval(route.expectedTravelTime / DebugSettings.timeScale)),
                        title: "Ankunft",
                        id: "routeArrival"
                    )
                }
            }

            TextField("Woran arbeitest du? (optional)", text: $task)
                .focused($taskFocused)
                .submitLabel(.done)
                .onSubmit { taskFocused = false }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .accessibilityIdentifier("taskField")

            Button {
                taskFocused = false
                onStart()
            } label: {
                Label("Losfahren", systemImage: "car.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .accessibilityIdentifier("startTripButton")

            if DebugSettings.timeScale > 1 {
                Text("Zeitraffer aktiv: Die Fahrt läuft \(Int(DebugSettings.timeScale))× schneller.")
                    .font(.caption)
                    .foregroundStyle(Theme.warning)
            }
        }
    }
}
