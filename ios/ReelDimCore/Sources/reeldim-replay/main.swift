import Foundation
import ReelDimSim

// Usage:
//   reeldim-replay scenarios <dir>              per-scenario verdict + trace digest
//   reeldim-replay trace <dir> <scenario-id>    full canonical trace of one scenario
//   reeldim-replay fuzz <firstSeed> <count> [notifications-only]
// Output is compared line-by-line with android/core (tools/compare_replay.py).

let args = CommandLine.arguments
func die(_ message: String) -> Never {
    FileHandle.standardError.write((message + "\n").data(using: .utf8)!)
    exit(2)
}

switch args.dropFirst().first {
case "scenarios", "trace":
    guard args.count >= 3 else { die("missing scenario directory") }
    let all = try ScenarioRunner.loadAll(directory: URL(fileURLWithPath: args[2]))
    var failed = 0
    for spec in all {
        let r = try ScenarioRunner.run(spec)
        if args[1] == "trace" {
            if r.id == args[3] { print(r.trace.joined(separator: "\n")) }
            continue
        }
        print("SCENARIO \(r.id) \(r.passed ? "PASS" : "FAIL") \(hex(fnv1a64(r.trace.joined(separator: "\n"))))")
        for f in r.failures { print("  - \(f)") }
        if !r.passed { failed += 1 }
    }
    if args[1] == "scenarios" {
        print("TOTAL \(all.count) FAILED \(failed)")
        exit(failed == 0 ? 0 : 1)
    }
case "fuzz":
    guard args.count >= 4, let first = UInt64(args[2]), let count = UInt64(args[3]) else { die("fuzz <firstSeed> <count>") }
    let notificationsOnly = args.count > 4 && args[4] == "notifications-only"
    var combined: UInt64 = 0xCBF2_9CE4_8422_2325
    var steps = 0
    var violations: [String] = []
    var coverage: [String: Int] = [:]
    for seed in first..<(first + count) {
        let o = fuzzHistory(seed: seed, notificationsOnly: notificationsOnly)
        print("SEED \(seed) \(hex(o.digest)) \(o.steps)")
        combined = fnv1a64(hex(o.digest), combined)
        steps += o.steps
        violations += o.violations
        for t in o.transitions { coverage[t, default: 0] += 1 }
    }
    for (t, n) in coverage.sorted(by: { $0.key < $1.key }) { print("TRANSITION \(t) \(n)") }
    for v in violations.prefix(50) { print("VIOLATION \(v)") }
    print("FUZZ histories=\(count) reducerSteps=\(steps) violations=\(violations.count) digest=\(hex(combined))")
    exit(violations.isEmpty ? 0 : 1)
default:
    die("usage: reeldim-replay scenarios|trace|fuzz ...")
}
