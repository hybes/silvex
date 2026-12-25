// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

extension Checks {
    /// Reads what small scripts print, on a queue as during a game. They stand in for the engine. Nothing else is started.
    static func checkSession(_ base: URL) throws {
        let done = DispatchSemaphore(value:0)
        var result = Result<Void,Error>.success(())
        DispatchQueue.global(qos:.userInitiated).async {
            result = Result { try readSessions(base.appendingPathComponent("Session output")) }
            done.signal()
        }
        done.wait()
        try result.get()
        print("PASS · engine output in order, split and long lines, crashes, reasons, live samples and steady memory")
    }

    private static func readSessions(_ folder: URL) throws {
        let fm = FileManager.default
        try fm.createDirectory(at:folder,withIntermediateDirectories:true)
        let script = folder.appendingPathComponent("engine.zsh"), seen = folder.appendingPathComponent("seen")
        // The handle belongs to the same running task, and is delivered just once,
        // after prewarming. A Metal diagnostic must not hide the actual error.
        try Data("print SILVEX_PREPARING 1 1\nprint SILVEX_STARTING_GAME\nprint SILVEX_STARTING_GAME\nprint 'Cannot open window'\nprint 'winmac_metal: texture census grew: 12'\nexit 1\n".utf8).write(to:script)
        var launches = 0, prepared = false
        do {
            try Session.run(Job(script:script,arguments:[],environment:[:]),launching:{ process in
                precondition(prepared && process.processIdentifier > 0)
                launches += 1
            },load:{ prepared = $0.done }) { _ in }
            preconditionFailure()
        } catch {
            precondition(launches == 1 && error.localizedDescription == "Cannot open window")
        }

        func play(_ body: String, listening: Bool) throws -> (events:[String],problem:String) {
            try? fm.removeItem(at:seen)
            try Data(body.utf8).write(to:script)
            let job = Job(script:script,arguments:[seen.path],environment:[:])
            var events = [String]()
            func queue(_ tick: ShaderTick) {
                events.append("queue \(tick.left) built \(tick.built)")
                precondition(fm.createFile(atPath:seen.path,contents:nil))
            }
            func sample(_ value: Sample) { events.append("sample \(value.real) of \(value.total), \(value.intervals?.count ?? 0) times") }
            do {
                if listening { try Session.run(job,output:{ events.append("> "+$0) },queue:queue,sample:sample) }
                else { try Session.run(job,queue:queue,sample:sample) }
                return (events,"")
            } catch { return (events,error.localizedDescription) }
        }
        // Setup listens to every line and a game does not. Samples, their order and what went wrong are the same.
        func check(_ body: String, _ expected: [String], problem: String = "") throws {
            for listening in [true,false] {
                let result = try play(body,listening:listening)
                precondition(result.events == expected.filter { listening || !$0.hasPrefix("> ") },"\(result.events)")
                precondition(problem.isEmpty ? result.problem.isEmpty : result.problem.hasPrefix(problem),result.problem)
            }
        }
        func say(_ lines: [String]) -> String { "cat <<'LOG'\n" + lines.joined(separator:"\n") + "\nLOG\n" }
        let log = "\u{1B}[2m2026-12-23T22:15:18.948397Z\u{1B}[0m \u{1B}[32m INFO\u{1B}[0m HTTP connection blocked"
        let logs = [log,"\u{1B}[1;33m\u{1B}[m2026-12-23T22:15:19Z slow","2026-12-23T22:15:20Z plain"]

        // Both streams, Windows line ends, an empty line, the longest sample in two pieces and a last line without an end.
        let times = (0..<512).map { $0 < 64 ? "1954" : "1953" }.joined(separator:",")
        let full = "FPS_SAMPLE t=1 duration=1 real=512 generated=512 queue=6 built=14 max_ms=1.95 us=" + times
        try check("""
        printf 'first\\r\\n\\n  padded \\t\\n\(full.prefix(2000))'
        sleep 0.02
        printf '\(full.dropFirst(2000))\\n' >&2
        printf 'SHADER_SAMPLE t=2 queue=0 built=15'
        """,["> first","> ","> padded","> "+full,"queue 6 built 14","sample 512.0 of 1024.0, 512 times","> SHADER_SAMPLE t=2 queue=0 built=15","queue 0 built 15"])

        // The reason is the last line that is not the engine's log, a sample or empty.
        try check(say(["Something else.","Choose the main .exe."] + logs + ["","SHADER_SAMPLE t=1 queue=1 built=2"]) + "exit 1",
                  ["> Something else.","> Choose the main .exe."] + logs.map { "> "+$0 } + ["> ","> SHADER_SAMPLE t=1 queue=1 built=2","queue 1 built 2"],
                  problem:"Choose the main .exe.")
        for (line,reason) in [("2026-12-23 is a date","2026-12-23 is a date"),("2026-12-2","2026-12-2"),("\u{1B}[2J2026-12-23T22:15:20Z","[2J2026-12-23T22:15:20Z"),
                              ("Bell\u{7} "+String(repeating:"é",count:300),"Bell "+String(repeating:"é",count:215)),
                              ("\u{7}","The engine exited with code 7. Check your installation.")] {
            let result = try play(say([log,line,log]) + "exit 7",listening:false)
            precondition(result.problem == reason,result.problem)
        }

        // A crash counts inside a log line and in two pieces, but only when the engine fails.
        let crash = "printf '\(log), unhandled exc'; sleep 0.02; printf 'eption 0xc0000005\\nmore\\n'\n"
        try check(crash + "exit 1",["> \(log), unhandled exception 0xc0000005","> more"],problem:"The game stopped unexpectedly")
        try check(crash,["> \(log), unhandled exception 0xc0000005","> more"])

        // 8,192 bytes without an end are kept. One more and they are dropped, and what follows is read as usual.
        // The scripts wait until Silvex has handled a sample they printed, so samples must arrive while the engine runs.
        for (count,kept) in [(8192,"> "+String(repeating:"0",count:8192)),(8193,"> ")] {
            let result = try play("""
            printf 'SHADER_SAMPLE t=1 queue=4 built=1\\n%0\(count)d' 0
            for n in {1..500}; do [[ ! -e $1 ]] || break; sleep 0.01; done; [[ -e $1 ]] || exit 9
            sleep 0.05
            printf '\\nnext\\n'
            """,listening:true)
            precondition(result.events == ["> SHADER_SAMPLE t=1 queue=4 built=1","queue 4 built 1",kept,"> next"] && result.problem.isEmpty,"\(count) \(result.problem)")
        }

        // The memory a session takes does not grow with what the engine prints.
        func memory() -> UInt64 {
            var info = rusage_info_v4()
            let result = withUnsafeMutablePointer(to:&info) {
                $0.withMemoryRebound(to:rusage_info_t?.self,capacity:1) { proc_pid_rusage(getpid(),RUSAGE_INFO_V4,$0) }
            }
            precondition(result == 0)
            return info.ri_phys_footprint
        }
        let printed: UInt64 = 2_000_000, before = memory()
        var during = UInt64.max
        try Data("yes '\(log)' | head -c \(printed)\nprintf '\\nSHADER_SAMPLE t=1 queue=0 built=1\\n'".utf8).write(to:script)
        try Session.run(Job(script:script,arguments:[],environment:[:]),queue:{ _ in during = memory() }) { _ in }
        precondition(during < before + printed/2,"\(before) bytes, then \(during)")

        // A script that cannot start says why.
        do { try Session.run(Job(script:folder.appendingPathComponent("none.zsh"),arguments:[],environment:[:])) { _ in }; preconditionFailure() }
        catch { precondition(error.localizedDescription.contains("can't open input file"),error.localizedDescription) }
        reject { try Session.run(Job(script:folder.appendingPathComponent("none/engine.zsh"),arguments:[],environment:[:])) { _ in } }
    }
}
