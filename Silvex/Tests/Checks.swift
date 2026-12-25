// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

@main struct Checks {
    static func reject(_ work: () throws -> Void) {
        do { try work(); fatalError("Invalid input was accepted") } catch { }
    }
    @MainActor static func main() throws {
        let fm = FileManager.default
        let base = URL(fileURLWithPath:CommandLine.arguments[1]).resolvingSymlinksInPath()
        if CommandLine.arguments.dropFirst(2).first == "--measure" {
            try measureLauncher(base)
            return
        }
        try installTests(base)
        try progressTests(base)
        try performanceTests(base)
        Graphics.easy = false
        try checkAirProfile()
        try checkSession(base)
        try checkShaderCache(base)
        let files = base.appendingPathComponent("Two Words")
        let backend = base.appendingPathComponent("engine")
        var managedLibrary = Library()
        managedLibrary.engine = Installer.root.path
        precondition(managedLibrary.waitsForQueue)
        managedLibrary.waitForShaders = false
        precondition(!managedLibrary.waitsForQueue)
        let cacheFixture = base.appendingPathComponent("Managed cache test")
        let bridge = cacheFixture.appendingPathComponent("target/metal/x86_64-unix/winmac_metal.so")
        try fm.createDirectory(at:bridge.deletingLastPathComponent(),withIntermediateDirectories:true)
        try Data().write(to:cacheFixture.appendingPathComponent(".silvex-studio"))
        precondition(!Installer.hasMetalUpdate(at:cacheFixture))
        try Data().write(to:cacheFixture.appendingPathComponent(".silvex-metal-ir"))
        precondition(!Installer.hasMetalUpdate(at:cacheFixture))
        try Data("cacheFixture".utf8).write(to:bridge)
        precondition(Installer.hasMetalUpdate(at:cacheFixture))
        print("PASS · managed Metal upgrade detection")
        let script = base.appendingPathComponent("outputs/Play Silvex.command")
        try fm.createDirectory(at:script.deletingLastPathComponent(),withIntermediateDirectories:true)
        let exe = files.appendingPathComponent("Test $(whoami) & copy.exe")
        let settings = base.appendingPathComponent("Library.json")
        let runner = backend.appendingPathComponent("tools/macos/repro-native.sh")
        try fm.createDirectory(at:files,withIntermediateDirectories:true)
        try fm.createDirectory(at:runner.deletingLastPathComponent(),withIntermediateDirectories:true)
        try Data().write(to:exe)
        reject { _ = try GameFile.choose(exe) }
        var header = Data(repeating:0,count:512)
        header[0]=77; header[1]=90; header[60]=128
        header[128]=80; header[129]=69; header[132]=100; header[133]=134
        header[150]=2; header[152]=11; header[153]=2
        try header.write(to:exe)
        reject { _ = try GameFile.choose(files) }
        header[211] = 8  // The in-memory image spans 128 MiB.
        try header.write(to:exe)
        let picked = try GameFile.choose(files)
        precondition(picked.url == exe)
        let alternateFile = files.appendingPathComponent("alternateFile.exe")
        var dll = header
        dll[151] = 32
        try dll.write(to:alternateFile)
        // A wrong program is never taken, but the one game beside it is found.
        reject { _ = try GameFile.inspect(alternateFile) }
        for pick in [files,alternateFile] { let found = try GameFile.choose(pick); precondition(found.url == exe) }
        dll[132] = 76; dll[151] = 0
        try dll.write(to:alternateFile)
        reject { _ = try GameFile.inspect(alternateFile) }
        let beside = try GameFile.choose(alternateFile)
        precondition(beside.url == exe)
        // On macOS the selected folder can start with /var while its parent lists it under /private/var.
        do {
            let temp = fm.temporaryDirectory.appendingPathComponent("Silvex-selection-\(UUID().uuidString)")
            defer { try? fm.removeItem(at:temp) }
            let folder = temp.appendingPathComponent("Game")
            try fm.createDirectory(at:folder,withIntermediateDirectories:true)
            try header.write(to:folder.appendingPathComponent("main.exe"))
            try dll.write(to:folder.appendingPathComponent("setup.exe"))
            let found = try GameFile.choose(folder)
            precondition(found.url.lastPathComponent == "main.exe")
            try header.write(to:folder.appendingPathComponent("other.exe"))
            reject { _ = try GameFile.choose(folder) }
        }
        try fm.removeItem(at:alternateFile)
        // The launcher and the game in folders of their own.
        let pack = base.appendingPathComponent("Pack/One")
        for name in ["Launcher","Game","Game 2"] { try fm.createDirectory(at:pack.appendingPathComponent(name),withIntermediateDirectories:true) }
        let starter = pack.appendingPathComponent("Launcher/start.exe"), main = pack.appendingPathComponent("Game/main.exe")
        var small = header; small[211] = 0; small[210] = 0xE5
        try small.write(to:starter)
        reject { _ = try GameFile.choose(starter) }
        reject { _ = try GameFile.choose(pack) }
        try header.write(to:main)
        for pick in [starter,starter.deletingLastPathComponent(),pack,main] { let found = try GameFile.choose(pick); precondition(found.url == main) }
        // Two games: the player decides.
        try header.write(to:pack.appendingPathComponent("Game 2/main.exe"))
        reject { _ = try GameFile.choose(pack) }
        reject { _ = try GameFile.choose(starter) }
        let title = files.appendingPathComponent("Title.exe")
        let archive = files.appendingPathComponent("appdata0.rpf")
        try header.write(to:title)
        _ = try GameFile.inspect(title)
        let second = files.appendingPathComponent("other.rpf")
        try Data("9FPR".utf8).write(to:second)
        reject { _ = try GameFile.inspect(title) }
        try Data("test".utf8).write(to:archive)
        reject { _ = try GameFile.inspect(title) }
        try Data("9FPR".utf8).write(to:archive)
        _ = try GameFile.inspect(title)
        try fm.removeItem(at:title)
        try fm.removeItem(at:archive)
        try fm.removeItem(at:second)
        precondition(Preset.recommend(chip:"Apple M3 Pro",memory:36,modern:true) == 8)
        precondition(Preset.recommend(chip:"Apple M4",memory:16,modern:true) == 7)
        precondition(Preset.recommend(chip:"Apple M5",memory:16,modern:false) == 1)
        precondition(Preset.recommend(chip:"Apple M2",memory:16,modern:true) == 3)
        precondition(Preset.recommend(chip:"Apple M1",memory:8,modern:true) == 1)
        precondition(Installer.stage("SX_STEP Verifying the engine source") == "Verifying the engine source")
        let dmg = base.appendingPathComponent("Apple Toolkit.dmg")
        try Data().write(to:base.appendingPathComponent("install.zsh"))
        let install = try Installer.job(toolkit:dmg,bundle:base)
        precondition(install.arguments.isEmpty && install.environment == ["GPTK_DMG":dmg.path])
        print("PASS · folder selection, PE headers, Auto, installer isolation")
        try Data().write(to:backend.appendingPathComponent(".winmac-root"))
        try Data().write(to:runner)
        try fm.setAttributes([.posixPermissions:0o700],ofItemAtPath:runner.path)
        // Emit a split FPS line via a harmless stand-in. It never executes the .exe.
        let stub = """
        [[ "$#" == 2 && ( "$1" == [1-9] || "$1" == 10 ) && -f "$2" ]] || exit 99
        [[ "$WINMAC_MOUSE_SENS" == 1.5 && "$WINMAC_METAL_FPS_OVERLAY" == 0 ]] || exit 98
        printf 'line one\nFPS_SAM'
        printf 'PLE t=55.0 duration=5 real=80 generated=60 queue=6 built=14\n'
        """
        try Data(stub.utf8).write(to:script)
        var lib = Library()
        lib.choose(5)
        try lib.add(files)
        try lib.add(exe)
        precondition(lib.games.count == 1 && lib.preset.id == 5)
        reject { _ = try Job.make(lib,check:false,bundle:base) }
        reject { try lib.add(script) }
        lib.engine = backend.path
        lib.options.sensitivity=1.5
        lib.options.hud=false
        try lib.save(to:settings)
        let old = try Library.load(from:settings)
        precondition(old.options.fullscreen == nil)
        lib.options.fullscreen=true
        try lib.save(to:settings)
        lib = try Library.load(from:settings)
        let kit = base.appendingPathComponent("resources")
        try fm.createDirectory(at:kit,withIntermediateDirectories:false)
        try fm.copyItem(at:script,to:kit.appendingPathComponent("Play Silvex.command"))
        for preset in Preset.all {
            lib.choose(preset.id)
            let job = try Job.make(lib,check:false,bundle:kit)
            precondition(job.arguments == [String(preset.id),exe.path])
            precondition(job.environment["SILVEX_FULLSCREEN"] == "1")
            precondition(job.environment["WINMAC_ROOT"] == backend.path)
            precondition(job.environment["SILVEX_PRESENT_HZ"] == "0")
            var measured: Sample?
            var queued: ShaderTick?
            try Session.run(job,queue:{ queued=$0 }) { measured=$0 }
            precondition(queued == ShaderTick(time:55,left:6,built:14))
            precondition(job.environment["SILVEX_SHADER_STATUS"] == "1")
            precondition(job.environment["WINMAC_METAL_CACHE"] == lib.cacheRoot?.path)
            precondition(measured?.real == 16 && measured?.total == 28)
        }
        let modern = backend.appendingPathComponent(".silvex-next")
        try Data().write(to:modern)
        var pacedGame = lib
        for (graphics, expected) in [(Graphics(preset:7), Hardware.fanless ? "20" : "0"),
                                     (Graphics(preset:7,generation:false), "0"),
                                     (Graphics(preset:7,presentHz:24), "24"),
                                     (Graphics(preset:10), "30")] {
            pacedGame.graphics = graphics
            let job = try Job.make(pacedGame,check:false,bundle:kit)
            precondition(job.environment["SILVEX_PRESENT_HZ"] == expected)
            precondition(pacedGame.graphics == graphics)
        }
        try fm.removeItem(at:modern)
        let player = kit.appendingPathComponent("Play Silvex.command"), working = try Data(contentsOf:player)
        func ends(_ body:String) throws -> String {
            try Data(("cat <<'LOG'\n" + body + "\nLOG\nexit 1\n").utf8).write(to:player)
            defer { try? working.write(to:player) }
            do { try Session.run(try Job.make(lib,check:false,bundle:kit)) { _ in }; return "" } catch { return error.localizedDescription }
        }
        let logged = "\u{1B}[2m2026-12-23T22:15:18.948397Z\u{1B}[0m \u{1B}[32m INFO\u{1B}[0m HTTP connection blocked"
        let stopped = try ends("WinMac: unhandled exception 0x80000003 at game\n" + logged), refused = try ends("Choose the main .exe.\n" + logged)
        precondition(stopped.hasPrefix("The game stopped unexpectedly"))
        precondition(refused == "Choose the main .exe.")
        let check = try Job.make(lib,check:true,bundle:kit)
        precondition(check.arguments == ["--check-runtime"])
        try Data().write(to:exe)
        reject { _ = try Job.make(lib,check:true,bundle:kit) }
        reject { _ = try Job.make(lib,check:false,bundle:kit) }
        try header.write(to:exe)
        let pinned = try Job.digest(script)
        lib.games.append(Game(name:"Linked",path:script.path,linkedHash:pinned))
        lib.selected=lib.games.last!.id
        lib.waitForShaders = true
        for n in 1...10 {
            lib.choose(n)
            let job = try Job.make(lib,check:false,bundle:kit)
            precondition(job.arguments == ["--silvex",String(n < 6 ? n : [3,4,5,5,3][n-6])])
            precondition(job.environment["SILVEX_FULLSCREEN"] == nil)
            precondition(job.environment["SILVEX_PRESENT_HZ"] == nil)
            precondition(job.environment["WINMAC_METAL_FPS_OVERLAY"] == "1")
            precondition(job.environment["WINMAC_METAL_CACHE"] == nil)
        }
        precondition(ShaderLoad.read("SILVEX_PREPARING 5633 8228") == ShaderLoad(made:5633,of:8228) && ShaderLoad.read("SILVEX_PREPARING 1 1")!.done)
        for bad in ["SILVEX_PREPARING 2 1","SILVEX_PREPARING -1 4","SILVEX_PREPARING 1","SILVEX_PREPARING 0 0","PREPARING 1 2"] { precondition(ShaderLoad.read(bad) == nil) }
        lib.waitForShaders = false
        let noPanel = try Job.make(lib,check:false,bundle:kit)
        precondition(noPanel.environment["WINMAC_METAL_FPS_OVERLAY"] == "0")
        let safety = Store(preview:true)
        safety.library = lib
        precondition(safety.needsPlayPrompt(safety.game!))
        let fps = base.appendingPathComponent("work/fps")
        try fm.createDirectory(at:fps,withIntermediateDirectories:true)
        let guardFile = fps.appendingPathComponent("bench.sb")
        try Data("local".utf8).write(to:fps.appendingPathComponent("start.py"))
        try Data("profile".utf8).write(to:guardFile)
        safety.setAskBeforePlay(false)
        try safety.library.save(to:settings)
        let reopened = Store(preview:true)
        reopened.library = try Library.load(from:settings)
        precondition(!reopened.needsPlayPrompt(reopened.game!))
        var other = reopened.game!
        other.id = UUID()
        precondition(reopened.needsPlayPrompt(other))
        precondition(reopened.needsPlayPrompt(lib.games[0]))
        try Data("changed".utf8).write(to:guardFile)
        precondition(reopened.needsPlayPrompt(reopened.game!))
        try Data("profile".utf8).write(to:guardFile)
        reopened.setAskBeforePlay(true)
        precondition(reopened.needsPlayPrompt(reopened.game!))
        print("PASS · Play preference survives reopening and is scoped to one linked setup")
        try Data("Changed".utf8).write(to:script)
        reject { _ = try Job.make(lib,check:true,bundle:kit) }
        lib.removeCurrent()
        precondition(lib.games.count == 1 && lib.current?.path == exe.path && lib.preset.id == 10)
        lib.removeCurrent()
        precondition(lib.current == nil && fm.fileExists(atPath:exe.path))
        precondition(Sample.read("FPS_SAMPLE duration=0 real=1 generated=0") == nil)
        let saves = base.appendingPathComponent("Saves")
        let save = saves.appendingPathComponent("slot 01/example.sav")
        try fm.createDirectory(at:save.deletingLastPathComponent(),withIntermediateDirectories:true)
        try Data("fixture".utf8).write(to:save)
        let folder = try SaveCopy.backup(from:saves,into:base)
        precondition(fm.contentsEqual(atPath:save.path,andPath:folder.appendingPathComponent("slot 01/example.sav").path))
        do {
            let temp = fm.temporaryDirectory.appendingPathComponent("Silvex-backup-\(UUID().uuidString)")
            defer { try? fm.removeItem(at:temp) }
            try fm.createDirectory(at:temp,withIntermediateDirectories:true)
            let source = temp.appendingPathComponent("Saves")
            try fm.copyItem(at:saves,to:source)
            let backup = try SaveCopy.backup(from:source,into:temp)
            precondition(fm.contentsEqual(atPath:save.path,andPath:backup.appendingPathComponent("slot 01/example.sav").path))
            try fm.createSymbolicLink(at:source.appendingPathComponent("alias"),withDestinationURL:save)
            reject { _ = try SaveCopy.backup(from:source,into:temp) }
        }
        reject { _ = try SaveCopy.backup(from:saves,into:saves) }
        try fm.createSymbolicLink(at:saves.appendingPathComponent("link"),withDestinationURL:exe)
        reject { _ = try SaveCopy.backup(from:saves,into:base) }
        // Exercise the bridge-only format, linked HUD samples and a warm empty queue.
        precondition(ShaderTick.read("SHADER_SAMPLE t=nan queue=2 built=3") == nil)
        precondition(ShaderTick.read("SHADER_SAMPLE t=1.0 queue=-1 built=3") == nil)
        precondition(ShaderTick.read("FPS_SAMPLE duration=5 real=10 generated=0") == nil)
        var stats = ShaderQueue()
        stats.receive(ShaderTick.read("SHADER_SAMPLE t=1 queue=120 built=30")!)
        precondition(stats.eta == nil && stats.percent == "20%")
        stats.receive(ShaderTick.read("FPS_SAMPLE t=6 queue=100 built=50 real=10 generated=0")!)
        precondition(stats.eta == 25 && !stats.settled)
        stats.receive(ShaderTick(time:11,left:0,built:150))
        precondition(!stats.settled)
        stats.receive(ShaderTick(time:12,left:4,built:150))
        precondition(!stats.settled && stats.eta == nil)
        stats.receive(ShaderTick(time:14,left:0,built:154))
        stats.receive(ShaderTick(time:19,left:0,built:154))
        precondition(stats.settled && stats.fraction == 1)
        stats.receive(ShaderTick(time:22,left:8,built:155))
        precondition(!stats.settled && stats.eta == nil)
        stats.receive(ShaderTick(time:34,left:0,built:155))
        stats.receive(ShaderTick(time:54,left:0,built:155))
        precondition(!stats.settled)
        let store = Store(preview:true)
        store.library.waitForShaders = true
        // A startup can be stopped only while waiting for the first live reading.
        // Lost readings later in the game must never bring that action back.
        let stalled = Process()
        stalled.executableURL = URL(fileURLWithPath:"/bin/sleep")
        stalled.arguments = ["10"]
        try stalled.run()
        store.beginTracking()
        store.launchSeconds = 100
        precondition(!store.canCancelLaunch)
        store.gameLaunching(stalled)
        precondition(store.launchSeconds == 0 && store.starting && !store.canCancelLaunch)
        store.launchSeconds = 31
        precondition(store.canCancelLaunch && store.readyLabel.contains("0:31"))
        store.handleSample(Sample(real:30,total:30))
        store.sample = nil
        store.missing = true
        store.cancelLaunch()
        precondition(!store.starting && !store.canCancelLaunch && stalled.isRunning)
        store.endTracking()
        store.beginTracking()
        store.gameLaunching(stalled)
        store.receive(ShaderTick(time:1,left:0,built:10))
        store.launchSeconds = 31
        precondition(!store.canCancelLaunch)
        store.endTracking()
        store.beginTracking()
        store.gameLaunching(stalled)
        store.missing = true
        store.launchSeconds = 91
        precondition(store.canCancelLaunch)
        store.cancelLaunch()
        precondition(!store.canCancelLaunch && !store.waiting)
        stalled.waitUntilExit()
        precondition(stalled.terminationReason == .uncaughtSignal)
        store.endTracking()
        store.busy = ""
        store.beginTracking()
        precondition(store.waiting)
        store.receive(ShaderTick(time:2,left:0,built:0))
        store.receive(ShaderTick(time:7,left:0,built:0))
        precondition(store.waiting)
        store.receive(ShaderTick(time:12,left:0,built:0))
        precondition(!store.waiting && store.shaders.settled)
        store.receive(ShaderTick(time:17,left:9,built:0))
        precondition(!store.waiting && !store.shaders.settled)
        store.endTracking()
        precondition(store.shaders.latest == nil)
        store.library.waitForShaders = false
        store.beginTracking()
        precondition(!store.waiting)
        store.endTracking()
        let metal = base.appendingPathComponent("Test cache")
        let family = metal.appendingPathComponent("metal-cache-v1-f1010")
        let ir = family.appendingPathComponent("ir")
        let newer = metal.appendingPathComponent("metal-cache-m4-v2-f1010-c0123456789abcdef-hd")
        try fm.createDirectory(at:newer,withIntermediateDirectories:true)
        try Data("more".utf8).write(to:newer.appendingPathComponent("pipelines-m-01.metallib"))
        try Data("ignore".utf8).write(to:newer.appendingPathComponent("temporal-scaler.key"))
        let recognised = try ShaderCache.measure(metal)
        precondition(recognised.files == 1 && recognised.bytes == 4)
        try fm.removeItem(at:newer)
        try fm.createDirectory(at:ir,withIntermediateDirectories:true)
        let file = ir.appendingPathComponent(String(repeating:"a",count:64)+".ir")
        try Data("shader".utf8).write(to:file)
        try Data("pipeline".utf8).write(to:family.appendingPathComponent("pipelines.metallib"))
        try Data("ignore".utf8).write(to:ir.appendingPathComponent("unrelated.exe"))
        try Data("ignore".utf8).write(to:metal.appendingPathComponent("slot.sav"))
        let original = try ShaderCache.measure(metal)
        precondition(original.files == 2 && original.bytes == 14)
        let saved = try ShaderCache.backup(metal,into:base)
        let copied = try ShaderCache.measure(saved)
        precondition(original == copied && !fm.fileExists(atPath:saved.appendingPathComponent("slot.sav").path))
        precondition(!fm.fileExists(atPath:saved.appendingPathComponent("metal-cache-v1-f1010/ir/unrelated.exe").path))
        reject { _ = try ShaderCache.backup(metal,into:ir) }
        let evil = ir.appendingPathComponent(String(repeating:"b",count:64)+".ir")
        try fm.createSymbolicLink(at:evil,withDestinationURL:exe)
        reject { _ = try ShaderCache.backup(metal,into:base) }
        print("PASS · shader queue, warm start, ETA, stale/reset conditions, wait panel lifecycle, selective cache copy")
        print("PASS · Library, 4 presets plus legacy compatibility, 2 launch routes, linked integrity, settings, FPS parsing, safe save copy")
        // A frozen 1.2 fixture exercises absent keys, a disconnected external
        // drive and a game-specific preset. No access to the real home directory.
        let v1 = base.appendingPathComponent("OldLibrary.json")
        let v1ID = "00112233-4455-6677-8899-AABBCCDDEEFF"
        let fixture = Data("""
        {"games":[{"id":"\(v1ID)","name":"Original","preset":3,"path":"/Volumes/Absent/\(exe.lastPathComponent)","saves":"/Volumes/Absent/Slots"}],"selected":"\(v1ID)","engine":"/Original/Engine","defaultPreset":4,"options":{"sensitivity":1.75,"mouse":true,"smoothing":false,"hud":true,"fullscreen":true},"waitForShaders":true}
        """.utf8)
        try fixture.write(to:v1)
        var migrated = try Library.openForUpgrade(at:v1)
        let snapshot = base.appendingPathComponent("Library.before-2.0.json")
        let originalBytes = try Data(contentsOf:v1)
        precondition(originalBytes == fixture)
        precondition(migrated.graphics == Graphics(preset:3) && migrated.options.fullscreen == true)
        precondition(migrated.current?.id == UUID(uuidString:v1ID) && migrated.options.sensitivity == 1.75)
        try migrated.relocate(exe)
        precondition(migrated.current?.saves == "/Volumes/Absent/Slots" && migrated.current?.path == exe.path)
        precondition(migrated.engine == "/Original/Engine" && migrated.waitsForQueue)
        migrated.beginProfile()
        migrated.endProfile(success:true)
        migrated.graphics = Graphics(preset:5,output:.full,scale:75,sharpness:45,generation:false,extraDetail:true)
        migrated.input.zone = 20
        migrated.input.buttons = InputSettings.swapping("ABXYLR",in:InputSettings.pad,index:0,key:"B")
        migrated.input.keys = InputSettings.swapping(InputSettings.keyboard,in:InputSettings.keyboard,index:0,key:"S")
        migrated.input.gain = 150
        migrated.input.sound = true
        migrated.beginProfile()
        try migrated.save(to:v1)
        migrated = try Library.openForUpgrade(at:v1)
        let archived = try Data(contentsOf:snapshot)
        precondition(archived == fixture && migrated.format == 2)
        precondition(migrated.current?.pendingProfile == migrated.graphics && migrated.current?.previous == Graphics(preset:3))
        migrated.endProfile(success:false)
        precondition(migrated.current?.previous == Graphics(preset:3) && migrated.current?.pendingProfile == nil)
        let keep = migrated.current!.id
        migrated.engine = backend.path
        let custom = try Job.make(migrated,check:false,bundle:kit).environment
        precondition(custom["SILVEX_FG"] == "0" && custom["SILVEX_OUTPUT"] == "1920x1080")
        precondition(custom["SILVEX_KEYS"]?.hasPrefix("SAWD") == true && custom["SILVEX_BUTTONS"] == "BAXYLR")
        precondition(custom["SILVEX_STICK"] == "1.5" && custom["WINMAC_STICK_DEADZONE"] == "0.2")
        precondition(custom["SILVEX_SHARP"] == "45" && custom["SILVEX_SCALE"] == "66")
        precondition(custom["WINMAC_AUDIO_RT"] == nil && custom["SILVEX_DETAIL"] == "1")
        var soft = Graphics(preset:7)
        precondition(soft.environment["SILVEX_SCREEN_SCALE"] == nil && !soft.custom)
        soft.sharpScreen = false
        precondition(soft.environment["SILVEX_SCREEN_SCALE"] == "0" && soft.custom)
        precondition(!Installer.hasAudioUpdate(at:backend))
        try Data().write(to:backend.appendingPathComponent(".silvex-audio"))
        precondition(Installer.hasAudioUpdate(at:backend) && Installer.stage("SX_STEP Adding smooth audio support") != nil)
        precondition(!Installer.hasSmoothUpdate(at:backend))
        try Data().write(to:backend.appendingPathComponent(".silvex-smooth"))
        precondition(Installer.hasSmoothUpdate(at:backend) && Installer.stage("SX_STEP Adding 60 Hz frame generation") != nil)
        precondition(!Installer.hasSteadyUpdate(at:backend) && Installer.stage("SX_STEP Updating the engine source") != nil)
        try Data().write(to:backend.appendingPathComponent(".silvex-steady"))
        precondition(Installer.hasSteadyUpdate(at:backend))
        migrated.games.append(Game(name:"Other",path:"other.exe",preset:1))
        migrated.selected = migrated.games.last!.id
        precondition(migrated.graphics.output == .hd)
        migrated.selected = keep
        precondition(migrated.graphics.output == .full)
        migrated.choose(1)
        precondition(!migrated.graphics.custom && !migrated.graphics.fg)
        let corrupt = Data("{bad json}".utf8)
        try corrupt.write(to:v1)
        reject { _ = try Library.openForUpgrade(at:v1) }
        let after = try Data(contentsOf:v1)
        precondition(after == corrupt)
        print("PASS · 1.2 migration, backup, offline paths, relocation, recovery and per-game graphics")
        precondition(Graphics.auto(chip:"Apple M5",memory:16,modern:true) == Graphics(preset:7))
        precondition(Graphics.auto(chip:"Apple M5 Pro",memory:24,modern:true) == Graphics(preset:8))
        Graphics.easy = false
        precondition(Graphics(preset:7).output == .full && Graphics(preset:7).fg && Graphics(preset:7).render == "864 × 480")
        Graphics.easy = true
        var warm = Graphics(preset:7)
        precondition(!warm.custom && warm.frames == 4 && warm.resolvedRate(fanless:true) == 15 && warm.environment["SILVEX_FG_MULTIPLIER"] == "4")
        precondition(warm.environment["SILVEX_STEADY_EDGES"] == "1" && warm.environment["SILVEX_SMOOTH_LIGHT"] == "1" && !Graphics(preset:6).edges)
        precondition(warm.percent == 50 && warm.sharpen == 20 && warm.environment["SILVEX_SMOOTH_GLASS"] == "1" && Graphics(preset:8).percent == 60)
        let fanless = Graphics.auto(chip:"Apple M5",memory:24,modern:true,fanless:true)
        precondition(fanless.frames == 4 && fanless.resolvedRate(fanless:true) == 15 && fanless.percent == 50)
        precondition(fanless.environment["SILVEX_SHARP"] == "20")
        warm.sharpness = 45
        precondition(warm.environment["SILVEX_SHARP"] == "45")
        warm.sharpness = nil
        warm.steadyEdges = false
        precondition(warm.custom && warm.environment["SILVEX_STEADY_EDGES"] == nil && warm.environment["SILVEX_SMOOTH_LIGHT"] == "1")
        warm.steadyEdges = nil; warm.generate(2)
        precondition(warm.custom && warm.frames == 2 && warm.resolvedRate(fanless:true) == 20)
        warm.generate(4)
        precondition(warm.multiplier == nil && warm.frames == 4)
        Graphics.easy = false
        var paced = Graphics(preset:7)
        precondition(paced.frames == 2 && paced.pacing == 0 && paced.environment["SILVEX_FG_MULTIPLIER"] == "2")
        paced.generate(3); paced.presentHz = 20
        precondition(paced.fg && paced.custom && paced.frames == 3 && paced.motion.contains("60 FPS") && paced.environment["SILVEX_FG_MULTIPLIER"] == "3")
        paced = try JSONDecoder().decode(Graphics.self,from:JSONEncoder().encode(paced))
        precondition(paced.frames == 3 && paced.pacing == 20)
        paced.multiplier = 9; paced.presentHz = 35
        precondition(paced.frames == 4 && paced.pacing == 0)
        paced.generate(1)
        precondition(!paced.fg && paced.frames == 1 && paced.environment["SILVEX_FG"] == "0" && paced.environment["SILVEX_FG_MULTIPLIER"] == nil)
        precondition(!Graphics(preset:7).custom && !Graphics(preset:6).fg && Graphics.refined(.find(6)).pacing == 40)
        precondition(Graphics(preset:4).output == .hd && !Graphics(preset:4).custom)
        precondition(Graphics.auto(chip:"Apple M5 Max",memory:36,modern:true).output == .full)
        precondition(Graphics.auto(chip:"Apple M3 Max",memory:36,modern:false).output == .hd)
        precondition(Graphics(preset:4,scale:999).percent == 100)
        precondition(InputSettings.validated("AAAYLR",InputSettings.pad) == "ABXYLR")
        var measure = Benchmark()
        for n in 0...6 {
            measure.record(Sample(real:15,total:30,duration:5,time:Double(n)*5),settled:true,constrained:false)
        }
        precondition(measure.seconds == 30)
        measure.record(Sample(real:20,total:40,duration:5,time:35),settled:false,constrained:false)
        precondition(measure.seconds == 0)
        for n in 0...12 {
            measure.record(Sample(real:15,total:30,duration:5,time:40+Double(n)*5),settled:true,constrained:false)
        }
        precondition(measure.complete && measure.adviseLower && measure.rendered == 15 && measure.displayed == 30)
        precondition(Graphics(preset:4).lighter.percent == 70)
        var autosave = Game(name:"Example",path:exe.path,saves:saves.path)
        try fm.removeItem(at:saves.appendingPathComponent("link"))
        let copy = try SaveCopy.automatic(autosave,root:base)!
        precondition(fm.contentsEqual(atPath:save.path,andPath:copy.appendingPathComponent("slot 01/example.sav").path))
        autosave.saves = base.path
        reject { _ = try SaveCopy.automatic(autosave,root:base) }
        // A game without saves, or with a folder that is gone, still plays.
        let none = base.appendingPathComponent("No saves yet")
        autosave.saves = none.path
        precondition(try! SaveCopy.automatic(autosave,root:base) == nil)
        try fm.createDirectory(at:none.appendingPathComponent("7952987A/temp"),withIntermediateDirectories:true)
        precondition(try! SaveCopy.automatic(autosave,root:base) == nil)
        precondition(try! SaveCopy.automatic(Game(name:"New",path:exe.path),source:none,root:base) == nil)
        do { _ = try SaveCopy.backup(from:none,into:base); preconditionFailure() } catch { precondition(error is NothingToBackUp) }
        let kept = try SaveCopy.automatic(Game(name:"New",path:exe.path),source:saves,root:base)!
        precondition(fm.contentsEqual(atPath:save.path,andPath:kept.appendingPathComponent("slot 01/example.sav").path))
        print("PASS · performance suggestions, measured FPS, shader resets, mapping, automatic backups, playing without saves")
        // Automatic stays until the player changes something, and comes back when asked.
        var auto = Library(games:[Game(name:"A",path:exe.path),Game(name:"B",path:exe.path)])
        auto.selected = auto.games[1].id
        precondition(!auto.automatic)
        auto.automatic = true
        precondition(auto.automatic && auto.graphics == auto.suggestedGraphics && auto.games[0].automatic == nil)
        auto.graphics.water = 2
        precondition(!auto.automatic && auto.graphics.environment["SILVEX_WATER"] == "2" && auto.graphics.custom)
        auto.automatic = true
        precondition(auto.graphics.water == nil && auto.graphics.environment["SILVEX_WATER"] == nil)
        auto.games[1].graphics = Graphics(preset:9)
        auto.games[1].automatic = true
        auto.selected = auto.games[0].id
        auto.refreshAutomatic()
        precondition(auto.selected == auto.games[0].id && auto.games[1].graphics?.preset == Graphics.auto().preset && auto.games[0].automatic == nil)
        let again = try JSONDecoder().decode(Library.self,from:JSONEncoder().encode(auto))
        precondition(again.games[1].automatic == true)
        var world = Graphics(preset:7)
        precondition(world.viewPercent == 50 && world.trafficPercent == 35 && world.waterLevel == 0 && Graphics(preset:8).waterLevel == 0 && Graphics(preset:9).waterLevel == 0)
        // No choice may ask for a picture the game cannot start with.
        for output in Output.allCases { for level in 0...2 {
            var big = Graphics(preset:9,output:output,scale:100); big.water = level
            let pixels = Double(big.percent)/100*Double(output.width) * Double(big.percent)/100*Double(output.rawValue)
            precondition(pixels <= (level == 2 ? 1200*672:1280*720), "\(output) \(level) \(big.percent)")
            precondition(big.environment["SILVEX_SCALE"] == String(big.most))
        } }
        precondition(Graphics(preset:9).render == "1264 × 720" && Graphics(preset:9).render == Preset.find(9).resolution)
        world.crowds = 80; world.viewDistance = 500
        precondition(world.environment["SILVEX_CROWD"] == "80" && world.environment["SILVEX_DRAW"] == "150" && world.environment["SILVEX_TRAFFIC"] == nil)
        precondition(Graphics(preset:7).resolvedRate(fanless:true) == 20 && Graphics(preset:7).resolvedRate(fanless:false) == nil)
        var look = Graphics(preset:7)
        precondition(!look.touched && look.environment.keys.allSatisfy { !["SILVEX_FG_METHOD","SILVEX_STEADY_EDGES","SILVEX_PLANTS"].contains($0) })
        look.method = .fast; look.steadyEdges = true; look.smoothLight = false; look.heatHaze = false; look.richPlants = true
        let sent = look.environment
        precondition(look.custom && sent["SILVEX_FG_METHOD"] == "fast" && sent["SILVEX_STEADY_EDGES"] == "1" && sent["SILVEX_HEAT_HAZE"] == "0" && sent["SILVEX_PLANTS"] == "1" && sent["SILVEX_SMOOTH_LIGHT"] == nil)
        look.generate(1)
        let back = try JSONDecoder().decode(Graphics.self,from:JSONEncoder().encode(look))
        precondition(look.environment["SILVEX_FG_METHOD"] == nil && back == look)
        var log = PlayLog()
        log.add(Sample(real:20,total:40,duration:10,time:1)); log.add(Sample(real:10,total:20,duration:10,time:2))
        precondition(log.seconds == 20 && log.rendered == 15 && log.shown == 30 && PlayLog.length(3720) == "1 h 2 min")
        let apps = OpenApps.pick([OpenApp(id:1,name:"Small",bytes:90<<20,browser:false),OpenApp(id:2,name:"Chat",bytes:500<<20,browser:false),OpenApp(id:3,name:"Web",bytes:3<<30,browser:true)])
        precondition(apps.map(\.id) == [3,2,1] && OpenApp.size(3<<30) == "3.0 GB" && OpenApp.size(500<<20) == "500 MB")
        precondition(OpenApps.isBrowser("com.brave.Browser") && OpenApps.isBrowser("com.apple.Safari") && !OpenApps.isBrowser("com.apple.TextEdit") && !OpenApps.isBrowser(nil))
        precondition(OpenApps.memory(of:[getpid()])[getpid()] ?? 0 > 1<<20)
        for id in ["", "com.apple.finder", "com.tailscale.ipn.macos", "io.tailscale.ipn.macsys", "com.google.drivefs", "com.microsoft.OneDrive"] {
            precondition(!OpenApps.eligible(id))
        }
        let menu = URL(fileURLWithPath:"/Applications/Example.app")
        precondition(OpenApps.canManage("org.example.tray",at:menu,policy:.accessory))
        precondition(OpenApps.canManage("org.example.menu",at:menu.appendingPathComponent("Contents/Library/LoginItems/Menu.app"),policy:.accessory))
        precondition(!OpenApps.canManage("org.example.helper",at:menu.appendingPathComponent("Contents/Frameworks/Renderer.app"),policy:.accessory))
        precondition(!OpenApps.canManage("org.example.daemon",at:menu,policy:.prohibited))
        precondition(!OpenApps.canManage("com.apple.helper",at:menu,policy:.accessory))
        precondition(!OpenApps.canManage("org.example.extension",at:menu.appendingPathComponent("Contents/PlugIns/Service.appex"),policy:.accessory))
        let suite = "Silvex.Tests.\(UUID())"
        let defaults = UserDefaults(suiteName:suite)!
        defer { defaults.removePersistentDomain(forName:suite) }
        let session = PlayApps(defaults:defaults)
        let a = OpenApp(id:123,name:"Web",bytes:100,browser:true,bundleID:"org.example.browser")
        let b = OpenApp(id:456,name:"Editor",bytes:100,browser:false,bundleID:"org.example.editor")
        precondition(session.selection([a,b]).isEmpty)
        session.remember([b],among:[a,b])
        let restarted = OpenApp(id:123,name:b.name,bytes:b.bytes,browser:false,bundleID:b.bundleID)
        precondition(session.selection([restarted]) == [123] && session.selection([a]).isEmpty)
        session.remember([a],among:[a])
        precondition(session.selection([a,b]) == [123,456])
        session.remember([],among:[a,b])
        precondition(session.selection([a,b]).isEmpty)
        session.quit([OpenApp(id:getpid(),name:"Self",bytes:0,browser:false,bundleID:"org.example.invalid")])
        session.restore { _ in preconditionFailure("No request for the launcher itself") }
        let quiet = try JSONDecoder().decode(Options.self,from:JSONEncoder().encode(Options()))
        precondition(quiet.appWarning == nil)
        print("PASS · automatic graphics with overrides, water, world, the last session and open apps")
    }

    @MainActor static func performanceTests(_ base:URL) throws {
        precondition(Preset.visible.map(\.id) == [6,7,8,10,9] && Preset.visible.map(\.position) == [1,2,3,4,5])
        let low = Graphics(preset:10)
        precondition(!low.custom && !low.fg && low.output == .hd && low.render == "768 × 432" && low.resolvedRate(fanless:false) == 30 && low.viewPercent == 40)
        let game = Game(name:"game_example_master",path:"original.exe",preset:2)
        precondition(game.homeTitle == "Your game" && game.name == "game_example_master")
        precondition(Game(name:"game example master",path:"a.exe").homeTitle == "Your game" && Game(name:"Another game",path:"a.exe").homeTitle == "Another game")
        var lib = Library(games:[game])
        precondition(lib.graphics.percent == 40)
        let store = Store(preview:true)
        store.library = lib
        let smooth = store.speedProfile
        precondition(smooth.render == "768 × 432" && smooth.percent == 40 && smooth.pacing == 40)
        precondition(smooth.lightWorld == true && !smooth.fg && smooth.environment["SILVEX_FG"] == "0")
        precondition(Graphics.refined(.find(1)).render == "832 × 464")
        precondition(Graphics.refined(.find(3),linked:true).pacing == 0)
        store.applyPerformance(smooth)
        precondition(store.library.graphics == smooth && store.profileLabel == "Native 40")
        store.undoPerformance()
        precondition(store.library.graphics == Graphics(preset:2))
        precondition(store.profileLabel == "Legacy")
        store.applyPerformance(smooth)
        store.busy = "Testing"
        store.undoPerformance()
        precondition(store.library.graphics == smooth)
        store.beginTracking()
        store.receive(ShaderTick(time:0,left:0,built:500))
        store.receive(ShaderTick(time:6,left:0,built:500))
        let us = ([50000]+[Int](repeating:25000,count:38)).map(String.init).joined(separator:",")
        let line = "FPS_SAMPLE t=6 duration=1 real=39 generated=0 queue=0 built=500 max_ms=50 us=" + us
        let sample = Sample.read(line)!
        precondition(sample.intervals?.count == 39)
        precondition(Sample.read(line+",")?.intervals == nil && Sample.read(line+"0")?.intervals == nil)
        precondition(Sample.read(line.replacingOccurrences(of:"real=39",with:"real=38"))?.intervals == nil)
        // A hidden window still detects missing telemetry and samples GPU use in a test.
        store.gpu = -1
        store.ram = -1
        store.sample = sample
        store.refresh(visible:false)
        precondition(store.sample == nil && store.gpu == -1 && store.ram == -1)
        store.handleSample(sample)
        store.startMeasurement()
        store.refresh(visible:false)
        precondition(store.measuring && store.gpu != -1 && store.ram == -1)
        for t in 7...67 {
            var next = sample
            next.time = Double(t)
            store.receive(ShaderTick(time:Double(t),left:0,built:500))
            store.handleSample(next)
        }
        precondition(!store.measuring && store.runs.count == 1)
        let report = store.runs[0]
        precondition(report.fps == 39 && report.gap == 50 && report.low == 20 && report.cleanTarget)
        store.refresh(visible:true)
        precondition(store.ram != -1)
        store.endTracking()
        store.busy = ""
        lib = try JSONDecoder().decode(Library.self,from:JSONEncoder().encode(store.library))
        precondition(lib.current?.results?.first?.low == 20 && lib.current?.beforeOptimization?.preset == 2)
        var test = Benchmark(length:.sustained)
        for i in 0...900 {
            test.record(Sample(real:27,total:54,duration:1,time:Double(i),gap:95),
                        settled:i != 140,constrained:i == 222,thermal:i == 650,gpu:92,measuringShaders:i == 140)
        }
        precondition(test.complete && test.seconds == 900 && test.shaderTime == 1 && test.pressure)
        let result = RunReport(test,profile:smooth)!
        precondition(result.generated && !result.reached && result.gpu == 92 && result.low == nil)
        precondition(result.memory && result.hot && result.next(linked:false) == nil)
        // Keep the advice and the action consistent when the run needs repeating first.
        for issue in ["thermal","memory","shaders","gap","none"] {
            var trial = Benchmark(length:.sustained)
            for t in 0...900 {
                let affected = t == 20
                let compiling = affected && issue == "shaders"
                trial.record(Sample(real:20,total:40,duration:1,time:Double(t),gap:affected && issue == "gap" ? 181 : 50),
                             settled:!compiling,constrained:affected && issue == "memory",
                             thermal:affected && issue == "thermal",measuringShaders:compiling)
            }
            for profile in [Graphics(preset:7),Graphics(preset:7,presentHz:30),Graphics(preset:7,presentHz:40)] {
                let report = RunReport(trial,profile:profile)!
                if issue == "none" {
                    precondition(report.retestReason == nil)
                    let next = report.next(linked:false)
                    if report.limit != nil {
                        if report.reached { precondition(next == nil) }
                        else { precondition(next?.fg == true && next?.pacing == profile.pacing) }
                    } else { precondition(next?.pacing == 40 && next?.fg == false) }
                } else {
                    precondition(report.retestReason == report.observation && report.next(linked:false) == nil)
                }
            }
        }
        var quick = Benchmark()
        for n in 0...60 {
            quick.record(Sample(real:28,total:28,duration:1,time:Double(n)),settled:true,constrained:false,gpu:96)
        }
        let under = RunReport(quick,profile:Graphics.refined(.find(3)))!
        precondition(quick.adviseLower && under.next(linked:false)?.percent == 65)
        precondition(RunReport(quick,profile:Graphics(preset:4,generation:false))?.next(linked:false)?.pacing == 40)
        // A fanless Mac is held to 15 or 20 rendered frames. Holding that is a pass, and never a reason to turn frame generation off.
        func capped(_ rate:Double,_ profile:Graphics) throws -> RunReport {
            var run = Benchmark()
            for n in 0...60 { run.record(Sample(real:rate,total:rate*Double(profile.frames),duration:1,time:Double(n)),settled:true,constrained:false,gpu:70) }
            return RunReport(run,profile:profile,engine:"1.3-8")!
        }
        let air = Graphics(preset:7,presentHz:20,multiplier:2)
        let held = try capped(19.5,air), slow = try capped(12,air)
        precondition(held.limit == 20 && held.reached && held.next(linked:false) == nil && held.observation.hasPrefix("Held its limit of 20"))
        precondition(!slow.reached && slow.next(linked:false)?.fg == true && slow.next(linked:false) != air)
        let four = Graphics(preset:7,presentHz:15,multiplier:4)
        let steady = try capped(15,four), behind = try capped(12,four)
        precondition(steady.limit == 15 && steady.reached && steady.generated && !steady.cleanTarget)
        precondition(!behind.reached && behind.next(linked:false) != nil)
        var step:Graphics? = air, steps = 0
        while let now = step { precondition(now.fg); step = try capped(12,now).next(linked:false); steps += 1; precondition(steps < 12) }
        precondition(result.limit == nil && result.engine == nil)
        // Runs saved by earlier versions still open, without an engine.
        var saved = try JSONSerialization.jsonObject(with:JSONEncoder().encode(held)) as! [String:Any]
        saved["engine"] = nil
        precondition(try! JSONDecoder().decode(RunReport.self,from:JSONSerialization.data(withJSONObject:saved)).engine == nil)
        quick.reset()
        quick.record(sample,settled:true,constrained:false)
        quick.record(Sample(real:40,total:40,duration:1,time:9),settled:true,constrained:false)
        precondition(quick.seconds == 0 && !quick.complete)
        quick.record(Sample(real:40,total:40,duration:1,time:.nan),settled:true,constrained:false)
        precondition(!quick.started)
        print("PASS · 2.1 home, four profiles, undo, timing parser, real 1% lows, 15-minute samples, per-game reports and 35 FPS advice")
    }

    @MainActor static func progressTests(_ base:URL) throws {
        let root = base.appendingPathComponent("Build with spaces")
        let target = root.appendingPathComponent("target")
        let fm = FileManager.default
        let start = Date(timeIntervalSince1970:1_700_000_000)
        let reader = SetupReader(root:root, now:start)
        func time(_ seconds:Int) -> Date { start.addingTimeInterval(Double(seconds)) }
        func write(_ file:String, _ text:String, _ when:Int) throws {
            let url = target.appendingPathComponent(file)
            try fm.createDirectory(at:url.deletingLastPathComponent(),withIntermediateDirectories:true)
            try Data(text.utf8).write(to:url)
            try fm.setAttributes([.modificationDate:time(when)],ofItemAtPath:url.path)
        }
        let first=reader.snapshot(now:time(1))
        precondition(first.phase == .prepare && first.percent == nil)
        precondition(Installer.stage("SX_STEP /private/local/path") == nil)
        precondition(Installer.stage("==> building the x86_64 libraries Wine needs") == "Building libraries")
        precondition(Installer.stage("==> building CrossOver Wine (about 30 minutes the first time)") == "Building Wine")
        precondition(Installer.stage("==> adding D3DMetal from sample.dmg") == "Preparing Apple graphics")
        precondition(Installer.stage("==> building WinMac") == "Building the engine")
        precondition(Installer.stage("==> building the Metal bridge") == "Building the Metal bridge")
        reader.record("Building libraries",now:time(2))
        try write("deps-x86/lib/libgmp.10.dylib","lib",3)
        try write("deps-x86/lib/libnettle.8.9.dylib","lib",4)
        try fm.createSymbolicLink(atPath:target.appendingPathComponent("deps-x86/lib/libnettle.8.dylib").path,
                                  withDestinationPath:"libnettle.8.9.dylib")
        let libs = reader.snapshot(now:time(6))
        precondition(libs.completed == 2 && libs.total == 5)
        let dir = "crossover/build/"
        try write(dir+"make.log","previous run",-60)
        try write(dir+"install.log","previous run",-50)
        reader.record("Building Wine",now:time(10))
        let stale = reader.snapshot(now:time(10))
        precondition(stale.title == "Building Wine" && stale.fraction == nil)
        try write(dir+"make.log","busy",11)
        try write(dir+"compile_commands.json","[",11)
        precondition(reader.snapshot(now:time(12)).fraction == nil)
        try write(dir+"compile_commands.json",#"[{"output":"../escape.o"}]"#,12)
        precondition(reader.snapshot(now:time(12)).fraction == nil)
        let paths = (1...200).map { ["output":"objects/\($0).o"] }
        try write(dir+"compile_commands.json",String(decoding:try JSONEncoder().encode(paths),as:UTF8.self),13)
        try write(dir+"objects/1.o","",13)
        try write(dir+"objects/other.o","ignore",13)
        precondition(reader.snapshot(now:time(13)).completed == 0)
        for i in 1...120 {
            try write(dir+"objects/\(i).o","OK",13+i)
            if i%30 == 0 { _ = reader.snapshot(now:time(13+i)) }
        }
        let wine = reader.snapshot(now:time(133))
        precondition(wine.completed == 120 && wine.total == 200 && wine.percent == "60.0%")
        precondition(wine.estimate == 80 && wine.elapsed == 133 && !wine.paused)
        let quiet = reader.snapshot(now:time(225))
        precondition(quiet.paused && quiet.estimate == nil)
        try write(dir+"make.log","still busy",226)
        precondition(!reader.snapshot(now:time(227)).paused)
        try write(dir+"install.log","linking",228)
        let install = reader.snapshot(now:time(229))
        precondition(install.title == "Installing Wine" && install.percent == nil && install.estimate == nil)
        reader.record("Preparing Apple graphics",now:time(230))
        reader.record("Building the engine",now:time(231))
        reader.record("Building libraries",now:time(232))
        precondition(reader.snapshot(now:time(232)).phase == .engine)
        reader.record("Checking the finished build",now:time(233))
        precondition(reader.snapshot(now:time(234)).phase == .verify)
        let store = Store(preview:true)
        store.installing = true
        store.setupProgress = wine
        store.autoPlay = true
        store.pendingGame = UUID()
        store.skipAutoPlay()
        precondition(!store.autoPlay && store.pendingGame == nil && store.installing)
        precondition(store.readyLabel.contains("60.0%"))
        store.installing = false
        store.beginTracking()
        precondition(store.readyLabel.contains("Starting the engine"))
        store.receive(ShaderTick(time:1,left:150,built:50))
        precondition(store.readyLabel.contains("25%"))
        store.endTracking()
        print("PASS · live stages, library symlinks, scoped Wine counts, retries, stale activity, ETA, skip and game startup")
    }

    static func packedTests() throws {
        let fm = FileManager.default
        let folder = fm.temporaryDirectory.appendingPathComponent("Silvex-packed-\(UUID().uuidString)")
        defer { try? fm.removeItem(at:folder) }
        let bundle = folder.appendingPathComponent("app"), root = folder.appendingPathComponent("engine")
        try fm.createDirectory(at:bundle,withIntermediateDirectories:true)
        let hash = String(repeating:"a",count:64)
        func write(_ macOS:String) throws { try Data("version=1.2-1\nmacos=\(macOS)\nfiles=3\nsha256=\(hash)\n".utf8).write(to:bundle.appendingPathComponent("Engine.txt")) }
        func usable() -> PackedEngine? { PackedEngine.usable(bundle:bundle,root:root) }
        try write("15.0")
        precondition(usable() == nil) // no archive
        try Data([1]).write(to:bundle.appendingPathComponent("Engine.tar.xz"))
        precondition(usable()?.version == "1.2-1")
        for name in ["engine.zsh","install.zsh"] { try Data().write(to:bundle.appendingPathComponent(name)) }
        try write("99.0")
        precondition(usable() == nil)
        try write("15.0")
        // An engine built on this Mac is never replaced. A ready-built one can be repaired.
        try fm.createDirectory(at:root,withIntermediateDirectories:true)
        precondition(usable() == nil)
        try Data().write(to:root.appendingPathComponent(".silvex-prebuilt"))
        precondition(usable() != nil)
        precondition(PackedEngine("version=1\nmacos=26\nsha256=\(hash)") == nil && PackedEngine("") == nil)

        precondition(Installer.percent("SX_PERCENT 42") == 42 && Installer.percent("SX_PERCENT 101") == nil && Installer.percent("SX_PERCENT x") == nil)
        let start = Date(timeIntervalSince1970:1_000)
        let reader = SetupReader(root:root,packed:true,now:start)
        var last = -1
        for (index,item) in SetupPhase.packedSteps.enumerated() {
            precondition(Installer.stage("SX_STEP "+item.step) == item.step)
            reader.record(item.step,now:start)
            reader.record(percent:index*20,now:start)
            reader.record(percent:0,now:start) // never moves back
            let now = reader.snapshot(now:start.addingTimeInterval(5))
            precondition(now.phase == item.phase && now.title == item.step && now.overall == index*20 && now.overall! > last)
            precondition(SetupPhase.shown(packed:true).contains(now.phase) && now.percent == "\(index*20)%")
            last = now.overall!
        }
    }
    /// Only the engine inside Silvex is used. A folder from an earlier version is let go of, and its saves come along.
    @MainActor static func ownEngineTests() throws {
        let fm = FileManager.default
        let base = fm.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent("Silvex own \(UUID().uuidString)")
        defer { try? fm.removeItem(at:base) }
        let kit = base.appendingPathComponent("kit"), engine = base.appendingPathComponent("engine"), tools = engine.appendingPathComponent("tools/macos")
        for dir in [kit,tools] { try fm.createDirectory(at:dir,withIntermediateDirectories:true) }
        for name in ["engine.zsh","install.zsh","Play Silvex.command"] { try Data().write(to:kit.appendingPathComponent(name)) }
        precondition(try! Installer.job(toolkit:nil,bundle:kit).environment.isEmpty)
        let dmg = kit.appendingPathComponent("a.dmg")
        precondition(try! Installer.job(toolkit:dmg,bundle:kit).environment == ["GPTK_DMG":dmg.path])
        precondition(Store.isOwn(engine.path) && !Store.isOwn(Installer.root.path) && !Store.isOwn(Installer.previous.path))
        try Data().write(to:engine.appendingPathComponent(".winmac-root"))
        let runner = tools.appendingPathComponent("repro-native.sh")
        try Data().write(to:runner); try fm.setAttributes([.posixPermissions:0o700],ofItemAtPath:runner.path)
        var library = Library()
        library.engine = engine.path
        precondition(try! Job.make(library,check:true,bundle:kit).environment["SILVEX_OLD_ENGINE"] == nil)
        library.oldEngine = "/Volumes/Games/My Folder"
        precondition(try! Job.make(library,check:true,bundle:kit).environment["SILVEX_OLD_ENGINE"] == "/Volumes/Games/My Folder")
        let reopened = try JSONDecoder().decode(Library.self,from:JSONEncoder().encode(library))
        precondition(reopened.oldEngine == library.oldEngine && reopened.engine == library.engine)
        // The engine's messages are shown without its internal name. Paths are not touched.
        precondition(Library.plain("WinMac: panic on thread 3") == "Engine: panic on thread 3")
        precondition(Library.plain("Update WinMac in Setup") == "Update Engine in Setup")
        precondition(Library.plain("/a/Engines/WinMac-1.3/x") == "/a/Engines/WinMac-1.3/x")
        // Nothing the player can read has it either: not in any language, and not in the app's own texts.
        let name = "Win" + "Mac"
        let phrases = try String(contentsOf:URL(fileURLWithPath:"Assets/Languages.txt"),encoding:.utf8)
        precondition(!phrases.contains(name))
        for file in try fm.contentsOfDirectory(atPath:".") where file.hasSuffix(".swift") {
            for line in try String(contentsOfFile:file,encoding:.utf8).components(separatedBy:"\n") where line.contains(name) {
                let internalUse = line.contains("Engines/"+name) || line.contains("building "+name) || line.contains("replacingOccurrences") || line.trimmingCharacters(in:.whitespaces).hasPrefix("//")
                precondition(internalUse,"\(file): \(line)")
            }
        }
        print("PASS · only the included engine, saves of an earlier folder kept, its name shown nowhere")
        var input = InputSettings()
        precondition(input.picture == "auto")
        input.prompts = "playstation"
        precondition(input.picture == "playstation")
        input.prompts = "other"
        precondition(input.picture == "auto")
        input.enabled = false
        precondition(input.picture == "keyboard")
        let old = try JSONDecoder().decode(InputSettings.self,from:Data(#"{"keys":"WASDFGHQEUOVRCPIJKLBXY","buttons":"ABXYLR","enabled":true,"unified":false,"rumble":false,"zone":15,"gain":100,"sound":false}"#.utf8))
        precondition(old.picture == "auto")
        print("PASS · button pictures follow the controller, settings of earlier versions open")
    }
    static func languageTests() throws {
        let text = try String(contentsOf:URL(fileURLWithPath:"Assets/Languages.txt"),encoding:.utf8)
        var seen = Set<String>()
        for block in text.components(separatedBy:"\n\n") {
            let lines = block.split(separator:"\n").filter { !$0.hasPrefix("#") }.map(String.init)
            if lines.isEmpty { continue }
            precondition(lines.count == Language.allCases.count,"Six lines each: \(lines[0])")
            precondition(seen.insert(lines[0]).inserted,"Twice: \(lines[0])")
            for line in lines { precondition(Phrases.found(in:line).sorted() == Phrases.found(in:lines[0]).sorted(),"Marks differ: \(line)") }
        }
        let phrases = Phrases(text)
        func say(_ text:String,_ language:Language) -> String? { phrases.translate(text,to:language) }
        for page in Page.allCases { for language in Language.allCases { precondition(say(page.rawValue,language) != nil) } }
        for preset in Preset.visible { precondition(say(preset.hint + " Press \(preset.position).",.chinese)?.contains("按 \(preset.position)") == true) }
        for step in SetupPhase.packedSteps { precondition(say(step.step,.hindi) != nil && say(step.phase.note(packed:true),.russian) != nil) }
        precondition(say("Compiling shaders · 40% · 12 left",.chinese) == "正在编译着色器 · 40% · 剩余 12")
        precondition(say("Remove Water from Silvex?",.french) == "Retirer Water de Silvex ?")
        precondition(say("1 h 5 min",.russian) == "1 ч 5 мин")
        precondition(say("Something new",.arabic) == nil)
        precondition(say("864 × 480 to 1080p, 2x frames",.arabic)?.contains("\u{2066}864 × 480\u{2069}") == true)
        precondition(Language.current == .english && tr("Play") == "Play")
        print("PASS · six languages, every text complete, names and numbers kept")
    }
    @MainActor static func installTests(_ root: URL) throws {
        let home = root.appendingPathComponent("Test User")
        func misplaced(_ path: String) -> Bool { AppInstall.isMisplaced(URL(fileURLWithPath:path),home:home) }
        precondition(misplaced(home.path + "/Downloads/Silvex.app"))
        precondition(misplaced("/private/var/folders/x/AppTranslocation/test/d/Silvex.app"))
        precondition(!misplaced("/Applications/Silvex.app"))
        precondition(!misplaced(home.path + "/Applications/Silvex.app"))
        precondition(!misplaced("/Volumes/No Such Disk/Silvex.app"))
        let toolkit = root.appendingPathComponent("toolkit.dmg")
        precondition(FileManager.default.createFile(atPath:toolkit.path,contents:Data()))
        for packed in [false,true] {
            precondition(!Installer.missing(toolkit:toolkit,packed:packed).contains(.toolkit))
            precondition(Installer.missing(toolkit:toolkit,packed:packed).isSubset(of:Installer.missing(toolkit:nil,packed:packed)))
        }
        precondition(Installer.missing(toolkit:nil,packed:true).isSubset(of:Set(Installer.steps(packed:true))))
        try packedTests()
        try ownEngineTests()
        try languageTests()
        print("PASS · opening from Downloads or a translocated copy asks for a move to Applications")
    }
}
