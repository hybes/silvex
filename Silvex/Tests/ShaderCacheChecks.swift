// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

extension Checks {
    /// What a scan counts and refuses, and that a backup copies exactly that. Every cache here is made up.
    static func checkShaderCache(_ base: URL) throws {
        // The temporary directory is below /var, a link. Foundation lists the files in it below /private/var.
        for place in [base,FileManager.default.temporaryDirectory.resolvingSymlinksInPath()] {
            try checkShaderCache(in:place.appendingPathComponent("Shader cache checks \(UUID().uuidString)"))
        }
        print("PASS · shader cache contents, exact copies, refused faults and a change during backup, also in the temporary directory")
    }
    private static func checkShaderCache(in home: URL) throws {
        let fm = FileManager.default
        try fm.createDirectory(at:home,withIntermediateDirectories:true)
        defer { try? fm.removeItem(at:home) }
        let v1 = "metal-cache-v1-f1010", v2 = "metal-cache-m4-v2-f1010-c0123456789abcdef-h1"
        func digits(_ digit: String, _ count: Int = 64) -> String { String(repeating:digit,count:count) }
        /// Every file holds its own path, so a mixed-up copy shows.
        func cache(_ title: String, _ files: [String]) throws -> URL {
            let root = home.appendingPathComponent(title)
            for file in files {
                let url = root.appendingPathComponent(file)
                try fm.createDirectory(at:url.deletingLastPathComponent(),withIntermediateDirectories:true)
                try Data(file.utf8).write(to:url)
            }
            return root
        }
        func folder(_ title: String) throws -> URL {
            let url = home.appendingPathComponent(title)
            try fm.createDirectory(at:url,withIntermediateDirectories:true)
            return url
        }
        /// Our own message, or the code of a system error. Nil if nothing was refused.
        func refusal(_ work: () throws -> Void) -> String? {
            do { try work(); return nil } catch { return (error as? Problem)?.message ?? String((error as NSError).code) }
        }

        // Where the disk ignores case, IR is the same folder, and a copy keeps its spelling.
        let ir = try home.resourceValues(forKeys:[.volumeSupportsCaseSensitiveNamesKey]).volumeSupportsCaseSensitiveNames == true ? "ir" : "IR"
        let wanted = ["\(v1)/pipelines.metallib","\(v1)/ir/\(digits("a")).ir","\(v1)/ir/\(digits("9F",32)).ir",
                      "\(v2)/pipelines-m-01.metallib","\(v2)/pipelines-m-02.metallib","\(v2)/\(ir)/\(digits("0")).ir"]
        let hidden = "\(v1)/ir/\(digits("1")).ir"
        let others = [hidden,"\(v1)/pipelines.metallib.tmp.41","\(v1)/temporal-scaler.key","\(v1)/\(digits("b")).ir",
                      "\(v1)/ir/\(digits("c")).ir.tmp.41.7","\(v1)/ir/\(digits("c",63)).ir","\(v1)/ir/\(digits("c",65)).ir","\(v1)/ir/\(digits("g")).ir",
                      "\(v1)/ir/pipelines.metallib","\(v1)/ir/older/\(digits("d")).ir","metal-cache-v1/pipelines.metallib","Saves/pipelines.metallib","slot.sav"]
        let mixed = try cache("Mixed",wanted+others)
        precondition(chflags(mixed.appendingPathComponent(hidden).path,UInt32(UF_HIDDEN)) == 0)
        let summary = try ShaderCache.measure(mixed)
        precondition(summary == CacheSummary(files:wanted.count,bytes:Int64(wanted.joined().utf8.count)),"\(summary)")

        let copies = try folder("Copies")
        let saved = try ShaderCache.backup(mixed,into:copies)
        let copied = try fm.subpathsOfDirectory(atPath:saved.path).filter { fm.contents(atPath:"\(saved.path)/\($0)") != nil } // no folders
        precondition(copied.sorted() == wanted.sorted(),"\(copied)")
        for file in wanted { precondition(fm.contents(atPath:saved.appendingPathComponent(file).path) == Data(file.utf8),file) }

        let none = home.appendingPathComponent("None"), nothing = try ShaderCache.measure(none)
        precondition(nothing == CacheSummary())
        precondition(refusal { _ = try ShaderCache.backup(none,into:copies) } == "There are no compiled shaders to back up yet.")

        // One fault at a time, in a cache that is fine otherwise.
        let shader = "\(v1)/ir/\(digits("a")).ir"
        func replace(_ url: URL, linkingTo target: URL?) throws {
            try fm.moveItem(at:url,to:home.appendingPathComponent(UUID().uuidString))
            if let target { try fm.createSymbolicLink(at:url,withDestinationURL:target) } else { try Data().write(to:url) }
        }
        let faults: [(String,String,(URL) throws -> Void)] = [
            ("Linked cache","The shader folder must be a local directory without links.",{ try replace($0,linkingTo:mixed) }),
            ("Linked family","Invalid Metal cache folder.",{ try replace($0.appendingPathComponent(v1),linkingTo:mixed.appendingPathComponent(v1)) }),
            ("Family as a file","Invalid Metal cache folder.",{ try replace($0.appendingPathComponent(v1),linkingTo:nil) }),
            ("Linked ir","Invalid shader subfolder.",{ try replace($0.appendingPathComponent("\(v1)/ir"),linkingTo:mixed.appendingPathComponent("\(v1)/ir")) }),
            ("ir as a file","Invalid shader subfolder.",{ try replace($0.appendingPathComponent("\(v1)/ir"),linkingTo:nil) }),
            ("Linked shader","Invalid file in the Metal shader cache.",{ try replace($0.appendingPathComponent(shader),linkingTo:mixed.appendingPathComponent(shader)) }),
            ("Broken link","Invalid file in the Metal shader cache.",{ try replace($0.appendingPathComponent(shader),linkingTo:none) }),
            ("Linked pipelines","Invalid file in the Metal shader cache.",{ try replace($0.appendingPathComponent("\(v1)/pipelines.metallib"),linkingTo:mixed.appendingPathComponent("\(v1)/pipelines.metallib")) }),
            ("Shader as a folder","Invalid file in the Metal shader cache.",{ try fm.createDirectory(at:$0.appendingPathComponent("\(v1)/ir/\(digits("e")).ir"),withIntermediateDirectories:false) }),
        ]
        for (title,reason,damage) in faults {
            let root = try cache(title,[shader,"\(v1)/pipelines.metallib","\(v2)/pipelines.metallib"])
            try damage(root)
            let measured = refusal { _ = try ShaderCache.measure(root) }, backedUp = refusal { _ = try ShaderCache.backup(root,into:copies) }
            precondition(measured == reason && backedUp == reason,"\(title): \(measured ?? "counted"), \(backedUp ?? "copied")")
        }

        // The game finishes a shader after its copy was compared. The size is the same, so only the time tells.
        let files = (0..<400).map { "\(v2)/ir/" + String(format:"%064x.ir",$0) }
        let busy = try cache("Busy",files), partial = try folder("Busy copies")
        let changed = DispatchSemaphore(value:0)
        DispatchQueue.global(qos:.userInitiated).async {
            defer { changed.signal() }
            for _ in 0..<20_000 {
                if let staging = try? fm.contentsOfDirectory(atPath:partial.path).first, fm.fileExists(atPath:"\(partial.path)/\(staging)/\(files[1])") {
                    try! Data(files[0].utf8).write(to:busy.appendingPathComponent(files[0]),options:.atomic)
                    return
                }
                usleep(100)
            }
        }
        let noticed = refusal { _ = try ShaderCache.backup(busy,into:partial) }
        changed.wait()
        precondition(noticed == "Shaders changed during backup. Try again when the game is closed.",noticed ?? "copied")
        // A refused backup leaves nothing behind, and the cache as it was.
        let kept = try fm.contentsOfDirectory(atPath:copies.path) + fm.contentsOfDirectory(atPath:partial.path)
        precondition(kept == [saved.lastPathComponent],"\(kept)")
        let still = try [ShaderCache.measure(busy).files,ShaderCache.measure(mixed).files]
        precondition(still == [files.count,wanted.count],"\(still)")
    }
}
