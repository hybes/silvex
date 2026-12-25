// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit

/// A desktop or menu bar app and the memory it uses together with its helpers.
struct OpenApp: Identifiable, Equatable {
    let id: pid_t
    let name: String
    let bytes: UInt64
    let browser: Bool
    var background = false
    var bundleID = ""
    var url: URL?
    var launched: Date?
    static func size(_ bytes: UInt64) -> String {
        bytes >= 1 << 30 ? String(format:"%.1f GB",Double(bytes)/1_073_741_824) : "\(bytes >> 20) MB"
    }
}

enum OpenApps {
    // Keep the desktop, network, sync and input services available during play.
    private static let protected = ["com.apple.finder", "com.apple.dock", "com.apple.systemuiserver",
        "com.apple.controlcenter", "com.apple.gamecontroller", "com.apple.systemsettings",
        "com.apple.systempreferences", "com.apple.loginwindow", "com.apple.windowmanager",
        "com.google.drivefs", "com.getdropbox.dropbox", "com.microsoft.onedrive", "io.syncthing",
        "com.tailscale", "io.tailscale", "net.tunnelblick", "com.wireguard", "com.nordvpn", "com.protonvpn",
        "com.cisco.secureclient", "org.pqrs.karabiner", "com.valvesoftware.steam",
        "com.macpaw.cleanmymac-setapp.healthmonitor", "org.sparkle-project.sparkle"]
    static func eligible(_ id: String) -> Bool {
        let name = id.lowercased()
        return !id.isEmpty && id != Bundle.main.bundleIdentifier &&
            !protected.contains { name == $0 || name.hasPrefix($0 + ".") }
    }
    // A menu bar app can be a login item inside a larger app. Renderers,
    // updaters and extensions inside the same bundle cannot be reopened safely.
    static func canManage(_ id: String, at url: URL, policy: NSApplication.ActivationPolicy) -> Bool {
        guard eligible(id), url.pathExtension.lowercased() == "app",
              policy == .regular || policy == .accessory else { return false }
        if policy == .accessory && (id.hasPrefix("com.apple.") || url.path.hasPrefix("/System/")) { return false }
        let parent = url.deletingLastPathComponent().path
        return !parent.contains(".app/") || parent.hasSuffix(".app/Contents/Library/LoginItems")
    }
    private static func available(_ app: NSRunningApplication) -> Bool {
        guard !app.isTerminated, app.processIdentifier != getpid(),
              let id = app.bundleIdentifier, let url = app.bundleURL else { return false }
        return canManage(id,at:url,policy:app.activationPolicy)
    }
    private static let browsers = ["com.apple.safari","com.google.chrome","com.brave.browser","org.mozilla","com.microsoft.edgemac","company.thebrowser",
                                   "com.operasoftware","com.vivaldi","org.chromium","app.zen-browser","com.kagi","com.duckduckgo","org.torproject"]
    static func isBrowser(_ bundle: String?) -> Bool {
        guard let bundle = bundle?.lowercased() else { return false }
        return browsers.contains { bundle.hasPrefix($0) }
    }
    static func pick(_ apps: [OpenApp]) -> [OpenApp] {
        apps.sorted { $0.bytes > $1.bytes }
    }
    static func running() -> [OpenApp] {
        let apps = NSWorkspace.shared.runningApplications.filter(available)
        guard !apps.isEmpty else { return [] }
        let use = memory(of:Set(apps.map(\.processIdentifier)))
        return pick(apps.map {
            OpenApp(id:$0.processIdentifier,name:$0.localizedName ?? "App",bytes:use[$0.processIdentifier] ?? 0,
                    browser:isBrowser($0.bundleIdentifier),background:$0.activationPolicy == .accessory,
                    bundleID:$0.bundleIdentifier ?? "",url:$0.bundleURL,launched:$0.launchDate)
        })
    }
    /// Browser tabs are processes of their own. macOS knows which app each one works for.
    private static let owner: (pid_t) -> pid_t = {
        typealias Call = @convention(c) (pid_t) -> pid_t
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern:-2),"responsibility_get_pid_responsible_for_pid") else { return { $0 } }
        let call = unsafeBitCast(symbol,to:Call.self)
        return { call($0) }
    }()
    static func memory(of apps: Set<pid_t>) -> [pid_t:UInt64] {
        var pids = [pid_t](repeating:0,count:Int(max(0,proc_listallpids(nil,0))) + 64)
        let count = proc_listallpids(&pids,Int32(pids.count * MemoryLayout<pid_t>.stride))
        var total = [pid_t:UInt64]()
        for pid in pids.prefix(Int(max(0,count))) where pid > 0 {
            let app = apps.contains(pid) ? pid : owner(pid)
            guard apps.contains(app) else { continue }
            var info = rusage_info_v4()
            let result = withUnsafeMutablePointer(to:&info) {
                $0.withMemoryRebound(to:rusage_info_t?.self,capacity:1) { proc_pid_rusage(pid,RUSAGE_INFO_V4,$0) }
            }
            if result == 0 { total[app,default:0] += info.ri_phys_footprint }
        }
        return total
    }
    // A PID can be reused between opening the sheet and clicking Quit.
    static func original(_ app: OpenApp) -> NSRunningApplication? {
        guard eligible(app.bundleID), app.id != getpid(), let url = app.url,
              let current = NSRunningApplication(processIdentifier:app.id),
              available(current), (current.activationPolicy == .accessory) == app.background,
              current.bundleIdentifier == app.bundleID, current.bundleURL == url,
              current.launchDate == app.launched else { return nil }
        return current
    }
    static func stillOpen(_ apps: [OpenApp]) -> [OpenApp] {
        apps.filter { original($0) != nil }
    }
}

/// The selection persists between games. A separate list survives an interrupted session.
@MainActor struct PlayApps {
    var defaults: UserDefaults = .standard
    private let favourites = "SelectedPlayApps"
    private let pending = "ReopenAfterPlay"

    func selection(_ apps: [OpenApp]) -> Set<pid_t> {
        let ids = Set(defaults.stringArray(forKey:favourites) ?? [])
        return Set(apps.filter { ids.contains($0.bundleID) }.map(\.id))
    }
    func remember(_ chosen: [OpenApp], among apps: [OpenApp]) {
        var ids = Set(defaults.stringArray(forKey:favourites) ?? [])
        ids.subtract(apps.map(\.bundleID))
        ids.formUnion(chosen.map(\.bundleID))
        defaults.set(ids.sorted(),forKey:favourites)
    }
    func quit(_ apps: [OpenApp]) {
        var requests = defaults.dictionary(forKey:pending) as? [String:String] ?? [:]
        for app in apps {
            guard let url = app.url, let current = OpenApps.original(app), current.terminate() else { continue }
            requests[app.bundleID] = url.path
            defaults.set(requests,forKey:pending)
        }
    }
    // An app that vetoed Quit or still has a save dialog belongs to the player.
    // Do not reopen it if the player chooses to close it later during the game.
    func finishQuitting() {
        guard let requests = defaults.dictionary(forKey:pending) as? [String:String] else { return }
        let closed = requests.filter { NSRunningApplication.runningApplications(withBundleIdentifier:$0.key).isEmpty }
        defaults.set(closed,forKey:pending)
    }
    func restore(onFailure: @escaping (String) -> Void) {
        guard let requests = defaults.dictionary(forKey:pending) as? [String:String] else { return }
        defaults.removeObject(forKey:pending)
        for (id,path) in requests where OpenApps.eligible(id) {
            guard NSRunningApplication.runningApplications(withBundleIdentifier:id).isEmpty else { continue }
            let url = URL(fileURLWithPath:path)
            guard url.pathExtension == "app", Bundle(url:url)?.bundleIdentifier == id else {
                onFailure(url.lastPathComponent)
                continue
            }
            let config = NSWorkspace.OpenConfiguration()
            config.activates = false
            config.createsNewApplicationInstance = false
            NSWorkspace.shared.openApplication(at:url,configuration:config) { app,_ in
                if app == nil { DispatchQueue.main.async { onFailure(url.lastPathComponent) } }
            }
        }
    }
}
