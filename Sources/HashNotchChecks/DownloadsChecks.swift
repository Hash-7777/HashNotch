import FeatureDownloads
import Foundation
import HashNotchKit

/// The Downloads folder, and the question macOS asks before it can be read.
@MainActor
func downloadsFolderChecks() {
    let folder = FileManager.default.temporaryDirectory
        .appendingPathComponent("hashnotch-downloads-\(UUID().uuidString)", isDirectory: true)
    try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    func put(_ name: String) { try? Data().write(to: folder.appendingPathComponent(name)) }
    func finish(_ name: String) {
        try? FileManager.default.moveItem(
            at: folder.appendingPathComponent(name + ".crdownload"), to: folder.appendingPathComponent(name))
    }
    func wait(upTo seconds: Double, until done: () -> Bool) {
        let limit = Date().addingTimeInterval(seconds)
        while !done(), Date() < limit { RunLoop.current.run(until: Date().addingTimeInterval(0.02)) }
    }
    put("old.zip")
    put("film.mp4.crdownload")

    // The listing held up, as it is while the question is on screen. It gives up
    // by itself after two seconds, so a wait on this thread fails, not hangs.
    let answer = DispatchSemaphore(value: 0)
    let monitor = DownloadsMonitor(folder: folder) { url in
        _ = answer.wait(timeout: .now() + 2)
        answer.signal()
        return DownloadsMonitor.names(in: url)
    }
    let asked = Date()
    monitor.start(presence: LivePresence())
    check("the app carries on while macOS asks about Downloads", Date().timeIntervalSince(asked) < 1)
    answer.signal()
    wait(upTo: 0.6) { monitor.latest != nil }
    check("what was in Downloads already is not announced", monitor.latest == nil)
    finish("film.mp4")
    wait(upTo: 3) { monitor.latest != nil }
    check("and a download that finishes after the answer is", monitor.latest?.name == "film.mp4")
    monitor.stop()

    // Switched off with the question still unanswered.
    let late = DispatchSemaphore(value: 0)
    let presence = LivePresence()
    let left = DownloadsMonitor(folder: folder) { url in
        _ = late.wait(timeout: .now() + 2)
        late.signal()
        return DownloadsMonitor.names(in: url)
    }
    put("song.mp3.crdownload")
    left.start(presence: presence)
    left.stop()
    late.signal()
    wait(upTo: 0.4) { false }
    finish("song.mp3")
    wait(upTo: 0.6) { left.latest != nil }
    check("an answer after it was switched off starts nothing", left.latest == nil)

    check("a folder that cannot be read is not an empty one",
          DownloadsMonitor.names(in: folder.appendingPathComponent("nowhere")) == nil)
}
