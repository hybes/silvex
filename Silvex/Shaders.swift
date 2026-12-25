// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

// A queue sample describes the pipelines that the engine has discovered so far.
struct ShaderTick: Equatable {
    let time: Double
    let left, built: Int

    static func read(_ line: String) -> Self? {
        guard line.hasPrefix("FPS_SAMPLE ") || line.hasPrefix("SHADER_SAMPLE ") else { return nil }
        var fields: [Substring:Substring] = [:]
        for field in line.split(separator:" ").dropFirst() {
            let pair = field.split(separator:"=",maxSplits:1)
            if pair.count == 2 { fields[pair[0]] = pair[1] }
        }
        guard let t = fields["t"].flatMap({ Double($0) }), t.isFinite, t >= 0,
              let left = fields["queue"].flatMap({ Int($0) }), (0...Int(Int32.max)).contains(left),
              let built = fields["built"].flatMap({ Int($0) }), (0...Int(Int32.max)).contains(built)
        else { return nil }
        return Self(time:t,left:left,built:built)
    }
}

/// Every shader the game lists, made before it starts.
struct ShaderLoad: Equatable {
    let made, of: Int
    var done: Bool { made >= of }
    var fraction: Double { of > 1 ? Double(made) / Double(of) : 0 }
    static func read(_ line: String) -> Self? {
        let parts = line.split(separator:" ")
        guard parts.count == 3, parts[0] == "SILVEX_PREPARING", let made = Int(parts[1]), let of = Int(parts[2]),
              made >= 0, of > 0, made <= of else { return nil }
        return Self(made:made,of:of)
    }
}

struct ShaderQueue {
    private(set) var latest: ShaderTick?
    private var history = [ShaderTick]()
    private var emptySince: Double?
    var settled: Bool {
        guard let latest, let emptySince else { return false }
        // Give a completely cold start time to report its first work.
        return latest.left == 0 && latest.time - emptySince >= (latest.built == 0 ? 10 : 5)
    }
    var fraction: Double? {
        guard let tick = latest else { return nil }
        if tick.left == 0 { return settled ? 1 : nil }
        return Double(tick.built) / Double(tick.built + tick.left)
    }
    var percent: String {
        guard let fraction else { return "—" }
        return "\(Int(fraction * 100))%"
    }
    var eta: Int? {
        guard let latest, latest.left > 0, let first = history.first,
              latest.time-first.time >= 2, latest.built > first.built else { return nil }
        let rate = Double(latest.built-first.built)/(latest.time-first.time)
        let seconds = Double(latest.left)/rate
        guard seconds.isFinite, seconds < 86400 else { return nil }
        return max(1,Int(ceil(seconds)))
    }
    var remaining: String {
        if settled { return "Ready" }
        guard let eta else { return "—" }
        return String(format:"~%d:%02d",eta/60,eta%60)
    }
    mutating func receive(_ tick: ShaderTick) {
        if let last = latest {
            guard tick.time > last.time else { return }
            if tick.built < last.built || tick.time-last.time > 15 || (tick.left > 0 && last.left == 0) {
                history.removeAll()
                emptySince = nil
            }
        }
        latest = tick
        if tick.left == 0 {
            if emptySince == nil { emptySince = tick.time }
        } else {
            emptySince = nil
        }
        history.removeAll { tick.time-$0.time > 21 }
        history.append(tick)
        if history.count > 128 { history.removeFirst(history.count-128) }
    }
}

extension Library {
    // Both Air builds use the same Metal archive names. Keep the pipelines
    // for the new shader compiler separate when switching engines in Setup.
    private var engineBuild: String? {
        guard !engine.isEmpty else { return nil }
        return PackedEngine.installedVersion(at:URL(fileURLWithPath:engine))
    }
    var cacheRoot: URL? {
        guard let game = current else { return nil }
        if game.linked {
            // Linked profiles own their own Metal directory. Never create or redirect it.
            let home = URL(fileURLWithPath:game.path).deletingLastPathComponent().deletingLastPathComponent()
            let root = home.appendingPathComponent("work/fps/runtime/ir-cache",isDirectory:true)
            return FileManager.default.fileExists(atPath:root.path) ? root : nil
        }
        let name = [PackedEngine.air16,PackedEngine.air2].contains(engineBuild ?? "") ? "MetalCache-0.1.16" : "MetalCache"
        return Self.directory.appendingPathComponent(name,isDirectory:true)
    }
    var waitsForQueue: Bool {
        if let waitForShaders { return waitForShaders }
        if current?.linked == true { return options.hud }
        guard !engine.isEmpty else { return false }
        if URL(fileURLWithPath:engine).standardizedFileURL.path == Installer.root.standardizedFileURL.path { return true }
        return PackedEngine.airBuilds.contains(engineBuild ?? "")
    }
}

struct CacheSummary: Equatable {
    var files = 0
    var bytes: Int64 = 0
    var size: String {
        ByteCountFormatter.string(fromByteCount:bytes,countStyle:.file)
    }
}

// Only recognised Metal artifacts are included. Saves, user profiles, temporary
// files and other contents of the parent directory never enter the snapshot.
enum ShaderCache {
    private struct Entry: Equatable {
        let name: String
        let size: Int64
        let seconds, nanoseconds: Int // when it was last modified
    }
    /// Gets a file's folder as a prefix for its name. Only a backup needs to join them. Its names never come from
    /// listed paths, because Foundation lists a folder below /var as /private/var.
    private typealias Visitor = (_ prefix: String, _ name: String, _ info: stat) throws -> Void
    private static let fm = FileManager.default

    private static func isPipelineArchive(_ name: String) -> Bool {
        name.hasPrefix("pipelines") && (name as NSString).pathExtension == "metallib"
    }
    private static func isShader(_ name: String) -> Bool {
        guard name.hasSuffix(".ir") else { return false }
        let key = name.dropLast(3)
        // The engine's names are ASCII, and bytes are several times quicker to check than characters.
        if key.utf8.count == 64 { return key.utf8.allSatisfy { isxdigit(Int32($0)) != 0 } }
        return key.count == 64 && key.allSatisfy(\.isHexDigit)
    }
    /// The same error Foundation gives for a folder it cannot list.
    private static func unreadable(_ dir: URL, _ code: Int32) -> CocoaError {
        let known: [Int32:CocoaError.Code] = [EACCES:.fileReadNoPermission,EPERM:.fileReadNoPermission,ENOENT:.fileReadNoSuchFile]
        return CocoaError(known[code] ?? .fileReadUnknown,userInfo:[NSFilePathErrorKey:dir.path])
    }
    /// Reads one folder, an entry at a time. A URL for each of its thousands of files
    /// takes several times as long, and all of them are in memory at once.
    private static func scan(_ dir: URL, prefix: String, where included: (String) -> Bool, _ visit: Visitor) throws {
        // A folder that can be listed but not entered must not pass for an empty one.
        guard access(dir.path,X_OK) == 0, let list = opendir(dir.path) else { throw unreadable(dir,errno) }
        defer { closedir(list) }
        // Not `pointee.d_name`: that is always 1,024 bytes, and an entry ends with its name.
        let offset = MemoryLayout<dirent>.offset(of:\.d_name)!
        while true {
            errno = 0
            guard let item = readdir(list) else {
                if errno != 0 { throw unreadable(dir,errno) }
                return
            }
            let name = String(cString:(UnsafeRawPointer(item)+offset).assumingMemoryBound(to:CChar.self))
            guard included(name) else { continue }
            var info = stat()
            guard fstatat(dirfd(list),name,&info,AT_SYMLINK_NOFOLLOW) == 0 else {
                if errno == ENOENT { continue } // deleted since it was listed
                throw unreadable(dir,errno)
            }
            if info.st_flags & UInt32(UF_HIDDEN) != 0 { continue }
            guard info.st_mode & S_IFMT == S_IFREG else { throw Problem("Invalid file in the Metal shader cache.") }
            try visit(prefix,name,info)
        }
    }
    /// Finds and checks every recognised file.
    private static func forEachFile(in source: URL, _ visit: Visitor) throws {
        let root = source.standardizedFileURL
        guard root.path != "/", root.path == root.resolvingSymlinksInPath().path else {
            throw Problem("The shader folder must be a local directory without links.")
        }
        if !fm.fileExists(atPath:root.path) { return }
        let keys: Set<URLResourceKey> = [.isDirectoryKey,.isSymbolicLinkKey,.nameKey]
        for folder in try fm.contentsOfDirectory(at:root,includingPropertiesForKeys:Array(keys),options:.skipsHiddenFiles) {
            let name = folder.lastPathComponent
            // metal-cache-v1-f1010 (engine 1.2), metal-cache-m4-v2-f1010-c0123456789abcdef-h1 (1.3).
            guard name.range(of:"^metal-cache-(m4-)?v[0-9]+-f[0-9]+(-c?[0-9a-f]+)?(-h[0-9a-f]+)?$",options:.regularExpression) != nil else { continue }
            let meta = try folder.resourceValues(forKeys:keys)
            guard meta.isDirectory == true, meta.isSymbolicLink == false else { throw Problem("Invalid Metal cache folder.") }
            try scan(folder,prefix:name+"/",where:isPipelineArchive,visit)
            let ir = folder.appendingPathComponent("ir",isDirectory:true)
            if fm.fileExists(atPath:ir.path) {
                let info = try ir.resourceValues(forKeys:keys)
                guard info.isDirectory == true && info.isSymbolicLink == false else { throw Problem("Invalid shader subfolder.") }
                // A backup compares paths, so the prefix is spelled as on disk.
                try scan(ir,prefix:"\(name)/\(info.name ?? "ir")/",where:isShader,visit)
            }
        }
    }
    private static func entries(_ source: URL) throws -> [Entry] {
        var items = [Entry]()
        try forEachFile(in:source) { prefix,name,info in
            items.append(Entry(name:prefix+name,size:info.st_size,seconds:info.st_mtimespec.tv_sec,nanoseconds:info.st_mtimespec.tv_nsec))
        }
        return items.sorted { $0.name < $1.name }
    }

    static func measure(_ root: URL) throws -> CacheSummary {
        var summary = CacheSummary()
        try forEachFile(in:root) { _,_,info in
            summary.files += 1
            summary.bytes += info.st_size
        }
        return summary
    }

    static func backup(_ root: URL, into parent: URL) throws -> URL {
        let target = parent.resolvingSymlinksInPath().standardizedFileURL
        let src = root.standardizedFileURL
        guard !target.path.hasPrefix(src.path + "/"), target.path != src.path else {
            throw Problem("Choose a backup destination outside the active cache.")
        }
        let list = try entries(src)
        guard !list.isEmpty else { throw Problem("There are no compiled shaders to back up yet.") }
        let stamp = ISO8601DateFormatter().string(from:Date()).replacingOccurrences(of:":",with:"-")
        let token = UUID().uuidString
        let staging = target.appendingPathComponent(".Silvex-\(token)")
        let final = target.appendingPathComponent("Silvex Shaders \(stamp) \(token.prefix(5))")
        try fm.createDirectory(at:staging,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        var finished = false
        defer { if !finished { try? fm.removeItem(at:staging) } }
        for file in list {
            let original = src.appendingPathComponent(file.name)
            let copy = staging.appendingPathComponent(file.name)
            guard original.resolvingSymlinksInPath().path == original.path,
                  try original.resourceValues(forKeys:[.isRegularFileKey]).isRegularFile == true else {
                throw Problem("A cache file changed during backup. Try again after quitting the game.")
            }
            try fm.createDirectory(at:copy.deletingLastPathComponent(),withIntermediateDirectories:true)
            try fm.copyItem(at:original,to:copy)
            guard try copy.resourceValues(forKeys:[.isSymbolicLinkKey]).isSymbolicLink == false,
                  fm.contentsEqual(atPath:original.path,andPath:copy.path) else {
                throw Problem("Shader backup did not match. Your active cache was left untouched.")
            }
        }
        guard try entries(src) == list else { throw Problem("Shaders changed during backup. Try again when the game is closed.") }
        try fm.moveItem(at:staging,to:final)
        finished = true
        return final
    }
}
