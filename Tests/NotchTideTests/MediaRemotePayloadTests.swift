import Foundation
import XCTest
@testable import NotchTide

/// The system "Now Playing" bridge: full payloads, diffs and player names.
final class MediaRemotePayloadTests: XCTestCase {
    private func object(_ json: String) -> [String: Any] {
        (try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any]) ?? [:]
    }

    private func date(_ string: String) -> Date {
        ISO8601DateFormatter().date(from: string) ?? Date(timeIntervalSince1970: 0)
    }

    func testReadsASafariYouTubeSession() {
        let payload = object("""
        {"title":"A video","artist":"A channel","album":"","duration":240,
         "elapsedTime":10,"playbackRate":1,"playing":true,
         "bundleIdentifier":"com.apple.WebKit.GPU",
         "parentApplicationBundleIdentifier":"com.apple.Safari",
         "timestamp":"2026-12-13T12:00:00Z"}
        """)

        let snapshot = MediaRemotePayload.snapshot(
            from: payload,
            now: date("2026-12-13T12:00:05Z"),
            artwork: nil
        )

        XCTAssertEqual(snapshot?.title ?? "", "A video")
        XCTAssertEqual(snapshot?.artist ?? "", "A channel")
        XCTAssertEqual(snapshot?.appName ?? "", "Safari")
        XCTAssertEqual(snapshot?.isPlaying ?? false, true)
        XCTAssertEqual(snapshot?.duration ?? 0, 240, accuracy: 0.01)
        XCTAssertEqual(snapshot?.position ?? 0, 15, accuracy: 0.01)
    }

    func testPausedTrackDoesNotMove() {
        let payload = object("""
        {"title":"Paused","playing":false,"duration":240,"elapsedTime":42,
         "bundleIdentifier":"com.apple.Safari","timestamp":"2026-12-13T12:00:00Z"}
        """)

        let snapshot = MediaRemotePayload.snapshot(
            from: payload,
            now: date("2026-12-13T12:05:00Z"),
            artwork: nil
        )

        XCTAssertEqual(snapshot?.isPlaying ?? true, false)
        XCTAssertEqual(snapshot?.position ?? 0, 42, accuracy: 0.01)
    }

    func testADiffKeepsTheKeysItDoesNotName() {
        let base = object(#"{"title":"Old","artist":"Channel","duration":100}"#)
        let diff = object(#"{"title":"New"}"#)

        let merged = MediaRemotePayload.merged(base, with: diff)

        XCTAssertEqual(merged["title"] as? String ?? "", "New")
        XCTAssertEqual(merged["artist"] as? String ?? "", "Channel")
        XCTAssertEqual(MediaRemotePayload.number(merged["duration"]), 100)
    }

    func testANullInADiffRemovesTheKey() {
        let base = object(#"{"title":"Song","album":"Record"}"#)
        let diff: [String: Any] = ["album": NSNull()]

        let merged = MediaRemotePayload.merged(base, with: diff)

        XCTAssertNil(merged["album"])
        XCTAssertEqual(merged["title"] as? String ?? "", "Song")
    }

    func testSafariIsNamedForWebKitSessions() {
        XCTAssertEqual(MediaRemotePayload.appName(bundleID: "com.apple.WebKit.GPU", parent: nil), "Safari")
        XCTAssertEqual(MediaRemotePayload.appName(bundleID: "com.apple.WebKit.GPU", parent: "com.apple.Safari"), "Safari")
        XCTAssertEqual(MediaRemotePayload.appName(bundleID: "com.apple.Safari", parent: nil), "Safari")
    }

    func testKnownPlayersKeepTheirAppNames() {
        XCTAssertEqual(MediaRemotePayload.appName(bundleID: "com.apple.Music", parent: nil), "Musique")
        XCTAssertEqual(MediaRemotePayload.appName(bundleID: "com.spotify.client", parent: nil), "Spotify")
        XCTAssertEqual(MediaRemotePayload.appName(bundleID: "com.apple.podcasts", parent: nil), "Podcasts")
        XCTAssertEqual(MediaRemotePayload.appName(bundleID: "org.videolan.vlc", parent: nil), "VLC")
    }

    func testAnUnknownPlayerFallsBackToItsProcessName() {
        XCTAssertEqual(
            MediaRemotePayload.appName(bundleID: "com.example.player", parent: nil, processName: "Player"),
            "Player"
        )
    }

    func testATrackWithoutTitleIsIgnored() {
        let payload = object(#"{"title":"   ","bundleIdentifier":"com.apple.Safari"}"#)
        XCTAssertNil(MediaRemotePayload.snapshot(from: payload, now: Date(), artwork: nil))
    }

    func testSeekUsesMicroseconds() {
        XCTAssertEqual(MediaRemoteService.seekArgument(seconds: 60), "60000000")
        XCTAssertEqual(MediaRemoteService.seekArgument(seconds: 1.5), "1500000")
        XCTAssertEqual(MediaRemoteService.seekArgument(seconds: -3), "0")
    }

    func testTheArtworkIsPassedThrough() {
        let payload = object(#"{"title":"Song","bundleIdentifier":"com.apple.Music"}"#)
        let data = Data([0x01, 0x02])
        let snapshot = MediaRemotePayload.snapshot(from: payload, now: Date(), artwork: data)
        XCTAssertEqual(snapshot?.artwork ?? Data(), data)
    }
}
