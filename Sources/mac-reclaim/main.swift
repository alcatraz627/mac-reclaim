import AppKit
import ClaudeMacKit

// With no flags, mac-reclaim opens its window. The flags below check and picture it without a screen.

let usage = """
usage: mac-reclaim [flags]
With none, it opens the window.

  --dump                          what the window would show of the last scan, as text
  --self-test                     check the app against the installed zreclaim; exit 1 when one fails
  --pictures <dir> [names] [--live]  draw every state, dark and light, out of sight
  --rehearse <dir> <steps> [--state name] [--live] [--home dir]
                                  use the window by keys and clicks, out of sight; --home clears for real, in a home
                                  that tests/made-home.py made
  --probe-cost <seconds> [scan]   what the open window costs
  --render-icon <dir>             write the app icon as an .iconset
  --help                          this list
"""

let args = Array(CommandLine.arguments.dropFirst())
func value(_ flag: String, _ offset: Int = 1) -> String? {
    guard let i = args.firstIndex(of: flag), i + offset < args.count, !args[i + offset].hasPrefix("--") else { return nil }
    return args[i + offset]
}

let known = ["--dump", "--self-test", "--pictures", "--rehearse", "--probe-cost", "--render-icon", "--help", "-h", "--live", "--state", "--home", "--still", "--slow"]
if args.contains("--help") || args.contains("-h") { print(usage); exit(0) }
// A mistyped flag never opens a window. One dash and a value is a setting macOS lets any app take.
if let odd = args.first(where: { $0.hasPrefix("--") && !known.contains($0) }) {
    FileHandle.standardError.write(Data("mac-reclaim: unknown: \(odd)\n\n\(usage)\n".utf8))
    exit(64)
}

if args.contains("--self-test") { exit(MainActor.assumeIsolated { SelfTest.run() }) }
if args.contains("--dump") { exit(MainActor.assumeIsolated { Probes.dump() }) }
if args.contains("--render-icon") {
    guard let dir = value("--render-icon") else { print(usage); exit(64) }
    do { try IconArt.writeIconset(to: URL(fileURLWithPath: dir)); exit(0) }
    catch { print("render-icon failed: \(error)"); exit(1) }
}
if args.contains("--pictures") {
    guard let dir = value("--pictures") else { print(usage); exit(64) }
    exit(MainActor.assumeIsolated { Pictures.take(into: dir, only: value("--pictures", 2), live: args.contains("--live")) })
}
if args.contains("--rehearse") {
    guard let dir = value("--rehearse"), let steps = value("--rehearse", 2) else { print(usage); exit(64) }
    exit(MainActor.assumeIsolated { Rehearsal.run(into: dir, steps: steps, live: args.contains("--live"), state: value("--state"), home: value("--home")) })
}
if args.contains("--probe-cost") {
    let seconds = value("--probe-cost").flatMap(Double.init) ?? 30
    exit(MainActor.assumeIsolated { Probes.cost(seconds: seconds, scan: value("--probe-cost", 2) == "scan") })
}

if !SingleInstance.claim(in: URL.applicationSupportDirectory.appendingPathComponent("mac-reclaim")) {
    print("mac-reclaim is already open; showing its window.")
    exit(0)
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.regular)
    withExtendedLifetime(delegate) { app.run() }
}
