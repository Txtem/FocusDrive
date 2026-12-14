import SwiftUI

/// Vorschau vor dem Losfahren: Strecke, Fokuszeit, Ankunft und die optionale Aufgabe.
struct RoutePreview: View {
    let route: PlannedRoute
    @Binding var task: String
    @FocusState private var taskFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 0) {
                stat(title: "Strecke", value: Format.distance(route.distance), id: "routeDistance")
                Divider().frame(height: 36)
                stat(title: "Fokuszeit", value: Format.duration(route.expectedTravelTime), id: "routeDuration")
                Divider().frame(height: 36)
                TimelineView(.periodic(from: .now, by: 30)) { context in
                    stat(title: "Ankunft", value: Format.clock(context.date.addingTimeInterval(route.expectedTravelTime)), id: "routeArrival")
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
                // Phase 2: Fahrt starten
            } label: {
                Label("Losfahren", systemImage: "car.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(true)
            .accessibilityIdentifier("startTripButton")

            Text("Losfahren kommt in Phase 2.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func stat(title: String, value: String, id: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.title3.weight(.bold).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .accessibilityIdentifier(id)
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}
