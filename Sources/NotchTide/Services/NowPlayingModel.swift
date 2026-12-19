import AppKit
import Combine

struct NowPlayingTrack: Equatable {
    var title: String
    var artist: String
    var album: String
    var isPlaying: Bool
    var position: Double
    var duration: Double
    var source: String
    var artworkURL: String
    var updatedAt: Date
    var isFavorite: Bool = false
    var artworkData: Data? = nil

    /// Playback position at the given time, clamped to the track length.
    func currentPosition(at date: Date) -> Double {
        var value = position
        if isPlaying {
            value += date.timeIntervalSince(updatedAt)
        }
        return min(max(value, 0), max(duration, 0))
    }
}

@MainActor
final class NowPlayingModel: ObservableObject {
    @Published private(set) var track: NowPlayingTrack?
    @Published private(set) var artwork: NSImage?

    private var timer: Timer?
    private var loadedArtworkURL: String?
    private var loadedArtworkData: Data?
    private var localTrack: NowPlayingTrack?
    private var remoteTrack: NowPlayingTrack?

    init() {
        refresh()

        let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.refresh()
            }
        }
        timer.tolerance = 0.3
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func playPause() {
        send("playpause")
    }

    func next() {
        send("next track")
    }

    func previous() {
        send("previous track")
    }

    /// Moves the playhead. The bar shows the new spot at once, then the player
    /// confirms it 250 ms later.
    func seek(toFraction fraction: Double) {
        guard let track, track.duration > 0 else { return }
        seek(toSeconds: min(max(fraction, 0), 1) * track.duration)
    }

    func seek(toSeconds seconds: Double) {
        guard var current = track else { return }
        let target = min(max(seconds, 0), max(current.duration - 0.5, 0))
        current.position = target
        current.updatedAt = Date()
        track = current

        if isAppleScriptSource(current.source) {
            let appName = current.source == "Spotify" ? "Spotify" : "Music"
            _ = runAppleScript("tell application \"\(appName)\" to set player position to \(Self.appleScriptPosition(target))")
        } else {
            MediaRemoteService.shared.setElapsedTime(target)
        }

        Task {
            try? await Task.sleep(nanoseconds: 300_000_000)
            refresh()
        }
    }

    /// Music only: the Spotify dictionary exposes its star as read-only.
    func toggleFavorite() {
        guard var current = track, current.source == "Musique" else { return }
        let next = !current.isFavorite
        current.isFavorite = next
        current.updatedAt = Date()
        track = current

        Task {
            _ = runAppleScript("""
            tell application "Music"
                try
                    set favorited of current track to \(next ? "true" : "false")
                end try
            end tell
            """)
            try? await Task.sleep(nanoseconds: 300_000_000)
            refresh()
        }
    }

    func refresh() {
        let spotify = read(bundleID: "com.spotify.client", script: Self.spotifyScript, source: "Spotify")
        let music = read(bundleID: "com.apple.Music", script: Self.musicScript, source: "Musique")

        if let spotify, spotify.isPlaying {
            localTrack = spotify
        } else if let music, music.isPlaying {
            localTrack = music
        } else {
            localTrack = spotify ?? music
        }

        applyCombined()
        refreshRemote()
    }

    // MARK: - System session

    /// Safari (YouTube), Podcasts, VLC and every other player that feeds the
    /// system "Now Playing" session. The AppleScript sources win when one of
    /// them plays: they carry the favourite state and the audio output picker.
    private func refreshRemote() {
        if let snapshot = MediaRemoteService.shared.snapshot() {
            remoteTrack = NowPlayingTrack(
                title: snapshot.title,
                artist: snapshot.artist,
                album: snapshot.album,
                isPlaying: snapshot.isPlaying,
                position: snapshot.position,
                duration: snapshot.duration,
                source: snapshot.appName,
                artworkURL: "",
                updatedAt: Date(),
                artworkData: snapshot.artwork
            )
        } else {
            remoteTrack = nil
        }
        applyCombined()
    }

    private func applyCombined() {
        let chosen: NowPlayingTrack?

        if let localTrack, localTrack.isPlaying {
            chosen = localTrack
        } else if let remoteTrack, remoteTrack.isPlaying {
            chosen = remoteTrack
        } else {
            // Nothing plays: the system session is the player the user just
            // used, so a paused YouTube video wins over a paused song.
            chosen = remoteTrack ?? localTrack
        }

        apply(chosen)
    }

    // MARK: - Transport

    private func send(_ command: String) {
        guard let current = track else { return }

        if isAppleScriptSource(current.source) {
            let appName = current.source == "Spotify" ? "Spotify" : "Music"
            _ = runAppleScript("tell application \"\(appName)\" to \(command)")
        } else {
            let remote: MediaRemoteService.Command
            switch command {
            // Safari supports Play and Pause, but not TogglePlayPause.
            case "playpause": remote = current.isPlaying ? .pause : .play
            case "next track": remote = .next
            default: remote = .previous
            }
            MediaRemoteService.shared.send(remote)
        }

        Task {
            try? await Task.sleep(nanoseconds: 250_000_000)
            refresh()
        }
    }

    private func isAppleScriptSource(_ source: String) -> Bool {
        source == "Spotify" || source == "Musique"
    }

    // MARK: - AppleScript

    /// Reads a number written by AppleScript, with a comma or a dot.
    nonisolated static func parsePosition(_ raw: String) -> Double {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return Double(text.replacingOccurrences(of: ",", with: ".")) ?? 0
    }

    /// AppleScript takes a dot, whatever the system language.
    nonisolated static func appleScriptPosition(_ seconds: Double) -> String {
        String(format: "%.3f", locale: Locale(identifier: "en_US_POSIX"), seconds)
    }

    private func read(bundleID: String, script: String, source: String) -> NowPlayingTrack? {
        guard isRunning(bundleID) else { return nil }
        guard let raw = runAppleScript(script) else { return nil }
        return parse(raw, source: source)
    }

    private func isRunning(_ bundleID: String) -> Bool {
        NSWorkspace.shared.runningApplications.contains { $0.bundleIdentifier == bundleID }
    }

    private func runAppleScript(_ source: String) -> String? {
        guard let script = NSAppleScript(source: source) else { return nil }
        var error: NSDictionary?
        let result = script.executeAndReturnError(&error)
        if error != nil { return nil }
        return result.stringValue
    }

    private func parse(_ raw: String, source: String) -> NowPlayingTrack? {
        let parts = raw.components(separatedBy: "\n")
        guard parts.count >= 6 else { return nil }

        let title = parts[0].trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return nil }

        let artist = parts[1].trimmingCharacters(in: .whitespacesAndNewlines)
        let album = parts[2].trimmingCharacters(in: .whitespacesAndNewlines)
        let state = parts[3].trimmingCharacters(in: .whitespacesAndNewlines)
        // AppleScript writes the decimal separator of the system language.
        let position = Self.parsePosition(parts[4])
        let duration = Double(parts[5].trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
        let artworkURL = parts.count > 6 ? parts[6].trimmingCharacters(in: .whitespacesAndNewlines) : ""
        let isFavorite = parts.count > 7 && parts[7].trimmingCharacters(in: .whitespacesAndNewlines) == "true"

        return NowPlayingTrack(
            title: title,
            artist: artist,
            album: album,
            isPlaying: state == "playing",
            position: position,
            duration: duration,
            source: source,
            artworkURL: artworkURL,
            updatedAt: Date(),
            isFavorite: isFavorite
        )
    }

    // MARK: - Artwork

    private func apply(_ newTrack: NowPlayingTrack?) {
        track = newTrack

        if let data = newTrack?.artworkData, !data.isEmpty {
            loadedArtworkURL = nil
            if data != loadedArtworkData {
                loadedArtworkData = data
                artwork = NSImage(data: data)
            }
            return
        }

        loadedArtworkData = nil

        if let urlString = newTrack?.artworkURL, !urlString.isEmpty {
            if urlString != loadedArtworkURL {
                loadedArtworkURL = urlString
                loadArtwork(urlString)
            }
        } else {
            loadedArtworkURL = nil
            artwork = nil
        }
    }

    private func loadArtwork(_ string: String) {
        if string.hasPrefix("/") {
            artwork = NSImage(contentsOfFile: string)
            return
        }
        guard let url = URL(string: string) else { return }
        Task {
            do {
                let (data, _) = try await URLSession.shared.data(from: url)
                if let image = NSImage(data: data), loadedArtworkURL == string {
                    artwork = image
                }
            } catch {
                // Artwork is optional: keep the placeholder.
            }
        }
    }

    private static let musicScript = """
    tell application "Music"
        if player state is stopped then return ""
        if player state is playing then
            set playState to "playing"
        else
            set playState to "paused"
        end if
        set t to (get name of current track)
        set ar to (get artist of current track)
        set al to (get album of current track)
        set pos to (get player position)
        set dur to (get duration of current track) as integer
        set fav to "false"
        try
            set fav to (favorited of current track) as text
        end try
        set artPath to ""
        try
            if (count of artworks of current track) > 0 then
                set artPath to "/tmp/notchtide-art-" & (persistent ID of current track) & ".jpg"
                if not (exists (POSIX file artPath)) then
                    set artData to data of artwork 1 of current track
                    set f to open for access (POSIX file artPath) with write permission
                    set eof f to 0
                    write artData to f
                    close access f
                end if
            end if
        on error
            set artPath to ""
        end try
        return t & linefeed & ar & linefeed & al & linefeed & playState & linefeed & pos & linefeed & dur & linefeed & artPath & linefeed & fav
    end tell
    """

    private static let spotifyScript = """
    tell application "Spotify"
        if player state is stopped then return ""
        if player state is playing then
            set playState to "playing"
        else
            set playState to "paused"
        end if
        set t to (get name of current track)
        set ar to (get artist of current track)
        set al to (get album of current track)
        set pos to (get player position)
        set dur to (((get duration of current track) / 1000) as integer)
        set art to ""
        try
            set art to (get artwork url of current track)
        end try
        return t & linefeed & ar & linefeed & al & linefeed & playState & linefeed & pos & linefeed & dur & linefeed & art
    end tell
    """
}
