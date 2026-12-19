import AppKit
import Foundation

/// One reading of the system "Now Playing" session.
struct MediaRemoteSnapshot {
    var title: String
    var artist: String
    var album: String
    var isPlaying: Bool
    var position: Double
    var duration: Double
    var artwork: Data?
    var appName: String
    var bundleIdentifier: String
}

/// Reads the system "Now Playing" session and sends transport commands.
///
/// Since macOS 15.4 the system answers only Apple-signed processes: a plain
/// app reads an empty dictionary. NotchTide bundles the open source
/// MediaRemoteAdapter (BSD 3-Clause) and runs it through `/usr/bin/perl`,
/// which is Apple-signed. The bridge streams the session as JSON lines.
/// Transport commands also go through the bridge: players such as Safari
/// ignore commands from an app that macOS does not trust.
final class MediaRemoteService {
    static let shared = MediaRemoteService()

    enum Command: Int32 {
        case play = 0
        case pause = 1
        case next = 4
        case previous = 5
    }

    private let lock = NSLock()
    private var payload: [String: Any] = [:]
    private var lastArtworkString: String?
    private var lastArtworkData: Data?

    private var streamProcess: Process?
    private var streamBuffer = ""
    private var receivedData = false
    private var restartTimes: [Date] = []
    private var restartScheduled = false
    private var isShuttingDown = false
    /// One-shot bridge calls are kept alive until they exit.
    private var commandProcesses: [Process] = []

    private init() {
        startStream()

        NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.stopStream()
        }
    }

    // MARK: - Reading

    /// The last session the bridge reported, or nil when nothing plays.
    func snapshot() -> MediaRemoteSnapshot? {
        lock.lock()
        let current = payload
        lock.unlock()
        guard !current.isEmpty else { return nil }

        let artwork = artworkData(for: current["artworkData"] as? String)
        let processName = (current["processIdentifier"] as? NSNumber).flatMap {
            NSRunningApplication(processIdentifier: pid_t($0.int32Value))?.localizedName
        }
        return MediaRemotePayload.snapshot(
            from: current,
            now: Date(),
            artwork: artwork,
            processName: processName
        )
    }

    // MARK: - Transport

    func send(_ command: Command) {
        runAdapter(["send", String(command.rawValue)])
    }

    func setElapsedTime(_ seconds: Double) {
        runAdapter(["seek", Self.seekArgument(seconds: seconds)])
    }

    /// The bridge counts microseconds; the app counts seconds.
    static func seekArgument(seconds: Double) -> String {
        String(Int64((max(0, seconds) * 1_000_000).rounded()))
    }

    // MARK: - Bridge

    /// Transport commands go through the bridge too: since macOS 15.4 a plain
    /// app can send them, but players such as Safari ignore them.
    private func runAdapter(_ arguments: [String]) {
        guard let folder = Self.resourceDirectory() else { return }
        let script = folder.appendingPathComponent("mediaremote-adapter.pl")
        let framework = folder.appendingPathComponent("MediaRemoteAdapter.framework")
        guard FileManager.default.fileExists(atPath: script.path),
              FileManager.default.fileExists(atPath: framework.path)
        else { return }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        process.arguments = [script.path, framework.path] + arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        process.terminationHandler = { [weak self, weak process] _ in
            guard let self, let process else { return }
            DispatchQueue.main.async {
                self.commandProcesses.removeAll { $0 === process }
            }
        }
        commandProcesses.append(process)
        do {
            try process.run()
        } catch {
            commandProcesses.removeAll { $0 === process }
            return
        }

        // A stuck perl must not stay in the list forever.
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak process] in
            guard let process, process.isRunning else { return }
            process.terminate()
        }
    }

    private func clearPayload() {
        lock.lock()
        payload = [:]
        lastArtworkString = nil
        lastArtworkData = nil
        lock.unlock()
    }

    private static func resourceDirectory() -> URL? {
        guard let resources = Bundle.main.resourceURL else { return nil }
        let folder = resources.appendingPathComponent("MediaRemote", isDirectory: true)
        guard FileManager.default.fileExists(atPath: folder.path) else { return nil }
        return folder
    }

    private func startStream() {
        guard !isShuttingDown, streamProcess == nil else { return }
        guard let folder = Self.resourceDirectory() else { return }

        let script = folder.appendingPathComponent("mediaremote-adapter.pl")
        let framework = folder.appendingPathComponent("MediaRemoteAdapter.framework")
        let manager = FileManager.default
        guard manager.fileExists(atPath: script.path),
              manager.fileExists(atPath: framework.path)
        else { return }

        // A shell keeps the bridge tied to this app: when NotchTide crashes or
        // is force quit, the watcher sees the missing parent and stops perl.
        // Without it, a killed app would leave a reader running forever.
        let parent = String(ProcessInfo.processInfo.processIdentifier)
        let command = """
        trap 'kill "$child" 2>/dev/null' TERM INT
        /usr/bin/perl "$1" "$2" stream &
        child=$!
        ( while kill -0 "$child" 2>/dev/null && kill -0 "$3" 2>/dev/null; do sleep 1; done
          kill "$child" 2>/dev/null
          kill -TERM $$ 2>/dev/null ) &
        wait "$child"
        """

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", command, "notchtide-bridge", script.path, framework.path, parent]
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice

        output.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            if data.isEmpty {
                handle.readabilityHandler = nil
                return
            }
            self?.ingest(data)
        }

        process.terminationHandler = { [weak self] _ in
            DispatchQueue.main.async {
                guard let self, !self.isShuttingDown else { return }
                self.streamProcess = nil
                // A dead bridge must not leave the last video on screen.
                self.clearPayload()
                self.scheduleRestart()
            }
        }

        do {
            try process.run()
            streamProcess = process
        } catch {
            scheduleRestart()
            return
        }

        // A bridge that never speaks is as bad as one that stops.
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self, weak process] in
            guard let self, let process, !self.receivedData else { return }
            if self.streamProcess === process {
                process.terminate()
            }
        }
    }

    private func scheduleRestart() {
        guard !isShuttingDown, !restartScheduled else { return }
        // Five starts a minute keeps a broken bridge from looping forever,
        // while still allowing a restart after a long successful run.
        let now = Date()
        restartTimes = restartTimes.filter { now.timeIntervalSince($0) < 60 }
        guard restartTimes.count < 5 else { return }

        restartScheduled = true
        restartTimes.append(now)
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            guard let self else { return }
            self.restartScheduled = false
            self.startStream()
        }
    }

    private func stopStream() {
        isShuttingDown = true
        streamProcess?.terminationHandler = nil
        streamProcess?.terminate()
        streamProcess = nil
    }

    private func ingest(_ data: Data) {
        let text = String(decoding: data, as: UTF8.self)
        var lines: [String] = []

        lock.lock()
        streamBuffer += text
        while let newline = streamBuffer.firstIndex(of: "\n") {
            lines.append(String(streamBuffer[streamBuffer.startIndex..<newline]))
            streamBuffer = String(streamBuffer[streamBuffer.index(after: newline)...])
        }
        lock.unlock()

        for line in lines where !line.isEmpty {
            handle(line)
        }
    }

    private func handle(_ line: String) {
        guard let data = line.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let type = object["type"] as? String, type == "data",
              let incoming = object["payload"] as? [String: Any]
        else { return }

        let isDiff = object["diff"] as? Bool ?? false
        lock.lock()
        payload = isDiff ? MediaRemotePayload.merged(payload, with: incoming) : incoming
        lock.unlock()

        DispatchQueue.main.async { [weak self] in
            self?.receivedData = true
        }
    }

    private func artworkData(for string: String?) -> Data? {
        guard let string, !string.isEmpty else { return nil }
        lock.lock()
        defer { lock.unlock() }
        if string == lastArtworkString {
            return lastArtworkData
        }
        let data = Data(base64Encoded: string, options: .ignoreUnknownCharacters)
        lastArtworkString = string
        lastArtworkData = data
        return data
    }
}

/// Turns the bridge payload into the values the app shows. Pure functions,
/// so the rules are easy to read and to test.
enum MediaRemotePayload {
    /// The stream sends full payloads first, then diffs with the keys that
    /// changed. A null value means the key is gone.
    static func merged(_ base: [String: Any], with diff: [String: Any]) -> [String: Any] {
        var result = base
        for (key, value) in diff {
            if value is NSNull {
                result.removeValue(forKey: key)
            } else {
                result[key] = value
            }
        }
        return result
    }

    static func snapshot(
        from payload: [String: Any],
        now: Date,
        artwork: Data?,
        processName: String? = nil
    ) -> MediaRemoteSnapshot? {
        guard let rawTitle = payload["title"] as? String else { return nil }
        let title = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return nil }

        let duration = number(payload["duration"])
        let playing = boolean(payload["playing"]) ?? (number(payload["playbackRate"]) > 0)
        var position = number(payload["elapsedTime"])
        if playing, let stamp = date(payload["timestamp"]) {
            position += max(0, now.timeIntervalSince(stamp))
        }
        if duration > 0 {
            position = min(position, duration)
        }

        return MediaRemoteSnapshot(
            title: title,
            artist: payload["artist"] as? String ?? "",
            album: payload["album"] as? String ?? "",
            isPlaying: playing,
            position: max(0, position),
            duration: duration,
            artwork: artwork,
            appName: appName(
                bundleID: payload["bundleIdentifier"] as? String,
                parent: payload["parentApplicationBundleIdentifier"] as? String,
                processName: processName
            ),
            bundleIdentifier: payload["bundleIdentifier"] as? String ?? ""
        )
    }

    /// Safari plays YouTube through WebKit, so the session often names
    /// `com.apple.WebKit.GPU` and not Safari.
    static func appName(bundleID: String?, parent: String?, processName: String? = nil) -> String {
        let identifiers = [bundleID, parent].compactMap { $0?.lowercased() }
        func matches(_ needles: [String]) -> Bool {
            identifiers.contains { identifier in
                needles.contains { identifier.contains($0) }
            }
        }

        if matches(["safari", "webkit"]) { return "Safari" }
        if matches(["com.apple.music"]) { return "Musique" }
        if matches(["spotify"]) { return "Spotify" }
        if matches(["podcast"]) { return "Podcasts" }
        if matches(["vlc"]) { return "VLC" }
        if matches(["chromium", "chrome"]) { return "Chrome" }
        if matches(["firefox"]) { return "Firefox" }
        if matches(["edgemac", "microsoft.edge"]) { return "Edge" }
        if let processName, !processName.isEmpty { return processName }
        if let identifier = bundleID, !identifier.isEmpty {
            return identifier.split(separator: ".").last.map(String.init) ?? identifier
        }
        return "Application"
    }

    static func number(_ value: Any?) -> Double {
        if let number = value as? NSNumber { return number.doubleValue }
        if let string = value as? String { return Double(string) ?? 0 }
        return 0
    }

    private static func boolean(_ value: Any?) -> Bool? {
        if let number = value as? NSNumber { return number.boolValue }
        return value as? Bool
    }

    private static let plainDateFormatter = ISO8601DateFormatter()
    private static let fractionalDateFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    /// The bridge writes an ISO 8601 date, with or without fractions.
    static func date(_ value: Any?) -> Date? {
        guard let string = value as? String else { return nil }
        return plainDateFormatter.date(from: string)
            ?? fractionalDateFormatter.date(from: string)
    }
}
