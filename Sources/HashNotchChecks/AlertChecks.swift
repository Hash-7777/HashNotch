import FeatureActivities
import Foundation
import HashNotchKit
import SwiftUI

private func alert(
    _ id: String, _ title: String = "Finished", icon: String = "checkmark", subtitle: String? = nil,
    endsAt: Date? = nil, dismissAfter: TimeInterval? = 3
) -> LiveActivity {
    LiveActivity(id: id, icon: icon, title: title, subtitle: subtitle, progress: nil,
                 endsAt: endsAt, dismissAfter: dismissAfter)
}

/// Which alerts are new, which are still to be shown, and in what order.
@MainActor
func alertRuleChecks() {
    let start = Date(timeIntervalSince1970: 1_800_000_000)
    var writes = 0
    /// A feed written at a moment, as a different file each time.
    func feed(_ items: [LiveActivity], at offset: TimeInterval, path: String = "feed") -> FeedFile {
        writes += 1
        return FeedFile(
            path: path, stamp: FeedFile.Stamp(number: UInt64(writes), seconds: Int(offset), nanoseconds: 0),
            written: start.addingTimeInterval(offset), items: items)
    }
    func shown(_ ledger: ActivityLedger, at offset: TimeInterval) -> [String] {
        ledger.showing(now: start.addingTimeInterval(offset), preferring: nil).map(\.id)
    }

    // The same words a second time, from a poster with nothing in its entry to
    // tell one from the next.
    var ledger = ActivityLedger()
    let done = alert("a")
    ledger.take([feed([done], at: 0)], now: start)
    check("a notice is shown when it is posted", shown(ledger, at: 1) == ["a"])
    check("and leaves by itself", shown(ledger, at: 3.5).isEmpty)
    let second = feed([done], at: 60)
    ledger.take([second], now: start.addingTimeInterval(60))
    check("the same notice posted again is shown again", shown(ledger, at: 61) == ["a"])
    ledger.take([second], now: start.addingTimeInterval(62))
    check("and reading that file again does not start it over", shown(ledger, at: 63.5).isEmpty)

    // The file is shared, so most of what is written to it is somebody else's.
    let other = alert("b", "Waiting", endsAt: start.addingTimeInterval(9_000), dismissAfter: nil)
    ledger.take([feed([done, other], at: 100)], now: start.addingTimeInterval(100))
    check("somebody else posting does not bring an old notice back", shown(ledger, at: 101) == ["b"])
    ledger.take([feed([done], at: 120)], now: start.addingTimeInterval(120))
    check("nor does somebody else clearing their own", shown(ledger, at: 121).isEmpty)
    ledger.take([feed([done, other], at: 130)], now: start.addingTimeInterval(130))
    ledger.take([feed([other, done], at: 140)], now: start.addingTimeInterval(140))
    check("posting again from behind another entry is still posting again", shown(ledger, at: 141) == ["a", "b"])

    // A question asked once and written down twice has waited since the first.
    var asked = ActivityLedger()
    asked.take([feed([other], at: 0)], now: start)
    asked.take([feed([other], at: 300)], now: start.addingTimeInterval(300))
    check("a question written down again has still been waiting all along", asked.arrived(other) == start)

    // Opening the app, or unlocking, onto a feed that nobody has cleared.
    var opened = ActivityLedger()
    opened.take([feed([done, other], at: 0)], now: start.addingTimeInterval(3_600))
    check("an old notice does not come back when the app opens", shown(opened, at: 3_600) == ["b"])
    check("and a question found standing has waited since it was asked", opened.arrived(other) == start)
    var ahead = ActivityLedger()
    ahead.take([feed([done], at: 500)], now: start)
    check("a file dated in the future arrived now, not then", ahead.arrived(done) == start)

    // The strip has room for one.
    let hand = alert("h", "Needs you", icon: "hand.raised.fill", subtitle: "Allow this?", dismissAfter: 6)
    let work = alert("w", "Working", dismissAfter: nil)
    var mixed = ActivityLedger()
    mixed.take([feed([work, other], at: -50, path: "one")], now: start)
    mixed.take([feed([work, other], at: -50, path: "one"), feed([hand], at: 0, path: "two"),
                feed([done], at: 1, path: "three")], now: start.addingTimeInterval(1))
    check("what asks comes first, then what finished, then what stands, then what goes on",
          shown(mixed, at: 2) == ["h", "a", "b", "w"])
    var pair = ActivityLedger()
    pair.take([feed([done], at: 0, path: "one"), feed([alert("n")], at: 1, path: "two")], now: start.addingTimeInterval(1))
    check("of two that finished, the newer comes first", shown(pair, at: 2) == ["n", "a"])
    check("and the next to leave is the one that came first",
          pair.nextDeparture(of: pair.showing(now: start.addingTimeInterval(2), preferring: nil), preferring: nil)
              == start.addingTimeInterval(3))

    // Asking, in a notice that leaves by itself.
    check("a raised hand is a question, whatever carries it", hand.asksForYou && !done.asksForYou && !other.asksForYou)
    check("so it is amber and not green",
          ActivitiesFeature.tint(for: hand) == ActivitiesFeature.tint(for: other)
              && ActivitiesFeature.tint(for: hand) != ActivitiesFeature.tint(for: done))
    check("and keeps its reason", hand.displaySubtitle == "Allow this?")
    check("and is never cut shorter than it asked for",
          hand.dismissalDate(firstSeen: start, preferring: 3) == start.addingTimeInterval(6)
              && hand.dismissalDate(firstSeen: start, preferring: 9) == start.addingTimeInterval(9))

    // Set to stay longer than the end its poster gave it.
    let brief = alert("e", endsAt: start.addingTimeInterval(3))
    var patient = ActivityLedger()
    patient.take([feed([brief], at: 0)], now: start)
    let late = patient.showing(now: start.addingTimeInterval(9), preferring: 10)
    check("a notice set to stay ten seconds stays ten seconds", late.map(\.id) == ["e"])
}

/// The feeds themselves, written the way the posters write them.
@MainActor
func alertFeedChecks() {
    let files = FileManager.default
    let root = files.temporaryDirectory.appendingPathComponent("hashnotch-alerts-\(UUID().uuidString)")
    let snapshots = root.appendingPathComponent("Support/Feed")
    let folder = root.appendingPathComponent(".hashnotch"), old = root.appendingPathComponent(".hashdisland")
    try? files.createDirectory(at: snapshots.deletingLastPathComponent(), withIntermediateDirectories: true)
    defer { try? files.removeItem(at: root) }

    /// Through a temporary file and a rename, so nobody reads half of it.
    func post(_ json: String, in place: URL, as name: String = ActivitiesReader.feedName) {
        try? files.createDirectory(at: place, withIntermediateDirectories: true)
        try? Data(json.utf8).write(to: place.appendingPathComponent(name), options: .atomic)
    }
    let presence = LivePresence()
    let monitor = ActivitiesMonitor(home: root, snapshots: snapshots)
    func waits(_ ids: [String]) -> Bool {
        let limit = Date().addingTimeInterval(3)
        while monitor.activities.map(\.id) != ids, Date() < limit {
            RunLoop.current.run(until: Date().addingTimeInterval(0.02))
        }
        return monitor.activities.map(\.id) == ids
    }
    func standing(_ id: String) -> String { #"{"id":"\#(id)","title":"Waiting","endsAt":"2099-01-01T00:00:00Z"}"# }

    monitor.start(presence: presence)
    check("with no folders at all there is nothing to show", monitor.activities.isEmpty)
    post("[\(standing("first"))]", in: folder)
    check("the first app ever to post is heard, in a folder made after the app opened", waits(["first"]))
    post("[\(standing("elder"))]", in: old)
    check("so is one still using the old folder, even later", waits(["first", "elder"]))
    post("[\(standing("own"))]", in: snapshots, as: "sample.activity.json")
    check("and one with a file of its own", waits(["own", "first", "elder"]))
    check("the strip is lit for them", presence.hasLive)

    try? files.removeItem(at: folder)
    check("a folder that is deleted takes its alerts with it", waits(["own", "elder"]))
    post("[\(standing("back"))]", in: folder)
    check("and is heard again when it returns", waits(["own", "back", "elder"]))

    // The way a script does it with a redirect: the same file, written over.
    if let handle = try? FileHandle(forWritingTo: folder.appendingPathComponent(ActivitiesReader.feedName)) {
        try? handle.truncate(atOffset: 0)
        try? handle.write(contentsOf: Data("[\(standing("over"))]".utf8))
        try? handle.close()
    }
    check("a feed written over in place is read again", waits(["own", "over", "elder"]))
    post("[]", in: folder)
    check("and one replaced after that still is", waits(["own", "elder"]))

    // The very same entry twice, which is all some posters have to say.
    try? files.removeItem(at: snapshots)
    post("[]", in: old)
    let quick = #"[{"id":"same","title":"Finished","dismissAfter":1}]"#
    post(quick, in: folder)
    let shownOnce = waits(["same"]) && waits([])
    post(quick, in: folder)
    check("the same alert twice is shown twice", shownOnce && waits(["same"]))
    let revision = presence.revision
    post(#"[{"id":"same","title":"Needs you","icon":"hand.raised.fill","dismissAfter":20}]"#, in: folder)
    let limit = Date().addingTimeInterval(3)
    while monitor.activities.first?.asksForYou != true, Date() < limit {
        RunLoop.current.run(until: Date().addingTimeInterval(0.02))
    }
    check("the island is told when the alert it is lit for changes", presence.revision > revision)

    // A lock is not a loss of memory, and switching off is.
    post("[\(standing("asked"))]", in: folder)
    _ = waits(["asked"])
    let arrived = monitor.activities.first.flatMap(monitor.arrived)
    monitor.suspend()
    let dark = !presence.hasLive
    post("[\(standing("asked")),\(standing("later"))]", in: folder)
    monitor.start(presence: presence)
    check("a question keeps its waiting time through a lock",
          dark && arrived != nil && monitor.activities.first.flatMap(monitor.arrived) == arrived)
    monitor.stop()
    check("switching it off lets go of everything", !presence.hasLive)

    // More than fits, with the newest at the end.
    let many = (0..<20).map { #"{"id":"x\#($0)","title":"Item"}"# }.joined(separator: ",")
    post("[\(many)]", in: folder)
    let kept = ActivitiesReader.read(from: folder.appendingPathComponent(ActivitiesReader.feedName)).map(\.id)
    check("a feed that has filled up keeps the newest", kept == (12..<20).map { "x\($0)" })
}
