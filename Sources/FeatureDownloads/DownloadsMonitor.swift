import Foundation
import SwiftUI
import HashNotchKit

/// A file that just finished downloading.
public struct FinishedDownload: Identifiable, Equatable {
    public let id: String        // file name
    public let name: String
    public let at: Date
}

/// Watches the Downloads folder and announces a file the moment its download
/// completes — like the iPhone's "download finished" moment. Browsers write
/// to a temporary part-file (`.crdownload`, `.download`, `.part`) and rename
/// it to the final name when done, so a NEW regular file whose name is not a
/// part-file, appearing while (or just after) a part-file was present, is a
/// completed download. Read-only: it lists names, never opens a file.
///
/// The folder is never listed on the main thread. The first time it is, macOS
/// asks whether HashNotch may look in Downloads, and the call does not return
/// until somebody answers: on the main thread, that is an app with no notch at
/// all for as long as the question is on screen.
@MainActor
public final class DownloadsMonitor: ObservableObject {
    @Published public private(set) var latest: FinishedDownload?

    private var watcher: DirectoryWatcher?
    private var sampler: PollingSampler?
    private weak var presence: LivePresence?
    /// What was there last time, or nil until the folder has been read once.
    private var known: Set<String>?
    private var sawPartFile = false
    private var clearWork: DispatchWorkItem?

    private static let partExtensions: Set<String> = ["crdownload", "download", "part", "tmp"]

    private let folder: URL
    private let list: @Sendable (URL) -> Set<String>?
    /// One at a time, so listings come back in the order they were asked for.
    private let queue = DispatchQueue(label: "com.hashnotch.downloads", qos: .utility)
    /// Raised by every start and stop, so an answer that arrives after the
    /// feature was switched off is dropped.
    private var generation = 0

    public convenience init() {
        self.init(
            folder: FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
                ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads"),
            list: { DownloadsMonitor.names(in: $0) }
        )
    }

    /// The folder, and how it is listed, are handed in so the checks can use one
    /// of their own and keep it waiting.
    package init(folder: URL, list: @escaping @Sendable (URL) -> Set<String>?) {
        self.folder = folder
        self.list = list
    }

    public func start(presence: LivePresence) {
        self.presence = presence
        known = nil
        sawPartFile = false
        generation += 1
        // What is there already is taken in first, so it is never announced, and
        // only then is the folder watched: opening it to watch it would wait on
        // the same question.
        read { [weak self] names in
            self?.take(names)
            self?.watch()
        }
    }

    private func watch() {
        // A download finishing IS a change to the folder, so wait to be told
        // instead of re-listing it every couple of seconds forever. A folder
        // nobody is writing to then costs nothing at all to watch.
        watcher = DirectoryWatcher(url: folder) { [weak self] in self?.scan() }
        if watcher == nil {
            // No Downloads folder, or no permission to watch it. Fall back to
            // the poll rather than quietly never noticing anything again.
            sampler = PollingSampler(interval: 3.0) { [weak self] in self?.scan() }
            sampler?.start()
        }
    }

    public func stop() {
        generation += 1
        watcher?.stop()
        watcher = nil
        sampler?.stop()
        sampler = nil
        clearWork?.cancel()
        clearWork = nil
        latest = nil
        presence?.setActive("downloads", false)
    }

    private func scan() {
        read { [weak self] names in self?.take(names) }
    }

    /// List the folder off the main thread and hand the names back on it.
    private func read(_ done: @escaping @MainActor (Set<String>?) -> Void) {
        let token = generation
        queue.async { [folder, list] in
            let names = list(folder)
            DispatchQueue.main.async {
                MainActor.assumeIsolated { [weak self] in
                    guard let self, self.generation == token else { return }
                    done(names)
                }
            }
        }
    }

    private func take(_ names: Set<String>?) {
        // A folder that could not be read says nothing about what is in it.
        guard let names else { return }
        let partPresent = names.contains(where: isPartName)
        guard let known else {
            self.known = names
            sawPartFile = partPresent
            return
        }
        // Only treat this as a completed download if a part-file was in flight
        // recently — otherwise a file merely copied in would masquerade as one.
        // A part-file seen in this scan or the previous one counts.
        let wasInFlight = sawPartFile || partPresent

        // New, non-part files that appeared since the last scan.
        let appeared = names.subtracting(known).filter { !isPartName($0) }
        self.known = names
        sawPartFile = partPresent

        guard wasInFlight, let name = appeared.sorted().last else { return }
        announce(FinishedDownload(id: name, name: name, at: Date()))
    }

    private func announce(_ download: FinishedDownload) {
        guard download != latest else { return }
        latest = download
        presence?.setActive("downloads", true)
        clearWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                self?.latest = nil
                self?.presence?.setActive("downloads", false)
            }
        }
        clearWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 6.0, execute: work)
    }

    /// The names in a folder, or nil when it cannot be read.
    package nonisolated static func names(in folder: URL) -> Set<String>? {
        guard let contents = try? FileManager.default.contentsOfDirectory(
            at: folder,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles, .skipsSubdirectoryDescendants]
        ) else { return nil }
        return Set(contents.map { $0.lastPathComponent })
    }

    /// A name is an in-progress download's temp file. Package-visible so the
    /// checks can pin the extension rule.
    package static func isPartFileName(_ name: String) -> Bool {
        let ext = (name as NSString).pathExtension.lowercased()
        return partExtensions.contains(ext)
    }

    private func isPartName(_ name: String) -> Bool { Self.isPartFileName(name) }
}
