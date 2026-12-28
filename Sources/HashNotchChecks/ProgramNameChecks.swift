import AppKit
import FeatureNetwork
import Foundation
import HashNotchKit

/// What a process is called, and how its share is drawn.
@MainActor
func programNameChecks() {
    typealias Facts = ProgramOwner.BundleFacts
    let bundles: [String: Facts] = [
        "/Applications/Browser.app": Facts(name: "Browser", identifier: "com.maker.browser", hasIcon: true),
        "/System/Applications/Pages.app": Facts(name: "Pages", identifier: "com.apple.pages", hasIcon: true),
        "/Applications/Studio.app": Facts(name: "Studio", identifier: "com.maker.studio", hasIcon: true),
        "/Applications/Other.app": Facts(name: "Other", identifier: "com.other.app", hasIcon: true),
        "/opt/maker/tool.app": Facts(name: "Studio Tool", identifier: "com.maker.tool", hasIcon: false),
    ]
    func owner(
        _ reported: String, _ executable: String,
        responsible: String? = nil, parents: [String] = []
    ) -> ProgramOwner {
        ProgramOwner.resolve(
            reported: reported, executable: executable,
            responsible: { responsible }, parents: { parents },
            describe: { bundles[$0] ?? Facts(name: "unread", identifier: nil, hasIcon: false) })
    }

    let helper = "/Applications/Browser.app/Contents/Frameworks/Browser Helper.app/Contents/MacOS/Browser Helper"
    check("a helper is its app, by the app's own name",
          owner("Browser Helper", helper) == ProgramOwner(name: "Browser", iconID: "com.maker.browser"))
    let webKit = "/System/Library/Frameworks/WebKit.framework/XPCServices/com.apple.WebKit.Networking.xpc/Contents/MacOS/com.apple.WebKit.Networking"
    let pages = "/System/Applications/Pages.app/Contents/MacOS/Pages"
    check("web traffic belongs to the app showing the page",
          owner("com.apple.WebKi", webKit, responsible: pages).name == "Pages")
    check("and is macOS's own when no app answers for it",
          owner("com.apple.WebKi", webKit).name == ProgramOwner.systemName)

    // A command is not the terminal it was typed in.
    let terminal = "/System/Applications/Terminal.app/Contents/MacOS/Terminal"
    check("a command keeps its own name",
          owner("curl", "/usr/bin/curl", responsible: terminal) == ProgramOwner(name: "curl"))
    check("one that arrived cut short is completed from its own file",
          owner("git-remote-http", "/opt/git/libexec/git-remote-https").name == "git-remote-https")
    check("and nothing is completed from a file that does not match",
          owner("fifteen-letters", "/opt/tool/versions/2.1").name == "fifteen-letters")
    check("a tool shipped inside the developer app is still a command",
          owner("git", "/Applications/Studio.app/Contents/Developer/usr/bin/git").name == "git")

    check("a macOS service is named for what it does",
          owner("cloudd", "/System/Library/PrivateFrameworks/CloudKitDaemon.framework/Support/cloudd").name == "iCloud")
    check("one with nothing plain to say about it is still called macOS",
          owner("somethingd", "/usr/libexec/somethingd").name == ProgramOwner.systemName)

    // A tool with a proper name and no picture.
    let tool = "/opt/maker/tool.app/Contents/MacOS/tool"
    let studio = "/Applications/Studio.app/Contents/MacOS/Studio"
    let other = "/Applications/Other.app/Contents/MacOS/Other"
    check("a tool with no icon wears its maker's",
          owner("tool", tool, parents: ["/bin/zsh", studio])
              == ProgramOwner(name: "Studio Tool", iconID: "com.maker.studio"))
    check("and never somebody else's",
          owner("tool", tool, parents: [other]) == ProgramOwner(name: "Studio Tool"))

    check("a name cannot bring a line break or a paragraph with it",
          ProgramOwner.cleaned(" Two\nLines\u{0} ") == "TwoLines"
              && ProgramOwner.cleaned(String(repeating: "a", count: 400)).count == ProgramOwner.nameLimit)

    // The real thing, about the one process certain to be running.
    let mine = ProcessInfo.processInfo.processIdentifier
    let me = ProgramOwner.owners(for: ["HashNotchChecks.\(mine)", "gone.999999"])
    check("a running program is named from this Mac", me["HashNotchChecks.\(mine)"]?.name == "HashNotchChecks")
    check("and one that has gone keeps the name it came with", me["gone.999999"] == nil)

    // Drawn to fill its square. A corner of a real icon is empty and its middle
    // is not, so the middle is what is asked.
    let icon = AppIcons.icon(for: "com.apple.finder")
    let bitmap = icon?.representations.first as? NSBitmapImageRep
    let middle = bitmap.flatMap { $0.colorAt(x: $0.pixelsWide / 2, y: $0.pixelsHigh / 2) }?.alphaComponent ?? 0
    check("an app's icon fills its place", middle > 0.9)

    recordChecks()
    shareChecks()
}

/// The names in the day-by-day record.
@MainActor
private func recordChecks() {
    let calendar = Calendar.current
    let start = calendar.startOfDay(for: Date()).addingTimeInterval(12 * 3600)
    func bytes(_ amount: UInt64, _ at: Date) -> ProcessBytes { ProcessBytes(received: amount, sent: 0, seenAt: at) }
    let owners = [
        "com.apple.WebKi.1": ProgramOwner(name: "Pages", iconID: "com.apple.pages"),
        "Pages.2": ProgramOwner(name: "Pages", iconID: "com.apple.pages"),
    ]
    var ledger = AppUsageLedger()
    for (step, amount) in [UInt64(1_000), 6_000].enumerated() {
        let now = start.addingTimeInterval(Double(step) * 60)
        ledger = NetworkAppUsageMath.folded(
            ledger,
            reading: ["com.apple.WebKi.1": bytes(amount, now), "Pages.2": bytes(amount, now), "curl.3": bytes(amount, now)],
            now: now, owners: owners, calendar: calendar)
    }
    let top = NetworkAppUsageMath.topApps(ledger, from: start, limit: 3, calendar: calendar)
    check("an app and its helper are one row, with its icon",
          top.first == AppUsageShare(name: "Pages", received: 10_000, sent: 0, iconID: "com.apple.pages"))
    check("a process nobody could name keeps the name it came with", top.last?.name == "curl")

    // Icons are kept for names in the record and no others.
    ledger.iconIDs?["Long gone"] = "com.long.gone"
    ledger = NetworkAppUsageMath.folded(ledger, reading: [:], now: start.addingTimeInterval(180), calendar: calendar)
    check("no icon is remembered for a name that is not in the record",
          ledger.iconIDs == ["Pages": "com.apple.pages"])

    let before = Data(#"{"days":[],"lastSeen":{},"started":true}"#.utf8)
    check("a record from before icons still loads",
          (try? JSONDecoder().decode(AppUsageLedger.self, from: before))?.started == true)
    let old = NetworkAppUsageMath.merged([
        "com.apple.WebKi": AppBytes(received: 5), "cloudd": AppBytes(received: 1), "iCloud": AppBytes(received: 2),
    ])
    check("names from before are read as what they were",
          old["Safari and web views"]?.received == 5 && old["iCloud"]?.received == 3 && old.count == 2)
}

/// The bar, and the percentages beside it.
@MainActor
private func shareChecks() {
    func app(_ name: String, _ amount: UInt64) -> AppUsageShare { AppUsageShare(name: name, received: amount, sent: 0) }
    let day = AppBreakdown(apps: [app("a", 600), app("b", 300)], whole: 1_000)
    check("what no named program accounts for is the rest", day.rest == 100 && day.parts == [600, 300, 100])
    let over = AppBreakdown(apps: [app("a", 600), app("b", 500)], whole: 1_000)
    check("the parts never come to more than the whole", over.whole == 1_100 && over.rest == 0)
    check("and with nothing left over there is no row for it", over.parts == [600, 500])

    let gap = NetworkAppsMetrics.gap, floor = NetworkAppsMetrics.minimumSegment
    func widths(_ parts: [UInt64]) -> [CGFloat] {
        NetworkAppUsageMath.segments(parts, full: Panel.rowWidth, gap: gap, floor: floor)
    }
    let filled = [[600, 300, 100], [1, 1, 10_000_000_000, 1], [5], [7, 7, 7, 7]].allSatisfy { parts in
        let drawn = widths(parts.map(UInt64.init))
        let total = drawn.reduce(0, +) + gap * CGFloat(parts.count - 1)
        return abs(total - Panel.rowWidth) < 0.001 && drawn.allSatisfy { $0 >= floor }
    }
    check("the bar is always full, and every part of it can be seen", filled)
    check("nothing measured is nothing drawn", widths([0, 0]) == [0, 0])

    let sums = [[1, 1, 1], [651, 633, 244, 262], [999, 1], [1, 0, 0, 5]].allSatisfy {
        NetworkAppUsageMath.percentages($0.map(UInt64.init)).reduce(0, +) == 100
    }
    check("the percentages add up to a hundred", sums)
    check("and each is its own share to within a point",
          NetworkAppUsageMath.percentages([651, 633, 244, 262]) == [36, 35, 14, 15])
    check("a share is never rounded away to nothing, or up to all of it",
          [(0, 2), (100, 2), (100, 1), (36, 4)].map { NetworkAppUsageMath.shareText($0.0, parts: $0.1) }
              == ["<1%", ">99%", "100%", "36%"])
    check("nothing measured is no percentage at all", NetworkAppUsageMath.percentages([0, 0]) == [0, 0])
}
