import SwiftUI
import UIKit

enum PigTab: String, CaseIterable {
    case player = "Player"
    case folders = "Pastas"
    case eq = "EQ"
    case config = "Config"

    var icon: String {
        switch self {
        case .player: return "waveform.circle.fill"
        case .folders: return "folder.fill"
        case .eq: return "slider.vertical.3"
        case .config: return "gearshape.fill"
        }
    }
}

/// Root shell of PIGPLAYER featuring the original Carbon Black & Fire Orange
/// modern automotive console design with a 4-tab floating dock.
struct MainPlayerView: View {
    @EnvironmentObject var library: FolderLibraryManager
    @EnvironmentObject var audio: AudioEngineManager

    @State private var selectedTab: PigTab = .player
    @State private var isDraggingSlider = false
    @State private var dragTime: TimeInterval = 0
    @State private var swipeOffset: CGFloat = 0

    var body: some View {
        ZStack(alignment: .bottom) {
            // Deep Carbon Background
            LinearGradient(
                colors: [
                    Color(red: 0.055, green: 0.052, blue: 0.062),
                    PigTheme.bgCarbon,
                    Color(red: 0.020, green: 0.020, blue: 0.026)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            // Subtle Reactive Fire-Orange Ambient Glow behind Hero
            let pulse = Double((audio.leftLevel + audio.rightLevel) * 0.5)
            Circle()
                .fill(PigTheme.fireOrange.opacity(selectedTab == .player ? (0.09 + pulse * 0.10) : 0.05))
                .frame(width: 340, height: 340)
                .blur(radius: 95)
                .offset(y: -220)
                .allowsHitTesting(false)
                .animation(.linear(duration: 0.08), value: pulse)

            VStack(spacing: 0) {
                // Active Tab Screen
                Group {
                    switch selectedTab {
                    case .player:
                        playerConsoleContent
                    case .folders:
                        MusicLibraryView(onTrackSelected: {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                selectedTab = .player
                            }
                        })
                    case .eq:
                        EqualizerView()
                    case .config:
                        SettingsView()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                // Floating Glassmorphic Bottom Tab Bar
                bottomTabBar
                    .padding(.horizontal, 14)
                    .padding(.top, 8)
                    .padding(.bottom, 6)
            }
        }
    }

    // MARK: - Player Console Tab
    private var playerConsoleContent: some View {
        VStack(spacing: 12) {
            // Top Original Brand Bar + Quick EQ Pill
            topBrandHeader

            // Hero Artwork + Track Identity Card
            heroArtworkCard

            // Horizontal Sports-Car Stereo L/R VU Meter with Peak Hold
            VUMeterView(
                leftLevel: audio.leftLevel,
                rightLevel: audio.rightLevel,
                leftPeak: audio.leftPeak,
                rightPeak: audio.rightPeak,
                style: audio.vuMeterStyle
            )

            // Progress Scrubber + Ergonomic Automotive Transport Controls
            VStack(spacing: 10) {
                progressScrubber
                transportRow
            }
            .padding(.horizontal, 4)

            // Horizontal Gain / dB Deck + MUTE + 0 dB Reset
            ProFaderView(
                valueDB: $audio.faderDB,
                isMuted: audio.isMuted,
                onToggleMute: { audio.toggleMute() }
            )
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 4)
    }

    // MARK: - Top Brand Header
    private var topBrandHeader: some View {
        HStack {
            // Original Geometric Brand Lockup
            HStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(PigTheme.fireGradient)
                        .frame(width: 30, height: 30)
                        .shadow(color: PigTheme.fireOrange.opacity(0.45), radius: 8)

                    Image(systemName: "waveform")
                        .font(.system(size: 14, weight: .black))
                        .foregroundColor(.black)
                }

                HStack(spacing: 0) {
                    Text("PIG")
                        .font(.system(size: 20, weight: .black, design: .rounded))
                        .foregroundColor(.white)
                    Text("PLAYER")
                        .font(.system(size: 20, weight: .black, design: .rounded))
                        .foregroundStyle(PigTheme.fireGradient)
                }
                .tracking(0.8)
            }

            Spacer()

            // Quick EQ Status Chip
            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                selectedTab = .eq
            } label: {
                HStack(spacing: 5) {
                    Circle()
                        .fill(audio.eqEnabled ? PigTheme.amberGlow : PigTheme.textMuted)
                        .frame(width: 6, height: 6)
                    Text(audio.eqEnabled ? "EQ: \(audio.selectedPreset.rawValue.uppercased())" : "EQ: OFF")
                        .font(.system(size: 10, weight: .heavy, design: .rounded))
                        .foregroundColor(.white.opacity(0.88))
                        .lineLimit(1)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    Capsule()
                        .fill(PigTheme.bgElevated)
                        .overlay(
                            Capsule()
                                .stroke(audio.eqEnabled ? PigTheme.fireOrange.opacity(0.45) : PigTheme.borderSubtle, lineWidth: 1)
                        )
                )
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Hero Artwork & Track Card (with Swipe Gestures + Favorite ❤️)
    private var heroArtworkCard: some View {
        ZStack {
            // Subtle directional swipe hints while dragging left/right
            if abs(swipeOffset) > 18 {
                HStack {
                    if swipeOffset > 18 {
                        Image(systemName: "backward.end.fill")
                            .font(.system(size: 26, weight: .black))
                            .foregroundColor(PigTheme.amberGlow.opacity(min(1, Double(swipeOffset) / 70.0)))
                            .padding(.leading, 18)
                    }
                    Spacer()
                    if swipeOffset < -18 {
                        Image(systemName: "forward.end.fill")
                            .font(.system(size: 26, weight: .black))
                            .foregroundColor(PigTheme.amberGlow.opacity(min(1, Double(-swipeOffset) / 70.0)))
                            .padding(.trailing, 18)
                    }
                }
            }

            VStack(spacing: 12) {
                Spacer(minLength: 0)

                // Large Centered Album Artwork / Original Acoustic Disc Emblem
                artworkEmblem
                    .offset(x: swipeOffset * 0.45)

                // Folder Chip + Track Title + Artist
                VStack(spacing: 5) {
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        selectedTab = .folders
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "folder.fill")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(PigTheme.amberGlow)
                            Text((audio.currentTrack?.folderName ?? "TOQUE EM PASTAS PARA ESCOLHER").uppercased())
                                .font(.system(size: 10.5, weight: .heavy, design: .rounded))
                                .tracking(0.8)
                                .foregroundColor(PigTheme.amberGlow)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(
                            Capsule()
                                .fill(PigTheme.fireOrange.opacity(0.14))
                                .overlay(
                                    Capsule().stroke(PigTheme.fireOrange.opacity(0.32), lineWidth: 1)
                                )
                        )
                    }
                    .buttonStyle(.plain)

                    MarqueeText(
                        text: (audio.currentTrack?.title ?? "PIGPLAYER PRONTO").uppercased(),
                        font: .system(size: 21, weight: .black, design: .rounded),
                        color: .white
                    )
                    .frame(height: 26)

                    Text(audio.currentTrack?.displaySubtitle ?? "Deslize a capa para trocar • Pastas no rodapé")
                        .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                        .foregroundColor(PigTheme.textSecondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)

            // Top-Right Favorite Heart Button
            if let track = audio.currentTrack {
                let fav = library.isFavorite(track)
                VStack {
                    HStack {
                        Spacer()
                        Button {
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            withAnimation(.spring(response: 0.25, dampingFraction: 0.6)) {
                                library.toggleFavorite(track)
                            }
                        } label: {
                            Image(systemName: fav ? "heart.fill" : "heart")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundColor(fav ? PigTheme.fireOrange : PigTheme.textMuted)
                                .frame(width: 38, height: 38)
                                .background(
                                    Circle()
                                        .fill(Color.black.opacity(0.35))
                                        .overlay(
                                            Circle().stroke(fav ? PigTheme.fireOrange.opacity(0.55) : PigTheme.borderSubtle, lineWidth: 1)
                                        )
                                )
                                .shadow(color: fav ? PigTheme.fireOrange.opacity(0.45) : .clear, radius: 8)
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer()
                }
                .padding(12)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 24)
                .fill(PigTheme.carbonCardGradient)
                .overlay(
                    RoundedRectangle(cornerRadius: 24)
                        .stroke(PigTheme.borderSubtle, lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.55), radius: 16, y: 8)
        )
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 20)
                .onChanged { value in
                    if abs(value.translation.width) > abs(value.translation.height) {
                        swipeOffset = max(-95, min(95, value.translation.width))
                    }
                }
                .onEnded { value in
                    let dx = value.translation.width
                    if dx < -55 {
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        audio.nextTrack()
                    } else if dx > 55 {
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        audio.previousTrack()
                    }
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.72)) {
                        swipeOffset = 0
                    }
                }
        )
    }

    @ViewBuilder
    private var artworkEmblem: some View {
        let energy = CGFloat((audio.leftLevel + audio.rightLevel) * 0.5)

        if let data = audio.currentTrack?.artworkData, let uiImage = UIImage(data: data) {
            Image(uiImage: uiImage)
                .resizable()
                .aspectRatio(1, contentMode: .fill)
                .frame(width: 158, height: 158)
                .clipShape(RoundedRectangle(cornerRadius: 26))
                .overlay(
                    RoundedRectangle(cornerRadius: 26)
                        .stroke(PigTheme.fireGradient, lineWidth: 2)
                )
                .shadow(color: PigTheme.fireOrange.opacity(0.30 + Double(energy) * 0.25), radius: 18, y: 6)
        } else {
            ZStack {
                // Outer Carbon Acoustic Ring
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                Color(red: 0.16, green: 0.15, blue: 0.18),
                                Color(red: 0.06, green: 0.06, blue: 0.08)
                            ],
                            center: .center,
                            startRadius: 12,
                            endRadius: 82
                        )
                    )
                    .frame(width: 154, height: 154)
                    .overlay(
                        Circle()
                            .stroke(PigTheme.fireGradient, lineWidth: 3.5)
                    )
                    .shadow(color: PigTheme.fireOrange.opacity(0.28 + Double(energy) * 0.35), radius: 20)

                // Inner Metallic Ring
                Circle()
                    .stroke(Color.white.opacity(0.10), lineWidth: 1.5)
                    .frame(width: 118, height: 118)

                // Live Reactive 5-Bar Equalizer Center Emblem
                HStack(spacing: 7) {
                    ForEach(0..<5, id: \.self) { idx in
                        let base: [CGFloat] = [24, 42, 56, 38, 22]
                        let boost: CGFloat = audio.isPlaying ? energy * (idx == 2 ? 28 : 20) : 0
                        Capsule()
                            .fill(PigTheme.fireVerticalGradient)
                            .frame(width: 9, height: min(74, base[idx] + boost))
                            .animation(.easeOut(duration: 0.09), value: boost)
                    }
                }
            }
        }
    }

    // MARK: - Progress Scrubber
    private var progressScrubber: some View {
        VStack(spacing: 6) {
            GeometryReader { geo in
                let safeDuration = max(audio.duration, 1)
                let displayed = isDraggingSlider ? dragTime : audio.currentTime
                let fraction = CGFloat(max(0, min(1, displayed / safeDuration)))
                let thumbX = fraction * geo.size.width

                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.14))
                        .frame(height: 5)

                    Capsule()
                        .fill(PigTheme.fireGradient)
                        .frame(width: max(5, thumbX), height: 5)
                        .shadow(color: PigTheme.fireOrange.opacity(0.45), radius: 5)

                    Circle()
                        .fill(Color.white)
                        .frame(width: 15, height: 15)
                        .overlay(
                            Circle().stroke(PigTheme.fireOrange, lineWidth: 2.5)
                        )
                        .shadow(color: PigTheme.fireOrange.opacity(0.7), radius: 5)
                        .position(x: max(7.5, min(geo.size.width - 7.5, thumbX)), y: geo.size.height / 2)
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            guard audio.duration > 0 else { return }
                            isDraggingSlider = true
                            let pct = max(0, min(1, value.location.x / max(1, geo.size.width)))
                            dragTime = Double(pct) * audio.duration
                        }
                        .onEnded { _ in
                            if isDraggingSlider {
                                audio.seek(to: dragTime)
                                isDraggingSlider = false
                            }
                        }
                )
            }
            .frame(height: 20)

            HStack {
                Text(TimeFormatterHelper.format(isDraggingSlider ? dragTime : audio.currentTime))
                    .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                    .foregroundColor(PigTheme.amberGlow)
                Spacer()
                Text(TimeFormatterHelper.format(audio.duration))
                    .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                    .foregroundColor(PigTheme.textMuted)
            }
        }
    }

    // MARK: - Ergonomic Automotive Transport Bar
    private var transportRow: some View {
        HStack(spacing: 0) {
            // Shuffle
            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                audio.toggleShuffle()
            } label: {
                Image(systemName: "shuffle")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(audio.isShuffle ? PigTheme.amberGlow : PigTheme.textMuted)
                    .frame(width: 44, height: 48)
            }
            .buttonStyle(.plain)

            Spacer()

            // Previous
            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                audio.previousTrack()
            } label: {
                Image(systemName: "backward.end.fill")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(.white)
                    .frame(width: 56, height: 56)
                    .background(
                        Circle()
                            .fill(PigTheme.bgElevated)
                            .overlay(Circle().stroke(PigTheme.borderSubtle, lineWidth: 1))
                    )
            }
            .buttonStyle(.plain)

            Spacer()

            // Hero Fire-Orange Play / Pause Button
            Button {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                audio.togglePlayPause()
            } label: {
                ZStack {
                    Circle()
                        .fill(PigTheme.fireGradient)
                        .frame(width: 68, height: 68)
                        .shadow(color: PigTheme.fireOrange.opacity(0.55), radius: 14, y: 4)

                    Image(systemName: audio.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 28, weight: .black))
                        .foregroundColor(.black)
                        .offset(x: audio.isPlaying ? 0 : 2)
                }
            }
            .buttonStyle(.plain)

            Spacer()

            // Next
            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                audio.nextTrack()
            } label: {
                Image(systemName: "forward.end.fill")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(.white)
                    .frame(width: 56, height: 56)
                    .background(
                        Circle()
                            .fill(PigTheme.bgElevated)
                            .overlay(Circle().stroke(PigTheme.borderSubtle, lineWidth: 1))
                    )
            }
            .buttonStyle(.plain)

            Spacer()

            // Repeat
            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                audio.cycleRepeatMode()
            } label: {
                Image(systemName: audio.repeatMode.systemImage)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(audio.repeatMode == .off ? PigTheme.textMuted : PigTheme.amberGlow)
                    .frame(width: 44, height: 48)
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Floating 4-Tab Bar
    private var bottomTabBar: some View {
        HStack(spacing: 4) {
            ForEach(PigTab.allCases, id: \.self) { tab in
                let isActive = selectedTab == tab
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    selectedTab = tab
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: tab.icon)
                            .font(.system(size: 17, weight: .bold))
                        Text(tab.rawValue.uppercased())
                            .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                            .tracking(0.6)
                    }
                    .foregroundColor(isActive ? .black : PigTheme.textSecondary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .background(
                        RoundedRectangle(cornerRadius: 14)
                            .fill(isActive ? AnyShapeStyle(PigTheme.fireGradient) : AnyShapeStyle(Color.clear))
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(5)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(Color(red: 0.08, green: 0.08, blue: 0.10).opacity(0.96))
                .overlay(
                    RoundedRectangle(cornerRadius: 20)
                        .stroke(PigTheme.borderSubtle, lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.65), radius: 14, y: 6)
        )
    }
}
