// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

extension Checks {
    /// Automatic on a 24 GB MacBook Air M5. The Mac is passed in, so this checks the same thing on every other one.
    @MainActor static func checkAirProfile() throws {
        let air = Graphics.auto(chip:"Apple M5",memory:24,modern:true,fanless:true), smart = Graphics(preset:7)
        let fast = ["SILVEX_FG_METHOD":"fast"]
        precondition(air.base.name == "Smooth 1080" && air.output == .full && air.percent == 45 && air.frames == 2)
        precondition(air.pacing == 0 && air.resolvedRate(fanless:true) == 20 && air.making == .fast)
        precondition(air.environment == smart.environment.merging(fast) { $1 })
        for (chip,memory,fanless) in [("Apple M5",16,true),("Apple M5",32,true),("Apple M5",24,false),("Apple M4",24,true),("Apple M2",24,true),
                                      ("Apple M5 Pro",24,false),("Apple M5 Max",36,false)] {
            let before = Graphics(preset:Preset.recommend(chip:chip,memory:memory,modern:true))
            precondition(Graphics.auto(chip:chip,memory:memory,modern:true,fanless:fanless) == before,"\(chip) \(memory)")
        }
        precondition(Graphics.auto(chip:"Apple M5",memory:24,modern:false,fanless:true) == Graphics(preset:1))

        // A program with only a header, two engines with only their markers, and an empty launcher.
        let fm = FileManager.default
        let base = fm.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent("Silvex-air-\(UUID().uuidString)")
        defer { try? fm.removeItem(at:base) }
        func write(_ path:String, _ data:Data = Data()) throws -> URL {
            let url = base.appendingPathComponent(path)
            try fm.createDirectory(at:url.deletingLastPathComponent(),withIntermediateDirectories:true)
            try data.write(to:url)
            return url
        }
        var header = Data(repeating:0,count:512)
        for (place,byte) in [(0,77),(1,90),(60,128),(128,80),(129,69),(132,100),(133,134),(150,2),(152,11),(153,2),(211,8)] { header[place] = UInt8(byte) }
        let exe = try write("Game/Test.exe",header), other = try write("Other/Test.exe",header)
        let kit = try write("kit/Play Silvex.command").deletingLastPathComponent()
        func engine(_ name:String) throws -> URL {
            let runner = try write(name + "/tools/macos/repro-native.sh")
            try fm.setAttributes([.posixPermissions:0o700],ofItemAtPath:runner.path)
            return try write(name + "/.winmac-root").deletingLastPathComponent()
        }
        let older = try engine("WinMac-1.2"), newer = try engine("WinMac-1.3"), marker = try write("WinMac-1.3/.silvex-next")
        let file = base.appendingPathComponent("Library.json")
        func reopen(_ library:Library, on mac:Graphics) throws -> Library {
            try library.save(to:file)
            var next = try Library.load(from:file)
            next.refreshAutomatic(mac)
            return next
        }

        // The first game is added before setup. There is no engine yet, so no choice of methods either.
        let store = Store(preview:true)
        store.library = try reopen(Library(defaultAutomatic:true),on:air)
        try store.library.add(exe)
        precondition(store.library.automatic && store.library.graphics == smart && store.library.defaultGraphics == smart)
        // Setup finishes, and then the engine changes back and forth. An older one gets exactly what it got before.
        for engine in [newer,older,newer] {
            store.useEngine(engine)
            precondition(store.library.graphics.method == (engine == newer ? Graphics.auto().method : nil)) // the app's own refresh, on this Mac
            store.library.refreshAutomatic(air)
            let expected = engine == newer ? air : smart
            precondition(store.library.automatic && store.library.graphics == expected && store.library.defaultGraphics == expected)
            var manual = store.library
            manual.graphics = smart
            let before = try Job.make(manual,check:false,bundle:kit).environment
            let sent = try Job.make(store.library,check:false,bundle:kit).environment
            precondition(sent == (engine == newer ? before.merging(fast) { $1 } : before),engine.lastPathComponent)
        }
        // Automatic follows the last device. A fixed style only
        // changes the artwork, even with the original buttons rearranged.
        var custom = store.library
        let standard = try Job.make(custom,check:false,bundle:kit).environment
        precondition(standard["WINMAC_PROMPTS"] == "auto" && standard["SILVEX_RAY_TRACING"] == nil)
        let shadowSettings = ["WINMAC_AMBIENT_FLOOR":"0.48", "WINMAC_AMBIENT_SKY":"0.34,0.018,0.4",
                              "WINMAC_AMBIENT_MIX":"0.18,0.9,0.35,1.8", "WINMAC_AMBIENT_SETTLE":"520,6"]
        func lighting(_ env:[String:String]) -> [String:String] { env.filter { shadowSettings[$0.key] != nil } }
        precondition(lighting(standard).isEmpty)
        var lifted = smart
        lifted.liftShadows = true
        precondition(lifted.custom && lifted.touched)
        custom.graphics = lifted
        custom = try reopen(custom,on:air)
        let shaded = try Job.make(custom,check:false,bundle:kit).process().environment!
        precondition(lighting(shaded) == shadowSettings && shaded["SILVEX_RAY_TRACING"] == nil)
        custom.input.buttons = "BAXYLR"
        custom.graphics.rayTracing = true
        precondition(custom.graphics.custom && custom.graphics.lighter.rayTracing == nil)
        for style in ButtonPrompts.allCases {
            custom.input.prompts = style.rawValue
            let again = try reopen(custom,on:air)
            let env = try Job.make(again,check:false,bundle:kit).process().environment!
            precondition(env["WINMAC_PROMPTS"] == style.rawValue && env["SILVEX_BUTTONS"] == "BAXYLR")
            precondition(env["WINMAC_DUALSENSE"] == nil && env["WINMAC_HOST_PADS"] == "1")
            precondition(env["SILVEX_RAY_TRACING"] == (Graphics.supportsRayTracing ? "1" : nil))
            precondition(lighting(env) == (Graphics.supportsRayTracing ? [:] : shadowSettings))
        }
        custom.input.enabled = false
        let disabled = try Job.make(custom,check:false,bundle:kit).environment
        precondition(disabled["WINMAC_PROMPTS"] == "keyboard" && disabled["WINMAC_HOST_PADS"] == "0")
        custom.input.enabled = true
        custom.engine = older.path
        let legacy = try Job.make(custom,check:false,bundle:kit).environment
        precondition(legacy["WINMAC_PROMPTS"] == nil && legacy["SILVEX_RAY_TRACING"] == nil)
        custom.graphics.rayTracing = nil
        let oldLighting = try Job.make(custom,check:false,bundle:kit).environment
        precondition(lighting(oldLighting).isEmpty)
        print("PASS · Button prompts, mappings, shadow detail and ray-traced lighting on supported engines")
        // The barrier was measured with one packaged engine. A manual Fast selection
        // still uses the engine's original dispatch path, as do unknown versions.
        let barrier = "WINMAC_MTL4_CLAMP_BARRIER"
        for version in ["1.3-6","1.3-1","1.3-60","1.3-6-air1","1.3-7-air1","1.3-8-air1",""] {
            _ = try write("WinMac-1.3/.silvex-prebuilt",Data((version+"\n").utf8))
            let automatic = try Job.make(store.library,check:false,bundle:kit)
            let enabled = version == "1.3-6" && Graphics.auto() == air && FrameMethod.own
            precondition(automatic.environment[barrier] == (enabled ? "1" : nil))
            precondition(automatic.process().environment?[barrier] == (enabled ? "1" : nil))
            precondition(automatic.environment["WINMAC_METAL_DIRECT_INDIRECT_COMPUTE"] == nil)
            precondition(automatic.environment["BRIDGE_DIR"] == nil)
            var manual = store.library
            manual.graphics = air
            let explicit = try Job.make(manual,check:false,bundle:kit)
            precondition(explicit.environment[barrier] == nil && explicit.environment["SILVEX_FG_METHOD"] == "fast")
        }
        // A partial update keeps the original bridge. Only the matching build on
        // a tested Mac selects the new one, including for manual settings.
        _ = try write("WinMac-1.3/.silvex-prebuilt",Data("1.3-6-air1\n".utf8))
        let bridge = "WinMac-1.3/target/metal-air1/"
        for part in ["x86_64-windows/winmac_metal.dll","x86_64-unix/winmac_metal.so",
                     "arm64-unix/winmac_metal.dylib","gpu-family"] { _ = try write(bridge + part) }
        let partial = try Job.make(store.library,check:false,bundle:kit)
        precondition(partial.environment["BRIDGE_DIR"] == nil)
        _ = try write(bridge + "x86_64-unix/winmac-msc-worker")
        var tuned = store.library
        tuned.graphics.scale = 50
        let previous = try Job.make(tuned,check:false,bundle:kit)
        precondition(tuned.waitsForQueue)
        _ = try write("WinMac-1.3/.silvex-prebuilt",Data("1.3-7-air1\n".utf8))
        let ready = try Job.make(tuned,check:false,bundle:kit)
        _ = try write("WinMac-1.3/.silvex-prebuilt",Data("1.3-8-air1\n".utf8))
        let v2 = Graphics.auto(chip:"Apple M5",memory:24,modern:true,fanless:true,engineBuild:PackedEngine.air2)
        precondition(v2.render == "1040 × 592")
        var lower = v2
        lower.scale = 53
        precondition(lower.render == "1024 × 560")
        var warm = store.library
        warm.refreshAutomatic(v2)
        precondition(warm.automatic && warm.graphics == v2 && warm.defaultGraphics == v2)
        let env = try Job.make(warm,check:false,bundle:kit).environment
        precondition(env["SILVEX_SCALE"] == "54" && env["SILVEX_OUTPUT"] == "1920x1080")
        precondition(env["SILVEX_FG_MULTIPLIER"] == "3" && env["SILVEX_PRESENT_HZ"] == "20")
        precondition(env["SILVEX_SCREEN_SCALE"] == "0" && env["SILVEX_SHARP"] == "60")
        warm.graphics = smart
        warm.refreshAutomatic(v2)
        precondition(!warm.automatic && warm.graphics == smart)
        for chip in ["Apple M4","Apple M5 Max"] {
            precondition(Graphics.auto(chip:chip,memory:24,modern:true,fanless:true,engineBuild:PackedEngine.air2).multiplier == nil)
        }
        precondition(Graphics.auto(chip:"Apple M5",memory:24,modern:true,fanless:true,engineBuild:PackedEngine.air16) == air)
        let nextAir = try Job.make(tuned,check:false,bundle:kit)
        precondition(nextAir.environment == ready.environment && tuned.waitsForQueue)
        let oldCache = Library.directory.appendingPathComponent("MetalCache").path
        let newCache = Library.directory.appendingPathComponent("MetalCache-0.1.16").path
        precondition(previous.environment["WINMAC_METAL_CACHE"] == oldCache)
        precondition(tuned.cacheRoot?.path == newCache && tuned.waitsForQueue)
        precondition(previous.environment.merging(["WINMAC_METAL_CACHE":newCache]) { _,new in new } == ready.environment)
        let airHost = FrameMethod.own && Hardware.fanless && Hardware.memory == 24 && Hardware.chip == "Apple M5"
        precondition(ready.process().environment?["BRIDGE_DIR"] == (airHost ? "metal-air1" : nil))
        precondition(ready.environment[barrier] == (airHost ? "1" : nil))
        for key in ["WINMAC_THREAD_ORDER","WINMAC_METAL_DISPLAY_SYNC"] {
            precondition(ready.environment[key] == (airHost ? "1" : nil) && partial.environment[key] == nil)
        }
        _ = try write("WinMac-1.3/.silvex-prebuilt",Data("1.3-6\n".utf8))
        let stock = try Job.make(tuned,check:false,bundle:kit)
        precondition(stock.environment["WINMAC_METAL_CACHE"] == oldCache)
        precondition(!tuned.waitsForQueue)
        precondition(stock.environment["BRIDGE_DIR"] == nil && stock.environment[barrier] == nil)
        // The next game has it from the start.
        try store.library.add(other)
        precondition(store.library.games.count == 2 && store.library.automatic && store.library.graphics == air)
        // Only a refresh looks at the engine. Reading the graphics does not.
        try fm.removeItem(at:marker)
        precondition(store.library.graphics == air)
        store.library.refreshAutomatic(air)
        precondition(store.library.games.allSatisfy { $0.automatic == true && $0.graphics == smart })
        _ = try write("WinMac-1.3/.silvex-next")

        // Reopening what Silvex 1.2.3 saved on the same Mac, then on another one.
        let here = try reopen(store.library,on:air), moved = try reopen(here,on:.auto(chip:"Apple M4",memory:24,modern:true,fanless:true))
        precondition(here.automatic && here.graphics == air && here.defaultGraphics == air && here.games[0].graphics == air)
        precondition(moved.automatic && moved.graphics == smart && moved.defaultGraphics == smart && moved.games[0].graphics == smart)
        for saved in [here,moved] { // the app's own way in, on this Mac
            try saved.save(to:file)
            let opened = try Library.openForUpgrade(at:file)
            precondition(opened.automatic && opened.graphics == opened.suggestedGraphics && opened.graphics.method == Graphics.auto().method)
        }

        // What the player picks stays. Smart is saved as no method at all.
        func chooseAutomatic() {
            store.library.automatic = true
            precondition(store.library.graphics.method == Graphics.auto().method)
            store.library.refreshAutomatic(air)
            precondition(store.library.automatic && store.library.graphics == air)
        }
        for pick in [nil,FrameMethod.motion,.metalfx] {
            chooseAutomatic()
            store.library.graphics.method = pick
            let kept = try reopen(store.library,on:air)
            precondition(!kept.automatic && kept.graphics.method == pick && kept.graphics.frames == 2)
        }
        chooseAutomatic()
        store.chooseProfile(.find(7))
        precondition(!store.library.automatic && store.library.graphics == smart)
        store.library.graphics.method = .motion
        for engine in [older,newer] {
            store.useEngine(engine)
            precondition(!store.library.automatic && store.library.graphics.method == .motion)
        }
        // Another control, moved with an older engine, does not save a method the player never saw there.
        chooseAutomatic()
        store.useEngine(older)
        store.library.graphics.scale = 50
        store.useEngine(newer)
        precondition(!store.library.automatic && store.library.graphics.method == nil && store.library.graphics.percent == 50)

        // Restore Last Run and Undo bring back the player's own settings, and Automatic returns when asked.
        var own = smart
        own.scale = 60; own.method = .motion; own.presentHz = 30
        store.library.graphics = own
        store.library.beginProfile()
        store.library.endProfile(success:true)
        chooseAutomatic()
        store.restoreProfile()
        store.library = try reopen(store.library,on:air)
        precondition(!store.library.automatic && store.library.graphics == own)
        store.applyPerformance(air)
        store.undoPerformance()
        precondition(!store.library.automatic && store.library.graphics == own)
        chooseAutomatic()

        // A linked launcher makes frames its own way, with and without Silvex's tuning. The next game is not linked.
        let launcher = try write("Linked/outputs/Play Silvex.command")
        var linked = Library(games:[Game(name:"Linked",path:launcher.path,linkedHash:try Job.digest(launcher))],engine:newer.path,defaultAutomatic:true)
        for tuning in ["","# Silvex tuning v2"] {
            _ = try write("Linked/work/fps/start.py",Data(tuning.utf8))
            linked.automatic = true
            linked.refreshAutomatic(air)
            precondition(linked.automatic && linked.graphics == smart && linked.current?.supportsTuning == !tuning.isEmpty)
            let sent = try Job.make(linked,check:false,bundle:kit).environment
            precondition(sent["SILVEX_FG_METHOD"] == nil)
            var otherLauncher = linked
            otherLauncher.input.prompts = "playstation"
            otherLauncher.graphics.rayTracing = true
            let untouched = try Job.make(otherLauncher,check:false,bundle:kit).environment
            precondition(untouched["WINMAC_PROMPTS"] == nil && untouched["SILVEX_RAY_TRACING"] == nil)
        }
        try linked.add(exe)
        precondition(linked.current?.linked == false && linked.automatic && linked.graphics == air)
        print("PASS · Automatic on a 24 GB MacBook Air M5: new games, reopening, engine changes, linked launchers, overrides and restore")
    }
}
