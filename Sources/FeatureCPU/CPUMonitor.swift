import Foundation
import SwiftUI
import HashNotchKit

/// Publishes processor load, and the shape of the last little while.
///
/// Load is a difference between two tick readings, so the first sample after
/// opening the panel produces no number — there is nothing recent to compare it
/// with. The reading after it, half a second later, is the first real one.
@MainActor
public final class CPUMonitor: ObservableObject {
    /// 0...1, or nil until two readings exist.
    @Published public private(set) var load: Double?
    /// Recent loads, oldest first, for the graph.
    @Published public private(set) var history: [Double] = []

    private var recent = RecentSamples()

    private var sampler: VisibleSampler?
    private var interval: TimeInterval = 1
    private var previous: (ticks: CPUTicks, at: Date)?
    private let read: () -> CPUTicks?

    public convenience init() { self.init(read: CPUReader.ticks) }

    /// `read` is handed in so the checks can say what the counters did.
    package init(read: @escaping () -> CPUTicks?) {
        self.read = read
    }

    public func start(visibility: PanelVisibility, scale: Double) {
        // A second is the natural grain: the counters are ticks, and a much
        // shorter window divides two small numbers and reports noise as load.
        interval = 1.0 * scale
        let sampler = VisibleSampler(
            interval: interval, visibility: visibility, secondAfter: 0.5
        ) { [weak self] in
            self?.sample()
        }
        self.sampler = sampler
        sampler.start()
    }

    public func stop() {
        sampler?.stop()
        sampler = nil
        previous = nil
        load = nil
        recent = RecentSamples()
        history = []
    }

    private func sample() {
        guard let ticks = read() else { return }
        let now = Date()
        defer { previous = (ticks, now) }
        guard let previous,
              !VisibleSampler.isStale(after: now.timeIntervalSince(previous.at), interval: interval)
        else {
            // A load from before the panel was shut is not the load now.
            load = nil
            return
        }
        guard let value = previous.ticks.load(to: ticks) else { return }

        load = value
        recent.add(value, at: now, every: interval)
        history = recent.values
    }
}
