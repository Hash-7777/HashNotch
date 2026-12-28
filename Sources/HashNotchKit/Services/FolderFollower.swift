import Foundation

/// Calls back when anything in a folder changes, for as long as this exists —
/// including while the folder itself comes and goes.
///
/// `DirectoryWatcher` holds one folder open, so a folder that is not there yet
/// cannot be watched, and one that is deleted and made again leaves the watcher
/// holding the old one, hearing nothing. This watches the parent as well. When
/// the parent changes and the folder is no longer the same folder, it takes
/// hold of the new one and says so.
///
/// The parent can be a busy place — a home folder is — so a change there costs
/// one look at the folder's identity and nothing else.
@MainActor
public final class FolderFollower {
    private let folder: URL
    /// A file in the folder whose contents matter as much as its presence.
    ///
    /// A folder says when a file is added, removed or replaced. It says nothing
    /// when one is written over in place, which is what a plain redirect in a
    /// shell script does, so that file is watched too.
    private let file: URL?
    private let onChange: () -> Void
    private var parentWatcher: DirectoryWatcher?
    private var folderWatcher: DirectoryWatcher?
    private var fileWatcher: DirectoryWatcher?
    private var folderIdentity: [UInt64]?
    private var fileIdentity: [UInt64]?

    public init(_ folder: URL, file name: String? = nil, onChange: @escaping () -> Void) {
        self.folder = folder
        file = name.map { folder.appendingPathComponent($0) }
        self.onChange = onChange
        // The parent first: a folder made between the two is then noticed by
        // one or the other, and never by neither.
        parentWatcher = DirectoryWatcher(url: folder.deletingLastPathComponent()) { [weak self] in
            guard let self, Self.identity(of: self.folder) != self.folderIdentity else { return }
            self.takeHold()
            self.onChange()
        }
        takeHold()
    }

    public func stop() {
        for watcher in [parentWatcher, folderWatcher, fileWatcher] { watcher?.stop() }
        parentWatcher = nil
        folderWatcher = nil
        fileWatcher = nil
    }

    private func takeHold() {
        folderIdentity = Self.identity(of: folder)
        folderWatcher?.stop()
        folderWatcher = DirectoryWatcher(url: folder) { [weak self] in
            self?.takeHoldOfFile()
            self?.onChange()
        }
        takeHoldOfFile()
    }

    /// Watches the file that is there now, which after a replacement is not the
    /// one that was there before.
    private func takeHoldOfFile() {
        guard let file else { return }
        let identity = Self.identity(of: file)
        guard identity != fileIdentity || fileWatcher == nil else { return }
        fileIdentity = identity
        fileWatcher?.stop()
        fileWatcher = DirectoryWatcher(url: file) { [weak self] in self?.onChange() }
    }

    /// The device and number of whatever is at a path, or nil when nothing is.
    package nonisolated static func identity(of url: URL) -> [UInt64]? {
        var info = stat()
        guard lstat(url.path, &info) == 0 else { return nil }
        return [UInt64(bitPattern: Int64(info.st_dev)), UInt64(info.st_ino)]
    }
}
