import Foundation
import SwiftUI
import HashNotchKit

/// Watches the activity feeds and keeps what they say on the notch.
///
/// Nothing here runs on a schedule unless it has to. The feeds are watched
/// rather than polled, the clock runs only while a request is standing, and a
/// notice is dismissed by a single timer set for the exact moment it is due.
/// With nothing posted, this costs nothing.
@MainActor
public final class ActivitiesMonitor: ObservableObject {
    /// What to show, the most pressing first.
    @Published public private(set) var activities: [LiveActivity] = []
    @Published public private(set) var now: Date = Date()
    /// Whether the hook installed in the home folder is the one this build
    /// ships. `.unknown` until something has been read, so nothing is claimed
    /// before anything is known.
    @Published public private(set) var hookState: HookState = .unknown

    private let hookQueue = DispatchQueue(label: "com.hashnotch.hookcheck", qos: .utility)
    private var hookCheckedAt: Date = .distantPast

    /// How often the installed hook is looked at again.
    ///
    /// The answer changes exactly once — when somebody runs the installer — and
    /// the notice has to go away when they do, or it teaches people that fixing
    /// the thing it asked for does nothing. A minute is far more often than
    /// that needs, and it is two file reads.
    private static let hookCheckInterval: TimeInterval = 60

    private let home: URL
    private let snapshots: URL
    /// One for each folder something can post to. A folder that is not there
    /// yet is waited for, so the first app ever to post is heard the first time
    /// it does.
    private var followers: [FolderFollower] = []
    private var ledger = ActivityLedger()
    private var clock: PollingSampler?
    private var dismissalWork: DispatchWorkItem?
    private weak var presence: LivePresence?

    /// How long a notice stays. The poster suggests a duration; this is the
    /// reader's preference, and the reader wins — it is your notch.
    private weak var settings: SettingsStore?

    public convenience init() {
        self.init(
            home: FileManager.default.homeDirectoryForCurrentUser,
            snapshots: LocalActivityFeed.directory)
    }

    /// The folders are handed in so the checks can post to some of their own.
    package init(home: URL, snapshots: URL) {
        self.home = home
        self.snapshots = snapshots
    }

    /// When this activity first arrived, for anything that wants to say how
    /// long it has been standing there rather than how long it has left.
    package func arrived(_ activity: LiveActivity) -> Date? { ledger.arrived(activity) }

    public func start(presence: LivePresence, settings: SettingsStore? = nil) {
        self.presence = presence
        self.settings = settings
        followers = ActivitiesReader.feedFolders.map { name in
            FolderFollower(home.appendingPathComponent(name, isDirectory: true),
                           file: ActivitiesReader.feedName) { [weak self] in self?.reload() }
        } + [FolderFollower(snapshots) { [weak self] in self?.reload() }]
        reload()
    }

    /// Stops watching, and forgets what was seen.
    public func stop() {
        suspend()
        ledger = ActivityLedger()
    }

    /// Stops watching, and keeps what was seen.
    ///
    /// For a lock or a sleep, after which the same question may still be
    /// standing and has been waiting the whole time.
    public func suspend() {
        followers.forEach { $0.stop() }
        followers = []
        clock?.stop()
        clock = nil
        dismissalWork?.cancel()
        dismissalWork = nil
        presence?.setActive("activities", false)
    }

    private func reload() {
        let now = Date()
        ledger.take(ActivitiesReader.files(home: home, snapshots: snapshots, now: now), now: now)
        show()
        // Riding on the feed rather than on a clock of its own. The feed
        // changes when a tool posts, and somebody who has just run the
        // installer is somebody about to use their tools — so the moment the
        // answer could have changed is a moment this is already awake for. The
        // throttle stops a burst of posts turning into a burst of file reads.
        refreshHookState()
    }

    /// Read the installed hook's version again, at most once a minute and off
    /// the main thread.
    ///
    /// Public because the settings page connects the hook and then needs the
    /// notice above it to stop saying it is out of date — the alternative is a
    /// page that reports the state it had before the button was pressed.
    public func refreshHookState() {
        let now = Date()
        guard now.timeIntervalSince(hookCheckedAt) >= Self.hookCheckInterval else { return }
        hookCheckedAt = now
        hookQueue.async { [weak self] in
            let state = HookInstallation.currentState()
            Task { @MainActor [weak self] in
                guard let self, state != self.hookState else { return }
                self.hookState = state
            }
        }
    }

    /// Works out what to show from what has already been read. No file is
    /// opened here, so it costs nothing to ask again as time passes.
    private func show() {
        let moment = Date()
        let preferred = settings?.alerts.noticeSeconds
        let showing = ledger.showing(now: moment, preferring: preferred)
        let changed = showing != activities
        if changed { activities = showing }
        presence?.setActive("activities", !showing.isEmpty)
        // The colour of the island's edge belongs to whichever of these comes
        // first, and the island does not watch this list. Without being told,
        // a "finished" that took the place of a "needs you" kept its colour.
        if changed { presence?.changed("activities") }
        schedule(ledger.nextDeparture(of: showing, preferring: preferred), from: moment)
        runClock(showing.contains(where: \.showsCountdown))
    }

    /// The one-second clock exists only for a request that is standing: to say
    /// how long it has waited, and to take it down when it ends.
    private func runClock(_ needed: Bool) {
        guard needed else {
            clock?.stop()
            clock = nil
            return
        }
        guard clock == nil else { return }
        let clock = PollingSampler(interval: 1.0) { [weak self] in
            guard let self else { return }
            self.now = Date()
            self.show()
            // How hard a standing request presses is worked out from this
            // clock, by the island, while it draws. The island is not watching
            // this clock — it watches which features are live, and this one has
            // been live the whole time it has been waiting — so without this
            // the line it traces would keep the urgency it had at the moment
            // the request arrived, which is none.
            self.presence?.changed("activities")
        }
        self.clock = clock
        clock.start()
    }

    /// Wake exactly once, when the soonest notice is due to leave — something
    /// measured in seconds cannot wait for a tick that may not be running.
    private func schedule(_ departure: Date?, from moment: Date) {
        dismissalWork?.cancel()
        dismissalWork = nil
        guard let departure else { return }
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.show() }
        }
        dismissalWork = work
        DispatchQueue.main.asyncAfter(
            deadline: .now() + max(0.05, departure.timeIntervalSince(moment)), execute: work)
    }
}
