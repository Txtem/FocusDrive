import ActivityKit
import SwiftUI
import WidgetKit

/// Sperrbildschirm und Dynamic Island während einer Fahrt.
struct DriveLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: DriveActivityAttributes.self) { context in
            LockScreenView(attributes: context.attributes, display: display(context))
                .activityBackgroundTint(Color(red: 0.05, green: 0.09, blue: 0.10).opacity(0.92))
                .activitySystemActionForegroundColor(Palette.route)
        } dynamicIsland: { context in
            let attributes = context.attributes
            let display = display(context)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    ExpandedTime(title: "Noch", alignment: .leading) {
                        RemainingTime(attributes: attributes, display: display)
                    }
                    .padding(.leading, 6)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    ExpandedTime(title: "Ankunft", alignment: .trailing) {
                        Text(attributes.arrival, style: .time)
                    }
                    .padding(.trailing, 6)
                }
                DynamicIslandExpandedRegion(.center) {
                    RouteTitle(attributes: attributes)
                        .font(.headline)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 8) {
                        RouteProgress(attributes: attributes, display: display)
                        StatusLine(attributes: attributes, display: display)
                            .font(.subheadline)
                    }
                    .padding(.horizontal, 6)
                    .padding(.top, 4)
                }
            } compactLeading: {
                CompactIcon(display: display)
            } compactTrailing: {
                CompactTrailing(attributes: attributes, display: display)
            } minimal: {
                MinimalView(attributes: attributes, display: display)
            }
            .keylineTint(display.tint)
        }
    }

    private func display(_ context: ActivityViewContext<DriveActivityAttributes>) -> DriveActivityDisplay {
        DriveActivityDisplay.resolve(
            state: context.state,
            arrival: context.attributes.arrival,
            isStale: context.isStale
        )
    }
}

// MARK: - Sperrbildschirm

private struct LockScreenView: View {
    let attributes: DriveActivityAttributes
    let display: DriveActivityDisplay

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: display.symbol)
                    .font(.title3)
                    .foregroundStyle(display.tint)
                VStack(alignment: .leading, spacing: 2) {
                    RouteTitle(attributes: attributes)
                        .font(.headline)
                    if let task = attributes.task, display == .driving {
                        Text(task)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 8)
                RemainingTime(attributes: attributes, display: display)
                    .font(.title2.weight(.semibold))
            }

            RouteProgress(attributes: attributes, display: display)

            StatusLine(attributes: attributes, display: display)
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
    let display: DriveActivityDisplay

    var body: some View {
        switch display {
        case .driving:
            Text(timerInterval: attributes.timerRange, countsDown: true)
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
        case .away(let abortAt):
            Text(timerInterval: attributes.startedAt...max(abortAt, attributes.startedAt), countsDown: true)
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
                .foregroundStyle(Palette.warning)
        case .arrived:
            Text("0:00")
                .monospacedDigit()
        case .aborted:
            Text("–")
        }
    }
}

private struct RouteProgress: View {
    let attributes: DriveActivityAttributes
    let display: DriveActivityDisplay

    var body: some View {
        Group {
            switch display {
            case .driving, .away:
                ProgressView(timerInterval: attributes.timerRange, countsDown: false) {
                    EmptyView()
                } currentValueLabel: {
                    EmptyView()
                }
            case .arrived:
                ProgressView(value: 1)
            case .aborted:
                ProgressView(value: 0)
            }
        }
        .progressViewStyle(.linear)
        .tint(display == .aborted ? Palette.warning : Palette.route)
        .accessibilityLabel("Fortschritt der Fahrt")
    }
}

private struct StatusLine: View {
    let attributes: DriveActivityAttributes
    let display: DriveActivityDisplay

    var body: some View {
        switch display {
        case .driving:
            HStack {
                Text("Ankunft \(attributes.arrival, style: .time)")
                Spacer()
                Text(Format.distance(attributes.distance))
            }
            .foregroundStyle(.secondary)
        case .away:
            Text("Zurück zu FocusDrive, sonst endet die Fahrt und du bleibst in \(attributes.start).")
                .foregroundStyle(Palette.warning)
                .lineLimit(2)
        case .arrived:
            Text("Angekommen in \(attributes.destination). Öffne FocusDrive für deine Bilanz.")
                .foregroundStyle(Palette.start)
                .lineLimit(2)
        case .aborted:
            Text("Fahrt abgebrochen. Du bleibst in \(attributes.start).")
                .foregroundStyle(Palette.warning)
                .lineLimit(2)
        }
    }
}

private struct ExpandedTime<Content: View>: View {
    let title: String
    let alignment: HorizontalAlignment
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: alignment, spacing: 2) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            content
                .font(.title3.weight(.semibold))
                .monospacedDigit()
                .lineLimit(1)
        }
    }
}

private struct CompactIcon: View {
    let display: DriveActivityDisplay

    var body: some View {
        Image(systemName: display.symbol)
            .foregroundStyle(display.tint)
            .padding(.leading, 2)
    }
}

private struct CompactTrailing: View {
    let attributes: DriveActivityAttributes
    let display: DriveActivityDisplay

    var body: some View {
        switch display {
        case .driving, .away:
            RemainingTime(attributes: attributes, display: display)
                .font(.system(size: 15, weight: .semibold))
                .frame(width: 58, alignment: .trailing)
        case .arrived:
            Image(systemName: "checkmark")
                .foregroundStyle(Palette.start)
        case .aborted:
            Image(systemName: "xmark")
                .foregroundStyle(Palette.warning)
        }
    }
}

private struct MinimalView: View {
    let attributes: DriveActivityAttributes
    let display: DriveActivityDisplay

    var body: some View {
        switch display {
        case .driving:
            ProgressView(timerInterval: attributes.timerRange, countsDown: false) {
                EmptyView()
            } currentValueLabel: {
                Image(systemName: "car.fill")
                    .font(.system(size: 9))
            }
            .progressViewStyle(.circular)
            .tint(Palette.route)
        default:
            Image(systemName: display.symbol)
                .foregroundStyle(display.tint)
        }
    }
}

private extension DriveActivityDisplay {
    var symbol: String {
        switch self {
        case .driving: return "car.fill"
        case .away: return "exclamationmark.triangle.fill"
        case .arrived: return "flag.checkered"
        case .aborted: return "xmark.octagon.fill"
        }
    }

    var tint: Color {
        switch self {
        case .driving: return Palette.route
        case .away, .aborted: return Palette.warning
        case .arrived: return Palette.start
        }
    }
}
