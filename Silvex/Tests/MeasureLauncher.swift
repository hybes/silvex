// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

extension Checks {
    /// Synthetic workloads in the test directory. Keep timing out of the pass/fail checks.
    static func measureLauncher(_ base: URL) throws {
        func measure(_ label: String, _ work: () throws -> Void) throws {
            try work() // warm up
            var elapsed = [Double](), cpu = [Double]()
            for _ in 0..<5 {
                let start = ProcessInfo.processInfo.systemUptime
                let used = clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID)
                try work()
                cpu.append(Double(clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID) - used) / 1_000_000)
                elapsed.append((ProcessInfo.processInfo.systemUptime - start) * 1000)
            }
            print(label, String(format:"· median of 5 runs · %.2f ms elapsed · %.2f ms launcher CPU",
                                elapsed.sorted()[2], cpu.sorted()[2]))
        }

        let script = base.appendingPathComponent("logs.zsh")
        try Data("exec /bin/cat fixture".utf8).write(to:script)
        let intervals = Array(repeating:"50000",count:20).joined(separator:",")
        let lines = (1...50_000).map { n in
            if n % 100 == 0 { return "FPS_SAMPLE t=\(n) duration=1 real=20 generated=20 queue=1 built=12 max_ms=54 us=\(intervals)" }
            if n % 50 == 0 { return "SHADER_SAMPLE t=\(n) queue=24 built=100" }
            return "\u{1B}[2m2026-12-18T12:23:33.2081Z\u{1B}[0m \u{1B}[32m INFO\u{1B}[0m winmac_gpu::metal: compiling pipeline \(n)"
        }
        try Data(lines.joined(separator:"\n").utf8).write(to:base.appendingPathComponent("fixture"))
        let job = Job(script:script,arguments:[],environment:[:])
        try measure("Session · 50,000 lines") {
            var samples = 0, ticks = 0
            try Session.run(job,queue:{ _ in ticks += 1 }) { sample in
                precondition(sample.real == 20 && sample.total == 40 && sample.intervals?.count == 20)
                samples += 1
            }
            precondition(samples == 500 && ticks == 1_000)
        }

        let ir = base.appendingPathComponent("metal-cache-m4-v2-f1010-c0123456789abcdef-h1/ir")
        try FileManager.default.createDirectory(at:ir,withIntermediateDirectories:true)
        for n in 0..<10_000 {
            try Data([1]).write(to:ir.appendingPathComponent(String(format:"%064x.ir",n)))
        }
        try measure("Shader cache · 10,000 files") {
            let info = try ShaderCache.measure(base)
            precondition(info.files == 10_000 && info.bytes == 10_000)
        }
    }
}
