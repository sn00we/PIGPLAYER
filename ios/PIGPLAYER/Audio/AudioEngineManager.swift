import AVFoundation
import AudioToolbox
import Combine
import Foundation
import UIKit

/// Core audio processor for PIGPLAYER: playback, 10-band graphic EQ + bass boost,
/// dB fader with peak limiter, real-time stereo L/R VU metering, and lock-screen integration.
final class AudioEngineManager: ObservableObject {
    // MARK: - Playback State
    @Published var currentTrack: Track?
    @Published var queue: [Track] = []
    @Published var currentIndex: Int = 0
    @Published var isPlaying: Bool = false
    @Published var currentTime: TimeInterval = 0
    @Published var duration: TimeInterval = 0
    @Published var isShuffle: Bool = false
    @Published var repeatMode: RepeatMode = .all
    @Published var lastError: String?

    // MARK: - Mixer & Metering State
    /// Gain in decibels from -40 dB to +15 dB.
    @Published var faderDB: Float = 0.0 {
        didSet {
            let clamped = max(-40.0, min(15.0, faderDB))
            if clamped != faderDB {
                faderDB = clamped
                return
            }
            UserDefaults.standard.set(faderDB, forKey: StorageKeys.faderDB)
            applyFaderGain()
        }
    }

    @Published var isMuted: Bool = false {
        didSet { applyFaderGain() }
    }

    /// Normalized stereo output levels (0.0 ... 1.0) and peak-hold levels for the LED VU Meter.
    @Published var leftLevel: Float = 0.0
    @Published var rightLevel: Float = 0.0
    @Published var leftPeak: Float = 0.0
    @Published var rightPeak: Float = 0.0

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

    @Published var antiClipEnabled: Bool = true {
        didSet {
            UserDefaults.standard.set(antiClipEnabled, forKey: StorageKeys.antiClip)
            peakLimiter.bypass = !antiClipEnabled
        }
    }

    @Published var vuMeterStyle: VUMeterStyle = .fireAmber {
        didSet {
            UserDefaults.standard.set(vuMeterStyle.rawValue, forKey: StorageKeys.vuStyle)
        }
    }

    @Published var keepScreenAwake: Bool = true {
        didSet {
            UserDefaults.standard.set(keepScreenAwake, forKey: StorageKeys.keepAwake)
            DispatchQueue.main.async {
                UIApplication.shared.isIdleTimerDisabled = self.keepScreenAwake
            }
        }
    }

    // MARK: - Private Audio Graph
    private let engine = AVAudioEngine()
    private let playerNode = AVAudioPlayerNode()
    private let inputMixer = AVAudioMixerNode()
    private let eqNode = AVAudioUnitEQ(numberOfBands: 11)
    private let faderMixer = AVAudioMixerNode()
    private let peakLimiter: AVAudioUnitEffect
    private let meterMixer = AVAudioMixerNode()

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

    private weak var libraryManager: FolderLibraryManager?
    private let nowPlaying = NowPlayingController()

    private enum StorageKeys {
        static let faderDB = "pig_fader_db"
        static let eqEnabled = "pig_eq_enabled"
        static let eqPreset = "pig_eq_preset"
        static let eqBands = "pig_eq_bands"
        static let bassBoost = "pig_bass_boost"
        static let antiClip = "pig_anti_clip"
        static let vuStyle = "pig_vu_style"
        static let keepAwake = "pig_keep_awake"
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
        if defaults.object(forKey: StorageKeys.faderDB) != nil {
            faderDB = defaults.float(forKey: StorageKeys.faderDB)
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
        if defaults.object(forKey: StorageKeys.antiClip) != nil {
            antiClipEnabled = defaults.bool(forKey: StorageKeys.antiClip)
        }
        if let rawStyle = defaults.string(forKey: StorageKeys.vuStyle),
           let parsedStyle = VUMeterStyle(rawValue: rawStyle) {
            vuMeterStyle = parsedStyle
        }
        if defaults.object(forKey: StorageKeys.keepAwake) != nil {
            keepScreenAwake = defaults.bool(forKey: StorageKeys.keepAwake)
        }
        DispatchQueue.main.async {
            UIApplication.shared.isIdleTimerDisabled = self.keepScreenAwake
        }
    }

    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .default, options: [])
            try session.setActive(true)
        } catch {
            lastError = "Falha na sessão de áudio: \(error.localizedDescription)"
        }
    }

    private func buildAudioGraph() {
        engine.attach(playerNode)
        engine.attach(inputMixer)
        engine.attach(eqNode)
        engine.attach(faderMixer)
        engine.attach(peakLimiter)
        engine.attach(meterMixer)

        // Configure 10 graphic EQ bands + 1 dedicated low-shelf bass boost band.
        for index in 0..<10 {
            let band = eqNode.bands[index]
            band.filterType = .parametric
            band.frequency = EQPreset.frequencies[index]
            band.bandwidth = 1.0
            band.gain = bandGains[index]
            band.bypass = false
        }

        let subBand = eqNode.bands[10]
        subBand.filterType = .lowShelf
        subBand.frequency = 70.0
        subBand.gain = bassBoostDB
        subBand.bypass = false

        let stereoFormat = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 2)

        // inputMixer automatically handles sample-rate / channel conversion from any audio file.
        engine.connect(playerNode, to: inputMixer, format: stereoFormat)
        engine.connect(inputMixer, to: eqNode, format: stereoFormat)
        engine.connect(eqNode, to: faderMixer, format: stereoFormat)
        engine.connect(faderMixer, to: peakLimiter, format: stereoFormat)
        engine.connect(peakLimiter, to: meterMixer, format: stereoFormat)
        engine.connect(meterMixer, to: engine.mainMixerNode, format: stereoFormat)

        peakLimiter.bypass = !antiClipEnabled
        applyFaderGain()
        applyEqualizerSettings()
        installVUMeterTap()

        engine.prepare()
        try? engine.start()
    }

    private func installVUMeterTap() {
        meterMixer.removeTap(onBus: 0)
        meterMixer.installTap(onBus: 0, bufferSize: 1024, format: nil) { [weak self] buffer, _ in
            guard let self = self else { return }
            let frameLength = Int(buffer.frameLength)
            guard frameLength > 0, let channelData = buffer.floatChannelData else { return }

            let channels = Int(buffer.format.channelCount)
            let leftRMS = Self.computeRMS(samples: channelData[0], count: frameLength)
            let rightRMS: Float
            if channels > 1 {
                rightRMS = Self.computeRMS(samples: channelData[1], count: frameLength)
            } else {
                rightRMS = leftRMS
            }

            let leftNorm = Self.rmsToNormalizedMeter(leftRMS)
            let rightNorm = Self.rmsToNormalizedMeter(rightRMS)

            DispatchQueue.main.async {
                if !self.isPlaying || self.isMuted {
                    self.leftLevel = max(0, self.leftLevel * 0.72)
                    self.rightLevel = max(0, self.rightLevel * 0.72)
                    self.leftPeak = max(0, self.leftPeak * 0.85)
                    self.rightPeak = max(0, self.rightPeak * 0.85)
                } else {
                    self.leftLevel = Self.smoothLevel(current: self.leftLevel, target: leftNorm)
                    self.rightLevel = Self.smoothLevel(current: self.rightLevel, target: rightNorm)
                    self.updatePeakHold(level: self.leftLevel, peak: &self.leftPeak, holdTicks: &self.leftPeakHoldTicks)
                    self.updatePeakHold(level: self.rightLevel, peak: &self.rightPeak, holdTicks: &self.rightPeakHoldTicks)
                }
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

    // MARK: - Gain & Equalizer
    private func applyFaderGain() {
        if isMuted {
            faderMixer.outputVolume = 0.0
        } else if faderDB <= -39.9 {
            faderMixer.outputVolume = 0.0
        } else {
            // Exact dB to linear gain conversion (-40 dB to +10 dB).
            faderMixer.outputVolume = powf(10.0, faderDB / 20.0)
        }
    }

    private func applyEqualizerSettings() {
        eqNode.bypass = !eqEnabled
        guard bandGains.count == 10 else { return }
        for idx in 0..<10 {
            eqNode.bands[idx].gain = bandGains[idx]
        }
        eqNode.bands[10].gain = bassBoostDB
    }

    func applyPreset(_ preset: EQPreset) {
        selectedPreset = preset
        if preset != .custom {
            bandGains = preset.gains
            bassBoostDB = preset.defaultBassBoost
        }
    }

    func applyFlat() {
        eqEnabled = true
        selectedPreset = .flat
        bandGains = EQPreset.flat.gains
        bassBoostDB = 0.0
    }

    func setBandGain(index: Int, gain: Float) {
        guard index >= 0 && index < 10 else { return }
        var updated = bandGains
        updated[index] = max(-12.0, min(12.0, gain))
        bandGains = updated
        selectedPreset = .custom
    }

    func toggleMute() {
        isMuted.toggle()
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

    func pause() {
        guard isPlaying else { return }
        currentTime = computeElapsedSeconds()
        seekFrameOffset = AVAudioFramePosition(currentTime * fileSampleRate)
        playerNode.pause()
        isPlaying = false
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

        ensureEngineRunning()
        if audioFile != nil {
            if playerNode.isPlaying {
                isPlaying = true
            } else {
                scheduleFromCurrentOffset(autoplay: true)
            }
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
            currentTrack = track
            currentTime = max(0, min(duration, seconds))
            seekFrameOffset = AVAudioFramePosition(currentTime * fileSampleRate)
            engine.disconnectNodeOutput(playerNode)
            engine.connect(playerNode, to: inputMixer, format: file.processingFormat)
            isPlaying = false
            enrichCurrentTrackMetadata(track)
            syncNowPlaying()
        } else {
            currentTrack = track
            currentTime = max(0, seconds)
            duration = track.duration
            enrichCurrentTrackMetadata(track)
        }
    }

    private func enrichCurrentTrackMetadata(_ track: Track) {
        libraryManager?.loadRichMetadata(for: track) { [weak self] enriched in
            guard let self = self, self.currentTrack?.id == enriched.id else { return }
            self.currentTrack = enriched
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

    private func stopPlayback() {
        playbackGeneration += 1
        playerNode.stop()
        isPlaying = false
        currentTime = 0
        seekFrameOffset = 0
        syncNowPlaying()
    }

    // MARK: - Internal Scheduling
    private func loadAndStart(track: Track, startAt seconds: TimeInterval) {
        playbackGeneration += 1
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
            currentTrack = track
            currentTime = max(0, min(duration, seconds))
            seekFrameOffset = AVAudioFramePosition(currentTime * fileSampleRate)
            lastError = nil

            // Reconnect playerNode using this file's native format; inputMixer converts cleanly to stereo.
            engine.disconnectNodeOutput(playerNode)
            engine.connect(playerNode, to: inputMixer, format: file.processingFormat)

            ensureEngineRunning()
            scheduleFromCurrentOffset(autoplay: true)
            saveLastSession()
            enrichCurrentTrackMetadata(track)
            syncNowPlaying()
        } catch {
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
        } else {
            isPlaying = false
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
                engine.prepare()
                try engine.start()
            }
        } catch {
            lastError = "Erro ao iniciar áudio: \(error.localizedDescription)"
        }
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
        progressTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            if self.isPlaying {
                self.currentTime = min(self.duration, self.computeElapsedSeconds())
                self.sessionSaveTickCounter += 1
                if self.sessionSaveTickCounter >= 12 {
                    self.sessionSaveTickCounter = 0
                    self.saveLastSession()
                }
            } else if self.leftLevel > 0.001 || self.rightLevel > 0.001 || self.leftPeak > 0.001 || self.rightPeak > 0.001 {
                self.leftLevel *= 0.65
                self.rightLevel *= 0.65
                self.leftPeak *= 0.78
                self.rightPeak *= 0.78
            }
        }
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
            elapsed: currentTime,
            duration: duration,
            isPlaying: isPlaying
        )
    }

    // MARK: - Interruptions & Bluetooth Route Changes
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
                self.pause()
            case .ended:
                if let optionsRaw = info[AVAudioSessionInterruptionOptionKey] as? UInt {
                    let options = AVAudioSession.InterruptionOptions(rawValue: optionsRaw)
                    if options.contains(.shouldResume) {
                        self.resumeOrStart()
                    }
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
