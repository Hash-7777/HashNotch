import AppKit
import SwiftUI
import HashNotchKit

/// Which programs the traffic went through: one bar for all of it, cut into the
/// programs that used the most, and a line saying which is which.
///
/// **One bar rather than one per program.** Each row used to be its own bar,
/// drawn against the biggest in the list. That says which of three used the
/// most and nothing about whether the three of them matter: the leader filled
/// its row whether it was nine tenths of the day or a twentieth. A bar for the
/// whole span answers both at once, and it has room for the part nothing here
/// accounts for, which the old list could only apologise for in a sentence.
///
/// It takes plain numbers rather than the monitor, so it can be drawn without a
/// Mac's network being read.
package struct NetworkAppsView: View {
    let breakdown: AppBreakdown
    let theme: Theme

    package init(breakdown: AppBreakdown, theme: Theme) {
        self.breakdown = breakdown
        self.theme = theme
    }

    package var body: some View {
        let shares = NetworkAppUsageMath.percentages(breakdown.parts)
        return VStack(alignment: .leading, spacing: 7) {
            bar
            VStack(spacing: 4.5) {
                ForEach(Array(breakdown.apps.enumerated()), id: \.element.name) { index, app in
                    row(color: color(index), name: app.name, bytes: app.total, share: shares[index]) {
                        AppIconView(app: app, color: theme.subtitleColor)
                    }
                    .help("\(Formatters.bytes(Int64(clamping: app.received))) down, \(Formatters.bytes(Int64(clamping: app.sent))) up")
                }
                if breakdown.rest > 0, let share = shares.last {
                    row(color: restColor, name: "Everything else", bytes: breakdown.rest, share: share) {
                        Image(systemName: "ellipsis.circle")
                            .font(.system(size: 11))
                            .foregroundStyle(theme.subtitleColor)
                    }
                    .help("Other apps, and anything used while HashNotch was closed")
                }
            }
        }
        .frame(width: Panel.rowWidth)
        .figureAnimation(.snappy, value: breakdown)
    }

    private var bar: some View {
        let widths = NetworkAppUsageMath.segments(
            breakdown.parts, full: Panel.rowWidth,
            gap: NetworkAppsMetrics.gap, floor: NetworkAppsMetrics.minimumSegment)
        return HStack(spacing: NetworkAppsMetrics.gap) {
            ForEach(Array(widths.enumerated()), id: \.offset) { index, width in
                Rectangle()
                    .fill(index < breakdown.apps.count ? color(index) : restColor)
                    .frame(width: width)
            }
        }
        .frame(width: Panel.rowWidth, height: NetworkAppsMetrics.barHeight, alignment: .leading)
        .clipShape(Capsule())
        // The lines below say all of it in words.
        .accessibilityHidden(true)
    }

    /// The accent, fainter down the list, so the order can be read off the
    /// colour and the bar still follows whatever the panel has been set to.
    private func color(_ index: Int) -> Color {
        let shades = NetworkAppsMetrics.shades
        return theme.accent.opacity(shades[min(index, shades.count - 1)])
    }

    private var restColor: Color { theme.textColor.opacity(NetworkAppsMetrics.restShade) }

    private func row(
        color: Color, name: String, bytes: UInt64, share: Int,
        @ViewBuilder icon: () -> some View
    ) -> some View {
        HStack(spacing: 7) {
            RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                .fill(color)
                .frame(width: 6, height: 6)
            icon().frame(width: AppIconView.size, height: AppIconView.size)
            Text(name)
                .foregroundStyle(theme.textColor)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 6)
            // A figure is never the thing that gives way. See `NetworkUsedView`.
            Text(Formatters.bytes(Int64(clamping: bytes)))
                .foregroundStyle(theme.textColor.opacity(0.8))
                .rollingDigits()
                .lineLimit(1)
                .layoutPriority(1)
            Text(NetworkAppUsageMath.shareText(share, parts: breakdown.parts.count))
                .foregroundStyle(theme.subtitleColor)
                .rollingDigits()
                .lineLimit(1)
                .frame(width: 32, alignment: .trailing)
        }
        .font(.system(size: 10.5, weight: .medium, design: .rounded))
        .monospacedDigit()
        .frame(width: Panel.rowWidth)
        // The whole line answers a hover, not only the letters on it.
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// What the breakdown is drawn with.
package enum NetworkAppsMetrics {
    package static let barHeight: CGFloat = 7
    package static let gap: CGFloat = 1.5
    /// The shortest a part is drawn while it stands for anything at all. A
    /// program that used a thousandth of the whole did still use something, and
    /// "nothing" is the one answer that is plainly false.
    package static let minimumSegment: CGFloat = 2
    /// How strongly the accent is drawn for the first, second and third.
    package static let shades: [Double] = [1, 0.62, 0.36]
    /// And how faintly the part nothing here accounts for.
    package static let restShade = 0.14
}

/// The mark beside a name: the app's own icon, or a plain one when there is no
/// app to take it from.
struct AppIconView: View {
    static let size: CGFloat = 15
    let app: AppUsageShare
    let color: Color

    var body: some View {
        if let id = app.iconID, let icon = AppIcons.icon(for: id) {
            Image(nsImage: icon)
        } else {
            Image(systemName: Self.symbol(for: app.name))
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(color)
        }
    }

    /// Gears for a piece of macOS, a prompt for a command.
    private static func symbol(for name: String) -> String {
        let system = name == ProgramOwner.systemName
            || ProgramOwner.recordedNames.values.contains(name)
        return system ? "gearshape" : "terminal"
    }
}

/// App icons, drawn once at the size they are used.
///
/// The system hands back an icon with every size it comes in, up to a thousand
/// pixels across. Keeping that for a mark fifteen points wide would hold on to
/// megabytes to draw something the size of a letter.
@MainActor
package enum AppIcons {
    private static var drawn: [String: NSImage] = [:]

    package static func icon(for id: String) -> NSImage? {
        if let icon = drawn[id] { return icon }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id),
              let icon = small(NSWorkspace.shared.icon(forFile: url.path))
        else { return nil }
        drawn[id] = icon
        return icon
    }

    private static func small(_ icon: NSImage) -> NSImage? {
        let points = AppIconView.size, pixels = Int(points * 3)
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
        else { return nil }
        // Before the context is made, which takes its scale from this.
        bitmap.size = NSSize(width: points, height: points)
        guard let context = NSGraphicsContext(bitmapImageRep: bitmap) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = context
        context.imageInterpolation = .high
        icon.draw(in: NSRect(x: 0, y: 0, width: points, height: points))
        let image = NSImage(size: bitmap.size)
        image.addRepresentation(bitmap)
        return image
    }
}
