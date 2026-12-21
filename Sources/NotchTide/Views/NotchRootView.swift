import SwiftUI

struct NotchRootView: View {
    @ObservedObject var state: PanelState
    @ObservedObject var player: NowPlayingModel
    @ObservedObject var system: SystemModel
    @ObservedObject var volume: VolumeMonitor
    @ObservedObject var power: PowerAlert
    @ObservedObject var notifications: NotificationMonitor
    @ObservedObject var lyrics: LyricsService
    @ObservedObject var timer: TimerModel
    @ObservedObject var shelf: ShelfModel

    private var isLive: Bool {
        player.track != nil || volume.isVisible || power.isVisible
            || notifications.current != nil || timer.alertVisible
    }

    private var compactSize: CGSize {
        IslandMetrics.compactSize(
            hasNotch: state.hasNotch,
            notchWidth: state.notchWidth,
            notchHeight: state.notchHeight,
            isLive: isLive,
            hasNotification: notifications.current != nil,
            scale: state.islandScale
        )
    }

    private var width: CGFloat {
        state.isExpanded ? Theme.panelWidth : compactSize.width
    }

    private var height: CGFloat {
        state.isExpanded ? Theme.panelHeight : compactSize.height
    }

    private var cornerRadius: CGFloat {
        // A floating pill on an external screen: fully rounded.
        if !state.hasNotch {
            return state.isExpanded ? 24 : height / 2
        }
        return IslandMetrics.cornerRadius(
            isExpanded: state.isExpanded,
            isLive: isLive,
            hasNotification: notifications.current != nil
        )
    }

    /// Charging green, or orange when the battery is low.
    private var alertTint: Color {
        power.kind == .low ? Theme.warning : Theme.charging
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                island
                content
            }
            .frame(width: width, height: height, alignment: .top)

            Spacer(minLength: 0)
        }
        .padding(.top, state.hasNotch ? 0 : Theme.pillTopGap)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(.spring(response: 0.34, dampingFraction: 0.82), value: width)
        .animation(.spring(response: 0.34, dampingFraction: 0.82), value: height)
        .animation(.spring(response: 0.34, dampingFraction: 0.82), value: cornerRadius)
        .animation(.easeOut(duration: 0.16), value: state.isExpanded)
        .animation(.easeOut(duration: 0.18), value: state.mode)
        .animation(.easeOut(duration: 0.18), value: volume.isVisible)
        .animation(.easeOut(duration: 0.22), value: power.isVisible)
    }

    /// Black island, plus a soft wash of the album colours while music plays.
    private var island: some View {
        ZStack {
            IslandShape(cornerRadius: cornerRadius, roundsTop: !state.hasNotch)
                .fill(
                    LinearGradient(
                        colors: [Color(white: 0.075), .black],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )

            // A slow wash of the cover colours on the left only: the rest stays
            // black, so the panel still reads as one island around the notch.
            if state.isExpanded, state.mode != .calendar, let image = player.artwork {
                ArtworkBackdrop(image: image, cornerRadius: cornerRadius, roundsTop: !state.hasNotch)
            }

            // Charging alert: a soft green light in the island, never on the open panel.
            if power.isVisible, !state.isExpanded {
                LinearGradient(
                    colors: [alertTint.opacity(0.30), alertTint.opacity(0)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .mask(IslandShape(cornerRadius: cornerRadius, roundsTop: !state.hasNotch))
            }

            IslandShape(cornerRadius: cornerRadius, roundsTop: !state.hasNotch)
                .stroke(
                    LinearGradient(
                        colors: [.white.opacity(0.16), .white.opacity(0.04)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.5
                )
        }
        .shadow(color: .black.opacity(0.45), radius: 8, y: 3)
    }

    @ViewBuilder
    private var content: some View {
        if state.isExpanded {
            ExpandedPanel(
                player: player,
                system: system,
                state: state,
                lyrics: lyrics,
                volume: volume,
                notifications: notifications,
                timer: timer,
                shelf: shelf,
                topInset: state.menuBarHeight
            )
            .transition(.opacity)
        } else {
            CompactActivity(
                player: player,
                volume: volume,
                power: power,
                notifications: notifications,
                timer: timer,
                state: state
            )
            .transition(.opacity)
        }
    }
}

/// Compact island. With a notch: artwork, HUD or waveform sit on the wings.
/// Without a notch: the island itself is the notch, so the content goes inside it.
private struct CompactActivity: View {
    @ObservedObject var player: NowPlayingModel
    @ObservedObject var volume: VolumeMonitor
    @ObservedObject var power: PowerAlert
    @ObservedObject var notifications: NotificationMonitor
    @ObservedObject var timer: TimerModel
    @ObservedObject var state: PanelState

    private var isPlaying: Bool { player.track?.isPlaying ?? false }
    private var isLive: Bool { player.track != nil }

    private var artSize: CGFloat {
        min(26, max(18, state.notchHeight - 8))
    }

    private var wing: CGFloat {
        Theme.wingWidth * state.islandScale
    }

    var body: some View {
        // A notification waits: the charge and volume alerts are shorter and
        // carry safety or immediate feedback.
        if power.isVisible {
            PowerAlertView(power: power, state: state)
        } else if volume.isVisible {
            hud
        } else if let notification = notifications.current {
            NotificationAlert(item: notification, state: state)
        } else if timer.alertVisible {
            TimerDoneView(state: state)
        } else if state.hasNotch {
            notched
        } else {
            notchless
        }
    }

    /// Alcove-style volume HUD. On a notched Mac the notch splits it in two.
    private var hud: some View {
        Group {
            if state.hasNotch {
                HStack(spacing: 0) {
                    Image(systemName: volume.symbol)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.primary)
                        .frame(width: wing)

                    Spacer(minLength: 0)
                        .frame(width: state.notchWidth)

                    VolumeBar(level: volume.effectiveLevel)
                        .frame(width: max(24, wing - 16))
                        .frame(width: wing)
                }
                .frame(height: state.notchHeight)
            } else {
                HStack(spacing: 10) {
                    Image(systemName: volume.symbol)
                        .font(.system(size: 12, weight: .semibold))

                    VolumeBar(level: volume.effectiveLevel)

                    Text("\(Int((volume.effectiveLevel * 100).rounded())) %")
                        .font(.system(size: 10, weight: .semibold))
                        .monospacedDigit()
                        .frame(width: 30, alignment: .trailing)
                }
                .foregroundStyle(Theme.primary)
                .padding(.horizontal, 13)
                .frame(
                    width: Theme.notchlessLiveWidth * state.islandScale,
                    height: Theme.notchlessLiveHeight * state.islandScale
                )
            }
        }
    }

    private var notched: some View {
        HStack(spacing: 0) {
            if isLive {
                Artwork(
                    player: player,
                    size: artSize,
                    cornerRadius: artSize * 0.28,
                    borderOpacity: 0.14
                )
                .frame(width: wing)
            }

            Spacer(minLength: 0)
                .frame(width: state.notchWidth)

            if isLive {
                LiveWaveform(
                    isPlaying: isPlaying,
                    barCount: 4,
                    barWidth: 2.5,
                    maxHeight: 14
                )
                .frame(width: wing)
            }
        }
        .frame(height: state.notchHeight)
    }

    private var notchless: some View {
        Group {
            if isLive {
                HStack(spacing: 10) {
                    Artwork(player: player, size: 20, cornerRadius: 6, borderOpacity: 0.14)
                    Spacer(minLength: 0)
                    LiveWaveform(
                        isPlaying: isPlaying,
                        barCount: 4,
                        barWidth: 2.5,
                        maxHeight: 13
                    )
                }
                .padding(.horizontal, 12)
                .frame(
                    width: Theme.notchlessLiveWidth * state.islandScale,
                    height: Theme.notchlessLiveHeight * state.islandScale
                )
            } else {
                LiveWaveform(isPlaying: false, barCount: 3, barWidth: 2.5, maxHeight: 10)
                    .opacity(0.4)
                    .frame(
                        width: Theme.notchlessIdleWidth * state.islandScale,
                        height: Theme.notchlessIdleHeight * state.islandScale
                    )
            }
        }
    }
}

/// Alcove-style charging alert: green bolt, battery gauge and the level.
/// On a notched Mac the notch splits it: bolt on the left wing, level on the right.
struct PowerAlertView: View {
    @ObservedObject var power: PowerAlert
    @ObservedObject var state: PanelState

    private var tint: Color {
        power.kind == .low ? Theme.warning : Theme.charging
    }

    private var symbol: String {
        switch power.kind {
        case .low: return "battery.25percent"
        case .full: return "battery.100percent"
        default: return "bolt.fill"
        }
    }

    private var wing: CGFloat {
        Theme.wingWidth * state.islandScale
    }

    var body: some View {
        if state.hasNotch {
            HStack(spacing: 0) {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(tint)
                    .frame(width: wing)

                Spacer(minLength: 0)
                    .frame(width: state.notchWidth)

                // Small enough that "100 %" still clears the notch: 57 pt in a 68 pt wing.
                HStack(spacing: 4) {
                    BatteryGauge(level: power.level, width: 22, height: 12, tint: tint)
                    Text("\(power.level) %")
                        .font(.system(size: 9.5, weight: .semibold))
                        .monospacedDigit()
                        .lineLimit(1)
                        .fixedSize()
                        .foregroundStyle(Theme.primary)
                }
                .frame(width: wing)
            }
            .frame(height: state.notchHeight)
        } else {
            HStack(spacing: 9) {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(tint)

                BatteryGauge(level: power.level, width: 32, height: 14, tint: tint)

                Text("\(power.level) %")
                    .font(.system(size: 11, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.primary)
            }
            .padding(.horizontal, 14)
            .frame(width: Theme.notchlessLiveWidth, height: Theme.notchlessLiveHeight)
        }
    }
}

/// Short alert when the countdown ends: clock on one wing, "Terminé" on the other.
struct TimerDoneView: View {
    @ObservedObject var state: PanelState

    private var wing: CGFloat {
        Theme.wingWidth * state.islandScale
    }

    var body: some View {
        if state.hasNotch {
            HStack(spacing: 0) {
                Image(systemName: "timer")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Theme.charging)
                    .frame(width: wing)

                Spacer(minLength: 0)
                    .frame(width: state.notchWidth)

                Text("Terminé")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(Theme.primary)
                    .lineLimit(1)
                    .fixedSize()
                    .frame(width: wing)
            }
            .frame(height: state.notchHeight)
        } else {
            HStack(spacing: 8) {
                Image(systemName: "timer")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Theme.charging)

                Text("Minuteur terminé")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.primary)
            }
            .padding(.horizontal, 14)
            .frame(
                width: Theme.notchlessLiveWidth * state.islandScale,
                height: Theme.notchlessLiveHeight * state.islandScale
            )
        }
    }
}

struct BatteryGauge: View {
    var level: Int
    var width: CGFloat = 32
    var height: CGFloat = 14
    var tint: Color = Theme.charging

    private var fraction: CGFloat {
        min(max(CGFloat(level) / 100, 0), 1)
    }

    var body: some View {
        HStack(spacing: 1.5) {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: height * 0.28, style: .continuous)
                    .stroke(Color.white.opacity(0.32), lineWidth: 1.2)
                    .frame(width: width, height: height)

                RoundedRectangle(cornerRadius: height * 0.18, style: .continuous)
                    .fill(tint)
                    .frame(width: max(2, (width - 4) * fraction), height: height - 4)
                    .padding(.leading, 2)
            }
            .frame(width: width, height: height)

            RoundedRectangle(cornerRadius: 1)
                .fill(Color.white.opacity(0.32))
                .frame(width: 2, height: height * 0.38)
        }
    }
}

struct VolumeBar: View {
    var level: Double

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(0.2))

                Capsule()
                    .fill(Color.white.opacity(0.92))
                    .frame(width: max(2, proxy.size.width * min(max(level, 0), 1)))
            }
        }
        .frame(height: 4)
    }
}

/// Open panel, with Alcove-style pages: swipe or click the dots to change page.
private struct ExpandedPanel: View {
    @ObservedObject var player: NowPlayingModel
    @ObservedObject var system: SystemModel
    @ObservedObject var state: PanelState
    @ObservedObject var lyrics: LyricsService
    @ObservedObject var volume: VolumeMonitor
    @ObservedObject var notifications: NotificationMonitor
    @ObservedObject var timer: TimerModel
    @ObservedObject var shelf: ShelfModel
    var topInset: CGFloat

    var body: some View {
        // A notification must not vanish because the panel happens to be open:
        // it drops in as a banner over the bottom of the panel.
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                Group {
                    switch state.mode {
                    case .duo:
                        DuoPage(player: player, system: system)
                    case .music:
                        MusicPage(player: player, lyrics: lyrics, volume: volume)
                    case .calendar:
                        CalendarPage(system: system)
                    case .timer:
                        TimerPage(timer: timer)
                    case .shelf:
                        ShelfPage(shelf: shelf)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

                ZStack {
                    PageDots(mode: $state.mode, pages: state.enabledModes)

                    HStack {
                        Spacer(minLength: 0)
                        SettingsButton()
                    }
                }
                .padding(.top, 4)
            }
            .padding(.horizontal, 26)
            .padding(.top, topInset + 8)
            .padding(.bottom, 8)

            if let item = notifications.current {
                PanelNotification(item: item)
                    .id(item.id)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.2), value: notifications.current)
    }
}

/// Alcove-style banner for an open panel: bell, title and body, at the bottom
/// so the page keeps its controls.
private struct PanelNotification: View {
    var item: IslandNotification

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: "bell.badge.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.primary)
                .frame(width: 15)

            VStack(alignment: .leading, spacing: 0) {
                Text(item.title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.primary)
                    .lineLimit(1)

                if !item.body.isEmpty {
                    Text(item.body)
                        .font(.system(size: 9.5))
                        .foregroundStyle(Theme.secondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .frame(width: 430, height: 32)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Color.black.opacity(0.94))
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.16), lineWidth: 0.5)
                )
                .shadow(color: .black.opacity(0.55), radius: 8, y: 3)
        )
    }
}

struct DuoPage: View {
    @ObservedObject var player: NowPlayingModel
    @ObservedObject var system: SystemModel

    var body: some View {
        HStack(alignment: .center, spacing: 22) {
            PlayerCard(player: player)
                .frame(maxWidth: .infinity, alignment: .leading)

            Rectangle()
                .fill(Theme.bar)
                .frame(width: 1, height: 96)

            InfoColumn(system: system)
                .frame(width: 188, alignment: .leading)
        }
    }
}

/// Canapé-like page: big glowing artwork, big title, round controls.
struct MusicPage: View {
    @ObservedObject var player: NowPlayingModel
    @ObservedObject var lyrics: LyricsService
    @ObservedObject var volume: VolumeMonitor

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
        HStack(alignment: .center, spacing: 24) {
            GlowArtwork(player: player, size: 132)

            VStack(alignment: .leading, spacing: 2) {
                Text(player.track?.title ?? "Aucune lecture")
                    .font(.system(size: 22, weight: .bold))
                    .tracking(-0.5)
                    .foregroundStyle(Theme.primary)
                    .lineLimit(2)

                Text(subtitle)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.secondary)
                    .lineLimit(1)

                if !lyrics.lines.isEmpty {
                    LyricsLines(player: player, lyrics: lyrics)
                    LyricsOffsetRow(lyrics: lyrics)
                } else if player.track != nil {
                    Text(lyrics.availability == .searching ? "Recherche des paroles…" : "Paroles indisponibles")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.tertiary)
                        .lineLimit(1)
                } else if let albumLine {
                    Text(albumLine)
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.tertiary)
                        .lineLimit(1)
                }

                Spacer(minLength: 6)

                TransportLine(player: player)

                HStack(spacing: 14) {
                    Controls(player: player)

                    Spacer(minLength: 0)

                    OutputPicker(volume: volume)

                    LiveWaveform(
                        isPlaying: player.track?.isPlaying ?? false,
                        barCount: 9,
                        barWidth: 2.5,
                        maxHeight: 18
                    )
                    .opacity(player.track == nil ? 0 : 1)
                }
                .padding(.top, 4)
            }
        }
    }
}

/// Album art with a blurred copy behind it: the colour glow of Canapé.
private struct GlowArtwork: View {
    @ObservedObject var player: NowPlayingModel
    var size: CGFloat

    private var isPlaying: Bool { player.track?.isPlaying ?? false }

    /// Canapé-style breathing: the cover moves a little while the music plays.
    var body: some View {
        TimelineView(.animation(minimumInterval: 0.1, paused: !isPlaying)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            let scale = isPlaying ? 1 + 0.012 * (0.5 + 0.5 * sin(time * 0.8)) : 1

            artwork.scaleEffect(scale)
        }
    }

    private var artwork: some View {
        ZStack {
            if let image = player.artwork {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size, height: size)
                    .blur(radius: 22)
                    .opacity(0.55)
                    .scaleEffect(1.02)
            }

            Artwork(
                player: player,
                size: size,
                cornerRadius: size * 0.2,
                borderOpacity: 0.12,
                showsShadow: true
            )
        }
        .frame(width: size, height: size)
    }
}

/// Gear at the right end of the dots row: the settings window is always one
/// click away, even when the menu bar item is hidden by the notch.
private struct SettingsButton: View {
    var body: some View {
        Button {
            SettingsWindow.show()
        } label: {
            Image(systemName: "gearshape")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Theme.tertiary)
                .frame(width: 18, height: 18)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Réglages…")
    }
}

private struct PageDots: View {
    @Binding var mode: PanelState.Mode
    var pages: [PanelState.Mode]

    var body: some View {
        HStack(spacing: 6) {
            ForEach(pages) { page in
                Button {
                    withAnimation(.easeOut(duration: 0.16)) {
                        mode = page
                    }
                } label: {
                    Circle()
                        .fill(Color.white.opacity(page == mode ? 0.85 : 0.22))
                        .frame(width: 5, height: 5)
                        .padding(4)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(page.title)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

/// Alcove-style instant notification. The island grows down for 5 s, so title
/// and body sit under the notch instead of on the narrow wings.
struct NotificationAlert: View {
    var item: IslandNotification
    @ObservedObject var state: PanelState

    var body: some View {
        if state.hasNotch {
            VStack(spacing: 0) {
                Color.clear
                    .frame(height: state.notchHeight)
                row
                    .padding(.horizontal, 18)
                    .frame(maxHeight: .infinity)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            row
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var row: some View {
        HStack(spacing: 10) {
            Image(systemName: "bell.badge.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.primary)
                .frame(width: 16)

            VStack(alignment: .leading, spacing: 1) {
                Text(item.title)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(Theme.primary)
                    .lineLimit(1)

                if !item.body.isEmpty {
                    Text(item.body)
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.secondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 0)
        }
    }
}

/// Current lyric line and the next one, timed with the playhead.
private struct LyricsLines: View {
    @ObservedObject var player: NowPlayingModel
    @ObservedObject var lyrics: LyricsService

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.1)) { context in
            let position = player.track?.currentPosition(at: context.date) ?? 0
            let index = lyrics.index(at: position)

            VStack(alignment: .leading, spacing: 1) {
                Text(lyrics.text(at: index) ?? "♪")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Theme.primary.opacity(0.92))
                    .lineLimit(1)
                    .contentTransition(.opacity)

                Text(lyrics.text(at: index + 1) ?? " ")
                    .font(.system(size: 10.5))
                    .foregroundStyle(Theme.tertiary)
                    .lineLimit(1)
                    .contentTransition(.opacity)
            }
            .frame(height: 30, alignment: .topLeading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .animation(.easeOut(duration: 0.2), value: index)
        }
    }
}

/// Small shift buttons for late or early lyric files. The step is 0.25 s.
private struct LyricsOffsetRow: View {
    @ObservedObject var lyrics: LyricsService

    private var label: String {
        lyrics.offset == 0 ? "0 s" : String(format: "%+.2f s", lyrics.offset)
    }

    var body: some View {
        HStack(spacing: 6) {
            Text("Paroles")
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(Theme.tertiary)

            Button {
                lyrics.shift(by: -0.25)
            } label: {
                Image(systemName: "minus")
                    .font(.system(size: 8, weight: .bold))
                    .frame(width: 15, height: 15)
                    .background(Circle().fill(Color.white.opacity(0.09)))
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)

            Text(label)
                .font(.system(size: 9, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(Theme.secondary)
                .frame(width: 44)

            Button {
                lyrics.shift(by: 0.25)
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 8, weight: .bold))
                    .frame(width: 15, height: 15)
                    .background(Circle().fill(Color.white.opacity(0.09)))
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)

            if lyrics.offset != 0 {
                Button("0") {
                    lyrics.resetOffset()
                }
                .buttonStyle(.plain)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(Theme.tertiary)
            }
        }
        .foregroundStyle(Theme.secondary)
        .padding(.top, 1)
        .help("Décalage des paroles : positif = paroles plus tard")
    }
}

/// Canapé-style output switch: AirPods, screen, interface, without leaving
/// the panel.
private struct OutputPicker: View {
    @ObservedObject var volume: VolumeMonitor

    var body: some View {
        Menu {
            if volume.outputs.isEmpty {
                Text("Aucune sortie")
            } else {
                ForEach(volume.outputs) { output in
                    Button {
                        volume.selectOutput(output.id)
                    } label: {
                        if output.id == volume.currentOutput {
                            Label(output.name, systemImage: "checkmark")
                        } else {
                            Text(output.name)
                        }
                    }
                }
            }
        } label: {
            Image(systemName: "airplayaudio")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.secondary)
                .frame(width: 22, height: 22)
                .contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .onAppear { volume.refreshOutputs() }
        .help("Sortie audio")
    }
}
