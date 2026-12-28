import Darwin
import Foundation
import HashNotchKit

/// What to call a process, so a row names something somebody recognises.
///
/// `nettop` answers with a process name cut to fifteen characters, and a great
/// deal of an app's traffic does not go through the app's own process at all. A
/// browser's pages are fetched by a networking process that belongs to WebKit,
/// so the row that should have said Safari said `com.apple.WebKi`.
///
/// Every name here is read from this Mac rather than guessed: the name inside
/// the application's own bundle, or the file name of the program that is
/// running. The one list written down is for macOS's own services, whose file
/// names mean nothing to anybody, and it says what Apple's manual page for each
/// says it is for.
package struct ProgramOwner: Equatable, Sendable {
    package var name: String
    /// The app whose icon stands beside the name, when there is one.
    package var iconID: String?

    package init(name: String, iconID: String? = nil) {
        self.name = name
        self.iconID = iconID
    }

    /// What macOS's own background services are called when Apple's manual
    /// says nothing plain about one.
    package static let systemName = "macOS services"

    /// The services with a plain answer, by the name of the program.
    package static let services: [String: String] = [
        "AMPLibraryAgent": "Music and TV library",
        "apsd": "Notifications",
        "bird": "iCloud Drive",
        "cloudd": "iCloud",
        "helpd": "Mac Help",
        "locationd": "Location Services",
        "mDNSResponder": "DNS lookups",
        "nsurlsessiond": "Background transfers",
        "photolibraryd": "Photos library",
        "replicatord": "Widget sync",
        "sharingd": "AirDrop and Handoff",
        "timed": "Clock sync",
        "trustd": "Certificate checks",
    ]

    /// Names already in a record from before owners were looked up.
    ///
    /// The process they stood for is long gone, so which app it belonged to
    /// cannot be asked any more. This one is WebKit's networking process, which
    /// is Safari's and also that of any app that shows web pages.
    package static let recordedNames: [String: String] = services.merging(
        ["com.apple.WebKi": "Safari and web views"], uniquingKeysWith: { first, _ in first })

    /// The application a program lives in: the OUTERMOST bundle on its path, so
    /// a helper several bundles deep belongs to the app it was shipped in.
    ///
    /// The developer tools are the exception. They are ordinary commands that
    /// happen to be delivered inside an app, and somebody fetching with one has
    /// not used that app at all.
    package static func applicationPath(of executable: String) -> String? {
        guard !executable.contains(".app/Contents/Developer/") else { return nil }
        var path = ""
        for part in executable.split(separator: "/") {
            path += "/" + part
            if part.hasSuffix(".app") { return path }
        }
        return nil
    }

    /// Whether a program is a piece of macOS rather than something installed or
    /// typed. `/usr/bin` is left out on purpose: those are commands.
    package static func isPartOfMacOS(_ executable: String) -> Bool {
        ["/System/", "/usr/libexec/", "/usr/sbin/", "/sbin/", "/Library/Apple/"]
            .contains { executable.hasPrefix($0) }
    }

    /// The whole name of a program whose name arrived cut short, or the name as
    /// it arrived. Completed only from the program's own file name, and only
    /// when what arrived is plainly the beginning of it.
    package static func completed(_ reported: String, executable: String) -> String {
        guard reported.count == NetworkAppUsageMath.reportedNameLimit else { return reported }
        let file = executable.split(separator: "/").last.map(String.init) ?? ""
        return file.hasPrefix(reported) ? file : reported
    }

    /// Settles who a program belongs to. Pure but for the three questions it is
    /// handed, so the checks can answer those with any Mac they like.
    ///
    /// - Parameters:
    ///   - reported: the name `nettop` gave.
    ///   - executable: the program's own path.
    ///   - responsible: the path of the process macOS holds responsible for it.
    ///   - parents: the paths of the processes that started it, nearest first.
    ///   - describe: the name and identifier inside a bundle, and whether it
    ///     has an icon.
    package static func resolve(
        reported: String,
        executable: String,
        responsible: () -> String?,
        parents: () -> [String],
        describe: (String) -> BundleFacts
    ) -> ProgramOwner {
        if let app = applicationPath(of: executable) {
            return owner(bundle: app, parents: parents, describe: describe)
        }
        guard isPartOfMacOS(executable) else {
            return ProgramOwner(name: completed(reported, executable: executable))
        }
        // Asked only for a piece of macOS. A command started from a terminal
        // has that terminal answering for it, and a row reading "Terminal"
        // would name the wrong thing.
        if let path = responsible(), let app = applicationPath(of: path) {
            return owner(bundle: app, parents: { [] }, describe: describe)
        }
        let file = executable.split(separator: "/").last.map(String.init) ?? reported
        return ProgramOwner(name: services[file] ?? systemName)
    }

    /// An application's own name, and whose icon to draw beside it.
    ///
    /// A command-line tool can be shipped as a bundle with a proper name and no
    /// icon. It is shown with the icon of the app that started it, and only
    /// when the two come from the same maker.
    private static func owner(
        bundle: String,
        parents: () -> [String],
        describe: (String) -> BundleFacts
    ) -> ProgramOwner {
        let facts = describe(bundle)
        guard let id = facts.identifier else { return ProgramOwner(name: facts.name) }
        guard !facts.hasIcon else { return ProgramOwner(name: facts.name, iconID: id) }
        for path in parents() {
            guard let app = applicationPath(of: path), app != bundle else { continue }
            let starter = describe(app)
            guard starter.hasIcon, let starterID = starter.identifier,
                  maker(of: starterID) == maker(of: id)
            else { continue }
            return ProgramOwner(name: facts.name, iconID: starterID)
        }
        return ProgramOwner(name: facts.name)
    }

    /// The maker's part of an identifier: `com.example` of `com.example.thing`.
    private static func maker(of identifier: String) -> String? {
        let parts = identifier.split(separator: ".")
        guard parts.count > 2 else { return nil }
        return parts.prefix(2).joined(separator: ".").lowercased()
    }

    /// What a bundle says about itself.
    package struct BundleFacts: Equatable, Sendable {
        package var name: String
        package var identifier: String?
        package var hasIcon: Bool

        package init(name: String, identifier: String?, hasIcon: Bool) {
            self.name = name
            self.identifier = identifier
            self.hasIcon = hasIcon
        }
    }

    /// The longest name worth carrying. A bundle can call itself anything.
    package static let nameLimit = 40

    /// A bundle's own words made safe for one line: no line breaks, no
    /// surrounding space, and never longer than the row could show.
    package static func cleaned(_ name: String) -> String {
        let line = name.unicodeScalars
            .filter { !CharacterSet.controlCharacters.contains($0) && !CharacterSet.newlines.contains($0) }
            .reduce(into: "") { $0.unicodeScalars.append($1) }
            .trimmingCharacters(in: .whitespaces)
        return String(line.prefix(nameLimit))
    }

    // MARK: - Asking this Mac

    /// The owner of every process in a reading that can still be asked about.
    package static func owners(for keys: some Sequence<String>) -> [String: ProgramOwner] {
        var found: [String: ProgramOwner] = [:]
        var described: [String: BundleFacts] = [:]
        for key in keys {
            guard let pid = ProcessStart.pid(fromKey: key),
                  let reported = NetworkAppUsageMath.programName(fromKey: key),
                  let executable = executable(of: pid)
            else { continue }
            found[key] = resolve(
                reported: reported,
                executable: executable,
                responsible: { ResponsibleProcess.responsible(for: pid).flatMap(Self.executable) },
                parents: { Self.parents(of: pid).compactMap(Self.executable) },
                describe: { path in
                    if let known = described[path] { return known }
                    let facts = facts(ofBundle: path)
                    described[path] = facts
                    return facts
                })
        }
        return found
    }

    private static func executable(of pid: pid_t) -> String? {
        var buffer = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
        guard proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 else { return nil }
        return String(cString: buffer)
    }

    /// The processes above this one, nearest first. Six is deeper than any app
    /// nests what it starts, and a limit is what stops a loop.
    private static func parents(of pid: pid_t) -> [pid_t] {
        var chain: [pid_t] = []
        var current = pid
        while chain.count < 6, let parent = ProcessStart.parent(of: current), parent > 1 {
            chain.append(parent)
            current = parent
        }
        return chain
    }

    private static func facts(ofBundle path: String) -> BundleFacts {
        let file = (path as NSString).lastPathComponent
        let fallback = file.hasSuffix(".app") ? String(file.dropLast(4)) : file
        guard let bundle = Bundle(path: path) else {
            return BundleFacts(name: cleaned(fallback), identifier: nil, hasIcon: false)
        }
        func text(_ key: String) -> String? {
            guard let value = bundle.object(forInfoDictionaryKey: key) as? String else { return nil }
            let name = cleaned(value)
            return name.isEmpty ? nil : name
        }
        return BundleFacts(
            name: text("CFBundleDisplayName") ?? text("CFBundleName") ?? cleaned(fallback),
            identifier: bundle.bundleIdentifier,
            hasIcon: text("CFBundleIconFile") != nil || text("CFBundleIconName") != nil)
    }
}
