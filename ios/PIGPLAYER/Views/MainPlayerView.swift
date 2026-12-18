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
    @State private var showQueueSheet = false
    @State private var showAddToPlaylistSheet = false

    var body: some View {
        let _ = audio.colorTheme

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

            // Subtle Fire-Orange Ambient Glow behind Hero (static GPU layer — zero per-frame blur lag)
            Circle()
                .fill(PigTheme.fireOrange.opacity(selectedTab == .player ? 0.13 : 0.05))
                .frame(width: 340, height: 340)
                .blur(radius: 95)
                .offset(y: -220)
                .allowsHitTesting(false)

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

                // Optional Mini-Player (activated in Settings to keep UI clean by default)
                if audio.showMiniPlayer && selectedTab != .player, let current = audio.currentTrack {
                    miniPlayerBar(track: current)
                        .padding(.horizontal, 14)
                        .padding(.top, 6)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                // Floating Glassmorphic Bottom Tab Bar
                bottomTabBar
                    .padding(.horizontal, 14)
                    .padding(.top, 8)
                    .padding(.bottom, 6)
            }

            // Transient Toast when adding a track to "Tocar a Seguir"
            if let toast = audio.queueToastMessage {
                VStack {
                    Text(toast)
                        .font(.system(size: 12.5, weight: .heavy, design: .rounded))
                        .foregroundColor(.black)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .background(Capsule().fill(PigTheme.fireGradient))
                        .shadow(color: .black.opacity(0.6), radius: 10, y: 4)
                        .padding(.top, 10)
                    Spacer()
                }
                .transition(.move(edge: .top).combined(with: .opacity))
                .allowsHitTesting(false)
            }
        }
        .sheet(isPresented: $showQueueSheet) {
            QueueView()
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showAddToPlaylistSheet) {
            if let track = audio.currentTrack {
                AddToPlaylistSheet(track: track)
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
            }
        }
    }

    private func miniPlayerBar(track: Track) -> some View {
        HStack(spacing: 10) {
            Button {
                withAnimation(.easeInOut(duration: 0.18)) {
                    selectedTab = .player
                }
            } label: {
                HStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 8)
                            .fill(PigTheme.fireOrange.opacity(0.2))
                            .frame(width: 36, height: 36)
                        Image(systemName: audio.isPlaying ? "waveform" : "music.note")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(PigTheme.amberGlow)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(track.title)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        Text(track.folderName)
                            .font(.system(size: 11))
                            .foregroundColor(PigTheme.textSecondary)
                            .lineLimit(1)
                    }
                    Spacer()
                }
            }
            .buttonStyle(.plain)

            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                audio.togglePlayPause()
            } label: {
                Image(systemName: audio.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(PigTheme.amberGlow)
                    .frame(width: 34, height: 34)
            }
            .buttonStyle(.plain)

            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                audio.nextTrack()
            } label: {
                Image(systemName: "forward.end.fill")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(.white)
                    .frame(width: 32, height: 34)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 15)
                .fill(PigTheme.bgElevated.opacity(0.97))
                .overlay(
                    RoundedRectangle(cornerRadius: 15)
                        .stroke(PigTheme.fireOrange.opacity(0.35), lineWidth: 1)
                )
        )
    }

    // MARK: - Player Console Tab
    private var playerConsoleContent: some View {
        VStack(spacing: 12) {
            // Top Original Brand Bar + Quick EQ Pill
            topBrandHeader

            // Hero Artwork + Track Identity Card
            heroArtworkCard

            // Horizontal Sports-Car Stereo L/R VU Meter (isolated AudioMeterStore observer + GPU Canvas)
            LiveVUMeterContainer(
                meterStore: audio.meterStore,
                style: audio.vuMeterStyle,
                customLow: audio.vuCustomLowColor,
                customMid: audio.vuCustomMidColor,
                customHigh: audio.vuCustomHighColor
            )

            // Progress Scrubber + Ergonomic Automotive Transport Controls
            VStack(spacing: 10) {
                progressScrubber
                transportRow
            }
            .padding(.horizontal, 4)

            // Clean Pro Volume Deck (0% - 100%, max 0 dB) + Instant MUTE
            ProFaderView(
                volumePercent: $audio.volumePercent,
                volumeDB: audio.currentVolumeDB,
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

            HStack(spacing: 6) {
                // Discreet Sleep Timer badge when active
                if audio.sleepTimerRemaining > 0 {
                    Button {
                        selectedTab = .config
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "moon.zzz.fill")
                                .font(.system(size: 9.5, weight: .bold))
                            Text(TimeFormatterHelper.format(audio.sleepTimerRemaining))
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                        }
                        .foregroundColor(PigTheme.amberGlow)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(
                            Capsule()
                                .fill(PigTheme.bgElevated)
                                .overlay(Capsule().stroke(PigTheme.fireOrange.opacity(0.45), lineWidth: 1))
                        )
                    }
                    .buttonStyle(.plain)
                }

                // Quick Queue ("A Seguir") button
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    showQueueSheet = true
                } label: {
                    Image(systemName: "list.bullet")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white.opacity(0.85))
                        .frame(width: 30, height: 28)
                        .background(
                            Capsule()
                                .fill(PigTheme.bgElevated)
                                .overlay(Capsule().stroke(PigTheme.borderSubtle, lineWidth: 1))
                        )
                }
                .buttonStyle(.plain)

                // Quick EQ Status Chip
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    selectedTab = .eq
                } label: {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(audio.eqEnabled || audio.loudnessEnabled ? PigTheme.amberGlow : PigTheme.textMuted)
                            .frame(width: 6, height: 6)
                        Text(audio.eqEnabled ? "EQ: \(audio.activePresetDisplayName.uppercased())" : (audio.loudnessEnabled ? "LOUD" : "EQ: OFF"))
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
                                    .stroke(audio.eqEnabled || audio.loudnessEnabled ? PigTheme.fireOrange.opacity(0.45) : PigTheme.borderSubtle, lineWidth: 1)
                            )
                    )
                }
                .buttonStyle(.plain)
            }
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

                // Center Visual: Optional 20-Band Live FFT Spectrum (from Settings) OR Clean Artwork/Emblem
                if audio.showSpectrumFFT {
                    liveSpectrumVisualizer
                        .offset(x: swipeOffset * 0.45)
                } else {
                    artworkEmblem
                        .offset(x: swipeOffset * 0.45)
                }

                // Prominent Folder Switcher Bar (‹  📁 NOME DA PASTA  ›) + Track Title + Artist
                VStack(spacing: 6) {
                    HStack(spacing: 8) {
                        Button {
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            var tx = Transaction()
                            tx.disablesAnimations = true
                            withTransaction(tx) {
                                audio.previousFolder()
                            }
                        } label: {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 15, weight: .black))
                                .foregroundColor(.white)
                                .frame(width: 36, height: 34)
                                .background(
                                    RoundedRectangle(cornerRadius: 11)
                                        .fill(PigTheme.fireOrange.opacity(0.24))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 11)
                                                .stroke(PigTheme.fireOrange.opacity(0.55), lineWidth: 1)
                                        )
                                )
                        }
                        .buttonStyle(.plain)

                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            selectedTab = .folders
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "folder.fill")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundColor(PigTheme.amberGlow)
                                Text((audio.currentTrack?.folderName ?? "TOQUE EM PASTAS PARA ESCOLHER").uppercased())
                                    .font(.system(size: 11, weight: .heavy, design: .rounded))
                                    .tracking(0.6)
                                    .foregroundColor(PigTheme.amberGlow)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 34)
                            .padding(.horizontal, 10)
                            .background(
                                RoundedRectangle(cornerRadius: 11)
                                    .fill(PigTheme.fireOrange.opacity(0.12))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 11)
                                            .stroke(PigTheme.fireOrange.opacity(0.32), lineWidth: 1)
                                    )
                            )
                        }
                        .buttonStyle(.plain)

                        Button {
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            var tx = Transaction()
                            tx.disablesAnimations = true
                            withTransaction(tx) {
                                audio.nextFolder()
                            }
                        } label: {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 15, weight: .black))
                                .foregroundColor(.white)
                                .frame(width: 36, height: 34)
                                .background(
                                    RoundedRectangle(cornerRadius: 11)
                                        .fill(PigTheme.fireOrange.opacity(0.24))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 11)
                                                .stroke(PigTheme.fireOrange.opacity(0.55), lineWidth: 1)
                                        )
                                )
                        }
                        .buttonStyle(.plain)
                    }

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

                    if !audio.currentAudioFormatLabel.isEmpty {
                        Text(audio.currentAudioFormatLabel)
                            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                            .foregroundColor(PigTheme.textMuted)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color.black.opacity(0.35)))
                    }
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)

            // Top-Left Add-to-Playlist + Top-Right Favorite Heart Buttons
            if let track = audio.currentTrack {
                let fav = library.isFavorite(track)
                VStack {
                    HStack {
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            showAddToPlaylistSheet = true
                        } label: {
                            Image(systemName: "text.badge.plus")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundColor(PigTheme.textSecondary)
                                .frame(width: 38, height: 38)
                                .background(
                                    Circle()
                                        .fill(Color.black.opacity(0.35))
                                        .overlay(Circle().stroke(PigTheme.borderSubtle, lineWidth: 1))
                                )
                        }
                        .buttonStyle(.plain)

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

    private var liveSpectrumVisualizer: some View {
        LiveSpectrumVisualizerView(
            meterStore: audio.meterStore,
            style: audio.spectrumColorStyle,
            customLow: audio.fftCustomLowColor,
            customMid: audio.fftCustomMidColor,
            customHigh: audio.fftCustomHighColor
        )
    }

    private var artworkEmblem: some View {
        LiveArtworkEmblemView(
            meterStore: audio.meterStore,
            artworkImage: audio.currentArtworkImage,
            isPlaying: audio.isPlaying
        )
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

            // Hero Fire-Orange Play / Pause Button (zero-lag instant state switch)
            Button {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    audio.togglePlayPause()
                }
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
                        .transaction { $0.animation = nil }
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

// MARK: - Isolated High-Frequency Meter Leaf Views (Zero MainPlayerView Re-renders)
private struct LiveSpectrumVisualizerView: View {
    @ObservedObject var meterStore: AudioMeterStore
    let style: VUMeterStyle
    let customLow: Color
    let customMid: Color
    let customHigh: Color

    var body: some View {
        VStack(spacing: 8) {
            Group {
                if style == .rainbowFlow {
                    TimelineView(.animation(minimumInterval: 1.0 / 24.0)) { context in
                        let phase = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3.0) / 3.0
                        spectrumCanvas(phase: phase)
                    }
                } else {
                    spectrumCanvas(phase: 0)
                }
            }
            .frame(height: 132)
            .padding(.horizontal, 10)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 18)
                    .fill(Color.black.opacity(0.42))
                    .overlay(
                        RoundedRectangle(cornerRadius: 18)
                            .stroke(PigTheme.fireOrange.opacity(0.28), lineWidth: 1)
                    )
            )

            HStack {
                Text("GRAVE")
                Spacer()
                Text("MÉDIO")
                Spacer()
                Text("AGUDO")
            }
            .font(.system(size: 8.5, weight: .black, design: .monospaced))
            .foregroundColor(PigTheme.textMuted)
            .padding(.horizontal, 8)
        }
    }

    private func spectrumCanvas(phase: Double) -> some View {
        let bands = meterStore.snapshot.spectrumBands
        return Canvas { context, size in
            let count = max(1, bands.count)
            let gap: CGFloat = 4
            let barW = max(2, (size.width - gap * CGFloat(count - 1)) / CGFloat(count))

            for idx in 0..<count {
                let val = CGFloat(max(0.05, min(1.0, bands[idx])))
                let ratio = Double(idx) / Double(max(1, count - 1))
                let barColor = barFillColor(ratio: ratio, level: Double(val), phase: phase)
                let barH = max(10, val * size.height)
                let x = CGFloat(idx) * (barW + gap)
                let rect = CGRect(x: x, y: size.height - barH, width: barW, height: barH)
                context.fill(Path(roundedRect: rect, cornerRadius: 3), with: .color(barColor))
            }
        }
    }

    private func barFillColor(ratio: Double, level: Double, phase: Double) -> Color {
        switch style {
        case .fireAmber:
            return Color.interpolate(from: PigTheme.fireOrange, to: PigTheme.amberGlow, t: level)
        case .sportSpectrum:
            if level > 0.85 { return PigTheme.clipRed }
            return Color.interpolate(from: PigTheme.fireOrange, to: PigTheme.warmGold, t: ratio)
        case .studioClassic:
            if level > 0.82 { return PigTheme.clipRed }
            if level > 0.55 { return Color(red: 1.0, green: 0.84, blue: 0.08) }
            return Color(red: 0.10, green: 0.90, blue: 0.36)
        case .rainbowStatic:
            let hue = (0.68 - ratio * 0.68 + 1.0).truncatingRemainder(dividingBy: 1.0)
            return Color(hue: hue, saturation: 0.95, brightness: 1.0)
        case .rainbowFlow:
            let hue = (ratio * 0.85 - phase + 1.0).truncatingRemainder(dividingBy: 1.0)
            return Color(hue: hue, saturation: 0.95, brightness: 1.0)
        case .customColors:
            if ratio < 0.5 {
                return Color.interpolate(from: customLow, to: customMid, t: ratio * 2.0)
            } else {
                return Color.interpolate(from: customMid, to: customHigh, t: (ratio - 0.5) * 2.0)
            }
        }
    }
}

private struct LiveArtworkEmblemView: View {
    @ObservedObject var meterStore: AudioMeterStore
    let artworkImage: UIImage?
    let isPlaying: Bool

    var body: some View {
        let s = meterStore.snapshot
        let energy = CGFloat((s.leftLevel + s.rightLevel) * 0.5)

        if let uiImage = artworkImage {
            Image(uiImage: uiImage)
                .resizable()
                .aspectRatio(1, contentMode: .fill)
                .frame(width: 158, height: 158)
                .clipShape(RoundedRectangle(cornerRadius: 26))
                .overlay(
                    RoundedRectangle(cornerRadius: 26)
                        .stroke(PigTheme.fireGradient, lineWidth: 2)
                )
                .shadow(color: PigTheme.fireOrange.opacity(0.35), radius: 14, y: 5)
        } else {
            ZStack {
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
                    .shadow(color: PigTheme.fireOrange.opacity(0.32), radius: 16)

                Circle()
                    .stroke(Color.white.opacity(0.10), lineWidth: 1.5)
                    .frame(width: 118, height: 118)

                // Live 5-Bar Equalizer Center Emblem (direct frame update — zero stacked CoreAnimation transactions)
                HStack(spacing: 7) {
                    ForEach(0..<5, id: \.self) { idx in
                        let base: [CGFloat] = [24, 42, 56, 38, 22]
                        let boost: CGFloat = isPlaying ? energy * (idx == 2 ? 28 : 20) : 0
                        Capsule()
                            .fill(PigTheme.fireVerticalGradient)
                            .frame(width: 9, height: min(74, base[idx] + boost))
                    }
                }
            }
        }
    }
}
