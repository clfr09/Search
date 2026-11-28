import AppKit

private extension UserDefaults {
    @objc dynamic var vorssaintFullscreenHover: Bool { bool(forKey: "vorssaintFullscreenHover") }
}

/// Search owns the presentation options of its active full-screen Space. While
/// the pointer is over Vorssaint's island, keep the hidden menu bar tucked away.
@MainActor
final class VorssaintFullscreenHover {
    static let shared = VorssaintFullscreenHover()
    private static let bundleIDs = ["com.vorssaint.utils", "com.vorssaint.utils.dev"]
    private var owners: Set<pid_t> = []
    private var displays: [CGRect] = []
    private var regions: [CGRect] = []
    private var lastRead = -TimeInterval.infinity
    private var watchUntil: TimeInterval = 0
    private var timer: Timer?
    private var presentation = Presentation()
    private var localMouse: Any?, globalMouse: Any?
    private var preference: NSKeyValueObservation?
    private var observers: [NSObjectProtocol] = []
    private let exiting = NSHashTable<NSWindow>.weakObjects()

    struct Presentation {
        typealias Options = NSApplication.PresentationOptions
        private var saved: Options?
        private var requested: Options?

        mutating func change(inside: Bool, current: Options) -> Options? {
            if inside {
                guard requested != current else { return nil }
                var hidden = current
                hidden.subtract([.autoHideMenuBar, .autoHideDock, .autoHideToolbar])
                hidden.formUnion([.hideMenuBar, .hideDock])
                saved = current
                requested = hidden
                return hidden == current ? nil : hidden
            }
            defer { saved = nil; requested = nil }
            guard current == requested, saved != current else { return nil }
            return saved
        }
    }

    /// WindowServer reports both display and panel bounds in global coordinates
    /// measured down from the main display's top edge. Window titles can be redacted.
    nonisolated static func hoverRegion(frame: CGRect, layer: Int, owner: pid_t,
                                        owners: Set<pid_t>, displays: [CGRect]) -> CGRect? {
        guard owners.contains(owner), layer == NSWindow.Level.statusBar.rawValue + 1,
              frame.width > 75, frame.height > 10,
              displays.contains(where: {
                  abs(frame.minY - $0.minY) <= 1 && frame.midX >= $0.minX && frame.midX < $0.maxX
              }) else { return nil }
        guard frame.height <= 50 else { return frame }
        return CGRect(x: frame.minX, y: frame.minY, width: frame.width, height: frame.height + 16)
    }

    func start() {
        guard preference == nil else { return }
        preference = Store.settings.observe(\.vorssaintFullscreenHover, options: [.new]) { [weak self] _, _ in
            DispatchQueue.main.async { self?.refresh() }
        }
        let center = NotificationCenter.default
        let workspace = NSWorkspace.shared.notificationCenter
        func watch(_ source: NotificationCenter, _ name: Notification.Name,
                   _ perform: @escaping @MainActor (Notification) -> Void) {
            observers.append(source.addObserver(forName: name, object: nil, queue: .main) { note in
                MainActor.assumeIsolated { perform(note) }
            })
        }
        watch(center, NSApplication.didBecomeActiveNotification) { [weak self] _ in self?.refresh() }
        watch(center, NSApplication.didResignActiveNotification) { [weak self] _ in self?.pause() }
        watch(center, NSApplication.willTerminateNotification) { [weak self] _ in self?.pause() }
        watch(center, NSApplication.didChangeScreenParametersNotification) { [weak self] _ in self?.refresh() }
        watch(workspace, NSWorkspace.activeSpaceDidChangeNotification) { [weak self] _ in
            self?.pause()
            DispatchQueue.main.async { self?.refresh() }
        }
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            watch(workspace, name) { [weak self] note in
                guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                      let id = app.bundleIdentifier, Self.bundleIDs.contains(id) else { return }
                self?.refresh()
            }
        }
        watch(center, NSWindow.didEnterFullScreenNotification) { [weak self] note in
            if let window = note.object as? NSWindow { self?.exiting.remove(window) }
            self?.refresh()
        }
        for name in [NSWindow.willExitFullScreenNotification, NSWindow.willCloseNotification] {
            watch(center, name) { [weak self] note in
                guard let window = note.object as? NSWindow, window.styleMask.contains(.fullScreen) else { return }
                self?.exiting.add(window)
                self?.refresh()
            }
        }
        refresh()
    }

    private func refresh() {
        guard Store.settings.vorssaintFullscreenHover, NSApp.isActive else { pause(); return }
        owners = Set(Self.bundleIDs.flatMap { NSRunningApplication.runningApplications(withBundleIdentifier: $0) }
            .filter { !$0.isTerminated }.map(\.processIdentifier))
        let ids = Set(NSApp.windows.compactMap { window -> CGDirectDisplayID? in
            guard window.styleMask.contains(.fullScreen), window.isVisible, window.isOnActiveSpace,
                  !exiting.contains(window), let screen = window.screen else { return nil }
            return (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
        })
        guard !owners.isEmpty, !ids.isEmpty else { pause(); return }
        displays = ids.map { CGDisplayBounds($0) }
        lastRead = -.infinity
        readRegions()
        if localMouse == nil {
            let moves: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]
            localMouse = NSEvent.addLocalMonitorForEvents(matching: moves) { [weak self] event in
                MainActor.assumeIsolated { self?.sample(moved: true) }
                return event
            }
            globalMouse = NSEvent.addGlobalMonitorForEvents(matching: moves) { [weak self] _ in
                MainActor.assumeIsolated { self?.sample(moved: true) }
            }
        }
        sample(moved: true)
    }

    private func pause() {
        if let localMouse { NSEvent.removeMonitor(localMouse); self.localMouse = nil }
        if let globalMouse { NSEvent.removeMonitor(globalMouse); self.globalMouse = nil }
        stopWatching()
        displays = []
        regions = []
        setInside(false)
    }

    private func setInside(_ inside: Bool) {
        if let options = presentation.change(inside: inside, current: NSApp.presentationOptions) {
            NSApp.presentationOptions = options
        }
    }

    private func readRegions() {
        lastRead = ProcessInfo.processInfo.systemUptime
        let rows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
        regions = (rows as? [[String: Any]] ?? []).compactMap { row in
            guard let pid = row[kCGWindowOwnerPID as String] as? pid_t, owners.contains(pid),
                  let layer = row[kCGWindowLayer as String] as? Int,
                  let bounds = row[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: bounds) else { return nil }
            return Self.hoverRegion(frame: frame, layer: layer, owner: pid, owners: owners, displays: displays)
        }
    }

    private func sample(moved: Bool) {
        let mouse = NSEvent.mouseLocation
        let position = CGPoint(x: mouse.x, y: CGDisplayBounds(CGMainDisplayID()).height - mouse.y)
        guard let screen = displays.first(where: { $0.contains(position) }) else {
            stopWatching()
            setInside(false)
            return
        }
        let now = ProcessInfo.processInfo.systemUptime
        let nearTop = position.y - screen.minY <= 64
        var inside = regions.contains { $0.contains(position) }
        if moved && (nearTop || inside) { watchUntil = now + 0.6 }
        // The window can open, animate or disappear under a stationary pointer.
        // Refresh its bounds during contact and briefly while approaching the edge.
        if (inside || (nearTop && now < watchUntil)), now - lastRead >= 0.15 {
            readRegions()
            inside = regions.contains { $0.contains(position) }
        }
        setInside(inside)
        guard inside || (nearTop && now < watchUntil) else { stopWatching(); return }
        guard timer == nil else { return }
        let watch = Timer(timeInterval: 0.2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.sample(moved: false) }
        }
        watch.tolerance = 0.025
        timer = watch
        RunLoop.main.add(watch, forMode: .common)
    }

    private func stopWatching() {
        timer?.invalidate()
        timer = nil
        watchUntil = 0
    }
}
