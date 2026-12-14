import MapKit
import SwiftUI

/// Ortssuche mit Autovervollständigung für Start oder Ziel.
struct SearchSheet: View {
    let target: PlaceTarget
    let near: Coordinate?
    let onSelect: (Place) -> Void

    @Environment(\.dismiss) private var dismiss
    @StateObject private var completer = SearchCompleter()
    @State private var query = ""
    @State private var isPresented = true
    @State private var resolving = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            List {
                if let errorMessage {
                    Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(Theme.warning)
                }
                ForEach(completer.results, id: \.self) { completion in
                    Button {
                        Task { await pick(completion) }
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(completion.title)
                                .foregroundStyle(.primary)
                            if !completion.subtitle.isEmpty {
                                Text(completion.subtitle)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .accessibilityIdentifier("searchResult")
                }
            }
            .listStyle(.plain)
            .overlay { emptyState }
            .overlay {
                if resolving {
                    ProgressView()
                        .controlSize(.large)
                }
            }
            .disabled(resolving)
            .searchable(
                text: $query,
                isPresented: $isPresented,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: "Stadt, Adresse oder Ort"
            )
            .navigationTitle(target == .start ? "Startpunkt" : "Ziel")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
            }
        }
        .onAppear {
            if let near { completer.bias(to: near) }
        }
        .onChange(of: query) { _, newValue in
            errorMessage = nil
            completer.update(query: newValue)
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        if query.trimmingCharacters(in: .whitespaces).isEmpty {
            ContentUnavailableView(
                target == .start ? "Wo startest du?" : "Wohin fährst du?",
                systemImage: "magnifyingglass",
                description: Text("Suche nach einer Stadt, Adresse oder Sehenswürdigkeit.")
            )
        } else if completer.failed {
            ContentUnavailableView(
                "Suche nicht möglich",
                systemImage: "wifi.exclamationmark",
                description: Text("Prüfe deine Internetverbindung.")
            )
        } else if completer.results.isEmpty && !completer.isSearching {
            ContentUnavailableView.search(text: query)
        }
    }

    private func pick(_ completion: MKLocalSearchCompletion) async {
        resolving = true
        defer { resolving = false }
        do {
            let place = try await PlaceSearch.resolve(completion)
            onSelect(place)
            dismiss()
        } catch {
            errorMessage = "Dieser Ort konnte nicht geladen werden. Versuch es noch einmal."
        }
    }
}
