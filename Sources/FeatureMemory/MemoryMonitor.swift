import Foundation
import SwiftUI
import HashNotchKit

/// Publishes how much memory is in use, and the shape of the last little while.
///
/// Unlike the processor, a single reading is already an answer — memory in use
/// is a level, not a rate — so the first sample after the panel opens is a real
/// number rather than a dash.
@MainActor
public final class MemoryMonitor: ObservableObject {
    @Published public private(set) var snapshot: MemorySnapshot?
    /// Recent readings, oldest first, for the graph.
    @Published public private(set) var history: [Double] = []

    private var recent = RecentSamples()

    private var sampler: VisibleSampler?
    private var interval: TimeInterval = 1

    public init() {}

    public func start(visibility: PanelVisibility, scale: Double) {
        interval = 1.0 * scale
        let sampler = VisibleSampler(interval: interval, visibility: visibility) { [weak self] in
            self?.sample()
        }
        self.sampler = sampler
        sampler.start()
    }

    public func stop() {
        sampler?.stop()
        sampler = nil
        snapshot = nil
        recent = RecentSamples()
        history = []
    }

    private func sample() {
        guard let fresh = MemoryReader.read() else { return }
        if fresh != snapshot { snapshot = fresh }
        recent.add(fresh.fraction, at: Date(), every: interval)
        history = recent.values
    }
}
