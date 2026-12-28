import FeatureFocus
import Foundation
import HashNotchKit

/// Closing the app keeps a focus stretch; switching Focus off ends it.
@MainActor
func focusSurvivesClosingChecks() {
    let defaults = InMemoryDefaults()
    let engine = FocusEngine()
    engine.start(presence: LivePresence(), away: AwayReport(), defaults: defaults)
    engine.begin(.work)
    let endsAt = engine.session?.endsAt
    engine.suspend()

    let relaunched = FocusEngine()
    relaunched.start(presence: LivePresence(), away: AwayReport(), defaults: defaults)
    let kept = endsAt != nil && relaunched.session?.endsAt == endsAt
    check("a focus stretch is still running after the app is closed and opened", kept)

    relaunched.stop()
    let ended = relaunched.session == nil && FocusStore.loadSession(from: defaults) == nil
    check("switching Focus off ends the stretch rather than leaving one to come back", ended)
    let ticking = relaunched.clockInterval != 0
    check("and leaves nothing ticking", !ticking)
}
