import Foundation
import HashNotchKit

/// What a lock, an unlock and a display going on and off do to the indicators.
///
/// Said straight to the coordinator. Posting the real announcements would tell
/// every other app on this Mac that the screen had been locked.
@MainActor
func screenAndLockChecks() {
    let settings = checkStore(defaults: InMemoryDefaults())
    let feature = CountingFeature(id: "counted")
    let registry = FeatureRegistry()
    registry.register([feature])
    settings.seed(features: registry.features)
    let context = FeatureContext(settings: settings)
    registry.syncRunning(context: context)
    let power = PowerCoordinator(registry: registry, context: context)
    var concealed = false
    power.onConcealed = { concealed = $0 }

    power.screenSlept()
    check("a sleeping display stops the indicators", !feature.isRunning)
    power.screenWoke()
    check("and waking it starts them", feature.isRunning)

    power.locked()
    check("locking stops the indicators and takes the island away", !feature.isRunning && concealed)
    let returned = context.away.lastReturn
    power.screenSlept()
    power.screenWoke()
    check("a display waking to the login window starts nothing", !feature.isRunning && concealed)
    check("and is not somebody coming back", context.away.lastReturn == returned)

    power.unlocked()
    check("unlocking brings both back", feature.isRunning && !concealed)
    check("and that is the return that counts", context.away.lastReturn != returned)
}
