import AVFoundation
import AudioToolbox
import Combine
import Foundation
import SwiftUI
import UIKit

/// Single atomic snapshot of live VU + FFT values so visualizer views update at 30fps
/// WITHOUT causing the rest of MainPlayerView / transport buttons / Library / EQ to re-render.
struct AudioMeterSnapshot {
    var leftLevel: Float = 0.0
    var rightLevel: Float = 0.0
    var leftPeak: Float = 0.0
    var rightPeak: Float = 0.0
    var spectrumBands: [Float] = Array(repeating: 0.0, count: 20)

    static let zero = AudioMeterSnapshot()
}

final class AudioMeterStore: ObservableObject {
    @Published var snapshot: AudioMeterSnapshot = .zero

    func reset() {
        if snapshot.leftLevel > 0 || snapshot.rightLevel > 0 || snapshot.leftPeak > 0 || snapshot.rightPeak > 0 {
            snapshot = .zero
        }
    }
}

/// Core audio processor for PIGPLAYER: playback, 10-band graphic EQ + bass boost,
/// dB fader with peak limiter, real-time stereo L/R VU metering, and lock-screen integration.
final class AudioEngineManager: ObservableObject {
    // MARK: - Playback State
    @Published var currentTrack: Track?
    /// Cached decoded album artwork (decoded ONCE per track instead of every frame!).
    @Published var currentArtworkImage: UIImage?
    @Published var queue: [Track] = []
    @Published var currentIndex: Int = 0
    @Published var isPlaying: Bool = false
    @Published var currentTime: TimeInterval = 0
    @Published var duration: TimeInterval = 0
    @Published var isShuffle: Bool = false
    @Published var repeatMode: RepeatMode = .all
    @Published var lastError: String?
    /// Real audio quality badge for the currently loaded file (e.g. "MP3 • 44.1 kHz" or "FLAC • 48 kHz").
    @Published var currentAudioFormatLabel: String = ""

    /// Dedicated high-frequency meter store isolated from AudioEngineManager's objectWillChange.
    let meterStore = AudioMeterStore()

    // MARK: - Volume & Metering State
    /// Clean master volume from 0% to 100% (mapped smoothly up to 0 dB max — zero overdrive distortion).
    @Published var volumePercent: Float = 100.0 {
        didSet {
            let clamped = max(0.0, min(100.0, volumePercent))
            if clamped != volumePercent {
                volumePercent = clamped
                return
            }
            UserDefaults.standard.set(volumePercent, forKey: StorageKeys.volumePercent)
            applyVolumeGain()
        }
    }

    /// Equivalent dB readout for the current 0...100% volume (-40 dB ... 0 dB).
    var currentVolumeDB: Float {
        guard !isMuted && volumePercent > 0.5 else { return -40.0 }
        return -40.0 + (volumePercent / 100.0) * 40.0
    }

    @Published var isMuted: Bool = false {
        didSet { applyVolumeGain() }
    }

    // MARK: - Equalizer & Audio Options
    @Published var eqEnabled: Bool = true {
        didSet {
            UserDefaults.standard.set(eqEnabled, forKey: StorageKeys.eqEnabled)
            applyEqualizerSettings()
        }
    }

    @Published var selectedPreset: EQPreset = .flat {
        didSet {
            UserDefaults.standard.set(selectedPreset.rawValue, forKey: StorageKeys.eqPreset)
        }
    }

    @Published var customPresets: [CustomEQPreset] = []
    @Published var activeCustomPresetID: String?

    @Published var bandGains: [Float] = Array(repeating: 0.0, count: 10) {
        didSet {
            UserDefaults.standard.set(bandGains, forKey: StorageKeys.eqBands)
            applyEqualizerSettings()
        }
    }

    /// Additional low-shelf sub-bass reinforcement (0 to +12 dB at 70 Hz).
    @Published var bassBoostDB: Float = 0.0 {
        didSet {
            UserDefaults.standard.set(bassBoostDB, forKey: StorageKeys.bassBoost)
            applyEqualizerSettings()
        }
    }

    /// One-tap Pioneer-style Loudness contour (+5.5 dB low shelf + +4.5 dB high shelf).
    @Published var loudnessEnabled: Bool = false {
        didSet {
            UserDefaults.standard.set(loudnessEnabled, forKey: StorageKeys.loudness)
            applyEqualizerSettings()
        }
    }

    /// Live Stage / Trio Elétrico spatial reverb mode & wet intensity (0% ... 60%).
    @Published var liveReverbMode: LiveReverbMode = .off {
        didSet {
            UserDefaults.standard.set(liveReverbMode.rawValue, forKey: StorageKeys.reverbMode)
            applyLiveReverbSettings()
        }
    }

    @Published var liveReverbMix: Float = 28.0 {
        didSet {
            let clamped = max(0.0, min(60.0, liveReverbMix))
            if clamped != liveReverbMix {
                liveReverbMix = clamped
                return
            }
            UserDefaults.standard.set(liveReverbMix, forKey: StorageKeys.reverbMix)
            applyLiveReverbSettings()
        }
    }

    @Published var antiClipEnabled: Bool = true {
        didSet {
            UserDefaults.standard.set(antiClipEnabled, forKey: StorageKeys.antiClip)
            applyEqualizerSettings()
        }
    }

    /// Optional 30 Hz sub-sonic high-pass filter to remove inaudible rumble and keep car/speaker bass tight.
    @Published var subsonicFilterEnabled: Bool = false {
        didSet {
            UserDefaults.standard.set(subsonicFilterEnabled, forKey: StorageKeys.subsonicFilter)
            applyEqualizerSettings()
        }
    }

    @Published var vuMeterStyle: VUMeterStyle = .fireAmber {
        didSet {
            UserDefaults.standard.set(vuMeterStyle.rawValue, forKey: StorageKeys.vuStyle)
        }
    }

    // Custom 3-stop VU Meter colors (used when vuMeterStyle == .customColors)
    @Published var vuCustomLowColor: Color = Color(hex: "#00E5FF") {
        didSet { UserDefaults.standard.set(vuCustomLowColor.toHexString(), forKey: StorageKeys.vuCustomLow) }
    }
    @Published var vuCustomMidColor: Color = Color(hex: "#9D4EDD") {
        didSet { UserDefaults.standard.set(vuCustomMidColor.toHexString(), forKey: StorageKeys.vuCustomMid) }
    }
    @Published var vuCustomHighColor: Color = Color(hex: "#FF2A6D") {
        didSet { UserDefaults.standard.set(vuCustomHighColor.toHexString(), forKey: StorageKeys.vuCustomHigh) }
    }

    @Published var keepScreenAwake: Bool = true {
        didSet {
            UserDefaults.standard.set(keepScreenAwake, forKey: StorageKeys.keepAwake)
            DispatchQueue.main.async {
                UIApplication.shared.isIdleTimerDisabled = self.keepScreenAwake
            }
        }
    }

    /// When enabled, sets AVAudioSession `.mixWithOthers` so Camera, Stories, and other apps
    /// do not interrupt playback (note: iOS hides Lock Screen controls while mixing).
    @Published var mixWithCameraAndApps: Bool = false {
        didSet {
            UserDefaults.standard.set(mixWithCameraAndApps, forKey: StorageKeys.mixWithCamera)
            configureAudioSession()
        }
    }

    // MARK: - Optional Visuals & Theme (Controlled in Settings for a clean default UI)
    @Published var showSpectrumFFT: Bool = false {
        didSet {
            UserDefaults.standard.set(showSpectrumFFT, forKey: StorageKeys.showSpectrumFFT)
            if !showSpectrumFFT {
                var snap = meterStore.snapshot
                snap.spectrumBands = Array(repeating: 0.0, count: 20)
                meterStore.snapshot = snap
            }
        }
    }

    @Published var spectrumColorStyle: VUMeterStyle = .fireAmber {
        didSet { UserDefaults.standard.set(spectrumColorStyle.rawValue, forKey: StorageKeys.fftStyle) }
    }
    @Published var fftCustomLowColor: Color = Color(hex: "#00F5D4") {
        didSet { UserDefaults.standard.set(fftCustomLowColor.toHexString(), forKey: StorageKeys.fftCustomLow) }
    }
    @Published var fftCustomMidColor: Color = Color(hex: "#FF9500") {
        didSet { UserDefaults.standard.set(fftCustomMidColor.toHexString(), forKey: StorageKeys.fftCustomMid) }
    }
    @Published var fftCustomHighColor: Color = Color(hex: "#FF006E") {
        didSet { UserDefaults.standard.set(fftCustomHighColor.toHexString(), forKey: StorageKeys.fftCustomHigh) }
    }

    @Published var showMiniPlayer: Bool = false {
        didSet {
            UserDefaults.standard.set(showMiniPlayer, forKey: StorageKeys.showMiniPlayer)
        }
    }

    @Published var colorTheme: AppColorTheme = .fireOrange {
        didSet {
            PigTheme.active = colorTheme
            UserDefaults.standard.set(colorTheme.rawValue, forKey: StorageKeys.colorTheme)
        }
    }

    // MARK: - Sleep Timer
    @Published var sleepTimerRemaining: TimeInterval = 0
    @Published var queueToastMessage: String?

    // MARK: - Private Audio Graph
    private let engine = AVAudioEngine()
    private let playerNode = AVAudioPlayerNode()
    private let inputMixer = AVAudioMixerNode()
    // 10 graphic bands + 1 Bass Boost (60Hz) + 2 Loudness contour bands + 1 Sub-sonic HPF (30Hz)
    private let eqNode = AVAudioUnitEQ(numberOfBands: 14)
    /// Parallel Aux Send mixer feeding the reverb unit (kept at 0.0 in OFF mode so zero echo can ever leak).
    private let reverbSendMixer = AVAudioMixerNode()
    private let reverbNode = AVAudioUnitReverb()
    private let faderMixer = AVAudioMixerNode()
    private let peakLimiter: AVAudioUnitEffect
    private let meterMixer = AVAudioMixerNode()
    private let fftAnalyzer = FFTSpectrumAnalyzer()

    private var audioFile: AVAudioFile?
    private var fileSampleRate: Double = 44100
    private var fileTotalFrames: AVAudioFramePosition = 0
    private var seekFrameOffset: AVAudioFramePosition = 0
    private var playbackGeneration: Int = 0
    private var progressTimer: Timer?
    private var activeSecurityURL: URL?
    private var leftPeakHoldTicks: Int = 0
    private var rightPeakHoldTicks: Int = 0
    private var sessionSaveTickCounter: Int = 0
    private var hasRestoredSession: Bool = false
    private var sleepFadeMultiplier: Float = 1.0
    private var isPausedWithScheduledBuffer: Bool = false
    private var lastLoadedReverbMode: LiveReverbMode = .off
    private var wasPlayingBeforeInterruption: Bool = false
    private var connectedPlayerFormat: AVAudioFormat?

    // Thread-safe backpressure & foreground gates so the audio tap can NEVER flood the Main Thread!
    private let meterLock = NSLock()
    private var isAppInForeground: Bool = true
    private var meterDispatchPending: Bool = false
    private var lastMeterDispatchTime: CFAbsoluteTime = 0
    private var smoothLeft: Float = 0
    private var smoothRight: Float = 0
    private var peakLeft: Float = 0
    private var peakRight: Float = 0

    private weak var libraryManager: FolderLibraryManager?
    private let nowPlaying = NowPlayingController()

    private enum StorageKeys {
        static let volumePercent = "pig_volume_percent"
        static let eqEnabled = "pig_eq_enabled"
        static let eqPreset = "pig_eq_preset"
        static let eqBands = "pig_eq_bands"
        static let bassBoost = "pig_bass_boost"
        static let loudness = "pig_loudness"
        static let reverbMode = "pig_reverb_mode"
        static let reverbMix = "pig_reverb_mix"
        static let customPresets = "pig_custom_eq_presets"
        static let antiClip = "pig_anti_clip"
        static let subsonicFilter = "pig_subsonic_filter"
        static let vuStyle = "pig_vu_style"
        static let vuCustomLow = "pig_vu_custom_low"
        static let vuCustomMid = "pig_vu_custom_mid"
        static let vuCustomHigh = "pig_vu_custom_high"
        static let keepAwake = "pig_keep_awake"
        static let mixWithCamera = "pig_mix_camera_apps"
        static let showSpectrumFFT = "pig_show_spectrum_fft"
        static let fftStyle = "pig_fft_style"
        static let fftCustomLow = "pig_fft_custom_low"
        static let fftCustomMid = "pig_fft_custom_mid"
        static let fftCustomHigh = "pig_fft_custom_high"
        static let showMiniPlayer = "pig_show_mini_player"
        static let colorTheme = "pig_color_theme"
        static let lastTrackID = "pig_last_track_id"
        static let lastFolderID = "pig_last_folder_id"
        static let lastPosition = "pig_last_position"
    }

    init() {
        let limiterDesc = AudioComponentDescription(
            componentType: kAudioUnitType_Effect,
            componentSubType: kAudioUnitSubType_PeakLimiter,
            componentManufacturer: kAudioUnitManufacturer_Apple,
            componentFlags: 0,
            componentFlagsMask: 0
        )
        peakLimiter = AVAudioUnitEffect(audioComponentDescription: limiterDesc)

        loadPersistedPreferences()
        configureAudioSession()
        buildAudioGraph()
        wireRemoteControls()
        observeAudioSessionNotifications()
        startProgressTimer()
    }

    deinit {
        progressTimer?.invalidate()
        meterMixer.removeTap(onBus: 0)
        releaseActiveSecurityScope()
        NotificationCenter.default.removeObserver(self)
    }

    func configure(library: FolderLibraryManager) {
        self.libraryManager = library
    }

    // MARK: - Setup
    private func loadPersistedPreferences() {
        let defaults = UserDefaults.standard
        if defaults.object(forKey: StorageKeys.volumePercent) != nil {
            volumePercent = defaults.float(forKey: StorageKeys.volumePercent)
        }
        if defaults.object(forKey: StorageKeys.eqEnabled) != nil {
            eqEnabled = defaults.bool(forKey: StorageKeys.eqEnabled)
        }
        if let rawPreset = defaults.string(forKey: StorageKeys.eqPreset),
           let parsed = EQPreset(rawValue: rawPreset) {
            selectedPreset = parsed
        }
        if let savedBands = defaults.array(forKey: StorageKeys.eqBands) as? [Float],
           savedBands.count == 10 {
            bandGains = savedBands
        }
        if defaults.object(forKey: StorageKeys.bassBoost) != nil {
            bassBoostDB = defaults.float(forKey: StorageKeys.bassBoost)
        }
        if defaults.object(forKey: StorageKeys.loudness) != nil {
            loudnessEnabled = defaults.bool(forKey: StorageKeys.loudness)
        }
        if let rawRev = defaults.string(forKey: StorageKeys.reverbMode),
           let parsedRev = LiveReverbMode(rawValue: rawRev) {
            liveReverbMode = parsedRev
        }
        if defaults.object(forKey: StorageKeys.reverbMix) != nil {
            liveReverbMix = defaults.float(forKey: StorageKeys.reverbMix)
        }
        if let presetData = defaults.data(forKey: StorageKeys.customPresets),
           let decoded = try? JSONDecoder().decode([CustomEQPreset].self, from: presetData) {
            customPresets = decoded
        }
        if defaults.object(forKey: StorageKeys.antiClip) != nil {
            antiClipEnabled = defaults.bool(forKey: StorageKeys.antiClip)
        }
        if defaults.object(forKey: StorageKeys.subsonicFilter) != nil {
            subsonicFilterEnabled = defaults.bool(forKey: StorageKeys.subsonicFilter)
        }
        if let rawStyle = defaults.string(forKey: StorageKeys.vuStyle),
           let parsedStyle = VUMeterStyle(rawValue: rawStyle) {
            vuMeterStyle = parsedStyle
        }
        if let hexLow = defaults.string(forKey: StorageKeys.vuCustomLow) {
            vuCustomLowColor = Color(hex: hexLow)
        }
        if let hexMid = defaults.string(forKey: StorageKeys.vuCustomMid) {
            vuCustomMidColor = Color(hex: hexMid)
        }
        if let hexHigh = defaults.string(forKey: StorageKeys.vuCustomHigh) {
            vuCustomHighColor = Color(hex: hexHigh)
        }
        if defaults.object(forKey: StorageKeys.keepAwake) != nil {
            keepScreenAwake = defaults.bool(forKey: StorageKeys.keepAwake)
        }
        if defaults.object(forKey: StorageKeys.mixWithCamera) != nil {
            mixWithCameraAndApps = defaults.bool(forKey: StorageKeys.mixWithCamera)
        }
        if defaults.object(forKey: StorageKeys.showSpectrumFFT) != nil {
            showSpectrumFFT = defaults.bool(forKey: StorageKeys.showSpectrumFFT)
        }
        if let rawFFTStyle = defaults.string(forKey: StorageKeys.fftStyle),
           let parsedFFT = VUMeterStyle(rawValue: rawFFTStyle) {
            spectrumColorStyle = parsedFFT
        }
        if let hex = defaults.string(forKey: StorageKeys.fftCustomLow) { fftCustomLowColor = Color(hex: hex) }
        if let hex = defaults.string(forKey: StorageKeys.fftCustomMid) { fftCustomMidColor = Color(hex: hex) }
        if let hex = defaults.string(forKey: StorageKeys.fftCustomHigh) { fftCustomHighColor = Color(hex: hex) }
        if defaults.object(forKey: StorageKeys.showMiniPlayer) != nil {
            showMiniPlayer = defaults.bool(forKey: StorageKeys.showMiniPlayer)
        }
        if let rawTheme = defaults.string(forKey: StorageKeys.colorTheme),
           let parsedTheme = AppColorTheme(rawValue: rawTheme) {
            colorTheme = parsedTheme
            PigTheme.active = parsedTheme
        }
        DispatchQueue.main.async {
            UIApplication.shared.isIdleTimerDisabled = self.keepScreenAwake
        }
    }

    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            let options: AVAudioSession.CategoryOptions = mixWithCameraAndApps ? [.mixWithOthers] : []
            try session.setCategory(.playback, mode: .default, options: options)
            // Prefer native 48 kHz Hi-Fi rate & stable 20ms buffer to minimize resampling and avoid glitches.
            try? session.setPreferredSampleRate(48000)
            try? session.setPreferredIOBufferDuration(0.02)
            try session.setActive(true)
        } catch {
            lastError = "Falha na sessão de áudio: \(error.localizedDescription)"
        }
    }

    private func buildAudioGraph() {
        engine.attach(playerNode)
        engine.attach(inputMixer)
        engine.attach(eqNode)
        engine.attach(reverbSendMixer)
        engine.attach(reverbNode)
        engine.attach(faderMixer)
        engine.attach(peakLimiter)
        engine.attach(meterMixer)

        // Configure 10 graphic EQ bands (individual bands are bypassed automatically when at 0 dB).
        for index in 0..<10 {
            let band = eqNode.bands[index]
            band.filterType = .parametric
            band.frequency = EQPreset.frequencies[index]
            band.bandwidth = 1.0
            band.gain = bandGains[index]
            band.bypass = abs(bandGains[index]) < 0.05
        }

        // Focused musical punch at 60 Hz (avoids muddy <25 Hz sub-rumble)
        let subBand = eqNode.bands[10]
        subBand.filterType = .parametric
        subBand.frequency = 60.0
        subBand.bandwidth = 0.9
        subBand.gain = bassBoostDB
        subBand.bypass = bassBoostDB < 0.05

        // Pioneer-style Loudness contour (gentle +4.0 dB low / +3.0 dB high for clean clarity without harshness)
        let loudLow = eqNode.bands[11]
        loudLow.filterType = .lowShelf
        loudLow.frequency = 85.0
        loudLow.gain = loudnessEnabled ? 4.0 : 0.0
        loudLow.bypass = !loudnessEnabled

        let loudHigh = eqNode.bands[12]
        loudHigh.filterType = .highShelf
        loudHigh.frequency = 10000.0
        loudHigh.gain = loudnessEnabled ? 3.0 : 0.0
        loudHigh.bypass = !loudnessEnabled

        // Optional 30 Hz sub-sonic high-pass filter for ultra-clean speaker excursion
        let hpfBand = eqNode.bands[13]
        hpfBand.filterType = .highPass
        hpfBand.frequency = 30.0
        hpfBand.bypass = !subsonicFilterEnabled

        // Calibrate Peak Limiter for clean, transparent vocal/transient protection
        AudioUnitSetParameter(peakLimiter.audioUnit, AudioUnitParameterID(kLimiterParam_AttackTime), kAudioUnitScope_Global, 0, 0.002, 0)
        AudioUnitSetParameter(peakLimiter.audioUnit, AudioUnitParameterID(kLimiterParam_DecayTime), kAudioUnitScope_Global, 0, 0.045, 0)
        AudioUnitSetParameter(peakLimiter.audioUnit, AudioUnitParameterID(kLimiterParam_PreGain), kAudioUnitScope_Global, 0, 0.0, 0)

        // Match the iPhone/DAC native output sample rate (typically 48 kHz) to prevent double resampling.
        let hwRate = engine.outputNode.outputFormat(forBus: 0).sampleRate
        let nativeRate = hwRate > 0 ? hwRate : 48000
        let stereoFormat = AVAudioFormat(standardFormatWithSampleRate: nativeRate, channels: 2)

        // Console Parallel Aux Send Topology:
        // Dry Path:  playerNode -> inputMixer -> eqNode -> faderMixer (bus 0) -> peakLimiter -> meterMixer -> mainMixerNode
        // Aux Path:  eqNode -> reverbSendMixer (0.0 when OFF!) -> reverbNode -> faderMixer (bus 1)
        // Guarantees 100% pure dry audio with ZERO phantom echo when Live Reverb is OFF.
        engine.connect(playerNode, to: inputMixer, format: stereoFormat)
        engine.connect(inputMixer, to: eqNode, format: stereoFormat)

        let dryPoint = AVAudioConnectionPoint(node: faderMixer, bus: 0)
        let auxSendPoint = AVAudioConnectionPoint(node: reverbSendMixer, bus: 0)
        engine.connect(eqNode, to: [dryPoint, auxSendPoint], fromBus: 0, format: stereoFormat)

        engine.connect(reverbSendMixer, to: reverbNode, format: stereoFormat)
        engine.connect(reverbNode, to: faderMixer, fromBus: 0, toBus: 1, format: stereoFormat)

        engine.connect(faderMixer, to: peakLimiter, format: stereoFormat)
        engine.connect(peakLimiter, to: meterMixer, format: stereoFormat)
        engine.connect(meterMixer, to: engine.mainMixerNode, format: stereoFormat)

        reverbSendMixer.outputVolume = 0.0
        reverbNode.bypass = true
        reverbNode.wetDryMix = 0.0

        installVUMeterTap()

        engine.prepare()
        try? engine.start()

        // Apply live DSP states AFTER engine.start() so CoreAudio AudioUnits always honor bypass/gain cleanly.
        applyVolumeGain()
        applyEqualizerSettings()
        applyLiveReverbSettings()
    }

    private func installVUMeterTap() {
        meterMixer.removeTap(onBus: 0)
        // Use 2048-frame tap (~23 Hz at 48 kHz) with strict foreground + single-in-flight backpressure gate
        // so the Main Thread can NEVER accumulate queued meter updates or freeze after long playback!
        meterMixer.installTap(onBus: 0, bufferSize: 2048, format: nil) { [weak self] buffer, _ in
            guard let self = self else { return }

            let now = CFAbsoluteTimeGetCurrent()
            self.meterLock.lock()
            let canDispatch = self.isAppInForeground
                && !self.meterDispatchPending
                && (now - self.lastMeterDispatchTime) >= 0.033
            if canDispatch {
                self.meterDispatchPending = true
                self.lastMeterDispatchTime = now
            }
            self.meterLock.unlock()

            guard canDispatch else { return }

            let frameLength = Int(buffer.frameLength)
            guard frameLength > 0, let channelData = buffer.floatChannelData else {
                self.meterLock.lock()
                self.meterDispatchPending = false
                self.meterLock.unlock()
                return
            }

            let channels = Int(buffer.format.channelCount)
            let leftRMS = Self.computeRMS(samples: channelData[0], count: frameLength)
            let rightRMS: Float = channels > 1
                ? Self.computeRMS(samples: channelData[1], count: frameLength)
                : leftRMS

            let leftNorm = Self.rmsToNormalizedMeter(leftRMS)
            let rightNorm = Self.rmsToNormalizedMeter(rightRMS)
            let computeFFT = self.showSpectrumFFT
            let computedSpectrum: [Float]? = computeFFT
                ? self.fftAnalyzer.process(samples: channelData[0], frameCount: frameLength)
                : nil

            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                defer {
                    self.meterLock.lock()
                    self.meterDispatchPending = false
                    self.meterLock.unlock()
                }

                if !self.isPlaying || self.isMuted {
                    if self.smoothLeft > 0.004 || self.smoothRight > 0.004 || self.peakLeft > 0.004 || self.peakRight > 0.004 {
                        self.smoothLeft *= 0.65
                        self.smoothRight *= 0.65
                        self.peakLeft *= 0.78
                        self.peakRight *= 0.78
                        self.meterStore.snapshot = AudioMeterSnapshot(
                            leftLevel: self.smoothLeft,
                            rightLevel: self.smoothRight,
                            leftPeak: self.peakLeft,
                            rightPeak: self.peakRight,
                            spectrumBands: Array(repeating: 0.0, count: 20)
                        )
                    } else {
                        self.smoothLeft = 0; self.smoothRight = 0
                        self.peakLeft = 0; self.peakRight = 0
                        self.meterStore.reset()
                    }
                    return
                }

                self.smoothLeft = Self.smoothLevel(current: self.smoothLeft, target: leftNorm)
                self.smoothRight = Self.smoothLevel(current: self.smoothRight, target: rightNorm)
                self.updatePeakHold(level: self.smoothLeft, peak: &self.peakLeft, holdTicks: &self.leftPeakHoldTicks)
                self.updatePeakHold(level: self.smoothRight, peak: &self.peakRight, holdTicks: &self.rightPeakHoldTicks)

                self.meterStore.snapshot = AudioMeterSnapshot(
                    leftLevel: self.smoothLeft,
                    rightLevel: self.smoothRight,
                    leftPeak: self.peakLeft,
                    rightPeak: self.peakRight,
                    spectrumBands: computedSpectrum ?? self.meterStore.snapshot.spectrumBands
                )
            }
        }
    }

    private static func computeRMS(samples: UnsafeMutablePointer<Float>, count: Int) -> Float {
        var sum: Float = 0
        // Sample every 2nd frame for ultra-low CPU usage with accurate visual metering.
        let step = max(1, count / 256)
        var n = 0
        var i = 0
        while i < count {
            let s = samples[i]
            sum += s * s
            n += 1
            i += step
        }
        guard n > 0 else { return 0 }
        return sqrtf(sum / Float(n))
    }

    private static func rmsToNormalizedMeter(_ rms: Float) -> Float {
        let floorRMS: Float = 0.0001
        let db = 20.0 * log10f(max(rms, floorRMS))
        // Map -40 dB .. +4 dB onto 0.0 .. 1.0 for punchy VU response.
        let normalized = (db + 40.0) / 44.0
        return max(0.0, min(1.0, normalized))
    }

    private static func smoothLevel(current: Float, target: Float) -> Float {
        if target >= current {
            return current + (target - current) * 0.58 // Fast LED attack
        } else {
            return current + (target - current) * 0.22 // Smooth LED decay
        }
    }

    /// Keeps the highest beat peak glowing briefly (~0.5s) before smoothly falling back.
    private func updatePeakHold(level: Float, peak: inout Float, holdTicks: inout Int) {
        if level >= peak {
            peak = level
            holdTicks = 18
        } else if holdTicks > 0 {
            holdTicks -= 1
        } else {
            peak = max(level, peak - 0.025)
        }
    }

    // MARK: - Clean Master Volume (0% - 100%, capped at 0 dB) & Equalizer
    private func applyVolumeGain() {
        // Cut output directly at mainMixerNode too when muted so PeakLimiter lookahead never lags.
        engine.mainMixerNode.outputVolume = isMuted ? 0.0 : 1.0
        if isMuted || volumePercent <= 0.1 {
            faderMixer.outputVolume = 0.0
            if isMuted {
                smoothLeft = 0; smoothRight = 0; peakLeft = 0; peakRight = 0
                meterStore.reset()
            }
        } else {
            // Smooth audio taper capped strictly at 0 dB (linear 1.0) for clean, distortion-free output.
            let db = -40.0 + (volumePercent / 100.0) * 40.0
            let linear = min(1.0, powf(10.0, db / 20.0))
            faderMixer.outputVolume = linear * sleepFadeMultiplier
        }
    }

    private func applyEqualizerSettings() {
        guard bandGains.count == 10 else { return }

        let maxGraphicBoost = eqEnabled ? (bandGains.max() ?? 0.0) : 0.0
        let effectiveBass = eqEnabled ? bassBoostDB : 0.0
        let loudnessBoost: Float = loudnessEnabled ? 4.0 : 0.0
        let peakPositiveBoost = max(0.0, max(maxGraphicBoost, effectiveBass) + (loudnessEnabled ? 2.5 : 0.0))

        let hasBandChanges = eqEnabled && (bandGains.contains(where: { abs($0) > 0.05 }) || bassBoostDB > 0.05)
        let hasPositiveBoost = peakPositiveBoost > 0.05 || loudnessBoost > 0.05
        let isCompletelyFlat = !hasBandChanges && !loudnessEnabled && !subsonicFilterEnabled

        // True Bypass when completely FLAT: 100% pure studio signal with zero phase shift!
        eqNode.bypass = isCompletelyFlat

        // Auto-Headroom prevents loud commercial tracks from slamming the limiter and sounding hoarse/muddy.
        if isCompletelyFlat {
            eqNode.globalGain = 0.0
        } else {
            eqNode.globalGain = -min(7.5, peakPositiveBoost * 0.55)
        }

        for idx in 0..<10 {
            let g = eqEnabled ? bandGains[idx] : 0.0
            eqNode.bands[idx].gain = g
            eqNode.bands[idx].bypass = abs(g) < 0.05
        }
        eqNode.bands[10].gain = effectiveBass
        eqNode.bands[10].bypass = effectiveBass < 0.05

        eqNode.bands[11].gain = loudnessEnabled ? 4.0 : 0.0
        eqNode.bands[11].bypass = !loudnessEnabled

        eqNode.bands[12].gain = loudnessEnabled ? 3.0 : 0.0
        eqNode.bands[12].bypass = !loudnessEnabled

        eqNode.bands[13].bypass = !subsonicFilterEnabled

        // Engage calibrated Anti-Clip Limiter automatically only when EQ/Bass/Loudness boosts above 0 dB.
        peakLimiter.bypass = !(antiClipEnabled && hasPositiveBoost)
    }

    private func applyLiveReverbSettings() {
        switch liveReverbMode {
        case .off:
            // Hard-mute parallel Aux Send + reset + bypass so ZERO echo can ever bleed into dry audio.
            reverbSendMixer.outputVolume = 0.0
            reverbNode.wetDryMix = 0.0
            reverbNode.bypass = true
            reverbNode.reset()
            lastLoadedReverbMode = .off
        case .stage:
            reverbNode.bypass = false
            if lastLoadedReverbMode != .stage {
                reverbNode.loadFactoryPreset(.mediumHall)
                lastLoadedReverbMode = .stage
            }
            reverbNode.wetDryMix = 100.0
            reverbSendMixer.outputVolume = (liveReverbMix / 100.0) * 0.65
        case .trioEletrico:
            reverbNode.bypass = false
            if lastLoadedReverbMode != .trioEletrico {
                reverbNode.loadFactoryPreset(.largeHall2)
                lastLoadedReverbMode = .trioEletrico
            }
            reverbNode.wetDryMix = 100.0
            reverbSendMixer.outputVolume = (liveReverbMix / 100.0) * 0.72
        case .arena:
            reverbNode.bypass = false
            if lastLoadedReverbMode != .arena {
                reverbNode.loadFactoryPreset(.cathedral)
                lastLoadedReverbMode = .arena
            }
            reverbNode.wetDryMix = 100.0
            reverbSendMixer.outputVolume = (min(50.0, liveReverbMix) / 100.0) * 0.68
        }
    }

    func applyPreset(_ preset: EQPreset) {
        activeCustomPresetID = nil
        selectedPreset = preset
        if preset != .custom {
            bandGains = preset.gains
            bassBoostDB = preset.defaultBassBoost
        }
    }

    func applyFlat() {
        eqEnabled = true
        activeCustomPresetID = nil
        selectedPreset = .flat
        bandGains = EQPreset.flat.gains
        bassBoostDB = 0.0
        loudnessEnabled = false
    }

    func setBandGain(index: Int, gain: Float) {
        guard index >= 0 && index < 10 else { return }
        var updated = bandGains
        updated[index] = max(-12.0, min(12.0, gain))
        bandGains = updated
        activeCustomPresetID = nil
        selectedPreset = .custom
    }

    func saveCustomPreset(name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let preset = CustomEQPreset(
            id: UUID().uuidString,
            name: trimmed,
            gains: bandGains,
            bassBoostDB: bassBoostDB,
            loudnessEnabled: loudnessEnabled
        )
        customPresets.append(preset)
        activeCustomPresetID = preset.id
        selectedPreset = .custom
        persistCustomPresets()
    }

    func applyCustomPreset(_ preset: CustomEQPreset) {
        eqEnabled = true
        bandGains = preset.gains
        bassBoostDB = preset.bassBoostDB
        loudnessEnabled = preset.loudnessEnabled
        activeCustomPresetID = preset.id
        selectedPreset = .custom
    }

    func deleteCustomPreset(_ preset: CustomEQPreset) {
        customPresets.removeAll { $0.id == preset.id }
        if activeCustomPresetID == preset.id {
            activeCustomPresetID = nil
        }
        persistCustomPresets()
    }

    private func persistCustomPresets() {
        if let encoded = try? JSONEncoder().encode(customPresets) {
            UserDefaults.standard.set(encoded, forKey: StorageKeys.customPresets)
        }
    }

    var activePresetDisplayName: String {
        if let cid = activeCustomPresetID,
           let custom = customPresets.first(where: { $0.id == cid }) {
            return custom.name
        }
        return selectedPreset.rawValue
    }

    func toggleMute() {
        isMuted.toggle()
    }

    // MARK: - Queue Management ("Tocar a Seguir")
    func playNextInQueue(_ track: Track) {
        if queue.isEmpty {
            play(track: track, inQueue: [track])
            return
        }
        let insertIndex = min(queue.count, currentIndex + 1)
        queue.insert(track, at: insertIndex)
        showQueueToast("Próxima: \(track.title)")
    }

    func playFromQueue(at index: Int) {
        guard index >= 0 && index < queue.count else { return }
        currentIndex = index
        loadAndStart(track: queue[index], startAt: 0)
    }

    func removeFromQueue(at offsets: IndexSet) {
        for idx in offsets.sorted(by: >) {
            guard idx != currentIndex && idx < queue.count else { continue }
            queue.remove(at: idx)
            if idx < currentIndex {
                currentIndex -= 1
            }
        }
    }

    func moveQueueItems(from source: IndexSet, to destination: Int) {
        let currentID = currentTrack?.id
        queue.move(fromOffsets: source, toOffset: destination)
        if let cid = currentID, let newIdx = queue.firstIndex(where: { $0.id == cid }) {
            currentIndex = newIdx
        }
    }

    private func showQueueToast(_ message: String) {
        queueToastMessage = message
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) { [weak self] in
            if self?.queueToastMessage == message {
                self?.queueToastMessage = nil
            }
        }
    }

    // MARK: - Sleep Timer (Auto Pause with Smooth Fade-Out)
    func setSleepTimer(minutes: Int) {
        sleepFadeMultiplier = 1.0
        applyVolumeGain()
        sleepTimerRemaining = minutes > 0 ? TimeInterval(minutes * 60) : 0
    }

    // MARK: - Playback Controls
    func play(track: Track, inQueue newQueue: [Track]) {
        queue = newQueue
        currentIndex = newQueue.firstIndex(of: track) ?? 0
        loadAndStart(track: track, startAt: 0)
    }

    func togglePlayPause() {
        if isPlaying {
            pause()
        } else {
            resumeOrStart()
        }
    }

    func pause(clearInterruptionFlag: Bool = true) {
        if clearInterruptionFlag {
            wasPlayingBeforeInterruption = false
        }
        guard isPlaying else { return }
        currentTime = computeElapsedSeconds()
        playerNode.pause()
        isPlaying = false
        isPausedWithScheduledBuffer = true
        // Instant visual meter drop on pause
        smoothLeft = 0; smoothRight = 0; peakLeft = 0; peakRight = 0
        meterStore.reset()
        saveLastSession()
        syncNowPlaying()
    }

    func resumeOrStart() {
        if currentTrack == nil {
            if let firstFolder = libraryManager?.folders.first,
               let firstTrack = firstFolder.tracks.first {
                play(track: firstTrack, inQueue: firstFolder.tracks)
            }
            return
        }

        // Fast-path (<1ms): only resume already-scheduled buffer if AVAudioEngine is STILL running.
        // If iOS stopped the engine while paused in background, scheduled segments are cleared and MUST be re-scheduled!
        if isPausedWithScheduledBuffer && audioFile != nil && engine.isRunning {
            playerNode.play()
            isPlaying = true
            isPausedWithScheduledBuffer = false
            syncNowPlaying()
            return
        }

        if audioFile != nil {
            seekFrameOffset = AVAudioFramePosition(currentTime * fileSampleRate)
            isPausedWithScheduledBuffer = false
            ensureEngineRunning()
            scheduleFromCurrentOffset(autoplay: true)
            syncNowPlaying()
        } else if let track = currentTrack {
            loadAndStart(track: track, startAt: currentTime)
        }
    }

    func nextTrack() {
        guard !queue.isEmpty else { return }
        if isShuffle && queue.count > 1 {
            var randomIdx = currentIndex
            while randomIdx == currentIndex {
                randomIdx = Int.random(in: 0..<queue.count)
            }
            currentIndex = randomIdx
        } else {
            let nextIdx = currentIndex + 1
            if nextIdx < queue.count {
                currentIndex = nextIdx
            } else if repeatMode == .all {
                currentIndex = 0
            } else {
                stopPlayback()
                return
            }
        }
        loadAndStart(track: queue[currentIndex], startAt: 0)
    }

    func previousTrack() {
        guard !queue.isEmpty else { return }
        if currentTime > 3.0 {
            seek(to: 0)
            return
        }
        if currentIndex > 0 {
            currentIndex -= 1
        } else if repeatMode == .all {
            currentIndex = queue.count - 1
        } else {
            seek(to: 0)
            return
        }
        loadAndStart(track: queue[currentIndex], startAt: 0)
    }

    func seek(to seconds: TimeInterval) {
        guard audioFile != nil else { return }
        let clamped = max(0, min(duration, seconds))
        currentTime = clamped
        seekFrameOffset = AVAudioFramePosition(clamped * fileSampleRate)
        isPausedWithScheduledBuffer = false
        let shouldContinuePlaying = isPlaying
        scheduleFromCurrentOffset(autoplay: shouldContinuePlaying)
        saveLastSession()
        syncNowPlaying()
    }

    // MARK: - Remember Last Track / Folder / Position
    func saveLastSession() {
        guard let track = currentTrack else { return }
        let defaults = UserDefaults.standard
        defaults.set(track.id, forKey: StorageKeys.lastTrackID)
        defaults.set(track.folderName, forKey: StorageKeys.lastFolderID)
        defaults.set(currentTime, forKey: StorageKeys.lastPosition)
    }

    /// Restores the last played track, folder queue, and timestamp cleanly (paused, ready to resume).
    func restoreLastSessionIfNeeded(from folders: [MusicFolder]) {
        guard !hasRestoredSession, currentTrack == nil else { return }
        let defaults = UserDefaults.standard
        guard let savedTrackID = defaults.string(forKey: StorageKeys.lastTrackID) else { return }
        let savedPosition = defaults.double(forKey: StorageKeys.lastPosition)

        for folder in folders {
            if let idx = folder.tracks.firstIndex(where: { $0.id == savedTrackID }) {
                hasRestoredSession = true
                queue = folder.tracks
                currentIndex = idx
                preparePausedTrack(track: folder.tracks[idx], startAt: savedPosition)
                return
            }
        }
    }

    private func preparePausedTrack(track: Track, startAt seconds: TimeInterval) {
        playbackGeneration += 1
        playerNode.stop()
        releaseActiveSecurityScope()

        if track.url.startAccessingSecurityScopedResource() {
            activeSecurityURL = track.url
        }

        if let file = try? AVAudioFile(forReading: track.url) {
            audioFile = file
            fileSampleRate = file.processingFormat.sampleRate
            fileTotalFrames = file.length
            duration = Double(fileTotalFrames) / max(1.0, fileSampleRate)
            currentAudioFormatLabel = Self.buildFormatBadge(url: track.url, format: file.fileFormat)
            currentTrack = track
            currentArtworkImage = track.artworkData.flatMap { UIImage(data: $0) }
            currentTime = max(0, min(duration, seconds))
            seekFrameOffset = AVAudioFramePosition(currentTime * fileSampleRate)
            reconnectPlayerNodeIfNeeded(format: file.processingFormat)
            isPlaying = false
            enrichCurrentTrackMetadata(track)
            syncNowPlaying()
        } else {
            currentTrack = track
            currentArtworkImage = track.artworkData.flatMap { UIImage(data: $0) }
            currentTime = max(0, seconds)
            duration = track.duration
            enrichCurrentTrackMetadata(track)
        }
    }

    private func reconnectPlayerNodeIfNeeded(format: AVAudioFormat) {
        if let existing = connectedPlayerFormat, existing.isEqual(format) {
            return
        }
        // Briefly pause engine when changing node format to prevent CoreAudio graph-lock stalls.
        let wasRunning = engine.isRunning
        if wasRunning {
            engine.pause()
        }
        engine.disconnectNodeOutput(playerNode)
        engine.connect(playerNode, to: inputMixer, format: format)
        connectedPlayerFormat = format
        if wasRunning {
            try? engine.start()
        }
    }

    private func enrichCurrentTrackMetadata(_ track: Track) {
        libraryManager?.loadRichMetadata(for: track) { [weak self] enriched in
            guard let self = self, self.currentTrack?.id == enriched.id else { return }
            self.currentTrack = enriched
            self.currentArtworkImage = enriched.artworkData.flatMap { UIImage(data: $0) }
            if self.duration <= 0 && enriched.duration > 0 {
                self.duration = enriched.duration
            }
            self.syncNowPlaying()
        }
    }

    func toggleShuffle() {
        isShuffle.toggle()
    }

    func cycleRepeatMode() {
        repeatMode = repeatMode.next
    }

    // MARK: - Folder Switching (Pioneer FOLDER - / +)
    func nextFolder() {
        switchFolder(step: 1)
    }

    func previousFolder() {
        switchFolder(step: -1)
    }

    private func switchFolder(step: Int) {
        guard let folders = libraryManager?.folders, !folders.isEmpty else { return }

        let currentFolderIdx: Int
        if let current = currentTrack,
           let match = folders.firstIndex(where: { folder in
               folder.tracks.contains(where: { $0.id == current.id }) || folder.name == current.folderName
           }) {
            currentFolderIdx = match
        } else {
            currentFolderIdx = step > 0 ? -1 : 0
        }

        let count = folders.count
        let targetIdx = ((currentFolderIdx + step) % count + count) % count
        let targetFolder = folders[targetIdx]
        guard let firstTrack = targetFolder.tracks.first else { return }

        play(track: firstTrack, inQueue: targetFolder.tracks)
        showQueueToast("📁 \(targetFolder.name)")
    }

    private func stopPlayback() {
        playbackGeneration += 1
        playerNode.stop()
        isPlaying = false
        isPausedWithScheduledBuffer = false
        currentTime = 0
        seekFrameOffset = 0
        syncNowPlaying()
    }

    // MARK: - Internal Scheduling
    private func loadAndStart(track: Track, startAt seconds: TimeInterval) {
        playbackGeneration += 1
        isPausedWithScheduledBuffer = false
        playerNode.stop()
        releaseActiveSecurityScope()

        if track.url.startAccessingSecurityScopedResource() {
            activeSecurityURL = track.url
        }

        do {
            let file = try AVAudioFile(forReading: track.url)
            audioFile = file
            fileSampleRate = file.processingFormat.sampleRate
            fileTotalFrames = file.length
            duration = Double(fileTotalFrames) / max(1.0, fileSampleRate)
            currentAudioFormatLabel = Self.buildFormatBadge(url: track.url, format: file.fileFormat)
            currentTrack = track
            currentArtworkImage = track.artworkData.flatMap { UIImage(data: $0) }
            currentTime = max(0, min(duration, seconds))
            seekFrameOffset = AVAudioFramePosition(currentTime * fileSampleRate)
            lastError = nil

            // Only reconnect playerNode if the audio format changed (avoids stalling a running AVAudioEngine).
            reconnectPlayerNodeIfNeeded(format: file.processingFormat)

            ensureEngineRunning()
            scheduleFromCurrentOffset(autoplay: true)
            saveLastSession()
            enrichCurrentTrackMetadata(track)
            syncNowPlaying()
        } catch {
            audioFile = nil
            currentArtworkImage = nil
            isPlaying = false
            lastError = "Não foi possível abrir \"\(track.title)\": \(error.localizedDescription)"
        }
    }

    private func scheduleFromCurrentOffset(autoplay: Bool) {
        guard let file = audioFile else { return }

        playbackGeneration += 1
        let gen = playbackGeneration

        playerNode.stop()

        let remainingFrames = max(0, fileTotalFrames - seekFrameOffset)
        guard remainingFrames > 0 else {
            handleTrackFinished()
            return
        }

        playerNode.scheduleSegment(
            file,
            startingFrame: seekFrameOffset,
            frameCount: AVAudioFrameCount(remainingFrames),
            at: nil,
            completionCallbackType: .dataPlayedBack
        ) { [weak self] _ in
            DispatchQueue.main.async {
                guard let self = self, self.playbackGeneration == gen else { return }
                self.handleTrackFinished()
            }
        }

        if autoplay {
            ensureEngineRunning()
            playerNode.play()
            isPlaying = true
            isPausedWithScheduledBuffer = false
        } else {
            isPlaying = false
            isPausedWithScheduledBuffer = true
        }
    }

    private func handleTrackFinished() {
        if repeatMode == .one, let track = currentTrack {
            loadAndStart(track: track, startAt: 0)
            return
        }
        nextTrack()
    }

    private func ensureEngineRunning() {
        do {
            try AVAudioSession.sharedInstance().setActive(true)
            if !engine.isRunning {
                installVUMeterTap()
                engine.prepare()
                try engine.start()
                applyVolumeGain()
                applyEqualizerSettings()
                applyLiveReverbSettings()
            }
        } catch {
            lastError = "Erro ao iniciar áudio: \(error.localizedDescription)"
        }
    }

    private static func buildFormatBadge(url: URL, format: AVAudioFormat) -> String {
        let ext = url.pathExtension.uppercased()
        let khz = format.sampleRate / 1000.0
        let rateStr = khz.truncatingRemainder(dividingBy: 1) == 0
            ? String(format: "%.0f kHz", khz)
            : String(format: "%.1f kHz", khz)
        let isLossless = ["FLAC", "WAV", "AIFF", "AIF", "ALAC"].contains(ext)
        return isLossless ? "\(ext) • \(rateStr) • HI-FI" : "\(ext) • \(rateStr)"
    }

    private func releaseActiveSecurityScope() {
        if let url = activeSecurityURL {
            url.stopAccessingSecurityScopedResource()
            activeSecurityURL = nil
        }
    }

    // MARK: - Progress Timer & Now Playing
    private func startProgressTimer() {
        progressTimer?.invalidate()
        let timer = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
            guard let self = self else { return }

            self.meterLock.lock()
            let inForeground = self.isAppInForeground
            self.meterLock.unlock()

            if self.isPlaying {
                let elapsed = min(self.duration, self.computeElapsedSeconds())
                if inForeground {
                    self.currentTime = elapsed
                }
                self.sessionSaveTickCounter += 1
                if self.sessionSaveTickCounter >= 12 {
                    self.sessionSaveTickCounter = 0
                    self.currentTime = elapsed
                    self.saveLastSession()
                }
            } else if inForeground && (self.smoothLeft > 0.004 || self.smoothRight > 0.004 || self.peakLeft > 0.004 || self.peakRight > 0.004) {
                self.smoothLeft *= 0.65
                self.smoothRight *= 0.65
                self.peakLeft *= 0.78
                self.peakRight *= 0.78
                self.meterStore.snapshot = AudioMeterSnapshot(
                    leftLevel: self.smoothLeft,
                    rightLevel: self.smoothRight,
                    leftPeak: self.peakLeft,
                    rightPeak: self.peakRight,
                    spectrumBands: Array(repeating: 0.0, count: 20)
                )
            }

            // Sleep Timer countdown with 3-second smooth fade-out
            if self.sleepTimerRemaining > 0 {
                self.sleepTimerRemaining = max(0, self.sleepTimerRemaining - 0.25)
                if self.sleepTimerRemaining <= 3.0 && self.sleepTimerRemaining > 0 {
                    self.sleepFadeMultiplier = Float(self.sleepTimerRemaining / 3.0)
                    self.applyVolumeGain()
                } else if self.sleepTimerRemaining == 0 {
                    self.pause()
                    self.sleepFadeMultiplier = 1.0
                    self.applyVolumeGain()
                }
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        progressTimer = timer
    }

    private func computeElapsedSeconds() -> TimeInterval {
        guard let nodeTime = playerNode.lastRenderTime,
              let playerTime = playerNode.playerTime(forNodeTime: nodeTime) else {
            return currentTime
        }
        let playedFrames = seekFrameOffset + playerTime.sampleTime
        return max(0, Double(playedFrames) / max(1.0, fileSampleRate))
    }

    private func wireRemoteControls() {
        nowPlaying.onPlay = { [weak self] in
            DispatchQueue.main.async { self?.resumeOrStart() }
        }
        nowPlaying.onPause = { [weak self] in
            DispatchQueue.main.async { self?.pause() }
        }
        nowPlaying.onToggle = { [weak self] in
            DispatchQueue.main.async { self?.togglePlayPause() }
        }
        nowPlaying.onNext = { [weak self] in
            DispatchQueue.main.async { self?.nextTrack() }
        }
        nowPlaying.onPrevious = { [weak self] in
            DispatchQueue.main.async { self?.previousTrack() }
        }
        nowPlaying.onSeek = { [weak self] position in
            DispatchQueue.main.async { self?.seek(to: position) }
        }
        nowPlaying.registerRemoteCommands()
    }

    private func syncNowPlaying() {
        nowPlaying.updateMetadata(
            track: currentTrack,
            artworkImage: currentArtworkImage,
            elapsed: currentTime,
            duration: duration,
            isPlaying: isPlaying
        )
    }

    // MARK: - Interruptions, Camera Hardware Reconfig & Bluetooth Route Changes
    private func observeAudioSessionNotifications() {
        let nc = NotificationCenter.default
        nc.addObserver(
            self,
            selector: #selector(handleAudioInterruption(_:)),
            name: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance()
        )
        nc.addObserver(
            self,
            selector: #selector(handleRouteChange(_:)),
            name: AVAudioSession.routeChangeNotification,
            object: AVAudioSession.sharedInstance()
        )
        // Camera opening / recording changes hardware audio format and stops AVAudioEngine;
        // listening here lets PIGPLAYER restart seamlessly without dropping playback.
        nc.addObserver(
            self,
            selector: #selector(handleEngineConfigurationChange(_:)),
            name: .AVAudioEngineConfigurationChange,
            object: engine
        )
        // Pause all UI meter dispatches while the iPhone screen is locked or app is in background
        // so zero DispatchQueue.main.async blocks can ever pile up and freeze the UI!
        nc.addObserver(
            self,
            selector: #selector(handleAppDidEnterBackground),
            name: UIApplication.didEnterBackgroundNotification,
            object: nil
        )
        nc.addObserver(
            self,
            selector: #selector(handleAppWillEnterForeground),
            name: UIApplication.willEnterForegroundNotification,
            object: nil
        )
    }

    @objc private func handleAppDidEnterBackground() {
        meterLock.lock()
        isAppInForeground = false
        meterLock.unlock()
    }

    @objc private func handleAppWillEnterForeground() {
        meterLock.lock()
        isAppInForeground = true
        meterDispatchPending = false
        lastMeterDispatchTime = 0
        meterLock.unlock()

        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            if self.isPlaying {
                self.currentTime = min(self.duration, self.computeElapsedSeconds())
            }
        }
    }

    @objc private func handleEngineConfigurationChange(_ notification: Notification) {
        DispatchQueue.main.async {
            let shouldKeepPlaying = self.isPlaying || self.wasPlayingBeforeInterruption
            // Never activate AVAudioSession or start AVAudioEngine while paused in background
            // (e.g. when sending a WhatsApp voice message without having pressed Play).
            guard shouldKeepPlaying else {
                self.isPausedWithScheduledBuffer = false
                return
            }

            self.configureAudioSession()
            self.installVUMeterTap()

            if !self.engine.isRunning {
                self.engine.prepare()
                try? self.engine.start()
            }

            // Re-assert bypass & aux send state after CoreAudio hardware reconfiguration
            self.applyVolumeGain()
            self.applyEqualizerSettings()
            self.applyLiveReverbSettings()

            if self.audioFile != nil {
                self.seekFrameOffset = AVAudioFramePosition(self.currentTime * self.fileSampleRate)
                self.isPausedWithScheduledBuffer = false
                self.scheduleFromCurrentOffset(autoplay: true)
                self.wasPlayingBeforeInterruption = false
                self.syncNowPlaying()
            }
        }
    }

    @objc private func handleAudioInterruption(_ notification: Notification) {
        guard let info = notification.userInfo,
              let typeRaw = info[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: typeRaw) else {
            return
        }
        DispatchQueue.main.async {
            switch type {
            case .began:
                self.wasPlayingBeforeInterruption = self.isPlaying
                if self.isPlaying {
                    self.pause(clearInterruptionFlag: false)
                }
            case .ended:
                let wasPlaying = self.wasPlayingBeforeInterruption
                self.wasPlayingBeforeInterruption = false

                // NEVER auto-start music if PIGPLAYER was paused or never started before the interruption!
                guard wasPlaying else { return }

                let shouldResumeFlag: Bool
                if let optionsRaw = info[AVAudioSessionInterruptionOptionKey] as? UInt {
                    shouldResumeFlag = AVAudioSession.InterruptionOptions(rawValue: optionsRaw).contains(.shouldResume)
                } else {
                    shouldResumeFlag = false
                }

                if shouldResumeFlag {
                    self.configureAudioSession()
                    self.installVUMeterTap()
                    if !self.engine.isRunning {
                        self.engine.prepare()
                        try? self.engine.start()
                    }
                    self.applyVolumeGain()
                    self.applyEqualizerSettings()
                    self.applyLiveReverbSettings()
                    self.resumeOrStart()
                }
            @unknown default:
                break
            }
        }
    }

    @objc private func handleRouteChange(_ notification: Notification) {
        guard let info = notification.userInfo,
              let reasonRaw = info[AVAudioSessionRouteChangeReasonKey] as? UInt,
              let reason = AVAudioSession.RouteChangeReason(rawValue: reasonRaw) else {
            return
        }
        if reason == .oldDeviceUnavailable {
            DispatchQueue.main.async {
                self.pause()
            }
        }
    }
}
