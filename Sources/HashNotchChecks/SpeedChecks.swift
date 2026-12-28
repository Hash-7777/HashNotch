import FeatureNetwork
import Foundation
import HashNotchKit

/// The live speed, against the real counters.
///
/// Run at a twentieth of the pace, so the few seconds it takes for a reading to
/// go stale are a fraction of one here.
@MainActor
func speedReadingChecks() {
    let panel = PanelVisibility()
    let monitor = NetworkMonitor()
    monitor.start(visibility: panel, scale: 0.05, showsApps: false, defaults: InMemoryDefaults())
    func waitForSpeed() -> Bool {
        let limit = Date().addingTimeInterval(4)
        while monitor.uploadBytesPerSec == nil, Date() < limit {
            RunLoop.current.run(until: Date().addingTimeInterval(0.02))
        }
        return monitor.uploadBytesPerSec != nil && monitor.downloadBytesPerSec != nil
    }

    let claimsNothing = monitor.uploadBytesPerSec == nil && NetworkDetailView.figure(nil) == "—"
    check("no speed is claimed before one is measured", claimsNothing)
    panel.setOpen(true)
    let first = waitForSpeed()
    check("an open panel gets a speed", first)

    panel.setOpen(false)
    RunLoop.current.run(until: Date().addingTimeInterval(0.4))
    panel.setOpen(true)
    let forgotten = monitor.uploadBytesPerSec == nil && monitor.downloadBytesPerSec == nil
    check("opening it again does not show the speed from last time", forgotten)
    let second = waitForSpeed()
    check("and a new one follows", second)

    monitor.stop()
    let clean = monitor.uploadBytesPerSec == nil && monitor.upHistory.isEmpty && monitor.downHistory.isEmpty
    check("stopping leaves no speed and no graph behind", clean)
}

/// The list of programs comes from another program, so how long that one takes
/// must never be felt here.
@MainActor
func appReadingChecks() {
    let panel = PanelVisibility()
    let started = Date()
    // Two programs, met once and then seen to have moved, answered slowly.
    let answers = SlowAnswers(delay: 0.3)
    let defaults = InMemoryDefaults()
    let monitor = NetworkMonitor(readApps: { answers.next() }, owners: { _ in [:] })
    monitor.start(visibility: panel, scale: 0.01, showsApps: true, defaults: defaults)
    let startCost = Date().timeIntervalSince(started)
    check("a slow answer about programs does not hold the app up", startCost < 0.25)

    let limit = Date().addingTimeInterval(8)
    while monitor.breakdown.isEmpty, Date() < limit {
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
    }
    let names = monitor.breakdown.apps.map(\.name)
    check("and the answer still arrives, biggest first", names == ["Mail", "Notes"])
    let kept = NetworkAppUsageStore.load(from: defaults) != nil
    check("and is written down", kept)

    // Off means off, including for an answer that was already on its way.
    RunLoop.current.run(until: Date().addingTimeInterval(0.65))
    monitor.setShowsApps(false)
    RunLoop.current.run(until: Date().addingTimeInterval(0.5))
    let gone = monitor.breakdown.isEmpty && NetworkAppUsageStore.load(from: defaults) == nil
    check("an answer that arrives after switching off is dropped", gone)
    monitor.stop()

    // At its real pace this one asks once a minute. Two answers are needed
    // before there is anything to show, so a list that is there within seconds
    // is a list that was asked for because the panel opened.
    let quick = SlowAnswers(delay: 0)
    let opened = NetworkMonitor(readApps: { quick.next() }, owners: { _ in [:] })
    let door = PanelVisibility()
    opened.start(visibility: door, showsApps: true, defaults: InMemoryDefaults())
    RunLoop.current.run(until: Date().addingTimeInterval(0.2))
    let beforeOpening = opened.breakdown.isEmpty
    door.setOpen(true)
    RunLoop.current.run(until: Date().addingTimeInterval(0.4))
    check("opening the panel asks about the programs at once", beforeOpening && !opened.breakdown.isEmpty)
    opened.stop()

    // The real tool, on this Mac. It is killed at five seconds, which is how
    // long it takes when it is left to look names up.
    let asked = Date()
    _ = AppTrafficReader.read()
    let took = Date().timeIntervalSince(asked)
    check("the real reading answers well inside its limit", took < 4)
}

/// Counters that grow by a fixed amount every time they are asked for, handed
/// back after a wait. Asked on one queue, so nothing here needs a lock.
private final class SlowAnswers: @unchecked Sendable {
    private let delay: TimeInterval
    private var asked: UInt64 = 0
    init(delay: TimeInterval) { self.delay = delay }

    func next() -> [String: ProcessBytes]? {
        Thread.sleep(forTimeInterval: delay)
        asked += 1
        let now = Date()
        return [
            "Mail.1": ProcessBytes(received: asked * 5_000_000, sent: 0, seenAt: now),
            "Notes.2": ProcessBytes(received: asked * 1_000_000, sent: 0, seenAt: now),
        ]
    }
}
