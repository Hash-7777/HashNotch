import Darwin

/// The process macOS holds responsible for another one.
///
/// This is the same question the system asks itself. When Safari's graphics
/// process opens the microphone, the orange dot in the menu bar says Safari,
/// because macOS attributes a helper to the application it was started for —
/// and it is the only thing that can, since the helper's bundle sits in
/// WebKit's framework rather than in Safari, and its parent process is
/// `launchd` rather than Safari. Neither the path nor the process tree leads
/// back to the app; this does.
///
/// Nothing public exposes that answer, so the symbol is looked up by name once,
/// at runtime, and the app simply does without it if it is ever withdrawn. That
/// is the reason this is a lookup rather than a declaration: a missing symbol
/// must not be a launch failure.
public enum ResponsibleProcess {
    /// The handle is never closed because the symbol is wanted for as long as
    /// the app runs.
    private static let lookup: (@Sendable (pid_t) -> pid_t)? = {
        typealias Lookup = @convention(c) (pid_t) -> pid_t
        guard let image = dlopen(nil, RTLD_LAZY),
              let symbol = dlsym(image, "responsibility_get_pid_responsible_for_pid")
        else { return nil }
        let function = unsafeBitCast(symbol, to: Lookup.self)
        return { function($0) }
    }()

    /// The process responsible for `pid`, or nil when that is itself, nobody,
    /// or something this macOS will not say.
    public static func responsible(for pid: pid_t) -> pid_t? {
        guard let owner = lookup?(pid), owner > 0, owner != pid else { return nil }
        return owner
    }
}
