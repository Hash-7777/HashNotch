import SwiftUI
import HashNotchKit

/// Expanded detail: internet speed as a clean row that matches the panel.
package struct NetworkDetailView: View {
    @ObservedObject var monitor: NetworkMonitor
    @ObservedObject var settings: SettingsStore
    let theme: Theme
    let style: NetworkStyle
    let period: NetworkUsagePeriod

    package var body: some View {
        // Speed, then the shape of the last half-minute, then the total. The
        // graph belongs directly under the numbers it is a picture of; the
        // total is a different question and reads as an answer to the graph if
        // it is put between them.
        VStack(alignment: .leading, spacing: 5) {
            row
            if style == .graph {
                ZStack {
                    Sparkline(values: scaled(monitor.upHistory), tint: theme.upColor)
                    Sparkline(values: scaled(monitor.downHistory), tint: theme.downColor)
                }
                .frame(width: Panel.rowWidth, height: Panel.graphHeight)
            }
            used
            byApp
        }
        // Scoped to the one value, rather than wrapped around the change that
        // produces it.
        //
        // The toggle used to sit inside `withAnimation`, which animates every
        // consequence of that transaction — and the value lives on the settings
        // store, which the whole panel and every feature in it observes. One
        // disclosure opening therefore invited unrelated views to animate their
        // own layout at the same time. Naming the value here keeps the motion
        // where it belongs.
        .animation(.snappy(duration: 0.22), value: settings.networkAppsExpanded)
    }

    private var row: some View {
        NotchRow("Internet", icon: .internet, theme: theme) {
            switch style {
            case .stacked:
                VStack(alignment: .trailing, spacing: 1) {
                    speed("arrow.up", monitor.uploadBytesPerSec, theme.upColor)
                    speed("arrow.down", monitor.downloadBytesPerSec, theme.downColor)
                }
            case .compact:
                HStack(spacing: 5) {
                    Text(Self.figure(monitor.uploadBytesPerSec))
                        .foregroundStyle(theme.textColor).monospacedDigit()
                    Text("·").foregroundStyle(theme.subtitleColor)
                    Text(Self.figure(monitor.downloadBytesPerSec))
                        .foregroundStyle(theme.textColor).monospacedDigit()
                    Text(Formatters.megabitsUnit)
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(theme.subtitleColor)
                }
            case .downloadOnly:
                speed("arrow.down", monitor.downloadBytesPerSec, theme.downColor)
            case .uploadOnly:
                speed("arrow.up", monitor.uploadBytesPerSec, theme.upColor)
            case .graph:
                // The numbers keep their row exactly as they are, and the graph
                // goes underneath. Putting the graph where the figures were
                // traded a reading you can act on for a shape you cannot — the
                // shape is context for the numbers, not a replacement.
                HStack(spacing: 12) {
                    speed("arrow.up", monitor.uploadBytesPerSec, theme.upColor)
                    speed("arrow.down", monitor.downloadBytesPerSec, theme.downColor)
                }
            case .both:
                HStack(spacing: 12) {
                    speed("arrow.up", monitor.uploadBytesPerSec, theme.upColor)
                    speed("arrow.down", monitor.downloadBytesPerSec, theme.downColor)
                }
            }
        }
    }

    /// How much has gone through, over the span the settings ask for.
    ///
    /// A block of its own rather than another row, because a total and a speed
    /// are different kinds of thing and drawing them the same way was making
    /// the second one read as a second opinion about the first. See
    /// `NetworkUsedView` for the whole of that reasoning.
    private var used: some View {
        NetworkUsedView(
            received: monitor.usage.received,
            sent: monitor.usage.sent,
            periodCaption: period.caption,
            note: caption,
            onReset: period == .sinceReset ? { monitor.resetUsage() } : nil,
            theme: theme
        )
    }

    /// Which programs the traffic went through, under the total it explains.
    ///
    /// A disclosure: one quiet heading that names the biggest while shut, and
    /// the bar with its lines while open. Shut, it costs a line and still
    /// answers "who used the most". Open, it can afford to say more, because
    /// somebody who opened it is asking rather than glancing.
    @ViewBuilder
    private var byApp: some View {
        if !monitor.breakdown.isEmpty {
            appsHeading
            if settings.networkAppsExpanded {
                NetworkAppsView(breakdown: monitor.breakdown, theme: theme)
                    // A fade, and nothing else. The height change IS the
                    // motion; sliding the block in as well describes one event
                    // twice, and looks like rows arriving from the wrong place
                    // and overshooting. The fade only stops them being drawn at
                    // full strength before there is room for them.
                    .transition(.opacity)
            }
        }
    }

    /// The heading, which is also the control.
    ///
    /// A whole row is the target rather than the chevron alone: a 9-point glyph
    /// is a hard thing to hit, and there is nothing else on this row to hit by
    /// mistake.
    ///
    /// Deliberately quieter than the block it belongs to: smaller than the
    /// figure above it, in the label colour, and with no mark of its own. It is
    /// a way into a breakdown of the total, not a reading beside it, and the
    /// commonest way to get a nested list wrong is to draw its heading with the
    /// same weight as the thing it is nested under.
    private var appsHeading: some View {
        Button {
            settings.networkAppsExpanded.toggle()
        } label: {
            HStack(spacing: 6) {
                Text("By app")
                    .foregroundStyle(theme.subtitleColor)
                    .lineLimit(1)
                Spacer(minLength: 8)
                // Shut, the heading still answers the question the list exists
                // for. A disclosure that says only "By app" makes somebody open
                // it to find out whether it was worth opening.
                if !settings.networkAppsExpanded, let first = monitor.breakdown.apps.first {
                    AppIconView(app: first, color: theme.subtitleColor)
                        .frame(height: 10)
                    Text(first.name)
                        .foregroundStyle(theme.textColor)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    if monitor.breakdown.apps.count > 1 {
                        Text("+\(monitor.breakdown.apps.count - 1)")
                            .foregroundStyle(theme.subtitleColor)
                            .monospacedDigit()
                    }
                }
                Image(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(theme.subtitleColor)
                    .rotationEffect(.degrees(settings.networkAppsExpanded ? 0 : -90))
            }
            .font(.system(size: 9.5, weight: .medium, design: .rounded))
            .frame(width: Panel.rowWidth)
            // The whole strip is the button, including the gap in the middle.
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // macOS keeps no history of which program used what: the counters live
        // inside each running program and go when it does. So a program can only
        // be counted while something is watching, and what went past before that
        // is in the total and in "Everything else".
        .help(settings.networkAppsExpanded
            ? "Apps are counted while HashNotch is open"
            : "Show which apps used the most")
    }

    /// What has to be admitted about the figures, or nothing when they are
    /// whole.
    ///
    /// Two different admissions, and they are not the same sentence: the count
    /// started late, or there is a hole in the middle of it. Both used to be
    /// three or four words of small print, which was short enough to fit and
    /// too short to mean anything — "some time not counted" says that
    /// something is missing without saying what, when, or why, which invites
    /// the worst reading available. They now say the whole thing, because a
    /// mark you hover has room for a sentence where a line under the row did
    /// not.
    private var caption: String? {
        if !monitor.usage.coversWholeSpan, let since = monitor.usage.countedSince {
            return """
                This figure starts at \(Self.sinceText(since)), not at the \
                beginning of \(period.caption). HashNotch counts from the \
                moment it is running, and it was not running for the whole of \
                this span — so the real number is higher than the one shown.
                """
        }
        if monitor.usage.missedTime {
            return """
                HashNotch was closed across a change of day during \
                \(period.caption), and what went through while it was closed \
                is not counted here. Your Mac's counters keep running, but \
                they do not record WHEN — so those bytes could not be put \
                against any one day, and were left out rather than guessed at. \
                The real number is higher than the one shown.
                """
        }
        return nil
    }

    /// The day for anything older than today, the time for today itself —
    /// "counted since 09:12" reads as this morning, where a date would leave
    /// somebody working out whether it means this morning.
    private static func sinceText(_ date: Date) -> String {
        let formatter = DateFormatter()
        if Calendar.current.isDateInToday(date) {
            formatter.dateFormat = "HH:mm"
        } else {
            formatter.dateFormat = "d MMM"
        }
        return formatter.string(from: date)
    }

    /// Both lines share one scale, so their heights can be compared. Scaling
    /// each to its own peak would draw a trickle and a torrent identically.
    private func scaled(_ values: [Double]) -> [Double] {
        let ceiling = monitor.graphCeiling
        return values.map { ceiling > 0 ? $0 / ceiling : 0 }
    }

    /// The printed speed, or a dash while there is not one yet.
    package static func figure(_ rate: Double?) -> String {
        rate.map(Formatters.megabitsPerSecond) ?? "—"
    }

    private func speed(_ symbol: String, _ rate: Double?, _ color: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: symbol)
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(color)
            Text(Self.figure(rate))
                .foregroundStyle(theme.textColor)
                .monospacedDigit()
                .rollingDigits()
                .figureAnimation(.snappy, value: rate)
            Text(Formatters.megabitsUnit)
                .font(.system(size: 8, weight: .semibold))
                .foregroundStyle(theme.subtitleColor)
        }
    }
}
