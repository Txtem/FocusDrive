import SwiftUI

/// Abschluss nach Ankunft oder Abbruch.
struct TripResultView: View {
    let result: FinishedTrip
    let onDone: () -> Void

    @State private var appeared = false

    private var arrived: Bool { result.kind == .arrived }

    private var title: String {
        arrived ? "Angekommen in \(result.destination)!" : "Fahrt abgebrochen"
    }

    private var message: String {
        switch result.kind {
        case .arrived:
            return "\(result.destination) ist jetzt dein Standort. Von hier startet deine nächste Fahrt."
        case .abortedManually:
            return "Du bleibst in \(result.start)."
        case .abortedLeftApp:
            return "Du warst länger als 30 Sekunden in einer anderen App. Du bleibst in \(result.start)."
        }
    }

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: arrived ? "flag.checkered.circle.fill" : "xmark.octagon.fill")
                .font(.system(size: 68))
                .foregroundStyle(arrived ? Theme.route : Theme.warning)
                .padding(.top, 28)

            Text(title)
                .font(.title.bold())
                .multilineTextAlignment(.center)
                .accessibilityIdentifier("resultTitle")

            Text(message)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 0) {
                StatColumn(value: Format.distance(arrived ? result.distance : 0), title: "Gefahren", id: "resultDistance")
                Divider().frame(height: 36)
                StatColumn(value: Format.duration(result.focusTime), title: "Fokuszeit", id: "resultFocus")
            }
            .opacity(arrived ? 1 : 0.6)

            if let task = result.task {
                Label(task, systemImage: "text.book.closed.fill")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)

            Button(action: onDone) {
                Text("Weiter")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .accessibilityIdentifier("resultDoneButton")
        }
        .padding(24)
        .presentationDetents([.fraction(0.62), .large])
        .presentationDragIndicator(.visible)
        .sensoryFeedback(arrived ? .success : .warning, trigger: appeared)
        .onAppear { appeared = true }
    }
}
