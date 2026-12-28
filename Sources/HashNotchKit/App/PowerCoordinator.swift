import AppKit

/// Stops the island when nobody can see it, and hides it outright when nobody
/// should.
///
/// Two different states, and they are not the same thing:
///
/// **Screen asleep.** Sampling nothing when nobody is looking is the single
/// biggest battery win: no timers fire, no work happens, until the display
/// comes back. Combined with the tolerant, coalesced timers in
/// `PollingSampler`, the app's idle cost is effectively nil.
///
/// **Screen locked.** The display is ON and somebody is standing in front of
/// it — just not necessarily you. A notch that carries what you are listening
/// to, which app has your microphone, how much you have spent on AI today and
/// what your machine is doing is a summary of your afternoon, and a locked Mac
/// is precisely the moment none of that should be readable. macOS puts the
/// login window above ordinary windows, so in practice the island is already
/// covered — but "in practice" and "covered" are not the same as "not there",
/// and this is the one claim where that difference matters. The overlay is
/// taken off screen and every feature is put down, so there is nothing to be
/// covered and nothing being read while the Mac is locked.
///
/// **Put down, not switched off.** The two are not the same and the difference
/// costs a timer. Everything a feature MEASURES stops either way — that is what
/// the claim above is about, and `suspend()` falls back to `stop()` so a
/// feature that says nothing on the subject cannot leak a reading through this
/// door. What may survive is something the PERSON created rather than something
/// the app read: a countdown they set themselves. Before this, locking the Mac
/// or letting the display sleep silently threw a running timer away — no alert,
/// no countdown, and nothing anywhere saying one had been set. A display that
/// sleeps after ten minutes is not an unusual thing to happen to a twenty-five
/// minute timer; it is the ordinary thing.
@MainActor
public final class PowerCoordinator {
    private let registry: FeatureRegistry
    private let context: FeatureContext
    private var workspaceObservers: [NSObjectProtocol] = []
    private var lockObservers: [NSObjectProtocol] = []
    private var isPaused = false
    /// Between the lock and the unlock. The display can wake in the middle of
    /// it — a key pressed, a notification — and that is not anybody coming back.
    private var isLocked = false
    /// What every feature was reporting when the screen went away.
    ///
    /// Held in memory only, on purpose. If the app is restarted mid-absence
    /// there is no "before", and the honest outcome is to say nothing — a
    /// digest reconstructed from a total would report a whole day's data as
    /// five minutes' worth.
    private var leftAt: AwaySnapshot?
    private var reportWork: DispatchWorkItem?

    /// Called with `true` when the island must leave the screen entirely, and
    /// `false` when it may come back. Wired by the app to the overlay window,
    /// because the coordinator deliberately knows nothing about windows.
    public var onConcealed: (Bool) -> Void = { _ in }

    /// Called with `true` when sampling stops because nobody can see the
    /// screen, and `false` when it starts again. For what the registry does not
    /// hold — the figures in the menu bar — so they stop and start with every
    /// indicator rather than on a rule of their own.
    public var onPaused: (Bool) -> Void = { _ in }

    public init(registry: FeatureRegistry, context: FeatureContext) {
        self.registry = registry
        self.context = context
    }

    public func begin() {
        let workspace = NSWorkspace.shared.notificationCenter
        workspaceObservers.append(workspace.addObserver(
            forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.screenSlept() }
        })
        workspaceObservers.append(workspace.addObserver(
            forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.screenWoke() }
        })

        // Locking and unlocking are announced on the distributed centre rather
        // than the workspace one, and under names macOS has used unchanged for
        // many releases.
        let distributed = DistributedNotificationCenter.default()
        lockObservers.append(distributed.addObserver(
            forName: Notification.Name(Self.lockedNotification), object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.locked() }
        })
        lockObservers.append(distributed.addObserver(
            forName: Notification.Name(Self.unlockedNotification), object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.unlocked() }
        })
    }

    /// How long to let the monitors settle before comparing them. Long enough
    /// for a count handed to a background queue to come back, short enough that
    /// the line still arrives as part of coming back to the Mac.
    private static let settleBeforeReporting: TimeInterval = 4

    package static let lockedNotification = "com.apple.screenIsLocked"
    package static let unlockedNotification = "com.apple.screenIsUnlocked"

    public func end() {
        let workspace = NSWorkspace.shared.notificationCenter
        workspaceObservers.forEach(workspace.removeObserver)
        workspaceObservers.removeAll()
        let distributed = DistributedNotificationCenter.default()
        lockObservers.forEach(distributed.removeObserver)
        lockObservers.removeAll()
    }

    private func pause() {
        guard !isPaused else { return }
        isPaused = true
        // A report that had not fired yet belongs to a spell that is now over.
        reportWork?.cancel()
        reportWork = nil
        leftAt = snapshot()
        registry.suspendAll()
        onPaused(true)
    }

    private func resume() {
        guard isPaused else { return }
        isPaused = false
        // Recorded BEFORE the features are picked up, so one that keeps a tally
        // of the day finds the spell already waiting when it starts and can
        // reconcile what it had running against it. Recorded on every return,
        // whether or not there is a digest to show — two minutes away is still
        // two minutes away.
        if let before = leftAt {
            context.away.recordReturn(leftAt: before.at, returnedAt: Date())
        }
        registry.resumeAll(context: context)
        onPaused(false)
        // Not immediately. The monitors have just been restarted, and not all of
        // them answer straight away: the network total and the battery are read
        // synchronously as they start, but the token count is done off the main
        // thread, so asking in the same turn of the loop gets the value from
        // BEFORE the screen went away and a difference of nothing.
        //
        // Measured rather than assumed — `PollingSampler.start()` ticks once
        // immediately, which is what makes the first two safe, and
        // `TokensMonitor.refresh()` hands its work to a queue, which is what
        // makes this wait necessary. A figure whose monitor is still not ready
        // simply shows no change and drops out of the line, so this is a
        // question of how much the digest can say, never of whether it is true.
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.report() }
        }
        reportWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.settleBeforeReporting, execute: work)
    }

    /// Everything the running features are willing to have compared, now.
    private func snapshot() -> AwaySnapshot {
        AwaySnapshot(at: Date(), figures: registry.runningFeatures.compactMap(\.awayFigure))
    }

    /// Work out what was missed, and hand it to whoever draws it.
    ///
    /// Taken AFTER `resumeAll`, so a feature that was put down while the screen
    /// was away has been picked up again and can answer. A feature that still
    /// cannot is simply absent from the second snapshot and drops out of the
    /// comparison rather than being guessed at.
    private func report() {
        guard let before = leftAt else { return }
        leftAt = nil
        guard let result = AwayDigest.result(from: before, to: snapshot()) else { return }
        context.away.post(line: result.line, changes: result.changes, awayFor: result.awayFor)
    }

    // The four things macOS says, package-visible so the checks can say them
    // without announcing a lock to every other app on the Mac.

    package func screenSlept() { pause() }

    /// A display that wakes to the login window has nobody signed in at it.
    ///
    /// Picking everything up here read the Mac while it was locked, and ended
    /// the spell away: the digest then spoke to an empty chair, and coming back
    /// after lunch was counted from the last time the display happened to wake.
    package func screenWoke() {
        guard !isLocked else { return }
        resume()
    }

    /// Off the screen, and everything stopped with it.
    package func locked() {
        isLocked = true
        onConcealed(true)
        pause()
    }

    package func unlocked() {
        isLocked = false
        resume()
        onConcealed(false)
    }
}
