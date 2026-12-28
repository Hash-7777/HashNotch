import Foundation

/// One feed file, as it stood when it was read.
package struct FeedFile: Equatable, Sendable {
    /// Which writing of the file this is. A file replaced by another with the
    /// same words in it is a different file, or the same one at a later time.
    package struct Stamp: Equatable, Sendable {
        package var number: UInt64
        package var seconds: Int
        package var nanoseconds: Int

        package init(number: UInt64, seconds: Int, nanoseconds: Int) {
            self.number = number
            self.seconds = seconds
            self.nanoseconds = nanoseconds
        }
    }

    package var path: String
    package var stamp: Stamp
    /// When it was put there.
    package var written: Date
    /// What it says, oldest first: everything that posts to a feed adds to the
    /// end of it.
    package var items: [LiveActivity]

    package init(path: String, stamp: Stamp, written: Date, items: [LiveActivity]) {
        self.path = path
        self.stamp = stamp
        self.written = written
        self.items = items
    }
}

/// What is remembered about the feeds between one look and the next, and what
/// follows from it: which alerts are new, when each arrived, which are still to
/// be shown and in what order.
///
/// A plain value with no files and no clock of its own, so every rule in it can
/// be pinned by the checks.
package struct ActivityLedger {
    private var files: [String: FeedFile] = [:]
    private var arrivals: [String: (activity: LiveActivity, at: Date)] = [:]
    /// Everything posted, one entry to an id, whether or not it is still shown.
    private var posted: [LiveActivity] = []

    package init() {}

    /// When this activity arrived.
    package func arrived(_ activity: LiveActivity) -> Date? { arrivals[activity.id]?.at }

    /// Takes in what the feeds say now. Files are given in order of preference:
    /// where two carry the same id, the first one's entry is the one believed.
    package mutating func take(_ fresh: [FeedFile], now: Date) {
        var seen = Set<String>()
        var next: [LiveActivity] = []
        for file in fresh {
            let again = Self.postedAgain(in: file, since: files[file.path], now: now)
            for activity in file.items where seen.insert(activity.id).inserted {
                next.append(activity)
                guard activity.id == again
                    || Self.startsFresh(activity, previously: arrivals[activity.id]?.activity)
                else { continue }
                // Arrived when it was written, not when it was read. The two
                // are a moment apart while the app is watching. When it was
                // not — the app was closed, or the Mac locked — this is what
                // stops an alert from an hour ago lighting the notch as if it
                // had just happened, and what lets a question say how long it
                // has really been waiting.
                arrivals[activity.id] = (activity, min(now, file.written))
            }
        }
        posted = next
        arrivals = arrivals.filter { seen.contains($0.key) }
        files = Dictionary(fresh.map { ($0.path, $0) }, uniquingKeysWith: { first, _ in first })
    }

    /// Whether this is something new, rather than the same words read again.
    ///
    /// Judged on the content and not the id alone. A poster uses one id for
    /// everything it sends, so "same id" says nothing about whether this is the
    /// same alert: judged by id, the second alert from anything was measured
    /// against the first one's clock, found to be long past, and dropped before
    /// it drew.
    package static func startsFresh(_ activity: LiveActivity, previously: LiveActivity?) -> Bool {
        previously != activity
    }

    /// The id of a notice that was posted a second time with the very same
    /// words, or nil.
    ///
    /// "Finished", then an hour later "finished" again: nothing in the entry
    /// differs, so content alone calls the second one a re-reading of the first
    /// and it is never shown. What does differ is that the file was written
    /// again. That alone is not enough, since a file is also written when
    /// somebody else posts to it or clears an entry of their own. A repeat is
    /// told apart by its place: posting takes out the poster's old entry and
    /// puts the new one last, so a file that has been written again, ends with
    /// a notice it already had, and is otherwise unchanged has had that notice
    /// posted to it again.
    ///
    /// Only a notice. The same question written down twice is still one
    /// question, and has been waiting since the first time.
    package static func postedAgain(in file: FeedFile, since before: FeedFile?, now: Date) -> String? {
        guard let before, before.stamp != file.stamp,
              let last = file.items.last, last.isNotice
        else { return nil }
        let earlier = before.items.filter { !$0.isExpired(at: now) }
        guard earlier.contains(last),
              Array(file.items.dropLast()) == earlier.filter({ $0.id != last.id })
        else { return nil }
        return last.id
    }

    /// What to show, the most pressing first.
    package func showing(now: Date, preferring preferred: TimeInterval?) -> [LiveActivity] {
        let current = posted.filter { activity in
            guard !activity.isExpired(at: now) else { return false }
            guard let leaves = leaves(activity, preferring: preferred) else { return true }
            return leaves > now
        }
        // The notch has room for one, and it is the first of these. A notice is
        // there for a few seconds and gone, so it goes in front of a question
        // that will still be standing when it leaves; behind it, it would come
        // and go without ever having been seen.
        let ranked = current.enumerated().sorted { left, right in
            let ranks = (Self.rank(left.element), Self.rank(right.element))
            if ranks.0 != ranks.1 { return ranks.0 < ranks.1 }
            guard left.element.isNotice else { return left.offset < right.offset }
            // Newest first, and of two that arrived together the later in the
            // file is the newer.
            let arrivals = (arrived(left.element) ?? now, arrived(right.element) ?? now)
            return arrivals.0 == arrivals.1 ? left.offset > right.offset : arrivals.0 > arrivals.1
        }
        return ranked.prefix(ActivitiesReader.maxActivities).map(\.element)
    }

    private static func rank(_ activity: LiveActivity) -> Int {
        if activity.isNotice { return activity.asksForYou ? 0 : 1 }
        return activity.showsCountdown ? 2 : 3
    }

    /// When the next of these is due to leave on its own.
    package func nextDeparture(of showing: [LiveActivity], preferring preferred: TimeInterval?) -> Date? {
        showing.compactMap { leaves($0, preferring: preferred) }.min()
    }

    private func leaves(_ activity: LiveActivity, preferring preferred: TimeInterval?) -> Date? {
        arrived(activity).flatMap { activity.dismissalDate(firstSeen: $0, preferring: preferred) }
    }
}
