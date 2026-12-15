import ActivityKit
import SwiftUI
import WidgetKit

/// Sperrbildschirm und Dynamic Island während einer Fahrt.
struct DriveLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: DriveActivityAttributes.self) { context in
            LockScreenView(attributes: context.attributes, arrived: context.isStale)
                .german()
                .activityBackgroundTint(Color(red: 0.05, green: 0.09, blue: 0.10).opacity(0.92))
                .activitySystemActionForegroundColor(Palette.route)
        } dynamicIsland: { context in
            let attributes = context.attributes
            // Der Inhalt läuft zur Ankunftszeit ab (staleDate). Das klappt auch, wenn die App nicht läuft.
            let arrived = context.isStale
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: statusSymbol(arrived))
                        .font(.title2)
                        .foregroundStyle(statusColor(arrived))
                        .padding(.leading, 8)
                        .padding(.top, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    RemainingTime(attributes: attributes, arrived: arrived)
                        .font(.title2.weight(.semibold))
                        .frame(maxWidth: 110, alignment: .trailing)
                        .padding(.trailing, 8)
                        .german()
                }
                DynamicIslandExpandedRegion(.center) {
                    RouteTitle(attributes: attributes)
                        .font(.headline)
                        .padding(.top, 6)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 8) {
                        RouteProgress(attributes: attributes, arrived: arrived)
                        StatusLine(attributes: attributes, arrived: arrived)
                            .font(.subheadline)
                    }
                    .padding(.horizontal, 8)
                    .padding(.top, 6)
                    .german()
                }
            } compactLeading: {
                CompactIcon(arrived: arrived)
            } compactTrailing: {
                CompactTrailing(attributes: attributes, arrived: arrived)
                    .german()
            } minimal: {
                MinimalView(attributes: attributes, arrived: arrived)
            }
            .keylineTint(statusColor(arrived))
        }
    }
}

// MARK: - Sperrbildschirm

private struct LockScreenView: View {
    let attributes: DriveActivityAttributes
    let arrived: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: statusSymbol(arrived))
                    .font(.title3)
                    .foregroundStyle(statusColor(arrived))
                VStack(alignment: .leading, spacing: 2) {
                    RouteTitle(attributes: attributes)
                        .font(.headline)
                    if let task = attributes.task, !arrived {
                        Text(task)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 8)
                RemainingTime(attributes: attributes, arrived: arrived)
                    .font(.title2.weight(.semibold))
            }

            RouteProgress(attributes: attributes, arrived: arrived)

            StatusLine(attributes: attributes, arrived: arrived)
                .font(.subheadline)
        }
        .padding(16)
        .foregroundStyle(.white)
    }
}

// MARK: - Bausteine

private struct RouteTitle: View {
    let attributes: DriveActivityAttributes

    var body: some View {
        Text("\(attributes.start) → \(attributes.destination)")
            .lineLimit(1)
            .minimumScaleFactor(0.8)
    }
}

/// Restzeit als Countdown, den das System selbst weiterzählt.
private struct RemainingTime: View {
    let attributes: DriveActivityAttributes
    let arrived: Bool

    var body: some View {
        if arrived {
            Text("0:00")
                .monospacedDigit()
        } else {
            Text(timerInterval: attributes.timerRange, countsDown: true)
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
        }
    }
}

private struct RouteProgress: View {
    let attributes: DriveActivityAttributes
    let arrived: Bool

    var body: some View {
        Group {
            if arrived {
                ProgressView(value: 1)
            } else {
                ProgressView(timerInterval: attributes.timerRange, countsDown: false) {
                    EmptyView()
                } currentValueLabel: {
                    EmptyView()
                }
            }
        }
        .progressViewStyle(.linear)
        .tint(Palette.route)
        .accessibilityLabel("Fortschritt der Fahrt")
    }
}

private struct StatusLine: View {
    let attributes: DriveActivityAttributes
    let arrived: Bool

    var body: some View {
        if arrived {
            Text("Angekommen in \(attributes.destination). Öffne FocusDrive für deine Bilanz.")
                .foregroundStyle(Palette.start)
                .lineLimit(2)
        } else {
            HStack {
                Text("Ankunft \(attributes.arrival, style: .time)")
                Spacer()
                Text(Format.distance(attributes.distance))
            }
            .foregroundStyle(.secondary)
        }
    }
}

private extension View {
    /// Uhrzeiten wie in der App auf Deutsch ("01:53"), unabhängig von der Systemsprache.
    func german() -> some View {
        environment(\.locale, Format.locale)
    }
}

private struct CompactIcon: View {
    let arrived: Bool

    var body: some View {
        Image(systemName: statusSymbol(arrived))
            .foregroundStyle(statusColor(arrived))
            .padding(.leading, 2)
    }
}

private struct CompactTrailing: View {
    let attributes: DriveActivityAttributes
    let arrived: Bool

    var body: some View {
        if arrived {
            Image(systemName: "checkmark")
                .foregroundStyle(Palette.start)
        } else {
            RemainingTime(attributes: attributes, arrived: arrived)
                .font(.system(size: 15, weight: .semibold))
                .frame(width: 58, alignment: .trailing)
        }
    }
}

private struct MinimalView: View {
    let attributes: DriveActivityAttributes
    let arrived: Bool

    var body: some View {
        if arrived {
            Image(systemName: statusSymbol(arrived))
                .foregroundStyle(statusColor(arrived))
        } else {
            ProgressView(timerInterval: attributes.timerRange, countsDown: false) {
                EmptyView()
            } currentValueLabel: {
                Image(systemName: "car.fill")
                    .font(.system(size: 9))
            }
            .progressViewStyle(.circular)
            .tint(Palette.route)
        }
    }
}

private func statusSymbol(_ arrived: Bool) -> String {
    arrived ? "flag.checkered" : "car.fill"
}

private func statusColor(_ arrived: Bool) -> Color {
    arrived ? Palette.start : Palette.route
}
