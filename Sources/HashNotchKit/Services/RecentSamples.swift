import Foundation

/// The last half-minute of a reading, which is what the graphs draw.
///
/// The panel is where these are read, so nothing is sampled while it is shut,
/// and it can be shut for hours. Samples kept across that would put this
/// morning beside this evening on one line, with a jump between them that never
/// happened. So a sample leaves when it is too old to be in the picture, not
/// only when there are too many after it.
package struct RecentSamples {
    package static let length = 30
    private var samples: [(at: Date, value: Double)] = []

    package init() {}

    /// Oldest first.
    package var values: [Double] { samples.map(\.value) }

    /// - Parameter interval: how often a sample is meant to come. They are
    ///   allowed to come half as late again, to share their waking up with
    ///   something else, so the window allows for that too.
    package mutating func add(_ value: Double, at now: Date, every interval: TimeInterval) {
        let window = Double(Self.length) * interval * 1.5
        samples.removeAll { now.timeIntervalSince($0.at) > window }
        samples.append((now, value))
        if samples.count > Self.length { samples.removeFirst(samples.count - Self.length) }
    }
}
