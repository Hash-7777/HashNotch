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
