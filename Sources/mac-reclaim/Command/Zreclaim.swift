import Foundation

/// A run of the command that can be asked to stop.
protocol Running: AnyObject, Sendable {
    var isRunning: Bool { get }
    func stop()
}

/// How a run ended.
struct Exit: Sendable, Equatable {
    var status: Int32
    /// The last of what it wrote to stderr, in its own words.
    var complaint: String = ""
}

/// The one door to the command. The app has a real one and a pretend one for pictures and tests.
protocol Runner: Sendable {
    /// Where the command was found, for the Settings card. Empty when there is none.
    var path: String { get }
    /// Runs `zreclaim <args>`. Each line of stdout reaches `line` in order, then `done` once, both on the main queue.
    func start(_ args: [String], line: @escaping @Sendable (String) -> Void, done: @escaping @Sendable (Exit) -> Void) -> Running
}

/// The installed `zreclaim`, run as a terminal would run it.
struct Zreclaim: Runner {
    var path: String
    /// Added to the environment, over what a login shell sets.
    var extra: [String: String] = [:]
    /// Run through a login shell, so the folders the owner sets for their tools (compiled Python, model
    /// caches) are the ones a terminal sees. Off in tests, which give the whole environment.
    var login = true
    /// Given in full instead of the app's own environment. Tests only.
    var environment: [String: String]?

    /// The command at the usual places, or nil. `MAC_RECLAIM_ZRECLAIM` overrides.
    static func find(_ env: [String: String] = ProcessInfo.processInfo.environment) -> String? {
        let home = env["HOME"] ?? NSHomeDirectory()
        let places = [env["MAC_RECLAIM_ZRECLAIM"], UserDefaults.standard.string(forKey: "zreclaimPath"),
                      "\(home)/.local/bin/zreclaim", "/opt/homebrew/bin/zreclaim", "/usr/local/bin/zreclaim",
                      "\(home)/.claude/scripts/zreclaim/zreclaim.sh"]
        return places.compactMap { $0 }.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    func start(_ args: [String], line: @escaping @Sendable (String) -> Void, done: @escaping @Sendable (Exit) -> Void) -> Running {
        let process = Process()
        var env = environment ?? ProcessInfo.processInfo.environment
        // An app opened from the Dock has a short PATH.
        if environment == nil {
            env["PATH"] = [env["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin", "/opt/homebrew/bin", "/usr/local/bin",
                           "\(env["HOME"] ?? NSHomeDirectory())/.local/bin"].joined(separator: ":")
        }
        env["ZRECLAIM_BY"] = "mac-reclaim"
        env.merge(extra) { _, new in new }
        process.environment = env
        if login {
            // The arguments travel as arguments, never as shell text.
            process.executableURL = URL(fileURLWithPath: "/bin/zsh")
            process.arguments = ["-lc", "exec \"$0\" \"$@\"", path] + args
        } else {
            process.executableURL = URL(fileURLWithPath: path)
            process.arguments = args
        }
        process.currentDirectoryURL = URL(fileURLWithPath: "/")
        let out = Pipe(), err = Pipe()
        process.standardOutput = out
        process.standardError = err
        process.standardInput = FileHandle.nullDevice
        let job = Job(process)
        do { try process.run() } catch {
            let why = error.localizedDescription
            DispatchQueue.main.async { done(Exit(status: 127, complaint: why)) }
            return job
        }
        Thread.detachNewThread { Self.read(process, out, err, line: line, done: done) }
        return job
    }

    /// Reads both streams until the command ends. A helper it left behind can hold a pipe open for
    /// good, so once the command itself has ended the rest gets one second.
    private static func read(_ process: Process, _ out: Pipe, _ err: Pipe,
                             line: @escaping @Sendable (String) -> Void, done: @escaping @Sendable (Exit) -> Void) {
        let fds = [out.fileHandleForReading.fileDescriptor, err.fileHandleForReading.fileDescriptor]
        var open = [true, true], text = [Data(), Data()]
        var buffer = [UInt8](repeating: 0, count: 65_536)
        var drain: TimeInterval?
        func emit() {
            while let end = text[0].firstIndex(of: 0x0A) {
                let one = String(decoding: text[0][text[0].startIndex..<end], as: UTF8.self)
                text[0] = Data(text[0][text[0].index(after: end)...])
                DispatchQueue.main.async { line(one) }
            }
        }
        while open.contains(true) {
            var waits = fds.indices.filter { open[$0] }.map { pollfd(fd: fds[$0], events: Int16(POLLIN), revents: 0) }
            poll(&waits, nfds_t(waits.count), 100)
            for w in waits where w.revents != 0 {
                guard let i = fds.firstIndex(of: w.fd) else { continue }
                let n = Darwin.read(w.fd, &buffer, buffer.count)
                if n > 0 {
                    text[i].append(buffer, count: n)
                    if i == 0 { emit() } else if text[1].count > 4000 { text[1] = Data(text[1].suffix(2000)) }
                } else if n == 0 || (errno != EAGAIN && errno != EINTR) {
                    open[i] = false
                }
            }
            if !process.isRunning {
                let now = ProcessInfo.processInfo.systemUptime
                if drain == nil { drain = now + 1 } else if now > drain! { break }
            }
        }
        process.waitUntilExit()
        if !text[0].isEmpty { text[0].append(0x0A); emit() }
        let complaint = String(decoding: text[1], as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        let status = process.terminationStatus
        DispatchQueue.main.async { done(Exit(status: status, complaint: String(complaint.suffix(600)))) }
    }

    private final class Job: Running, @unchecked Sendable {
        private let process: Process
        init(_ process: Process) { self.process = process }
        var isRunning: Bool { process.isRunning }
        /// SIGTERM, which zreclaim passes on to everything a scan started.
        func stop() { if process.isRunning { process.terminate() } }
    }
}
