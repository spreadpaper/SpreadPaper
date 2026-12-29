import AppKit

/// The Mission Control desktops of the connected displays at one moment.
/// macOS calls each one a Space and keeps a wallpaper for every one of them.
nonisolated struct SpaceLayout: Equatable, Sendable {
    /// Desktops the user can switch to. Full-screen apps are Spaces too, but carry no wallpaper of their own.
    let desktops: Set<Int>
    /// The Space each display shows now, which can be a full-screen one.
    let current: [CGDirectDisplayID: Int]

    /// Identifier macOS gives the only entry when every display switches together.
    private static let sharedDisplay = "Main"
    /// Kind of an ordinary desktop, next to full-screen and system Spaces.
    private static let desktopType = 0

    /// Reads the per-display dictionaries macOS returns.
    /// `displays` maps a display's UUID to its ID. Nil when anything is not in the expected shape,
    /// so a change in macOS turns the feature off instead of steering it wrong.
    static func parse(_ entries: [[String: Any]], displays: [String: CGDirectDisplayID]) -> SpaceLayout? {
        var desktops: Set<Int> = []
        var current: [CGDirectDisplayID: Int] = [:]
        for entry in entries {
            guard let identifier = entry["Display Identifier"] as? String,
                  let shown = entry["Current Space"] as? [String: Any],
                  let shownID = shown["id64"] as? Int,
                  let spaces = entry["Spaces"] as? [[String: Any]]
            else { return nil }

            let owners: [CGDirectDisplayID]
            if let display = displays[identifier] {
                owners = [display]
            } else if identifier == sharedDisplay {
                owners = Array(displays.values)
            } else {
                // A display that is not connected: its desktops cannot be reached.
                continue
            }

            for space in spaces {
                guard let id = space["id64"] as? Int, let type = space["type"] as? Int else { return nil }
                if type == desktopType { desktops.insert(id) }
            }
            for owner in owners { current[owner] = shownID }
        }
        guard !desktops.isEmpty, Set(current.keys) == Set(displays.values) else { return nil }
        return SpaceLayout(desktops: desktops, current: current)
    }
}

/// Which desktops still need the wallpaper the user applied.
/// Each one gets it once, so a wallpaper picked there afterwards stays.
nonisolated struct SpaceRun: Equatable, Sendable {
    private(set) var done: Set<Int>
    private(set) var pending: Set<Int>

    /// Starts from the moment of the apply, which reached every desktop then on screen.
    init(appliedOn layout: SpaceLayout) {
        done = layout.desktops.intersection(layout.current.values)
        pending = layout.desktops.subtracting(done)
    }

    var isFinished: Bool { pending.isEmpty }
    var total: Int { done.count + pending.count }

    /// Drops desktops the user has removed since. Ones added later are left alone.
    mutating func forgetRemoved(in layout: SpaceLayout) {
        pending.formIntersection(layout.desktops)
    }

    /// Displays showing a desktop that still needs the wallpaper.
    func displaysToSet(in layout: SpaceLayout) -> Set<CGDirectDisplayID> {
        Set(layout.current.filter { pending.contains($0.value) }.keys)
    }

    /// Ticks off the desktops that got the wallpaper on every display showing them.
    /// `before` and `after` are read around the set. One that was switched away
    /// from meanwhile stays pending, because the wallpaper may have landed elsewhere.
    mutating func markSet(_ displays: Set<CGDirectDisplayID>, before: SpaceLayout, after: SpaceLayout) {
        for desktop in pending {
            let showing = before.current.filter { $0.value == desktop }.keys
            guard !showing.isEmpty,
                  showing.allSatisfy({ displays.contains($0) && after.current[$0] == desktop })
            else { continue }
            pending.remove(desktop)
            done.insert(desktop)
        }
    }
}

/// Asks the window server which desktops exist. macOS has no public call for this, so the
/// functions are looked up by name, and the feature is unavailable when they are gone.
enum SpaceReader {
    private typealias ConnectionFunction = @convention(c) () -> Int32
    private typealias SpacesFunction = @convention(c) (Int32) -> Unmanaged<CFArray>?

    private static let functions: (connection: ConnectionFunction, spaces: SpacesFunction)? = {
        // RTLD_DEFAULT, a macro Swift does not import: search every loaded library.
        let everywhere = UnsafeMutableRawPointer(bitPattern: -2)
        guard let connection = dlsym(everywhere, "CGSMainConnectionID"),
              let spaces = dlsym(everywhere, "CGSCopyManagedDisplaySpaces")
        else { return nil }
        return (
            unsafeBitCast(connection, to: ConnectionFunction.self),
            unsafeBitCast(spaces, to: SpacesFunction.self)
        )
    }()

    /// The desktops of the connected displays, or nil when this macOS does not tell.
    static func read() -> SpaceLayout? {
        guard let functions,
              let entries = functions.spaces(functions.connection())?.takeRetainedValue() as? [[String: Any]]
        else { return nil }
        var displays: [String: CGDirectDisplayID] = [:]
        for screen in NSScreen.screens {
            let id = DisplayInfo(screen: screen).displayID
            guard let uuid = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue(),
                  let name = CFUUIDCreateString(nil, uuid) as String?
            else { return nil }
            displays[name] = id
        }
        return SpaceLayout.parse(entries, displays: displays)
    }
}
