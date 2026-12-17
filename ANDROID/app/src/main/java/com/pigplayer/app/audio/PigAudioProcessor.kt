package com.pigplayer.app.audio

import androidx.media3.common.C
import androidx.media3.common.audio.AudioProcessor
import androidx.media3.common.audio.BaseAudioProcessor
import androidx.media3.common.util.UnstableApi
import com.pigplayer.app.model.EQPreset
import com.pigplayer.app.model.LiveReverbMode
import java.nio.ByteBuffer
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.exp
import kotlin.math.ln
import kotlin.math.log10
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.sin
import kotlin.math.sqrt

/**
 * Real-time stereo PCM DSP processor running directly inside ExoPlayer's audio sink.
 *
 * Guarantees identical Hi-Fi quality on EVERY Android phone, tablet, and car head-unit:
 * - True Bypass in FLAT (zero phase shift)
 * - 10-band Peaking EQ + 60 Hz Bass Boost + calibrated Loudness (+4/+3 dB) + 30 Hz Sub-sonic HPF
 * - Dynamic Auto-Headroom (keeps voices crystal clear, never hoarse)
 * - Parallel Aux Send Live Stage / Trio Elétrico / Arena stereo reverb (ZERO echo bleed in OFF)
 * - Clean 0%..100% Master Volume strictly capped at 0 dB + 0 ms instant MUTE
 * - Transparent studio Peak Limiter (engaged only when EQ/Bass/Loudness boosts > 0 dB)
 * - Real 60fps stereo L/R RMS VU meter + optional 20-band Radix-2 FFT spectrum (no mic permission needed)
 */
@UnstableApi
class PigAudioProcessor : BaseAudioProcessor() {

    private class Biquad {
        @Volatile var enabled = false
        var b0 = 1.0; var b1 = 0.0; var b2 = 0.0
        var a1 = 0.0; var a2 = 0.0
        var x1L = 0.0; var x2L = 0.0; var y1L = 0.0; var y2L = 0.0
        var x1R = 0.0; var x2R = 0.0; var y1R = 0.0; var y2R = 0.0

        fun resetState() {
            x1L = 0.0; x2L = 0.0; y1L = 0.0; y2L = 0.0
            x1R = 0.0; x2R = 0.0; y1R = 0.0; y2R = 0.0
        }

        fun setPeaking(sampleRate: Double, freq: Double, q: Double, gainDb: Double) {
            if (abs(gainDb) < 0.05 || freq >= sampleRate * 0.46) {
                enabled = false
                return
            }
            val a = 10.0.pow(gainDb / 40.0)
            val w0 = 2.0 * PI * freq / sampleRate
            val cosW0 = cos(w0)
            val alpha = sin(w0) / (2.0 * q)
            val a0 = 1.0 + alpha / a
            b0 = (1.0 + alpha * a) / a0
            b1 = (-2.0 * cosW0) / a0
            b2 = (1.0 - alpha * a) / a0
            a1 = (-2.0 * cosW0) / a0
            a2 = (1.0 - alpha / a) / a0
            enabled = true
        }

        fun setLowShelf(sampleRate: Double, freq: Double, gainDb: Double) {
            if (abs(gainDb) < 0.05) {
                enabled = false
                return
            }
            val a = 10.0.pow(gainDb / 40.0)
            val w0 = 2.0 * PI * freq / sampleRate
            val cosW0 = cos(w0)
            val sinW0 = sin(w0)
            val sqrtA2 = 2.0 * sqrt(a) * sinW0 / sqrt(2.0)
            val a0 = (a + 1.0) + (a - 1.0) * cosW0 + sqrtA2
            b0 = (a * ((a + 1.0) - (a - 1.0) * cosW0 + sqrtA2)) / a0
            b1 = (2.0 * a * ((a - 1.0) - (a + 1.0) * cosW0)) / a0
            b2 = (a * ((a + 1.0) - (a - 1.0) * cosW0 - sqrtA2)) / a0
            a1 = (-2.0 * ((a - 1.0) + (a + 1.0) * cosW0)) / a0
            a2 = ((a + 1.0) + (a - 1.0) * cosW0 - sqrtA2) / a0
            enabled = true
        }

        fun setHighShelf(sampleRate: Double, freq: Double, gainDb: Double) {
            if (abs(gainDb) < 0.05 || freq >= sampleRate * 0.46) {
                enabled = false
                return
            }
            val a = 10.0.pow(gainDb / 40.0)
            val w0 = 2.0 * PI * freq / sampleRate
            val cosW0 = cos(w0)
            val sinW0 = sin(w0)
            val sqrtA2 = 2.0 * sqrt(a) * sinW0 / sqrt(2.0)
            val a0 = (a + 1.0) - (a - 1.0) * cosW0 + sqrtA2
            b0 = (a * ((a + 1.0) + (a - 1.0) * cosW0 + sqrtA2)) / a0
            b1 = (-2.0 * a * ((a - 1.0) + (a + 1.0) * cosW0)) / a0
            b2 = (a * ((a + 1.0) + (a - 1.0) * cosW0 - sqrtA2)) / a0
            a1 = (2.0 * ((a - 1.0) - (a + 1.0) * cosW0)) / a0
            a2 = ((a + 1.0) - (a - 1.0) * cosW0 - sqrtA2) / a0
            enabled = true
        }

        fun setHighPass(sampleRate: Double, freq: Double, active: Boolean) {
            if (!active) {
                enabled = false
                return
            }
            val w0 = 2.0 * PI * freq / sampleRate
            val cosW0 = cos(w0)
            val alpha = sin(w0) / sqrt(2.0)
            val a0 = 1.0 + alpha
            b0 = ((1.0 + cosW0) / 2.0) / a0
            b1 = (-(1.0 + cosW0)) / a0
            b2 = ((1.0 + cosW0) / 2.0) / a0
            a1 = (-2.0 * cosW0) / a0
            a2 = (1.0 - alpha) / a0
            enabled = true
        }

        fun processL(x: Double): Double {
            if (!enabled) return x
            val y = b0 * x + b1 * x1L + b2 * x2L - a1 * y1L - a2 * y2L
            x2L = x1L; x1L = x; y2L = y1L; y1L = y
            return y
        }

        fun processR(x: Double): Double {
            if (!enabled) return x
            val y = b0 * x + b1 * x1R + b2 * x2R - a1 * y1R - a2 * y2R
            x2R = x1R; x1R = x; y2R = y1R; y1R = y
            return y
        }
    }

    /** Lightweight stereo comb+allpass Schroeder/Freeverb engine for Parallel Aux Send Live Reverb. */
    private class StereoReverb {
        private var sampleRate = 48000
        private var combL = Array(4) { FloatArray(1600) }
        private var combR = Array(4) { FloatArray(1600) }
        private var combIdxL = IntArray(4)
        private var combIdxR = IntArray(4)
        private var lpL = FloatArray(4)
        private var lpR = FloatArray(4)
        private var apL = Array(2) { FloatArray(600) }
        private var apR = Array(2) { FloatArray(600) }
        private var apIdxL = IntArray(2)
        private var apIdxR = IntArray(2)

        private var feedback = 0.78f
        private var damp = 0.35f

        fun configure(sr: Int) {
            sampleRate = sr.coerceAtLeast(8000)
            val scale = sampleRate / 44100.0
            val baseCombs = intArrayOf(1116, 1277, 1422, 1617)
            val baseAps = intArrayOf(225, 556)
            for (i in 0 until 4) {
                combL[i] = FloatArray((baseCombs[i] * scale).toInt().coerceAtLeast(64))
                combR[i] = FloatArray(((baseCombs[i] + 23) * scale).toInt().coerceAtLeast(64))
            }
            for (i in 0 until 2) {
                apL[i] = FloatArray((baseAps[i] * scale).toInt().coerceAtLeast(32))
                apR[i] = FloatArray(((baseAps[i] + 17) * scale).toInt().coerceAtLeast(32))
            }
            reset()
        }

        fun setMode(mode: LiveReverbMode) {
            when (mode) {
                LiveReverbMode.OFF -> reset()
                LiveReverbMode.STAGE -> { feedback = 0.74f; damp = 0.34f }
                LiveReverbMode.TRIO_ELETRICO -> { feedback = 0.82f; damp = 0.28f }
                LiveReverbMode.ARENA -> { feedback = 0.87f; damp = 0.38f }
            }
        }

        fun reset() {
            for (i in 0 until 4) {
                combL[i].fill(0f); combR[i].fill(0f)
                combIdxL[i] = 0; combIdxR[i] = 0
                lpL[i] = 0f; lpR[i] = 0f
            }
            for (i in 0 until 2) {
                apL[i].fill(0f); apR[i].fill(0f)
                apIdxL[i] = 0; apIdxR[i] = 0
            }
        }

        fun process(inL: Float, inR: Float, out: FloatArray) {
            val monoIn = (inL + inR) * 0.22f
            var accL = 0f
            var accR = 0f
            val fb = feedback
            val d1 = damp
            val d2 = 1f - d1

            for (i in 0 until 4) {
                val bufL = combL[i]
                val idxL = combIdxL[i]
                val yL = bufL[idxL]
                val fL = yL * d2 + lpL[i] * d1
                lpL[i] = fL
                bufL[idxL] = monoIn + fL * fb
                combIdxL[i] = if (idxL + 1 >= bufL.size) 0 else idxL + 1
                accL += yL

                val bufR = combR[i]
                val idxR = combIdxR[i]
                val yR = bufR[idxR]
                val fR = yR * d2 + lpR[i] * d1
                lpR[i] = fR
                bufR[idxR] = monoIn + fR * fb
                combIdxR[i] = if (idxR + 1 >= bufR.size) 0 else idxR + 1
                accR += yR
            }

            var wL = accL * 0.42f
            var wR = accR * 0.42f
            for (i in 0 until 2) {
                val bL = apL[i]
                val iL = apIdxL[i]
                val dL = bL[iL]
                bL[iL] = wL + dL * 0.5f
                wL = dL - wL * 0.5f
                apIdxL[i] = if (iL + 1 >= bL.size) 0 else iL + 1

                val bR = apR[i]
                val iR = apIdxR[i]
                val dR = bR[iR]
                bR[iR] = wR + dR * 0.5f
                wR = dR - wR * 0.5f
                apIdxR[i] = if (iR + 1 >= bR.size) 0 else iR + 1
            }

            out[0] = wL
            out[1] = wR
        }
    }

    // DSP Filter Bank
    private val eqBands = Array(10) { Biquad() }
    private val bassFilter = Biquad()
    private val loudLowFilter = Biquad()
    private val loudHighFilter = Biquad()
    private val subsonicHpf = Biquad()
    private val reverb = StereoReverb()
    private val reverbOut = FloatArray(2)

    // Thread-safe DSP parameters
    private val lock = Any()
    @Volatile private var currentSampleRate = 48000
    @Volatile private var currentChannels = 2

    @Volatile private var volumeLinear = 1.0f
    @Volatile private var isMuted = false
    @Volatile private var sleepFadeMult = 1.0f

    @Volatile private var eqEnabled = true
    @Volatile private var bandGains = FloatArray(10) { 0f }
    @Volatile private var bassBoostDB = 0f
    @Volatile private var loudnessEnabled = false
    @Volatile private var subsonicFilterEnabled = false
    @Volatile private var antiClipEnabled = true

    @Volatile private var isCompletelyFlat = true
    @Volatile private var autoHeadroomLinear = 1.0f
    @Volatile private var limiterEngaged = false

    @Volatile private var reverbMode = LiveReverbMode.OFF
    @Volatile private var reverbWetGain = 0f
    @Volatile private var reverbDryGain = 1f

    // Limiter envelope state
    private var limiterGain = 1.0f
    private var limiterAttackCoeff = 0.01f
    private var limiterReleaseCoeff = 0.0005f

    // Live metering outputs (read by UI at 60fps)
    @Volatile var leftMeterNorm = 0f
        private set
    @Volatile var rightMeterNorm = 0f
        private set
    @Volatile var showSpectrumFFT = false
    @Volatile var spectrumBands = FloatArray(20)
        private set

    // FFT Ring Buffer (512-point Radix-2 Cooley-Tukey)
    private val fftSize = 512
    private val fftRing = FloatArray(fftSize)
    private var fftWriteIdx = 0
    private val hannWindow = FloatArray(fftSize) { i ->
        (0.5 * (1.0 - cos(2.0 * PI * i / (fftSize - 1)))).toFloat()
    }
    private val fftReal = FloatArray(fftSize)
    private val fftImag = FloatArray(fftSize)
    private val smoothBands = FloatArray(20)

    fun updateVolume(volumePercent: Float, muted: Boolean, sleepFade: Float = sleepFadeMult) {
        isMuted = muted
        sleepFadeMult = sleepFade.coerceIn(0f, 1f)
        if (muted || volumePercent <= 0.1f) {
            volumeLinear = 0f
            leftMeterNorm = 0f
            rightMeterNorm = 0f
        } else {
            val db = -40.0 + (volumePercent.coerceIn(0f, 100f) / 100.0) * 40.0
            volumeLinear = min(1.0, 10.0.pow(db / 20.0)).toFloat()
        }
    }

    fun updateEqualizer(
        enabled: Boolean,
        gains: FloatArray,
        bassDB: Float,
        loudness: Boolean,
        subsonic: Boolean,
        antiClip: Boolean
    ) {
        synchronized(lock) {
            eqEnabled = enabled
            bandGains = gains.copyOf(10)
            bassBoostDB = bassDB.coerceIn(0f, 12f)
            loudnessEnabled = loudness
            subsonicFilterEnabled = subsonic
            antiClipEnabled = antiClip
            recomputeFiltersLocked()
        }
    }

    fun updateReverb(mode: LiveReverbMode, mixPercent: Float) {
        synchronized(lock) {
            val changed = reverbMode != mode
            reverbMode = mode
            if (mode == LiveReverbMode.OFF) {
                reverbWetGain = 0f
                reverbDryGain = 1f
                reverb.reset()
            } else {
                if (changed) reverb.setMode(mode)
                val clamped = when (mode) {
                    LiveReverbMode.ARENA -> mixPercent.coerceIn(0f, 50f)
                    else -> mixPercent.coerceIn(0f, 60f)
                }
                val norm = clamped / 100f
                val scale = when (mode) {
                    LiveReverbMode.STAGE -> 0.65f
                    LiveReverbMode.TRIO_ELETRICO -> 0.72f
                    LiveReverbMode.ARENA -> 0.68f
                    LiveReverbMode.OFF -> 0f
                }
                reverbWetGain = norm * scale
                reverbDryGain = 1f - norm * 0.22f
            }
        }
    }

    fun resetMeters() {
        leftMeterNorm = 0f
        rightMeterNorm = 0f
        smoothBands.fill(0f)
        spectrumBands = FloatArray(20)
    }

    private fun recomputeFiltersLocked() {
        val sr = currentSampleRate.toDouble()
        val maxBand = if (eqEnabled) (bandGains.maxOrNull() ?: 0f) else 0f
        val effBass = if (eqEnabled) bassBoostDB else 0f
        val peakBoost = max(0f, max(maxBand, effBass) + if (loudnessEnabled) 2.5f else 0f)

        val hasBandChanges = eqEnabled && (bandGains.any { abs(it) > 0.05f } || bassBoostDB > 0.05f)
        isCompletelyFlat = !hasBandChanges && !loudnessEnabled && !subsonicFilterEnabled

        // Auto-Headroom matches iOS v2.4: protects vocal clarity on loud tracks
        val headroomDb = if (isCompletelyFlat) 0.0 else -min(7.5, peakBoost * 0.55)
        autoHeadroomLinear = 10.0.pow(headroomDb / 20.0).toFloat()
        limiterEngaged = antiClipEnabled && (peakBoost > 0.05f || loudnessEnabled)

        for (i in 0 until 10) {
            val g = if (eqEnabled) bandGains[i].toDouble() else 0.0
            eqBands[i].setPeaking(sr, EQPreset.FREQUENCIES[i].toDouble(), 1.4, g)
        }
        bassFilter.setLowShelf(sr, 60.0, effBass.toDouble())
        loudLowFilter.setLowShelf(sr, 85.0, if (loudnessEnabled) 4.0 else 0.0)
        loudHighFilter.setHighShelf(sr, 10000.0, if (loudnessEnabled) 3.0 else 0.0)
        subsonicHpf.setHighPass(sr, 30.0, subsonicFilterEnabled)
    }

    override fun onConfigure(inputAudioFormat: AudioProcessor.AudioFormat): AudioProcessor.AudioFormat {
        if (inputAudioFormat.encoding != C.ENCODING_PCM_16BIT) {
            return AudioProcessor.AudioFormat.NOT_SET
        }
        synchronized(lock) {
            currentSampleRate = inputAudioFormat.sampleRate.coerceAtLeast(8000)
            currentChannels = inputAudioFormat.channelCount.coerceAtLeast(1)
            limiterAttackCoeff = (1.0 - exp(-1.0 / (0.002 * currentSampleRate))).toFloat()
            limiterReleaseCoeff = (1.0 - exp(-1.0 / (0.045 * currentSampleRate))).toFloat()
            reverb.configure(currentSampleRate)
            reverb.setMode(reverbMode)
            recomputeFiltersLocked()
        }
        return inputAudioFormat
    }

    override fun onFlush() {
        synchronized(lock) {
            eqBands.forEach { it.resetState() }
            bassFilter.resetState()
            loudLowFilter.resetState()
            loudHighFilter.resetState()
            subsonicHpf.resetState()
            reverb.reset()
            limiterGain = 1.0f
        }
        resetMeters()
    }

    override fun onReset() {
        onFlush()
    }

    override fun queueInput(inputBuffer: ByteBuffer) {
        val remaining = inputBuffer.remaining()
        if (remaining <= 0) return

        val outBuf = replaceOutputBuffer(remaining)
        val channels = currentChannels
        val frameBytes = channels * 2
        val frames = remaining / frameBytes

        val masterVol = if (isMuted) 0f else (volumeLinear * sleepFadeMult)
        val flat = isCompletelyFlat
        val headroom = autoHeadroomLinear
        val revActive = reverbMode != LiveReverbMode.OFF && reverbWetGain > 0.001f
        val revWet = reverbWetGain
        val revDry = reverbDryGain
        val useLimiter = limiterEngaged
        val computeFft = showSpectrumFFT

        var sumSqL = 0.0
        var sumSqR = 0.0

        synchronized(lock) {
            for (f in 0 until frames) {
                val rawL = inputBuffer.short.toFloat() / 32768f
                val rawR = if (channels >= 2) inputBuffer.short.toFloat() / 32768f else rawL
                for (extra in 2 until channels) {
                    inputBuffer.short // drain extra surround channels if present
                }

                var l = rawL.toDouble()
                var r = rawR.toDouble()

                if (!flat) {
                    l *= headroom
                    r *= headroom
                    for (b in 0 until 10) {
                        val band = eqBands[b]
                        if (band.enabled) {
                            l = band.processL(l)
                            r = band.processR(r)
                        }
                    }
                    if (bassFilter.enabled) {
                        l = bassFilter.processL(l)
                        r = bassFilter.processR(r)
                    }
                    if (loudLowFilter.enabled) {
                        l = loudLowFilter.processL(l)
                        r = loudLowFilter.processR(r)
                    }
                    if (loudHighFilter.enabled) {
                        l = loudHighFilter.processL(l)
                        r = loudHighFilter.processR(r)
                    }
                    if (subsonicHpf.enabled) {
                        l = subsonicHpf.processL(l)
                        r = subsonicHpf.processR(r)
                    }
                }

                var fL = l.toFloat()
                var fR = r.toFloat()

                // Parallel Aux Send Reverb (physically skipped when OFF -> ZERO phantom echo)
                if (revActive) {
                    reverb.process(fL, fR, reverbOut)
                    fL = fL * revDry + reverbOut[0] * revWet
                    fR = fR * revDry + reverbOut[1] * revWet
                }

                // Clean 0..100% Master Volume (capped at 0 dB)
                fL *= masterVol
                fR *= masterVol

                // Calibrated Transparent Peak Limiter
                if (useLimiter) {
                    val peak = max(abs(fL), abs(fR))
                    val targetGain = if (peak > 0.94f) (0.94f / peak) else 1.0f
                    val coeff = if (targetGain < limiterGain) limiterAttackCoeff else limiterReleaseCoeff
                    limiterGain += (targetGain - limiterGain) * coeff
                    fL *= limiterGain
                    fR *= limiterGain
                }

                // Final safety clamp
                val outL = fL.coerceIn(-1f, 1f)
                val outR = fR.coerceIn(-1f, 1f)

                sumSqL += outL * outL
                sumSqR += outR * outR

                if (computeFft) {
                    fftRing[fftWriteIdx] = (outL + outR) * 0.5f
                    fftWriteIdx++
                    if (fftWriteIdx >= fftSize) {
                        fftWriteIdx = 0
                        runFft20Bands()
                    }
                }

                outBuf.putShort((outL * 32767f).toInt().coerceIn(-32768, 32767).toShort())
                if (channels >= 2) {
                    outBuf.putShort((outR * 32767f).toInt().coerceIn(-32768, 32767).toShort())
                }
                for (extra in 2 until channels) {
                    outBuf.putShort(0)
                }
            }
        }

        if (frames > 0 && masterVol > 0.0001f) {
            val rmsL = sqrt(sumSqL / frames).toFloat()
            val rmsR = sqrt(sumSqR / frames).toFloat()
            leftMeterNorm = rmsToNorm(rmsL)
            rightMeterNorm = rmsToNorm(rmsR)
        } else {
            leftMeterNorm = 0f
            rightMeterNorm = 0f
        }

        outBuf.flip()
    }

    private fun rmsToNorm(rms: Float): Float {
        val db = 20.0 * log10(max(rms.toDouble(), 0.0001))
        return ((db + 42.0) / 42.0).toFloat().coerceIn(0f, 1f)
    }

    private fun runFft20Bands() {
        val n = fftSize
        for (i in 0 until n) {
            fftReal[i] = fftRing[i] * hannWindow[i]
            fftImag[i] = 0f
        }
        // Bit-reversal permutation
        var j = 0
        for (i in 1 until n) {
            var bit = n shr 1
            while (j and bit != 0) {
                j = j xor bit
                bit = bit shr 1
            }
            j = j xor bit
            if (i < j) {
                val tr = fftReal[i]; fftReal[i] = fftReal[j]; fftReal[j] = tr
            }
        }
        // Iterative Cooley-Tukey Radix-2 FFT
        var len = 2
        while (len <= n) {
            val ang = -2.0 * PI / len
            val wLenR = cos(ang).toFloat()
            val wLenI = sin(ang).toFloat()
            var i = 0
            while (i < n) {
                var wR = 1f
                var wI = 0f
                val half = len shr 1
                for (k in 0 until half) {
                    val uR = fftReal[i + k]
                    val uI = fftImag[i + k]
                    val vR = fftReal[i + k + half] * wR - fftImag[i + k + half] * wI
                    val vI = fftReal[i + k + half] * wI + fftImag[i + k + half] * wR
                    fftReal[i + k] = uR + vR
                    fftImag[i + k] = uI + vI
                    fftReal[i + k + half] = uR - vR
                    fftImag[i + k + half] = uI - vI
                    val nextWR = wR * wLenR - wI * wLenI
                    wI = wR * wLenI + wI * wLenR
                    wR = nextWR
                }
                i += len
            }
            len = len shl 1
        }

        // Map bins logarithmically into 20 visual spectrum bars
        val halfN = n / 2
        val minLog = ln(1.0)
        val maxLog = ln(halfN.toDouble())
        val updated = FloatArray(20)
        for (band in 0 until 20) {
            val lo = exp(minLog + (maxLog - minLog) * (band / 20.0)).toInt().coerceIn(1, halfN - 1)
            val hi = exp(minLog + (maxLog - minLog) * ((band + 1) / 20.0)).toInt().coerceIn(lo + 1, halfN)
            var magSum = 0f
            for (b in lo until hi) {
                magSum += sqrt(fftReal[b] * fftReal[b] + fftImag[b] * fftImag[b])
            }
            val avg = magSum / ((hi - lo) * n * 0.25f)
            val db = 20.0 * log10(max(avg.toDouble(), 0.0002))
            val norm = ((db + 52.0) / 48.0).toFloat().coerceIn(0f, 1f)
            val prev = smoothBands[band]
            val sm = if (norm > prev) prev + (norm - prev) * 0.62f else prev * 0.80f
            smoothBands[band] = sm
            updated[band] = sm
        }
        spectrumBands = updated
    }
}
