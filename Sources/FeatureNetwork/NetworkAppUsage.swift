import Foundation
import CoreGraphics
import HashNotchKit

/// Which programs the traffic went through, kept the same way the totals are.
///
/// The totals beside them answer "how much"; this answers "what was it". A
/// figure of nine gigabytes today is not actionable on its own — it becomes
/// actionable the moment it says that eight of them were one program.
///
/// This is a different KIND of reading from everything else in the network
/// feature, and it is worth being plain about the difference. The byte counters
/// are per interface: they know how much went past and nothing whatever about
/// which program sent it. This asks macOS a second question — how much has each
/// of your own processes sent and received — so the app now knows the names of
/// the programs on this Mac that use the network. That is why it has its own
/// switch, and why turning it off stops the asking rather than hiding the
/// answer. It still leaves the Mac in every other respect: no address, no site,
/// no packet, and nothing about any of it goes anywhere.
///
/// The bookkeeping mirrors `NetworkUsage` deliberately. Both are counters that
/// only ever grow, turned into a day-by-day record by taking the difference
/// between one reading and the next, so the two figures shown side by side are
/// built the same way and cannot drift apart in their arithmetic.

/// What one process's counters read when they were last looked at.
///
/// Keyed by process rather than by program, because a counter belongs to a
/// running process: two runs of the same program are two counters, each
/// starting again at zero.
package struct ProcessBytes: Codable, Equatable, Sendable {
    package var received: UInt64
    package var sent: UInt64
    package var seenAt: Date

    package init(received: UInt64, sent: UInt64, seenAt: Date) {
        self.received = received
        self.sent = sent
        self.seenAt = seenAt
    }
}

/// One program's share of one day.
package struct AppBytes: Codable, Equatable, Sendable {
    package var received: UInt64
    package var sent: UInt64

    package init(received: UInt64 = 0, sent: UInt64 = 0) {
        self.received = received
        self.sent = sent
    }

    package var total: UInt64 { received &+ sent }
}

/// One day, broken down by program.
package struct AppDayUsage: Codable, Equatable, Sendable {
    package var day: Date
    package var apps: [String: AppBytes]

    package init(day: Date, apps: [String: AppBytes] = [:]) {
        self.day = day
        self.apps = apps
    }
}

/// The mark left behind when the count is started again, mirroring
/// `UsageReset` so the breakdown and the total it sits under agree about what
/// "since reset" means.
package struct AppUsageReset: Codable, Equatable, Sendable {
    package var at: Date
    package var dayApps: [String: AppBytes]

    package init(at: Date, dayApps: [String: AppBytes]) {
        self.at = at
        self.dayApps = dayApps
    }
}

/// The whole record: the days, and where each process's counters had got to.
package struct AppUsageLedger: Codable, Equatable, Sendable {
    package var days: [AppDayUsage]
    package var lastSeen: [String: ProcessBytes]
    /// Whether anything has been read yet.
    ///
    /// The very first reading is a baseline and counts nothing, because every
    /// process already running has a counter holding traffic from before
    /// anybody was watching. Every reading after it can trust that an unfamiliar
    /// process is a NEW one, whose counter started at zero since the last look.
    package var started: Bool
    package var reset: AppUsageReset?

    /// When the last sample was taken.
    ///
    /// The whole of the fix for the breakdown out-counting the total: it is
    /// what makes "did this process start since we last looked?" a question
    /// that can be answered rather than guessed at. Optional because a record
    /// written before this existed has no such time, and one that cannot say
    /// when it last looked treats every unfamiliar process as history — the
    /// direction that under-counts.
    package var lastSampleAt: Date?

    /// Whose icon stands beside each name, as the app's own identifier, for the
    /// names in the days above and no others. Optional because a record written
    /// before this existed has none, and must still load.
    package var iconIDs: [String: String]?

    package init(
        days: [AppDayUsage] = [],
        lastSeen: [String: ProcessBytes] = [:],
        started: Bool = false,
        reset: AppUsageReset? = nil,
        lastSampleAt: Date? = nil,
        iconIDs: [String: String]? = nil
    ) {
        self.iconIDs = iconIDs
        self.days = days
        self.lastSeen = lastSeen
        self.lastSampleAt = lastSampleAt
        self.started = started
        self.reset = reset
    }
}

/// One program in the panel: what it is called, and what it used.
package struct AppUsageShare: Equatable, Sendable {
    package var name: String
    package var received: UInt64
    package var sent: UInt64
    /// The app whose icon stands beside it, when there is one.
    package var iconID: String?

    package init(name: String, received: UInt64, sent: UInt64, iconID: String? = nil) {
        self.name = name
        self.received = received
        self.sent = sent
        self.iconID = iconID
    }

    package var total: UInt64 { received &+ sent }
}

/// The biggest programs, set against everything that went through.
package struct AppBreakdown: Equatable, Sendable {
    package var apps: [AppUsageShare]
    /// What the bar as a whole stands for: the total over the same span, as it
    /// stood when the programs were last asked.
    package var whole: UInt64

    package init(apps: [AppUsageShare] = [], whole: UInt64 = 0) {
        self.apps = apps
        // Two counters read a moment apart can disagree by a few bytes, and the
        // parts must never come to more than the whole they are parts of.
        self.whole = max(whole, apps.reduce(0) { $0 &+ $1.total })
    }

    package var isEmpty: Bool { apps.isEmpty }

    /// What none of the programs named accounts for: every other program, and
    /// whatever went through while this app was not running to see it.
    package var rest: UInt64 { whole - apps.reduce(0) { $0 &+ $1.total } }

    /// Every length in the bar, the rest last.
    package var parts: [UInt64] { apps.map(\.total) + (rest > 0 ? [rest] : []) }
}

/// How a reading of the per-process counters becomes a day-by-day record.
///
/// Pure, so the checks pin the arithmetic rather than whatever this machine's
/// own processes happened to be doing.
package enum NetworkAppUsageMath {
    /// Kept in step with `NetworkUsageMath.historyLength`, so the breakdown
    /// reaches back exactly as far as the total it explains.
    package static let historyLength = NetworkUsageMath.historyLength

    /// How many programs a day remembers.
    ///
    /// The panel shows two. It keeps more than that because the day is still
    /// being written: the program in third place at noon may be first by six,
    /// and a record that only ever kept the leaders would have thrown away the
    /// evidence for that before it happened. Twelve is far more than the panel
    /// will ever ask for and still small enough that sixty-two days of it is a
    /// few tens of kilobytes.
    package static let appsPerDay = 12

    /// A ceiling on how many processes are remembered between readings, so a
    /// machine that churns through short-lived processes cannot grow this
    /// record without end. The busiest sample on a working Mac is a few dozen.
    package static let processLimit = 256

    /// How long a process that has stopped appearing is remembered for.
    ///
    /// Short, unlike an interface, because a process id is not a lasting name:
    /// it is handed back to the system and given to something else. Holding one
    /// for weeks would eventually meet a different program wearing it and
    /// subtract one's counter from the other's.
    package static let forgetProcessAfter: TimeInterval = 10 * 60

    /// The program a process belongs to.
    ///
    /// `nettop` names a process `<program>.<pid>`, and a program name may
    /// itself contain dots, so the split is at the LAST one. Anything that does
    /// not end in a number is not a process line and is refused.
    ///
    /// The name is tidied here rather than where it is drawn, because the
    /// tidying decides what adds up with what. A browser or an Electron app
    /// does its networking in child processes called "<name> Helper", and
    /// leaving the suffix on would list one program twice — once as itself and
    /// once as its helper — with its data split between the two rows and
    /// neither of them true. Removing a suffix from the name this Mac reports
    /// is not the same as looking the program up in a list of applications this
    /// app knows about; nothing here has to be taught about any program.
    ///
    /// Nothing else is invented. `nettop` truncates a long name to fifteen
    /// characters, so what comes back can be a stump like `AMPDeviceDiscov`,
    /// and it is shown as a stump: a guessed name on the row that exists to say
    /// which program used your data would be worse than a short one.
    package static func programName(fromKey key: String) -> String? {
        guard let dot = key.lastIndex(of: "."), dot != key.startIndex else { return nil }
        let pid = key[key.index(after: dot)...]
        guard !pid.isEmpty, pid.allSatisfy(\.isNumber) else { return nil }
        return tidied(String(key[key.startIndex..<dot]))
    }

    /// The helper suffixes a program's own child processes carry.
    ///
    /// Longest first, so "Claude Helper (Renderer)" loses the whole suffix
    /// rather than being cut back to "Claude Helper (Renderer" by a shorter
    /// match landing first.
    package static let helperSuffixes = [
        " Helper (Renderer)", " Helper (GPU)", " Helper (Plugin)", " Helper",
    ]

    /// How many characters `nettop` allows a program name before it cuts it.
    ///
    /// Measured against this Mac rather than assumed: `com.apple.WebKi`,
    /// `Google Chrome H` and `AMPLibraryAgent` all come back at exactly this
    /// length, and the first two are plainly cut short.
    package static let reportedNameLimit = 15

    package static func tidied(_ raw: String) -> String {
        for suffix in helperSuffixes where raw.hasSuffix(suffix) {
            let name = String(raw.dropLast(suffix.count))
            return name.isEmpty ? raw : name
        }
        // A helper whose suffix was itself cut off. `Google Chrome Helper` is
        // 20 characters and arrives as `Google Chrome H`, so the rule above
        // never sees a suffix to remove and the browser appears in the list
        // under a name that is neither the browser's nor anything else's.
        //
        // This is not inventing a name. It fires only at the exact length macOS
        // truncates to, and only when what remains after the last space is the
        // beginning of the word "Helper" — so `Microsoft Excel`, which is also
        // fifteen characters and is not cut, keeps every letter of it. What it
        // recognises is the cut, and what it produces is the real program's own
        // name rather than a guess at the missing letters.
        guard raw.count == reportedNameLimit else { return raw }
        for length in stride(from: " Helper".count, through: 2, by: -1) {
            let partial = String(" Helper".prefix(length))
            guard raw.hasSuffix(partial) else { continue }
            let name = String(raw.dropLast(partial.count))
            return name.isEmpty ? raw : name
        }
        return raw
    }

    /// Whether a process's whole counter is traffic this app has not counted
    /// yet — which is true only if the process started since the last sample.
    ///
    /// This is the question that used to be answered by assumption, and the
    /// assumption was wrong in a way that could make a program's figure exceed
    /// the total it was a breakdown of.
    ///
    /// The old reasoning: a process missing from the last sample must have
    /// started since, and a process's counter starts at zero when the process
    /// does, so all of it is new. Sound reasoning, false premise. `nettop`
    /// lists the processes with traffic on the links it was asked about, so a
    /// process that is merely QUIET at the moment of a sample is not in it — and
    /// when it goes busy again, its whole lifetime's counter was booked into
    /// today. Measured on a real Mac before the fix: across four samples half a
    /// minute apart, two processes appeared that were absent from the first,
    /// and both had started half an hour before it.
    ///
    /// So the premise is checked. Anything that cannot be established — no
    /// start time, no record of a previous sample — is treated as history,
    /// because the two errors are not equal: under-counting shows a figure that
    /// is honestly a floor, which the panel already says it is, and
    /// over-counting shows a breakdown bigger than the thing it breaks down,
    /// which is arithmetic anybody can see is wrong.
    package static func countsWholeCounter(startedAt: Date?, since lastSample: Date?) -> Bool {
        guard let lastSample, let startedAt else { return false }
        return startedAt > lastSample
    }

    /// How much of a process's counter is new since it was last read.
    ///
    /// - Nothing has ever been read: nothing. Every counter in that first
    ///   sample holds traffic from before anybody was watching.
    /// - Never seen before: all of it ONLY if the process is known to have
    ///   started since the last sample — see `countsWholeCounter`. Otherwise
    ///   nothing, and this reading becomes its baseline.
    /// - Grown: the difference, which is the ordinary case.
    /// - Shrunk: a process id handed back and given to something else, so all
    ///   of what it now holds — on the same condition, since the something else
    ///   must also have started since we last looked.
    package static func delta(
        previous: UInt64?,
        current: UInt64,
        hasStarted: Bool,
        isNew: Bool
    ) -> UInt64 {
        guard hasStarted else { return 0 }
        guard let previous else { return isNew ? current : 0 }
        if current >= previous { return current - previous }
        return isNew ? current : 0
    }

    /// Folds one reading of the per-process counters into the ledger.
    /// - Parameter startTimes: when each process in the reading started, by the
    ///   same key. Supplied by the caller rather than looked up here, so this
    ///   stays a plain function of its arguments and the checks can hand it any
    ///   history they like.
    package static func folded(
        _ ledger: AppUsageLedger,
        reading: [String: ProcessBytes],
        now: Date,
        startTimes: [String: Date] = [:],
        owners: [String: ProgramOwner] = [:],
        calendar: Calendar = .current
    ) -> AppUsageLedger {
        var next = ledger

        var added: [String: AppBytes] = [:]
        for (key, bytes) in reading {
            guard let program = owners[key]?.name ?? programName(fromKey: key) else { continue }
            let previous = ledger.lastSeen[key]

            // The same refusal the totals make, for the same reason: a reading
            // whose predecessor was taken on an earlier day, long enough ago
            // that the app was plainly not running in between, cannot be put
            // against any one day. See `NetworkUsageMath.maximumGapAcrossDays`.
            if let previous,
               !calendar.isDate(previous.seenAt, inSameDayAs: now),
               now.timeIntervalSince(previous.seenAt) > NetworkUsageMath.maximumGapAcrossDays {
                continue
            }

            let isNew = countsWholeCounter(
                startedAt: startTimes[key], since: ledger.lastSampleAt)
            let received = delta(
                previous: previous?.received, current: bytes.received,
                hasStarted: ledger.started, isNew: isNew)
            let sent = delta(
                previous: previous?.sent, current: bytes.sent,
                hasStarted: ledger.started, isNew: isNew)
            guard received > 0 || sent > 0 else { continue }
            var entry = added[program] ?? AppBytes()
            entry.received &+= received
            entry.sent &+= sent
            added[program] = entry
        }

        let day = calendar.startOfDay(for: now)
        var today = next.days.first(where: { $0.day == day }) ?? AppDayUsage(day: day)
        for (program, bytes) in added {
            var entry = today.apps[program] ?? AppBytes()
            entry.received &+= bytes.received
            entry.sent &+= bytes.sent
            today.apps[program] = entry
        }
        // Only the day being written is trimmed. Trimming every day on every
        // fold would keep re-sorting sixty-two dictionaries a minute to no
        // purpose — the older ones cannot change again.
        today.apps = trimmed(today.apps)
        if let index = next.days.firstIndex(where: { $0.day == day }) {
            next.days[index] = today
        } else {
            next.days.append(today)
        }

        next.days.sort { $0.day < $1.day }
        if next.days.count > historyLength {
            next.days.removeFirst(next.days.count - historyLength)
        }

        // An icon is kept for as long as its name is in a day, and no longer.
        var icons = ledger.iconIDs ?? [:]
        for owner in owners.values { icons[owner.name] = owner.iconID ?? icons[owner.name] }
        let named = Set(next.days.flatMap(\.apps.keys))
        next.iconIDs = icons.filter { named.contains($0.key) }

        var seen = ledger.lastSeen
        for (key, bytes) in reading { seen[key] = bytes }
        seen = seen.filter { now.timeIntervalSince($0.value.seenAt) <= forgetProcessAfter }
        if seen.count > processLimit {
            let kept = seen.sorted { $0.value.seenAt > $1.value.seenAt }.prefix(processLimit)
            seen = Dictionary(uniqueKeysWithValues: kept.map { ($0.key, $0.value) })
        }
        next.lastSeen = seen
        next.started = true
        next.lastSampleAt = now
        return next
    }

    /// Keeps the biggest few, so one day's record cannot grow without end.
    package static func trimmed(_ apps: [String: AppBytes]) -> [String: AppBytes] {
        guard apps.count > appsPerDay else { return apps }
        let kept = apps.sorted { left, right in
            left.value.total == right.value.total
                ? left.key < right.key
                : left.value.total > right.value.total
        }.prefix(appsPerDay)
        return Dictionary(uniqueKeysWithValues: kept.map { ($0.key, $0.value) })
    }

    /// The programs that used the most over a span, biggest first.
    ///
    /// `from` is the start of the span — the same one the totals are summed
    /// over — or nil for a span with no fixed beginning.
    package static func topApps(
        _ ledger: AppUsageLedger,
        from: Date?,
        limit: Int,
        calendar: Calendar = .current
    ) -> [AppUsageShare] {
        let fromDay = from.map { calendar.startOfDay(for: $0) }
        var totals: [String: AppBytes] = [:]
        for entry in ledger.days where fromDay == nil || entry.day >= fromDay! {
            for (program, bytes) in entry.apps {
                var running = totals[program] ?? AppBytes()
                running.received &+= bytes.received
                running.sent &+= bytes.sent
                totals[program] = running
            }
        }

        // A reset part-way through a day: what that day already held is not
        // part of "since you reset it". Mirrors the totals exactly.
        if let reset = ledger.reset, let fromDay,
           calendar.startOfDay(for: reset.at) >= fromDay {
            for (program, before) in reset.dayApps {
                guard var running = totals[program] else { continue }
                running.received = running.received > before.received
                    ? running.received - before.received : 0
                running.sent = running.sent > before.sent ? running.sent - before.sent : 0
                totals[program] = running
            }
        }

        var shares: [AppUsageShare] = []
        for (program, bytes) in merged(totals) where bytes.total > 0 {
            shares.append(
                AppUsageShare(
                    name: program, received: bytes.received, sent: bytes.sent,
                    iconID: ledger.iconIDs?[program]))
        }
        // Biggest first, and ties broken by name so the order cannot flicker
        // between two draws of the same numbers.
        shares.sort { left, right in
            left.total == right.total ? left.name < right.name : left.total > right.total
        }
        return Array(shares.prefix(limit))
    }

    /// How long each part of the bar is drawn.
    ///
    /// Together with the gaps between them they fill the row exactly, whatever
    /// the figures are. A part too small to see is given the least that can be
    /// seen, since a program that used something must not be drawn as nothing,
    /// and the longest part pays for it.
    package static func segments(
        _ parts: [UInt64],
        full: CGFloat,
        gap: CGFloat,
        floor: CGFloat
    ) -> [CGFloat] {
        let sum = parts.reduce(0.0) { $0 + Double($1) }
        guard sum > 0 else { return parts.map { _ in 0 } }
        let room = full - gap * CGFloat(parts.count - 1)
        var widths = parts.map { max(floor, room * CGFloat(Double($0) / sum)) }
        if let longest = widths.indices.max(by: { widths[$0] < widths[$1] }) {
            widths[longest] -= widths.reduce(0, +) - room
        }
        return widths
    }

    /// Each part as a whole percentage, made to add up to a hundred.
    ///
    /// Rounded one at a time they come to ninety-nine or a hundred and one as
    /// often as not, beside a bar that is plainly full. So each is rounded down
    /// and the points left over go to the parts that lost the most.
    package static func percentages(_ parts: [UInt64]) -> [Int] {
        let sum = parts.reduce(0.0) { $0 + Double($1) }
        guard sum > 0 else { return parts.map { _ in 0 } }
        let exact = parts.map { Double($0) / sum * 100 }
        var whole = exact.map { Int($0) }
        let lost = exact.indices.sorted {
            let left = exact[$0] - Double(whole[$0]), right = exact[$1] - Double(whole[$1])
            return left == right ? $0 < $1 : left > right
        }
        for index in lost.prefix(max(0, 100 - whole.reduce(0, +))) { whole[index] += 1 }
        return whole
    }

    /// A share in words. A part that is there is never "0%", and one that is
    /// not alone is never "100%".
    package static func shareText(_ share: Int, parts: Int) -> String {
        if share == 0 { return "<1%" }
        return share == 100 && parts > 1 ? ">99%" : "\(share)%"
    }

    /// Folds together names that differ only in case.
    ///
    /// macOS genuinely reports `claude` and `Claude` as two programs, and in a
    /// strict sense they are: one is a command in a terminal, the other is an
    /// application. But the list exists to answer "what used my data", and two
    /// rows wearing the same word is a worse answer than one — it reads as the
    /// app having counted something twice, which is the reading that costs
    /// trust even when the figures are right.
    ///
    /// Done at the point of DISPLAY rather than when folding, so the record
    /// underneath keeps both apart. Nothing is lost that could be wanted back,
    /// and a ledger written before this existed reads correctly without being
    /// migrated.
    ///
    /// The surviving name is the one that looks like an application: macOS
    /// capitalises them, so a capitalised variant wins over a lower-case one.
    /// Between two of the same kind, the bigger wins, and an exact tie is
    /// broken alphabetically so the answer cannot change between two draws of
    /// the same numbers.
    package static func merged(_ totals: [String: AppBytes]) -> [String: AppBytes] {
        var groups: [String: (name: String, bytes: AppBytes)] = [:]
        for (rawName, bytes) in totals {
            // Tidied HERE as well as when folding, so a record written before a
            // tidying rule existed reads correctly without being migrated. A
            // ledger holding both `Google Chrome H` and `Google Chrome` — one
            // from before the truncated-helper rule and one from after — is a
            // ledger that would otherwise show the same browser twice.
            // The names macOS's own services were recorded under, the same way.
            let name = ProgramOwner.recordedNames[rawName] ?? tidied(rawName)
            let key = name.lowercased()
            guard var group = groups[key] else {
                groups[key] = (name, bytes)
                continue
            }
            group.bytes.received &+= bytes.received
            group.bytes.sent &+= bytes.sent
            group.name = preferredName(group.name, name, totals: totals)
            groups[key] = group
        }
        return Dictionary(uniqueKeysWithValues: groups.values.map { ($0.name, $0.bytes) })
    }

    /// Which spelling of a name to show.
    package static func preferredName(
        _ left: String,
        _ right: String,
        totals: [String: AppBytes]
    ) -> String {
        let leftIsApp = left.first?.isUppercase == true
        let rightIsApp = right.first?.isUppercase == true
        if leftIsApp != rightIsApp { return leftIsApp ? left : right }
        let leftBytes = totals[left]?.total ?? 0
        let rightBytes = totals[right]?.total ?? 0
        if leftBytes != rightBytes { return leftBytes > rightBytes ? left : right }
        return left < right ? left : right
    }

    /// Starts the breakdown again, without disturbing the day-by-day record the
    /// other two spans read from.
    package static func afterReset(
        _ ledger: AppUsageLedger,
        now: Date,
        calendar: Calendar = .current
    ) -> AppUsageLedger {
        var next = ledger
        let day = calendar.startOfDay(for: now)
        let today = next.days.first(where: { $0.day == day })?.apps ?? [:]
        next.reset = AppUsageReset(at: now, dayApps: today)
        return next
    }
}

/// Where the breakdown is kept between launches: beside the totals, in the
/// app's own preferences, so the promise that this app writes no files holds.
package enum NetworkAppUsageStore {
    package static let key = "hashnotch.network.apps.v1"

    package static func load(from defaults: UserDefaults) -> AppUsageLedger? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(AppUsageLedger.self, from: data)
    }

    package static func save(_ ledger: AppUsageLedger, to defaults: UserDefaults) {
        guard let data = try? JSONEncoder().encode(ledger) else { return }
        defaults.set(data, forKey: key)
    }

    package static func clear(from defaults: UserDefaults) {
        defaults.removeObject(forKey: key)
    }
}
