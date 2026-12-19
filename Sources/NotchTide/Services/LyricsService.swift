import Combine
import CryptoKit
import Foundation

/// Finds time-synced lyrics for the current track.
/// Source: lrclib.net, a free and open lyrics database. No account or key.
/// Results are kept on disk, so a song seen once keeps its lyrics offline.
@MainActor
final class LyricsService: ObservableObject {
    struct Key: Equatable {
        var title: String
        var artist: String
        var album: String
        var duration: Int

        init(track: NowPlayingTrack) {
            title = track.title.trimmingCharacters(in: .whitespacesAndNewlines)
            artist = track.artist.trimmingCharacters(in: .whitespacesAndNewlines)
            album = track.album.trimmingCharacters(in: .whitespacesAndNewlines)
            duration = Int(track.duration.rounded())
        }

        var cacheKey: String { "\(title)|\(artist)|\(album)|\(duration)" }
    }

    /// Where the lyrics stand for the current track.
    enum Availability {
        case idle
        case searching
        case found
        case unavailable
    }

    private static let offsetsKey = "lyricsOffsets"

    @Published private(set) var lines: [LyricLine] = []
    @Published private(set) var availability: Availability = .idle
    /// Positive values show the lyrics later. Step: 0.25 s, range: ±10 s.
    /// Kept per track: each recording can need its own shift.
    @Published private(set) var offset: Double = 0
    private var offsets: [String: Double] = [:]

    private(set) var key: Key?
    private var task: Task<Void, Never>?
    private var cache: [String: [LyricLine]] = [:]
    private let session: URLSession
    private let cacheDirectory: URL?

    init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 8
        configuration.timeoutIntervalForResource = 12
        session = URLSession(configuration: configuration)

        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
        cacheDirectory = base?.appendingPathComponent("NotchTide/Lyrics", isDirectory: true)
        if let cacheDirectory {
            try? FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
        }

        let saved = UserDefaults.standard.dictionary(forKey: Self.offsetsKey) ?? [:]
        offsets = saved.compactMapValues { ($0 as? NSNumber)?.doubleValue }
    }

    /// Called on every player refresh. The key check keeps the network quiet.
    func update(_ track: NowPlayingTrack?) {
        guard let track, !track.title.isEmpty else {
            clear()
            return
        }

        let next = Key(track: track)
        guard next != key else { return }

        key = next
        task?.cancel()
        offset = offsets[next.cacheKey] ?? 0

        if let cached = cache[next.cacheKey] ?? loadFromDisk(next) {
            cache[next.cacheKey] = cached
            lines = cached
            availability = .found
            return
        }

        lines = []
        availability = .searching
        let session = self.session
        task = Task { [weak self] in
            let fetched = await Self.fetch(next, session: session)
            guard !Task.isCancelled, let self, self.key == next else { return }
            self.lines = fetched
            self.availability = fetched.isEmpty ? .unavailable : .found
            guard !fetched.isEmpty else { return }
            if self.cache.count > 40 { self.cache.removeAll() }
            self.cache[next.cacheKey] = fetched
            self.saveToDisk(fetched, for: next)
        }
    }

    /// Index of the line that holds the playhead, offset included.
    func index(at time: Double) -> Int {
        LyricsTimeline.index(lines: lines, at: time, offset: offset)
    }

    func text(at index: Int) -> String? {
        guard lines.indices.contains(index) else { return nil }
        return lines[index].text
    }

    func shift(by seconds: Double) {
        setOffset(offset + seconds)
    }

    func resetOffset() {
        setOffset(0)
    }

    /// Steps of 0.25 s, kept between -10 s and +10 s.
    nonisolated static func stepped(_ value: Double) -> Double {
        let stepped = (value * 4).rounded() / 4
        return min(max(stepped, -10), 10)
    }

    private func setOffset(_ value: Double) {
        offset = Self.stepped(value)
        guard let key else { return }
        if offset == 0 {
            offsets.removeValue(forKey: key.cacheKey)
        } else {
            offsets[key.cacheKey] = offset
        }
        UserDefaults.standard.set(offsets, forKey: Self.offsetsKey)
    }

    private func clear() {
        task?.cancel()
        key = nil
        lines = []
        availability = .idle
    }

    // MARK: - Disk cache

    private func cacheFile(for key: Key) -> URL? {
        guard let cacheDirectory else { return nil }
        let digest = SHA256.hash(data: Data(key.cacheKey.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
        return cacheDirectory.appendingPathComponent(digest + ".json")
    }

    private func loadFromDisk(_ key: Key) -> [LyricLine]? {
        guard let url = cacheFile(for: key), let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode([LyricLine].self, from: data)
    }

    private func saveToDisk(_ lines: [LyricLine], for key: Key) {
        guard let url = cacheFile(for: key), let data = try? JSONEncoder().encode(lines) else { return }
        try? data.write(to: url, options: .atomic)
    }

    // MARK: - Network

    /// Removes version notes and guests from a title before a search:
    /// "Creep (Remastered)" and "Song (feat. X)" find more files.
    nonisolated static func searchTitle(_ raw: String) -> String {
        var text = raw

        let trailingMarkers = [
            "remaster", "live", "edit", "version", "mix", "demo",
            "deluxe", "acoustic", "bonus", "mono", "stereo", "soundtrack"
        ]
        if let dash = text.range(of: " - ", options: .backwards) {
            let suffix = text[dash.upperBound...].lowercased()
            if trailingMarkers.contains(where: { suffix.contains($0) }) {
                text = String(text[..<dash.lowerBound])
            }
        }

        while let open = text.lastIndex(where: { $0 == "(" || $0 == "[" }) {
            let close: Character = text[open] == "(" ? ")" : "]"
            guard let end = text[text.index(after: open)...].firstIndex(of: close) else { break }
            let inside = text[text.index(after: open)..<end].lowercased()
            let markers = [
                "feat", "remaster", "live", "edit", "version",
                "mix", "demo", "deluxe", "acoustic", "bonus", "soundtrack"
            ]
            guard markers.contains(where: { inside.contains($0) }) else { break }
            text.removeSubrange(open...end)
        }

        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func fetch(_ key: Key, session: URLSession) async -> [LyricLine] {
        // Exact match first, then a broader search: the get endpoint is picky
        // about duration and album.
        for search in [false, true] {
            guard let raw = await request(key, search: search, session: session) else { continue }
            let parsed = LyricsParser.parse(raw).filter { !$0.text.isEmpty }
            if !parsed.isEmpty { return parsed }
        }
        return []
    }

    private static func request(_ key: Key, search: Bool, session: URLSession) async -> String? {
        let path = search ? "https://lrclib.net/api/search" : "https://lrclib.net/api/get"
        var components = URLComponents(string: path)
        var items = [
            URLQueryItem(name: "track_name", value: search ? searchTitle(key.title) : key.title),
            URLQueryItem(name: "artist_name", value: key.artist)
        ]
        if !key.album.isEmpty {
            items.append(URLQueryItem(name: "album_name", value: key.album))
        }
        if key.duration > 0 {
            items.append(URLQueryItem(name: "duration", value: String(key.duration)))
        }
        components?.queryItems = items

        guard let url = components?.url else { return nil }
        var request = URLRequest(url: url)
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "3.1"
        request.setValue("NotchTide/\(version) (macOS)", forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                return nil
            }
            if search {
                let songs = try JSONDecoder().decode([Song].self, from: data)
                return closest(songs, to: key.duration)?.syncedLyrics
            }
            return try JSONDecoder().decode(Song.self, from: data).syncedLyrics
        } catch {
            return nil
        }
    }

    /// Best candidate: the one whose length is closest to the track playing.
    /// A live or remixed version would otherwise drift by several seconds.
    private static func closest(_ songs: [Song], to duration: Int) -> Song? {
        let synced = songs.filter { !($0.syncedLyrics ?? "").isEmpty }
        guard let first = synced.first else { return nil }
        guard duration > 0 else { return first }
        return synced.min { lhs, rhs in
            distance(lhs, from: duration) < distance(rhs, from: duration)
        }
    }

    /// An entry without a length must not win just because it reads as 0.
    private static func distance(_ song: Song, from duration: Int) -> Double {
        guard let value = song.duration else { return .greatestFiniteMagnitude }
        return abs(value - Double(duration))
    }

    private struct Song: Decodable {
        var syncedLyrics: String?
        var duration: Double?
    }
}
