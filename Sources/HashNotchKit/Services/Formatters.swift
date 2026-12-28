import Foundation

/// Shared, allocation-light formatters so numbers read consistently everywhere.
public enum Formatters {
    /// Unit label paired with `megabitsPerSecond` — always Mb/s.
    public static let megabitsUnit = "Mb/s"

    /// A bytes-per-second rate as megabits per second, e.g. 0.01, 12.3, 940.
    ///
    /// Megabits, and a million of them, because that is what a speed is quoted
    /// in everywhere else: by whoever sells the connection, by a speed test, by
    /// the page a video is being uploaded to. The kernel counts bytes, so the
    /// figure is eight times the byte rate.
    ///
    /// The unit never changes and neither does the width beyond four figures:
    /// the decimals give way as the number grows, and they are chosen AFTER
    /// rounding, so 9.996 reads "10.0" rather than "10.00".
    public static func megabitsPerSecond(_ bytesPerSecond: Double) -> String {
        let megabits = max(0, bytesPerSecond) * 8 / 1_000_000
        if (megabits * 100).rounded() < 1_000 { return String(format: "%.2f", megabits) }
        if (megabits * 10).rounded() < 1_000 { return String(format: "%.1f", megabits) }
        return String(format: "%.0f", megabits)
    }

    /// A duration in minutes as explicit hours/minutes — "45m", "2h 34m",
    /// "3h" — so a battery estimate never reads like an ambiguous clock time.
    public static func hoursMinutes(_ totalMinutes: Int) -> String {
        let minutes = max(0, totalMinutes)
        let hours = minutes / 60
        let mins = minutes % 60
        if hours == 0 { return "\(mins)m" }
        if mins == 0 { return "\(hours)h" }
        return "\(hours)h \(mins)m"
    }

    /// Compact count for large token totals, e.g. 812, 12.3K, 4.5M, 1.28B.
    ///
    /// Three significant figures like every other reading here, so the token
    /// total and the data figures under it are the same kind of number.
    public static func compactCount(_ count: Int64) -> String {
        scaled(count, units: ["", "K", "M", "B"])
    }

    /// A size on disk, in the units macOS itself uses.
    ///
    /// Powers of a thousand, not 1024. Apple switched to decimal units years
    /// ago, and a readout that disagrees with Finder about how much room is
    /// left is worse than no readout — the whole point of it is recognising the
    /// number you already know.
    public static func bytes(_ count: Int64) -> String {
        scaled(count, units: [" B", " KB", " MB", " GB", " TB"])
    }

    /// An amount of memory, in the units memory is sold and shown in.
    ///
    /// Powers of 1024, unlike a disk. A Mac with 8 GB in it holds 8,589,934,592
    /// bytes, and in a disk's units that is "8.59 GB" — a figure no Mac was
    /// ever sold with, and not the one Activity Monitor gives.
    public static func memory(_ count: UInt64) -> String {
        scaled(Int64(clamping: count), units: [" B", " KB", " MB", " GB", " TB"], step: 1_024)
    }

    /// A count in the largest unit it reaches, where reaching is judged on the
    /// figure as printed: 999.9 million bytes rounds to a thousand megabytes,
    /// which is a gigabyte and has to say so.
    private static func scaled(_ count: Int64, units: [String], step: Double = 1_000) -> String {
        var value = Double(max(0, count))
        var unit = 0
        while unit < units.count - 1, value >= (unit == 0 ? step : step - 0.5) {
            value /= step
            unit += 1
        }
        return trimmed(value) + units[unit]
    }

    /// Three significant figures, whatever the size.
    ///
    /// Every unit used to bring its own number of decimals, which made both
    /// ends of the scale wrong at once. A gigabyte figure carried two decimals
    /// however big it got — "914.27 GB" — which is precision the reading does
    /// not have and nobody has a use for, and it is also NINE characters, which
    /// is what pushed a month's total past the room its row has and got it cut
    /// short to "14.18…". Meanwhile a megabyte figure carried one decimal
    /// however small, so "364.8 MB" and "365 MB" sat side by side in the same
    /// row looking like two different kinds of number.
    ///
    /// Three figures is what a readout of this kind is worth and it bounds the
    /// width: the longest this can produce is seven characters ("9.99 GB"),
    /// where before it was nine.
    private static func trimmed(_ value: Double) -> String {
        let decimals: Int
        switch abs(value) {
        case ..<10: decimals = 2
        case ..<100: decimals = 1
        default: decimals = 0
        }
        let scale = pow(10, Double(decimals))
        let rounded = (value * scale).rounded() / scale
        // Trailing zeros are dropped, not just the all-zero case. Asking for
        // two decimals and printing them turns 5.5 into "5.50", which is a
        // digit of nothing and one more character than the row can spare —
        // three SIGNIFICANT figures, not three printed ones.
        var text = String(format: "%.\(decimals)f", rounded)
        if text.contains(".") {
            while text.hasSuffix("0") { text.removeLast() }
            if text.hasSuffix(".") { text.removeLast() }
        }
        return text
    }
}
