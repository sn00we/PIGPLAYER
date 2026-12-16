import SwiftUI
import UIKit

/// Main PIGPLAYER interface modeled after a dark pro-audio automotive player console.
struct MainPlayerView: View {
    @EnvironmentObject var library: FolderLibraryManager
    @EnvironmentObject var audio: AudioEngineManager

    @State private var showMusicSheet = false
    @State private var showEQSheet = false
    @State private var showConfigSheet = false
    @State private var isDraggingSlider = false
    @State private var dragTime: TimeInterval = 0

    var body: some View {
        ZStack {
            // Deep obsidian background with subtle ambient royal-blue glow
            LinearGradient(
                colors: [
                    Color(red: 0.035, green: 0.043, blue: 0.070),
                    Color(red: 0.020, green: 0.024, blue: 0.039),
                    Color(red: 0.015, green: 0.018, blue: 0.030)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            Circle()
                .fill(Color(red: 0.10, green: 0.35, blue: 0.95).opacity(0.08))
                .frame(width: 340, height: 340)
                .blur(radius: 90)
                .offset(x: 80, y: -140)
                .allowsHitTesting(false)

            VStack(spacing: 14) {
                // MARK: - Top Brand Header ("PIG Player")
                brandHeader
                    .padding(.top, 4)

                // MARK: - Center Dual Console Cards
                HStack(spacing: 12) {
                    leftPlayerCard
                        .frame(maxWidth: .infinity)
                    rightMixerCard
                        .frame(width: 152)
                }
                .frame(maxHeight: .infinity)

                // MARK: - Playback Transport Controls
                transportControlsBar
                    .padding(.top, 2)

                // MARK: - Bottom EQ & CONFIG Dock
                footerDock
                    .padding(.bottom, 6)
            }
            .padding(.horizontal, 14)
        }
        .sheet(isPresented: $showMusicSheet) {
            MusicLibraryView()
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showEQSheet) {
            EqualizerView()
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showConfigSheet) {
            SettingsView()
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
    }

    // MARK: - Brand Logo
    private var brandHeader: some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text("PIG")
                .font(.system(size: 31, weight: .black, design: .rounded))
                .italic()
                .foregroundStyle(
                    LinearGradient(
                        colors: [
                            Color.white,
                            Color(red: 0.72, green: 0.80, blue: 0.95)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .tracking(1.0)

            Text("Player")
                .font(.custom("SnellRoundhand-Bold", size: 32))
                .foregroundStyle(
                    LinearGradient(
                        colors: [
                            Color(red: 0.65, green: 0.76, blue: 0.98),
                            Color(red: 0.36, green: 0.56, blue: 0.96)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .shadow(color: Color(red: 0.16, green: 0.48, blue: 1.0).opacity(0.45), radius: 10)
        }
        .padding(.vertical, 2)
    }

    // MARK: - Left Card (Artwork, Info, Progress, MÚSICAS)
    private var leftPlayerCard: some View {
        VStack(spacing: 16) {
            Spacer(minLength: 4)

            // Artwork or Classic Royal-Blue Music Badge
            artworkView
                .padding(.top, 8)

            Spacer(minLength: 8)

            // Artist/Album & Track Title
            VStack(alignment: .leading, spacing: 4) {
                MarqueeText(
                    text: (audio.currentTrack?.displaySubtitle ?? "SELECIONE UMA PASTA").uppercased(),
                    font: .system(size: 11, weight: .bold, design: .rounded),
                    color: Color.white.opacity(0.62)
                )
                .frame(height: 16)

                MarqueeText(
                    text: (audio.currentTrack?.title ?? "PIGPLAYER PRONTO").uppercased(),
                    font: .system(size: 20, weight: .heavy, design: .rounded),
                    color: Color.white
                )
                .frame(height: 26)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // Custom Pro Progress Scrubber + Blue/Gray Timestamps
            VStack(spacing: 7) {
                progressBar
                HStack {
                    Text(TimeFormatterHelper.format(isDraggingSlider ? dragTime : audio.currentTime))
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundColor(Color(red: 0.22, green: 0.55, blue: 1.0))

                    Spacer()

                    Text(TimeFormatterHelper.format(audio.duration))
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundColor(Color.white.opacity(0.42))
                }
            }

            Spacer(minLength: 8)

            // MÚSICAS Folder Button
            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                showMusicSheet = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "folder.fill")
                        .font(.system(size: 15, weight: .semibold))
                    Text("MÚSICAS")
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .tracking(0.8)
                }
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 46)
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color(red: 0.11, green: 0.13, blue: 0.20))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(Color.white.opacity(0.08), lineWidth: 1)
                        )
                )
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 14)
        .background(cardSurface)
    }

    @ViewBuilder
    private var artworkView: some View {
        if let data = audio.currentTrack?.artworkData, let uiImage = UIImage(data: data) {
            Image(uiImage: uiImage)
                .resizable()
                .aspectRatio(1, contentMode: .fill)
                .frame(width: 132, height: 132)
                .clipShape(RoundedRectangle(cornerRadius: 24))
                .overlay(
                    RoundedRectangle(cornerRadius: 24)
                        .stroke(Color(red: 0.24, green: 0.52, blue: 1.0).opacity(0.35), lineWidth: 1.5)
                )
                .shadow(color: Color(red: 0.10, green: 0.36, blue: 0.96).opacity(0.28), radius: 14, y: 6)
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: 24)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.24, green: 0.34, blue: 0.62),
                                Color(red: 0.17, green: 0.24, blue: 0.46)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 132, height: 132)
                    .shadow(color: Color(red: 0.12, green: 0.28, blue: 0.72).opacity(0.35), radius: 14, y: 6)

                Image(systemName: "music.note")
                    .font(.system(size: 62, weight: .bold))
                    .foregroundColor(Color(red: 0.06, green: 0.08, blue: 0.15))
            }
        }
    }

    private var progressBar: some View {
        GeometryReader { geo in
            let safeDuration = max(audio.duration, 1)
            let displayed = isDraggingSlider ? dragTime : audio.currentTime
            let fraction = CGFloat(max(0, min(1, displayed / safeDuration)))
            let thumbX = fraction * geo.size.width

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(0.16))
                    .frame(height: 3.5)

                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [Color(red: 0.14, green: 0.46, blue: 1.0), Color(red: 0.35, green: 0.68, blue: 1.0)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: max(4, thumbX), height: 3.5)

                Circle()
                    .fill(Color.white)
                    .frame(width: 14, height: 14)
                    .shadow(color: Color.white.opacity(0.65), radius: 4)
                    .position(x: max(7, min(geo.size.width - 7, thumbX)), y: geo.size.height / 2)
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
    }

    // MARK: - Right Card (dB Readout, Stereo VU Meter, 3D Fader, MUTE)
    private var rightMixerCard: some View {
        VStack(spacing: 12) {
            // Top dB Readout
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                if audio.isMuted {
                    Text("MUTE")
                        .font(.system(size: 24, weight: .black, design: .rounded))
                        .foregroundColor(Color(red: 1.0, green: 0.34, blue: 0.38))
                } else {
                    let dbInt = Int(round(audio.faderDB))
                    let prefix = dbInt > 0 ? "+" : ""
                    Text("\(prefix)\(dbInt)")
                        .font(.system(size: 32, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                        .monospacedDigit()
                    Text("dB")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundColor(Color.white.opacity(0.55))
                }
            }
            .frame(height: 36)

            // VU Meter (L/R + dB scale) beside the Vertical 3D Metallic Fader
            HStack(alignment: .center, spacing: 6) {
                VUMeterView(
                    leftLevel: audio.leftLevel,
                    rightLevel: audio.rightLevel,
                    style: audio.vuMeterStyle
                )

                ProFaderView(valueDB: $audio.faderDB)
            }
            .frame(maxHeight: .infinity)

            // MUTE Button
            Button {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                audio.toggleMute()
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: audio.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        .font(.system(size: 14, weight: .semibold))
                    Text("MUTE")
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .tracking(0.8)
                }
                .foregroundColor(audio.isMuted ? .white : Color.white.opacity(0.92))
                .frame(maxWidth: .infinity)
                .frame(height: 46)
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(
                            audio.isMuted
                            ? Color(red: 0.80, green: 0.16, blue: 0.24)
                            : Color(red: 0.11, green: 0.13, blue: 0.20)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(
                                    audio.isMuted ? Color(red: 1.0, green: 0.45, blue: 0.50).opacity(0.7) : Color.white.opacity(0.08),
                                    lineWidth: 1
                                )
                        )
                )
                .shadow(color: audio.isMuted ? Color.red.opacity(0.45) : .clear, radius: 10)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 14)
        .background(cardSurface)
    }

    // MARK: - Transport Controls Row
    private var transportControlsBar: some View {
        HStack(spacing: 10) {
            // Shuffle
            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                audio.toggleShuffle()
            } label: {
                Image(systemName: "shuffle")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(audio.isShuffle ? Color(red: 0.24, green: 0.58, blue: 1.0) : Color.white.opacity(0.75))
                    .frame(width: 44, height: 48)
            }
            .buttonStyle(.plain)

            // Center Prev / Play-Pause / Next Bar
            HStack(spacing: 0) {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    audio.previousTrack()
                } label: {
                    Image(systemName: "backward.end.fill")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .buttonStyle(.plain)

                Button {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    audio.togglePlayPause()
                } label: {
                    Image(systemName: audio.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 28, weight: .black))
                        .foregroundColor(.white)
                        .frame(width: 68, height: 54)
                        .background(
                            Circle()
                                .fill(Color.white.opacity(0.07))
                                .overlay(
                                    Circle()
                                        .stroke(Color.white.opacity(0.10), lineWidth: 1)
                                )
                        )
                }
                .buttonStyle(.plain)

                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    audio.nextTrack()
                } label: {
                    Image(systemName: "forward.end.fill")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .buttonStyle(.plain)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 58)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color(red: 0.08, green: 0.095, blue: 0.145))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16)
                            .stroke(Color.white.opacity(0.06), lineWidth: 1)
                    )
            )

            // Repeat
            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                audio.cycleRepeatMode()
            } label: {
                Image(systemName: audio.repeatMode.systemImage)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(audio.repeatMode == .off ? Color.white.opacity(0.45) : Color(red: 0.24, green: 0.58, blue: 1.0))
                    .frame(width: 44, height: 48)
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Bottom Footer Buttons (EQ & CONFIG)
    private var footerDock: some View {
        HStack(spacing: 12) {
            dockButton(
                title: "EQ",
                systemImage: "slider.vertical.3",
                badgeActive: audio.eqEnabled && audio.selectedPreset != .flat
            ) {
                showEQSheet = true
            }

            dockButton(
                title: "CONFIG",
                systemImage: "gearshape.fill",
                badgeActive: false
            ) {
                showConfigSheet = true
            }
        }
    }

    private func dockButton(
        title: String,
        systemImage: String,
        badgeActive: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            action()
        } label: {
            ZStack(alignment: .topTrailing) {
                VStack(spacing: 4) {
                    Image(systemName: systemImage)
                        .font(.system(size: 18, weight: .semibold))
                    Text(title)
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .tracking(0.8)
                }
                .foregroundColor(Color.white.opacity(0.92))
                .frame(width: 82, height: 56)
                .background(
                    RoundedRectangle(cornerRadius: 14)
                        .fill(Color(red: 0.08, green: 0.095, blue: 0.145))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14)
                                .stroke(Color.white.opacity(0.09), lineWidth: 1)
                        )
                )

                if badgeActive {
                    Circle()
                        .fill(Color(red: 0.20, green: 0.58, blue: 1.0))
                        .frame(width: 7, height: 7)
                        .shadow(color: Color(red: 0.20, green: 0.58, blue: 1.0), radius: 4)
                        .padding(7)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private var cardSurface: some View {
        RoundedRectangle(cornerRadius: 20)
            .fill(
                LinearGradient(
                    colors: [
                        Color(red: 0.085, green: 0.098, blue: 0.145),
                        Color(red: 0.055, green: 0.065, blue: 0.100)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20)
                    .stroke(Color.white.opacity(0.07), lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.55), radius: 14, y: 8)
    }
}
