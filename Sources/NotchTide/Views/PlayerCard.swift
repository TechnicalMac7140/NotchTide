import Foundation
import SwiftUI

struct PlayerCard: View {
    @ObservedObject var player: NowPlayingModel

    private var subtitle: String {
        guard let track = player.track else { return "Ouvre Spotify ou Musique" }
        return track.artist.isEmpty ? track.album : track.artist
    }

    private var albumLine: String? {
        guard let track = player.track else { return nil }
        let album = track.album.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !album.isEmpty, album != subtitle else { return nil }
        return album
    }

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            Artwork(player: player, size: 90, cornerRadius: 18, borderOpacity: 0.1, showsShadow: true)

            VStack(alignment: .leading, spacing: 4) {
                Text(player.track?.title ?? "Aucune lecture")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.primary)
                    .lineLimit(1)

                Text(subtitle)
                    .font(.system(size: 12.5))
                    .foregroundStyle(Theme.secondary)
                    .lineLimit(1)

                if let albumLine {
                    Text(albumLine)
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.tertiary)
                        .lineLimit(1)
                }

                Spacer(minLength: 10)

                ProgressLine(player: player)

                TimeLabels(player: player)
                    .padding(.top, 2)

                HStack(spacing: 12) {
                    Controls(player: player)
                    Spacer(minLength: 0)
                    LiveWaveform(
                        isPlaying: player.track?.isPlaying ?? false,
                        barCount: 5,
                        barWidth: 2.5,
                        maxHeight: 16
                    )
                    .opacity(player.track == nil ? 0 : 1)
                }
                .padding(.top, 2)
            }
        }
    }
}

/// Album art. One view for the big card and for the small island.
struct Artwork: View {
    @ObservedObject var player: NowPlayingModel
    var size: CGFloat
    var cornerRadius: CGFloat
    var borderOpacity: Double
    var showsShadow = false

    var body: some View {
        ZStack {
            if let image = player.artwork {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                LinearGradient(
                    colors: [Color(white: 0.22), Color(white: 0.08)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                Image(systemName: "music.note")
                    .font(.system(size: max(10, size * 0.27), weight: .medium))
                    .foregroundStyle(Color.white.opacity(size > 40 ? 0.45 : 0.6))
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(Color.white.opacity(borderOpacity), lineWidth: 0.5)
        }
        .shadow(
            color: .black.opacity(showsShadow ? 0.45 : 0),
            radius: showsShadow ? 10 : 0,
            y: showsShadow ? 4 : 0
        )
    }
}

/// Animated bars. They move only while a track plays.
struct LiveWaveform: View {
    var isPlaying: Bool
    var barCount: Int = 5
    var barWidth: CGFloat = 2.5
    var maxHeight: CGFloat = 16

    private let resting: [CGFloat] = [0.45, 0.7, 0.35, 0.6, 0.42]

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.14, paused: !isPlaying)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            HStack(alignment: .center, spacing: barWidth) {
                ForEach(0..<barCount, id: \.self) { index in
                    Capsule()
                        .fill(Color.white.opacity(isPlaying ? 0.9 : 0.35))
                        .frame(width: barWidth, height: height(index: index, time: time))
                }
            }
        }
        .frame(height: maxHeight)
    }

    private func height(index: Int, time: Double) -> CGFloat {
        guard isPlaying else {
            return max(3, maxHeight * resting[index % resting.count])
        }
        let phase = time * 2.4 + Double(index) * 1.35
        let wave = (sin(phase) + sin(phase * 1.7 + 0.8)) / 2
        return max(3, maxHeight * (0.28 + 0.62 * CGFloat(abs(wave))))
    }
}

struct ProgressLine: View {
    @ObservedObject var player: NowPlayingModel
    @State private var dragFraction: Double?

    var body: some View {
        GeometryReader { proxy in
            TimelineView(.periodic(from: .now, by: 0.1)) { context in
                let fraction = dragFraction ?? fraction(at: context.date)
                let width = max(0, proxy.size.width * fraction)

                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Theme.bar)
                    Capsule()
                        .fill(Color.white.opacity(dragFraction == nil ? 0.85 : 1))
                        .frame(width: width)
                    if player.track != nil {
                        Circle()
                            .fill(Color.white)
                            .frame(width: 6, height: 6)
                            .offset(x: max(0, width - 3))
                    }
                }
                .frame(height: 6)
                .frame(maxHeight: .infinity, alignment: .center)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        guard player.track != nil, proxy.size.width > 0 else { return }
                        dragFraction = min(max(value.location.x / proxy.size.width, 0), 1)
                    }
                    .onEnded { _ in
                        if let fraction = dragFraction {
                            player.seek(toFraction: fraction)
                        }
                        dragFraction = nil
                    }
            )
        }
        .frame(height: 12)
    }

    private func fraction(at date: Date) -> Double {
        guard let track = player.track, track.duration > 0 else { return 0 }
        return min(max(track.currentPosition(at: date) / track.duration, 0), 1)
    }
}

/// Compact row for the music page: elapsed time, scrub bar, duration.
struct TransportLine: View {
    @ObservedObject var player: NowPlayingModel

    var body: some View {
        HStack(spacing: 8) {
            TimelineView(.periodic(from: .now, by: 0.1)) { context in
                Text(clockText(player.track?.currentPosition(at: context.date) ?? 0))
                    .monospacedDigit()
                    .frame(width: 30, alignment: .leading)
            }

            // The bar keeps its own gesture; no outer timeline can reset it.
            ProgressLine(player: player)

            Text(clockText(player.track?.duration ?? 0))
                .monospacedDigit()
                .frame(width: 30, alignment: .trailing)
        }
        .font(.system(size: 9.5, weight: .medium))
        .foregroundStyle(Theme.tertiary)
        .frame(height: 12)
    }
}

struct TimeLabels: View {
    @ObservedObject var player: NowPlayingModel

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.1)) { context in
            HStack(spacing: 0) {
                Text(clockText(elapsed(at: context.date)))
                Spacer(minLength: 8)
                Text(clockText(player.track?.duration ?? 0))
            }
            .font(.system(size: 10, weight: .medium))
            .monospacedDigit()
            .foregroundStyle(Theme.tertiary)
        }
    }

    private func elapsed(at date: Date) -> Double {
        player.track?.currentPosition(at: date) ?? 0
    }
}

/// "m:ss" for the player labels.
private func clockText(_ value: Double) -> String {
    guard value.isFinite, value > 0 else { return "0:00" }
    let total = Int(value.rounded())
    return String(format: "%d:%02d", total / 60, total % 60)
}

struct Controls: View {
    @ObservedObject var player: NowPlayingModel

    private var isPlaying: Bool {
        player.track?.isPlaying ?? false
    }

    /// Spotify exposes its star as read-only.
    private var canFavorite: Bool {
        player.track?.source == "Musique"
    }

    var body: some View {
        HStack(spacing: 14) {
            Button {
                player.previous()
            } label: {
                Image(systemName: "backward.fill")
                    .font(.system(size: 13, weight: .bold))
                    .frame(width: 26, height: 26)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                player.playPause()
            } label: {
                ZStack {
                    Circle()
                        .fill(Color.white)
                        .frame(width: 36, height: 36)
                    Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Color.black)
                        .offset(x: isPlaying ? 0 : 1)
                }
            }
            .buttonStyle(.plain)

            Button {
                player.next()
            } label: {
                Image(systemName: "forward.fill")
                    .font(.system(size: 13, weight: .bold))
                    .frame(width: 26, height: 26)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if player.track != nil {
                Button {
                    player.toggleFavorite()
                } label: {
                    Image(systemName: player.track?.isFavorite == true ? "heart.fill" : "heart")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(
                            canFavorite && player.track?.isFavorite == true ? Theme.favorite : Theme.primary
                        )
                        .frame(width: 22, height: 26)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!canFavorite)
                .opacity(canFavorite ? 1 : 0.35)
                .help(canFavorite
                    ? (player.track?.isFavorite == true ? "Retirer des favoris" : "Ajouter aux favoris")
                    : "Favori disponible dans Musique")
            }
        }
        .foregroundStyle(Theme.primary)
        .opacity(player.track == nil ? 0.35 : 1)
        .disabled(player.track == nil)
    }
}
