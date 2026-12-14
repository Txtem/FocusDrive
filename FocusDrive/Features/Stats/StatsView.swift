import Charts
import SwiftData
import SwiftUI

struct StatsView: View {
    @Query(sort: \Trip.startedAt) private var trips: [Trip]
    @State private var period: StatsPeriod = .day

    var body: some View {
        let records = trips.map(\.record)
        let summary = Stats.summary(trips: records, now: .now, calendar: .current)

        NavigationStack {
            ScrollView {
                if summary.arrivedCount + summary.abortedCount == 0 {
                    ContentUnavailableView(
                        "Noch keine Statistik",
                        systemImage: "chart.bar",
                        description: Text("Nach deiner ersten Fahrt siehst du hier Fokuszeit, Kilometer und Serien.")
                    )
                    .padding(.top, 80)
                } else {
                    VStack(spacing: 14) {
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                            StatTile(title: "Fokuszeit", value: Format.duration(summary.totalFocus), systemImage: "timer", id: "statFocus")
                            StatTile(title: "Kilometer", value: Format.distance(summary.totalDistance), systemImage: "road.lanes", id: "statDistance")
                            StatTile(title: "Fahrten", value: "\(summary.arrivedCount)", systemImage: "car.fill", id: "statTrips")
                            StatTile(title: "Besuchte Orte", value: "\(summary.placesVisited)", systemImage: "mappin.and.ellipse", id: "statPlaces")
                        }

                        streakCard(summary)
                        FocusChartCard(trips: records, period: $period)
                        if let longest = summary.longestTrip {
                            longestTripCard(longest)
                        }
                        abortCard(summary)
                    }
                    .padding(16)
                }
            }
            .navigationTitle("Statistik")
        }
    }

    private func streakCard(_ summary: StatsSummary) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 14) {
                Image(systemName: "flame.fill")
                    .font(.system(size: 30))
                    .foregroundStyle(summary.currentStreak > 0 ? Theme.route : Color.secondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(Format.days(summary.currentStreak))
                        .font(.title2.bold().monospacedDigit())
                        .accessibilityIdentifier("currentStreak")
                    Text("Aktuelle Serie")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(Format.days(summary.longestStreak))
                        .font(.title3.bold().monospacedDigit())
                        .accessibilityIdentifier("longestStreak")
                    Text("Längste Serie")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Text("Ein Tag zählt, wenn du an ihm irgendwo angekommen bist.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .cardStyle()
    }

    private func longestTripCard(_ trip: TripRecord) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Längste Fahrt", systemImage: "trophy.fill")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text("\(trip.start.name) → \(trip.destination.name)")
                .font(.headline)
                .accessibilityIdentifier("longestTrip")
            Text("\(Format.duration(trip.plannedDuration)) · \(Format.distance(trip.distance)) · \(Format.date(trip.endedAt ?? trip.startedAt))")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()
    }

    private func abortCard(_ summary: StatsSummary) -> some View {
        let finished = summary.arrivedCount + summary.abortedCount
        return HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
                Label("Abbruchquote", systemImage: "xmark.octagon")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("\(summary.abortedCount) von \(finished) \(finished == 1 ? "Fahrt" : "Fahrten") abgebrochen")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text(summary.abortRate.map(Format.percent) ?? "–")
                .font(.title2.bold().monospacedDigit())
                .accessibilityIdentifier("abortRate")
        }
        .cardStyle()
    }
}

/// Fokuszeit je Zeitraum als Balkendiagramm. Eine Datenreihe, daher keine Legende;
/// Antippen oder Ziehen zeigt den Wert eines Balkens in der Überschrift.
struct FocusChartCard: View {
    let trips: [TripRecord]
    @Binding var period: StatsPeriod
    @State private var selection: Date?

    private let calendar = Calendar.current

    var body: some View {
        let buckets = Stats.focusBuckets(trips: trips, period: period, now: .now, calendar: calendar)
        let selected = selection.flatMap { date in
            buckets.first { calendar.isDate(date, equalTo: $0.start, toGranularity: period.component) }
        }
        let total = buckets.reduce(0) { $0 + $1.seconds }

        VStack(alignment: .leading, spacing: 14) {
            Text("Fokuszeit")
                .font(.headline)

            Picker("Zeitraum", selection: $period) {
                ForEach(StatsPeriod.allCases) { period in
                    Text(period.title).tag(period)
                }
            }
            .pickerStyle(.segmented)

            VStack(alignment: .leading, spacing: 2) {
                Text(Format.duration(selected?.seconds ?? total))
                    .font(.title2.bold().monospacedDigit())
                    .accessibilityIdentifier("chartValue")
                Text(selected.map { caption(for: $0.start) } ?? rangeCaption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Chart(buckets) { bucket in
                BarMark(
                    x: .value("Zeitraum", bucket.start, unit: period.component),
                    y: .value("Stunden", bucket.seconds / 3_600),
                    width: .ratio(0.72)
                )
                .cornerRadius(4)
                .foregroundStyle(selected == nil || selected?.start == bucket.start ? Theme.route : Theme.route.opacity(0.3))
                .accessibilityLabel(Text(caption(for: bucket.start)))
                .accessibilityValue(Text(Format.duration(bucket.seconds)))
            }
            .chartXSelection(value: $selection)
            .chartYAxis {
                AxisMarks(position: .leading) { value in
                    AxisGridLine()
                        .foregroundStyle(Color.white.opacity(0.08))
                    AxisValueLabel {
                        if let hours = value.as(Double.self) {
                            Text(hoursLabel(hours))
                        }
                    }
                }
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: period.component, count: axisStride)) { _ in
                    AxisValueLabel(format: axisFormat)
                }
            }
            .frame(height: 200)
            .accessibilityIdentifier("focusChart")
        }
        .cardStyle()
        .onChange(of: period) {
            selection = nil
        }
    }

    private var axisStride: Int {
        switch period {
        case .day: return 3
        case .week: return 3
        case .month: return 2
        }
    }

    private var axisFormat: Date.FormatStyle {
        switch period {
        case .day, .week:
            return .dateTime.day().month(.abbreviated).locale(Format.locale)
        case .month:
            return .dateTime.month(.abbreviated).locale(Format.locale)
        }
    }

    private var rangeCaption: String {
        switch period {
        case .day: return "Letzte 14 Tage"
        case .week: return "Letzte 12 Wochen"
        case .month: return "Letzte 12 Monate"
        }
    }

    private func caption(for start: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Format.locale
        switch period {
        case .day:
            formatter.setLocalizedDateFormatFromTemplate("EEEEdMMMM")
            return formatter.string(from: start)
        case .week:
            formatter.setLocalizedDateFormatFromTemplate("dMMMM")
            return "Woche ab \(formatter.string(from: start))"
        case .month:
            formatter.setLocalizedDateFormatFromTemplate("MMMMyyyy")
            return formatter.string(from: start)
        }
    }

    private func hoursLabel(_ hours: Double) -> String {
        if hours == 0 { return "0" }
        let number = hours.formatted(.number.precision(.fractionLength(0...1)).locale(Format.locale))
        return "\(number) Std."
    }
}

struct StatTile: View {
    let title: String
    let value: String
    let systemImage: String
    let id: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: systemImage)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.title2.bold().monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .accessibilityIdentifier(id)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()
    }
}
