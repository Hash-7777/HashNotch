import AppKit
import SwiftUI
import HashNotchKit

/// Leading compact: the app's own icon, when there is an app to name.
///
/// The live state itself is carried by the badges on the other side, so the
/// icon wears no dot of its own. A camera on its own can never be attributed,
/// so this side stays empty for it rather than inventing an owner.
struct CallIconView: View {
    @ObservedObject var monitor: CallMonitor
    let theme: Theme

    var body: some View {
        if monitor.use != nil, let icon = monitor.appIcon() {
            Image(nsImage: icon)
                .resizable()
                .interpolation(.high)
                .frame(width: NotchState.livePictureSize, height: NotchState.livePictureSize)
                .transition(.scale(scale: 0.5).combined(with: .opacity))
        }
    }
}

/// Trailing compact: a round badge for each thing that is live, in the colours
/// macOS uses for them, then how long.
///
/// One badge per thing, so a glance says whether you are heard, seen, or both,
/// which is the thing people get wrong in a meeting. The small symbols that
/// stood here before were drawn straight on the black: at strip size the
/// camera read as a green square and the pair was easy to miss.
struct CallTitleView: View {
    @ObservedObject var monitor: CallMonitor
    let theme: Theme

    var body: some View {
        if let use = monitor.use {
            HStack(spacing: 6) {
                HStack(spacing: 4) {
                    ForEach(CallBadge.shown(microphone: use.microphone, camera: use.camera), id: \.self) { badge in
                        CallBadgeView(badge: badge)
                            .transition(.scale(scale: 0.6).combined(with: .opacity))
                    }
                }
                Text(CallReader.elapsedText(use.elapsed(now: monitor.now)))
                    .foregroundStyle(theme.textColor)
                    .monospacedDigit()
                    .rollingDigits()
            }
            .animation(.spring(response: 0.35, dampingFraction: 0.8), value: use.microphone)
            .animation(.spring(response: 0.35, dampingFraction: 0.8), value: use.camera)
            .fixedSize(horizontal: true, vertical: false)
            .transition(.opacity.combined(with: .offset(x: -6)))
        }
    }
}

/// Which thing a badge stands for, in the order they are drawn.
package enum CallBadge: Hashable, Sendable {
    case microphone
    case camera

    /// The badges for what is live: the microphone first, nearest the notch.
    package static func shown(microphone: Bool, camera: Bool) -> [CallBadge] {
        (microphone ? [.microphone] : []) + (camera ? [.camera] : [])
    }

    var symbol: String { self == .microphone ? "mic.fill" : "video.fill" }
    var fill: Color { self == .microphone ? CallPalette.microphone : CallPalette.camera }
}

/// One round badge. It breathes slowly while live, because a steady mark is
/// easy to stop seeing, and holds still when Reduce Motion is on.
struct CallBadgeView: View {
    let badge: CallBadge
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var breathing = false

    var body: some View {
        ZStack {
            Circle().fill(badge.fill)
            Image(systemName: badge.symbol)
                .font(.system(size: badge == .camera ? 7.5 : 8.5, weight: .bold))
                .foregroundStyle(Color.black.opacity(0.85))
        }
        .frame(width: CallBadge.diameter, height: CallBadge.diameter)
        .opacity(breathing && !reduceMotion ? CallBadge.breathFloor : 1)
        .animation(
            reduceMotion ? nil : .easeInOut(duration: CallBadge.breathPeriod).repeatForever(autoreverses: true),
            value: breathing
        )
        .onAppear { breathing = true }
    }
}

extension CallBadge {
    /// Big enough to read across a desk, small enough to sit in the strip's
    /// height with room above and below.
    package static let diameter: CGFloat = 16
    /// How low the breath dips, and how long one half of it takes.
    package static let breathFloor: Double = 0.75
    package static let breathPeriod: Double = 1.2
}

/// Expanded: what is live, which app when that can be answered, how long, and —
/// the part that matters — what this app does and does not know about it.
struct CallDetailView: View {
    @ObservedObject var monitor: CallMonitor
    let theme: Theme

    var body: some View {
        if let use = monitor.use {
            VStack(alignment: .leading, spacing: 7) {
                NotchSectionHeader(
                    CallReader.headline(microphone: use.microphone, camera: use.camera),
                    // The microphone's mark stands for both when both are live:
                    // one heading gets one mark, and the words beside it already
                    // name the pair.
                    icon: use.microphone ? .microphone : .camera,
                    theme: theme
                )

                HStack(spacing: 9) {
                    if let icon = monitor.appIcon() {
                        Image(nsImage: icon)
                            .resizable()
                            .interpolation(.high)
                            .frame(width: 26, height: 26)
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(CallPalette.dot(
                                    microphone: use.microphone, camera: use.camera))
                                .frame(width: 6, height: 6)
                            Text(use.appName)
                                .foregroundStyle(theme.textColor)
                                .lineLimit(1)
                        }
                        // Only claim an owner when there is one. When nothing
                        // could be attributed, the name above is already a
                        // statement rather than an app, and a second line
                        // insisting it belongs to something would invent a fact.
                        // A camera on its own is always in that case: nothing
                        // macOS publishes can say whose it is.
                        Text(CallReader.subtitle(
                            microphone: use.microphone,
                            camera: use.camera,
                            isNamedApp: use.isNamedApp
                        ))
                        .font(.system(size: 9))
                        .foregroundStyle(theme.subtitleColor)
                    }
                    Spacer(minLength: 8)
                    Text(CallReader.elapsedText(use.elapsed(now: monitor.now)))
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(theme.textColor)
                        .monospacedDigit()
                        .rollingDigits()
                }

                // Said here rather than only in a document, because this is the
                // one readout where somebody is entitled to wonder. An app that
                // notices your microphone should say what it noticed with, and
                // it should say it where the noticing is on screen.
                Text("HashNotch only sees that a microphone or camera was opened. It never listens, watches, records or transcribes, and holds no microphone or camera permission of its own.")
                    .font(.system(size: 9))
                    .foregroundStyle(theme.subtitleColor)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(width: Panel.rowWidth, alignment: .leading)
        }
    }
}

package enum CallPalette {
    /// The same orange macOS itself uses for its microphone indicator, so it
    /// reads as the system's own warning rather than as this app's decoration.
    package static let microphone = Color(red: 1.00, green: 0.58, blue: 0.00)

    /// And the green it uses for the camera, for exactly the same reason.
    ///
    /// The two halves of this readout were both drawn in the microphone's
    /// orange to begin with, which broke the promise the line above makes:
    /// macOS says orange for a microphone and GREEN for a camera, so a camera
    /// drawn in orange is speaking the system's language for one symbol and not
    /// the other. Somebody glancing at the strip during a call already has the
    /// system's colours in the menu bar above it.
    ///
    /// `NSColor.systemGreen` in the dark appearance, measured — rgb(0.188,
    /// 0.820, 0.345) — and written out rather than taken live, because the
    /// island is black whatever appearance the Mac is set to, and a dynamic
    /// colour would shift with a setting that changes nothing underneath it.
    package static let camera = Color(red: 0.188, green: 0.820, blue: 0.345)

    /// The colour of the live dot beside the app's name in the panel.
    ///
    /// One dot, two things it could mean, so the camera wins — which is what
    /// macOS does too: with both live it shows the green one. Being seen is the
    /// larger fact, and it is the one somebody wants to know from across the
    /// room.
    package static func dot(microphone: Bool, camera: Bool) -> Color {
        camera ? Self.camera : Self.microphone
    }
}
