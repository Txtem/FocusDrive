import SwiftUI

/// Details zu einer angetippten Route.
struct TripDetailCard: View {
    let trip: Trip
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(trip.startName) → \(trip.destinationName)")
                        .font(.headline)
                        .lineLimit(2)
                        .accessibilityIdentifier("detailTitle")
                    Text(Format.date(trip.endedAt ?? trip.startedAt))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Schließen")
            }
            HStack(spacing: 0) {
                StatColumn(value: Format.distance(trip.distance), title: "Strecke", id: "detailDistance")
                Divider().frame(height: 36)
                StatColumn(value: Format.duration(trip.plannedDuration), title: "Fokuszeit", id: "detailDuration")
            }
            Label(trip.task ?? "Keine Aufgabe notiert", systemImage: "text.book.closed.fill")
                .font(.subheadline)
                .foregroundStyle(trip.task == nil ? .tertiary : .secondary)
        }
    }
}

struct TripListSheet: View {
    let trips: [Trip]
    let onSelect: (UUID) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List(trips, id: \.id) { trip in
                Button {
                    onSelect(trip.id)
                    dismiss()
                } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("\(trip.startName) → \(trip.destinationName)")
                            .foregroundStyle(.primary)
                        Text("\(Format.date(trip.endedAt ?? trip.startedAt)) · \(Format.distance(trip.distance)) · \(Format.duration(trip.plannedDuration))")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .accessibilityIdentifier("tripRow")
            }
            .listStyle(.plain)
            .navigationTitle("Deine Fahrten")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

struct CurrentLocationDot: View {
    var body: some View {
        ZStack {
            Circle()
                .fill(Theme.start.opacity(0.25))
                .frame(width: 34, height: 34)
            Circle()
                .fill(Theme.start)
                .frame(width: 16, height: 16)
                .overlay(Circle().strokeBorder(Color.white, lineWidth: 3))
        }
        .accessibilityLabel("Dein Standort")
    }
}
