import FeatureBattery
import FeatureCPU
import FeatureMemory
import FeatureThermal
import Foundation
import HashNotchKit

/// What the processor, memory, temperature and battery rows claim.
@MainActor
func hardwareReadingChecks() {
    // The panel shut, a busy hour, and the panel open again.
    var busy: UInt64 = 0, idle: UInt64 = 0
    let monitor = CPUMonitor(read: {
        busy += 1
        idle += 9
        return CPUTicks(busy: busy, idle: idle)
    })
    let panel = PanelVisibility()
    monitor.start(visibility: panel, scale: 0.05)
    func waitForLoad() -> Double? {
        let limit = Date().addingTimeInterval(3)
        while monitor.load == nil, Date() < limit { RunLoop.current.run(until: Date().addingTimeInterval(0.01)) }
        return monitor.load
    }
    panel.setOpen(true)
    let first = waitForLoad()
    check("the processor's load is worked out from two readings", first.map { abs($0 - 0.1) < 0.001 } == true)
    panel.setOpen(false)
    busy += 1_000_000
    RunLoop.current.run(until: Date().addingTimeInterval(0.4))
    panel.setOpen(true)
    check("a busy hour with the panel shut is not the load now", monitor.load == nil)
    let after = waitForLoad()
    check("and the load that follows is", after.map { abs($0 - 0.1) < 0.001 } == true)
    monitor.stop()

    // The second reading, early, at the app's real pace.
    var taken = 0
    let door = PanelVisibility()
    let slow = VisibleSampler(interval: 60, visibility: door, secondAfter: 0.1) { taken += 1 }
    slow.start()
    door.setOpen(true)
    RunLoop.current.run(until: Date().addingTimeInterval(0.4))
    check("a reading that needs two does not wait a whole interval for the second", taken == 2)
    slow.stop()
    let hurried = PanelVisibility()
    var hurriedTaken = 0
    let brief = VisibleSampler(interval: 60, visibility: hurried, secondAfter: 0.2) { hurriedTaken += 1 }
    brief.start()
    hurried.setOpen(true)
    hurried.setOpen(false)
    RunLoop.current.run(until: Date().addingTimeInterval(0.5))
    check("nor is it taken once the panel has shut", hurriedTaken == 1)
    brief.stop()

    // The graphs say half a minute, and have to mean it.
    let start = Date(timeIntervalSince1970: 1_800_000_000)
    var recent = RecentSamples()
    for second in 0..<40 { recent.add(Double(second), at: start.addingTimeInterval(Double(second)), every: 1) }
    check("a graph holds the last thirty samples", recent.values == (10..<40).map(Double.init))
    recent.add(99, at: start.addingTimeInterval(60), every: 1)
    check("a short gap keeps what is still recent", recent.values.count == 26 && recent.values.last == 99)
    recent.add(7, at: start.addingTimeInterval(3_600), every: 1)
    check("and a long one starts the graph again", recent.values == [7])

    // The constant the real sensors are calibrated against.
    let cool: [(name: String, celsius: Double)] = [("PMU tcal", 51.85), ("PMU2 tcal", 51.85), ("PMU tdie1", 38.2)]
    check("a cool processor is not shown at the calibration constant",
          ThermalMonitor.grouped(cool).map(\.celsius) == [38.2])
    check("nor is the constant shown when it is all there is",
          ThermalMonitor.grouped([("PMU tcal", 51.85)]).isEmpty)
    check("and the menu bar follows the same rule", ThermalMonitor.menuBarReading(from: cool)?.text == "38°")

    // Memory is counted in the units it is sold in.
    check("a Mac with 8 GB says 8 GB", Formatters.memory(8_589_934_592) == "8 GB")
    check("and one with 128 GB says 128 GB", Formatters.memory(137_438_953_472) == "128 GB")
    check("what is in use is in the same units", Formatters.memory(5_948_571_648) == "5.54 GB")
    check("and goes up to the next one by them", Formatters.memory(1_073_600_000) == "1 GB"
        && Formatters.memory(1_048_576_000) == "1000 MB")

    let own: [String: Any] = ["Type": "InternalBattery", "Current Capacity": 40]
    let supply: [String: Any] = ["Type": "UPS", "Current Capacity": 100]
    check("a backup supply is never mistaken for the Mac's own battery",
          BatteryMonitor.battery(among: [supply, own])?["Current Capacity"] as? Int == 40
              && BatteryMonitor.battery(among: []) == nil)
}
