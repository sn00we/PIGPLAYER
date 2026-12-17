(() => {
  const EQ_FREQS = [32, 64, 125, 250, 500, 1000, 2000, 4000, 8000, 16000];
  const EQ_LABELS = ['32', '64', '125', '250', '500', '1K', '2K', '4K', '8K', '16K'];
  const EQ_PRESETS = {
    'Flat':            { gains: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0], bass: 0 },
    'Paredão':         { gains: [9, 8, 5, 1, -1, 0, 3, 5, 6, 5], bass: 8 },
    'Grave Pesado':    { gains: [10, 9, 6, 2, 0, -1, 0, 1, 2, 2], bass: 10 },
    'Forró / Piseiro': { gains: [6, 7, 4, 1, 0, 2, 4, 5, 4, 3], bass: 5 },
    'Sertanejo':       { gains: [4, 4, 2, 0, 1, 3, 4, 3, 4, 3], bass: 3 },
    'Eletrônica':      { gains: [7, 6, 3, 0, -2, 0, 2, 5, 6, 7], bass: 6 },
    'Voz / Claro':     { gains: [-2, -1, 0, 2, 4, 5, 5, 3, 2, 1], bass: 0 }
  };

  const COLOR_THEMES = [
    { id: 'fire_orange',  name: 'Laranja Fogo (Original)', fire: '#ff5a00', amber: '#ff951e', gold: '#ffc752', rgb: '255, 90, 0' },
    { id: 'sport_red',    name: 'Vermelho Esportivo',      fire: '#f52438', amber: '#ff6157', gold: '#ffa685', rgb: '245, 36, 56' },
    { id: 'emerald_neon', name: 'Verde Esmeralda',         fire: '#00c77a', amber: '#33f5ad', gold: '#9effd6', rgb: '0, 199, 122' },
    { id: 'luxury_gold',  name: 'Dourado Luxo',            fire: '#e0a829', amber: '#ffd666', gold: '#ffedad', rgb: '224, 168, 41' },
    { id: 'cyber_purple', name: 'Roxo Cyber',              fire: '#a33dff', amber: '#e06bff', gold: '#f5b3ff', rgb: '163, 61, 255' }
  ];

  const VU_SEGMENTS = 26;
  const FFT_BANDS = 20;
  const VOL_LED_COUNT = 20;

  let activeTab = 'player';
  let folders = [];
  let activeFolderView = null;
  let hasPickedRealFolder = false;
  let folderSortMode = 'recent'; // recent | az
  let queue = [];
  let currentIndex = 0;
  let isPlaying = false;
  let isDemoMode = true;
  let demoElapsed = 0;
  const DEMO_DURATION = 180;

  let volumePercent = 100;
  let isMuted = false;
  let isShuffle = false;
  let repeatMode = 'all';
  let eqEnabled = true;
  let loudnessEnabled = false;
  let reverbMode = 'off'; // off | stage | trio | arena
  let reverbMix = 28;
  let selectedPreset = 'Flat';
  let activeCustomPresetId = null;
  let customPresets = JSON.parse(localStorage.getItem('pig_custom_presets') || '[]');
  let bandGains = [...EQ_PRESETS['Flat'].gains];
  let bassBoostDB = 0;
  let antiClip = true;
  let vuStyle = 'fire_amber';
  let vuCustomLow = '#00e5ff';
  let vuCustomMid = '#9d4edd';
  let vuCustomHigh = '#ff2a6d';
  let fftStyle = 'fire_amber';
  let fftCustomLow = '#00f5d4';
  let fftCustomMid = '#ff9500';
  let fftCustomHigh = '#ff006e';
  let rainbowPhase = 0;

  // Optional Visuals (OFF by default to keep UI clean!)
  let showSpectrumFFT = false;
  let showMiniPlayer = false;
  let activeThemeId = 'fire_orange';

  // Sleep Timer
  let sleepRemaining = 0;
  let sleepFadeMult = 1;

  // Web Audio
  let audioCtx = null;
  let mediaSource = null;
  let eqFilters = [];
  let bassFilter = null;
  let loudLowFilter = null;
  let loudHighFilter = null;
  let reverbConvolver = null;
  let reverbDryGain = null;
  let reverbWetGain = null;
  let faderGain = null;
  let limiter = null;
  let analyserL = null;
  let analyserR = null;
  let demoInterval = null;
  let demoStep = 0;
  let smoothL = 0;
  let smoothR = 0;
  let peakL = 0;
  let peakR = 0;
  let peakHoldL = 0;
  let peakHoldR = 0;
  const favoriteIDs = new Set();
  let userPlaylists = JSON.parse(localStorage.getItem('pig_user_playlists') || '[]');
  let pendingTrackForPlaylist = null;

  // DOM
  const audioEl = document.getElementById('audioPlayer');
  const vuLeftEl = document.getElementById('vuLeft');
  const vuRightEl = document.getElementById('vuRight');
  const heroCard = document.getElementById('heroCard');
  const btnFavHero = document.getElementById('btnFavHero');
  const acousticEmblem = document.getElementById('acousticEmblem');
  const emblemBars = Array.from(document.querySelectorAll('#emblemBars span'));
  const fftVisualizer = document.getElementById('fftVisualizer');
  const fftBarsBox = document.getElementById('fftBarsBox');
  const ambientGlow = document.getElementById('ambientGlow');
  const topToast = document.getElementById('topToast');
  const dbValueEl = document.getElementById('dbValue');
  const dbUnitEl = document.getElementById('dbUnit');
  const volDbBadge = document.getElementById('volDbBadge');
  const volLedStrip = document.getElementById('volLedStrip');
  const gainDot = document.getElementById('gainDot');
  const faderArea = document.getElementById('faderArea');
  const faderKnob = document.getElementById('faderKnob');
  const faderFill = document.getElementById('faderFill');
  const btnMute = document.getElementById('btnMute');
  const btnMaxVol = document.getElementById('btnMaxVol');
  const btnPlay = document.getElementById('btnPlay');
  const playIcon = document.getElementById('playIcon');
  const btnPrev = document.getElementById('btnPrev');
  const btnNext = document.getElementById('btnNext');
  const btnShuffle = document.getElementById('btnShuffle');
  const btnRepeat = document.getElementById('btnRepeat');
  const repeatOneBadge = document.getElementById('repeatOneBadge');
  const trackFolderChip = document.getElementById('trackFolderChip');
  const trackSubtitleEl = document.getElementById('trackSubtitle');
  const trackTitleEl = document.getElementById('trackTitle');
  const scrubberTrack = document.getElementById('scrubberTrack');
  const scrubberFill = document.getElementById('scrubberFill');
  const scrubberThumb = document.getElementById('scrubberThumb');
  const timeElapsedEl = document.getElementById('timeElapsed');
  const timeTotalEl = document.getElementById('timeTotal');
  const topEqText = document.getElementById('topEqText');
  const topEqDot = document.getElementById('topEqDot');
  const topSleepPill = document.getElementById('topSleepPill');
  const topSleepText = document.getElementById('topSleepText');
  const miniPlayerBar = document.getElementById('miniPlayerBar');
  const miniTitle = document.getElementById('miniTitle');
  const miniFolder = document.getElementById('miniFolder');
  const miniPlayBtn = document.getElementById('miniPlayBtn');

  function showToast(msg) {
    topToast.textContent = msg;
    topToast.hidden = false;
    clearTimeout(showToast._t);
    showToast._t = setTimeout(() => { topToast.hidden = true; }, 2400);
  }

  function formatTime(sec) {
    if (!Number.isFinite(sec) || sec < 0) return '00:00';
    const total = Math.floor(sec);
    const m = String(Math.floor(total / 60)).padStart(2, '0');
    const s = String(total % 60).padStart(2, '0');
    return `${m}:${s}`;
  }

  // Build VU LEDs, Mini Preview LEDs & 20 FFT Bars
  const ledsL = [];
  const ledsR = [];
  const ledsMini = [];
  const vuMiniPreview = document.getElementById('vuMiniPreview');
  const vuCustomPickers = document.getElementById('vuCustomPickers');
  for (let i = 0; i < VU_SEGMENTS; i++) {
    const l = document.createElement('div'); l.className = 'vu-led'; vuLeftEl.appendChild(l); ledsL.push(l);
    const r = document.createElement('div'); r.className = 'vu-led'; vuRightEl.appendChild(r); ledsR.push(r);
    const m = document.createElement('div'); m.className = 'vu-led'; vuMiniPreview.appendChild(m); ledsMini.push(m);
  }
  const fftBars = [];
  for (let i = 0; i < FFT_BANDS; i++) {
    const b = document.createElement('div'); b.className = 'fft-bar'; fftBarsBox.appendChild(b); fftBars.push(b);
  }
  const volLedSegs = [];
  for (let i = 0; i < VOL_LED_COUNT; i++) {
    const seg = document.createElement('div'); seg.className = 'vol-led-seg'; volLedStrip.appendChild(seg); volLedSegs.push(seg);
  }

  // Navigation & Mini-Player Visibility
  function updateMiniPlayerVisibility() {
    const cur = queue[currentIndex];
    miniPlayerBar.hidden = !(showMiniPlayer && activeTab !== 'player' && cur);
    if (cur) {
      miniTitle.textContent = cur.title;
      miniFolder.textContent = cur.folderName;
    }
    miniPlayBtn.textContent = isPlaying ? '❚❚' : '▶';
  }

  function switchTab(name) {
    activeTab = name;
    document.querySelectorAll('.tab-view').forEach((v) => v.classList.toggle('active', v.id === `tab-${name}`));
    document.querySelectorAll('.tab-btn').forEach((b) => b.classList.toggle('active', b.dataset.tab === name));
    if (name === 'folders') renderMusicSheet();
    if (name === 'eq') syncEQUI();
    updateMiniPlayerVisibility();
  }

  document.querySelectorAll('.tab-btn').forEach((btn) => btn.addEventListener('click', () => switchTab(btn.dataset.tab)));
  document.getElementById('topEqPill').addEventListener('click', () => switchTab('eq'));
  document.getElementById('folderChipBtn').addEventListener('click', () => switchTab('folders'));
  topSleepPill.addEventListener('click', () => switchTab('config'));
  document.getElementById('miniPlayerTap').addEventListener('click', () => switchTab('player'));
  miniPlayBtn.addEventListener('click', () => btnPlay.click());
  document.getElementById('miniNextBtn').addEventListener('click', () => btnNext.click());

  // Color Theme Swatches
  const themeSwatches = document.getElementById('themeSwatches');
  const activeThemeName = document.getElementById('activeThemeName');

  function applyColorTheme(id) {
    const t = COLOR_THEMES.find((x) => x.id === id) || COLOR_THEMES[0];
    activeThemeId = t.id;
    document.documentElement.style.setProperty('--fire', t.fire);
    document.documentElement.style.setProperty('--amber', t.amber);
    document.documentElement.style.setProperty('--gold', t.gold);
    document.documentElement.style.setProperty('--fire-rgb', t.rgb);
    activeThemeName.textContent = t.name;
    themeSwatches.querySelectorAll('.swatch-btn').forEach((b) => b.classList.toggle('active', b.dataset.id === t.id));
    if (typeof updateFaderUI === 'function' && volLedSegs.length) updateFaderUI();
  }

  COLOR_THEMES.forEach((t) => {
    const b = document.createElement('button');
    b.type = 'button';
    b.className = 'swatch-btn';
    b.dataset.id = t.id;
    b.style.background = `linear-gradient(135deg, ${t.fire}, ${t.amber})`;
    b.title = t.name;
    b.addEventListener('click', () => applyColorTheme(t.id));
    themeSwatches.appendChild(b);
  });

  // Optional Visual Toggles
  const fftColorConfigBlock = document.getElementById('fftColorConfigBlock');
  const fftCustomPickers = document.getElementById('fftCustomPickers');

  document.getElementById('toggleFFT').addEventListener('change', (e) => {
    showSpectrumFFT = e.target.checked;
    acousticEmblem.hidden = showSpectrumFFT;
    fftVisualizer.hidden = !showSpectrumFFT;
    fftColorConfigBlock.hidden = !showSpectrumFFT;
  });

  document.getElementById('fftStyleSelect').addEventListener('change', (e) => {
    fftStyle = e.target.value;
    fftCustomPickers.hidden = fftStyle !== 'custom_colors';
  });
  document.getElementById('fftColorLow').addEventListener('input', (e) => { fftCustomLow = e.target.value; });
  document.getElementById('fftColorMid').addEventListener('input', (e) => { fftCustomMid = e.target.value; });
  document.getElementById('fftColorHigh').addEventListener('input', (e) => { fftCustomHigh = e.target.value; });

  document.getElementById('toggleMiniPlayer').addEventListener('change', (e) => {
    showMiniPlayer = e.target.checked;
    updateMiniPlayerVisibility();
  });

  // Web Audio Chain (with Loudness filters!)
  function ensureAudioContext() {
    if (audioCtx) {
      if (audioCtx.state === 'suspended') audioCtx.resume();
      return;
    }
    const Ctx = window.AudioContext || window.webkitAudioContext;
    audioCtx = new Ctx();
    mediaSource = audioCtx.createMediaElementSource(audioEl);

    eqFilters = EQ_FREQS.map((freq) => {
      const f = audioCtx.createBiquadFilter();
      f.type = 'peaking'; f.frequency.value = freq; f.Q.value = 1.4; f.gain.value = 0;
      return f;
    });

    bassFilter = audioCtx.createBiquadFilter();
    bassFilter.type = 'lowshelf'; bassFilter.frequency.value = 70; bassFilter.gain.value = 0;

    loudLowFilter = audioCtx.createBiquadFilter();
    loudLowFilter.type = 'lowshelf'; loudLowFilter.frequency.value = 85; loudLowFilter.gain.value = 0;

    loudHighFilter = audioCtx.createBiquadFilter();
    loudHighFilter.type = 'highshelf'; loudHighFilter.frequency.value = 10000; loudHighFilter.gain.value = 0;

    // Live Stage / Trio Elétrico Stereo Convolution Reverb (Dry + Wet parallel mix)
    reverbConvolver = audioCtx.createConvolver();
    reverbDryGain = audioCtx.createGain();
    reverbWetGain = audioCtx.createGain();
    reverbDryGain.gain.value = 1.0;
    reverbWetGain.gain.value = 0.0;

    faderGain = audioCtx.createGain();
    limiter = audioCtx.createDynamicsCompressor();
    limiter.threshold.value = -2; limiter.knee.value = 4; limiter.ratio.value = 14; limiter.attack.value = 0.002; limiter.release.value = 0.08;

    const splitter = audioCtx.createChannelSplitter(2);
    analyserL = audioCtx.createAnalyser();
    analyserR = audioCtx.createAnalyser();
    analyserL.fftSize = 512;
    analyserR.fftSize = 512;

    let node = mediaSource;
    for (const f of eqFilters) { node.connect(f); node = f; }
    node.connect(bassFilter);
    bassFilter.connect(loudLowFilter);
    loudLowFilter.connect(loudHighFilter);

    // Dry path always connected; Wet reverb branch is ONLY connected when Live Reverb != 'off'
    loudHighFilter.connect(reverbDryGain);
    reverbDryGain.connect(faderGain);
    reverbConnected = false;

    faderGain.connect(limiter);
    limiter.connect(audioCtx.destination);

    limiter.connect(splitter);
    splitter.connect(analyserL, 0);
    splitter.connect(analyserR, 1);

    applyFaderToAudio();
    applyEQToAudio();
    applyReverbToAudio();
  }

  function buildImpulseResponse(durationSec, decayPower) {
    const rate = audioCtx.sampleRate;
    const len = Math.floor(rate * durationSec);
    const buffer = audioCtx.createBuffer(2, len, rate);
    for (let ch = 0; ch < 2; ch++) {
      const data = buffer.getChannelData(ch);
      let lp = 0;
      for (let i = 0; i < len; i++) {
        const t = i / len;
        const env = Math.pow(1 - t, decayPower);
        // Gentle low-pass smoothing so highs sound warm like a live open-air PA/Trio Elétrico
        const noise = (Math.random() * 2 - 1);
        lp = lp * 0.62 + noise * 0.38;
        data[i] = lp * env;
      }
    }
    return buffer;
  }

  let lastReverbIRMode = null;
  let reverbConnected = false;

  function applyReverbToAudio() {
    if (!audioCtx || !reverbDryGain || !reverbWetGain) return;
    const now = audioCtx.currentTime;
    if (reverbMode === 'off') {
      reverbDryGain.gain.cancelScheduledValues(now);
      reverbWetGain.gain.cancelScheduledValues(now);
      reverbDryGain.gain.setValueAtTime(1.0, now);
      reverbWetGain.gain.setValueAtTime(0.0, now);
      if (reverbConnected) {
        try { loudHighFilter.disconnect(reverbConvolver); } catch (_) {}
        try { reverbConvolver.disconnect(); } catch (_) {}
        try { reverbWetGain.disconnect(); } catch (_) {}
        reverbConnected = false;
      }
      return;
    }
    if (!reverbConnected) {
      loudHighFilter.connect(reverbConvolver);
      reverbConvolver.connect(reverbWetGain);
      reverbWetGain.connect(faderGain);
      reverbConnected = true;
    }
    if (lastReverbIRMode !== reverbMode) {
      const spec = reverbMode === 'stage'
        ? { dur: 1.35, decay: 2.6 }
        : reverbMode === 'trio'
          ? { dur: 2.25, decay: 2.1 }
          : { dur: 3.4, decay: 1.8 };
      reverbConvolver.buffer = buildImpulseResponse(spec.dur, spec.decay);
      lastReverbIRMode = reverbMode;
    }
    const wet = reverbMix / 100;
    reverbDryGain.gain.setTargetAtTime(1.0 - wet * 0.35, now, 0.02);
    reverbWetGain.gain.setTargetAtTime(wet * 0.95, now, 0.02);
  }

  function applyFaderToAudio() {
    if (!faderGain) return;
    if (isMuted || volumePercent <= 0.1) {
      faderGain.gain.cancelScheduledValues(audioCtx.currentTime);
      faderGain.gain.setValueAtTime(0, audioCtx.currentTime);
      if (isMuted) { smoothL = 0; smoothR = 0; peakL = 0; peakR = 0; }
    } else {
      // Smooth clean audio taper capped strictly at 0 dB (linear 1.0) — zero distortion!
      const db = -40 + (volumePercent / 100) * 40;
      const linear = Math.min(1.0, Math.pow(10, db / 20));
      faderGain.gain.cancelScheduledValues(audioCtx.currentTime);
      faderGain.gain.setValueAtTime(linear * sleepFadeMult, audioCtx.currentTime);
    }
  }

  function activePresetName() {
    if (activeCustomPresetId) {
      const found = customPresets.find((p) => p.id === activeCustomPresetId);
      if (found) return found.name;
    }
    return selectedPreset;
  }

  function applyEQToAudio() {
    topEqText.textContent = eqEnabled ? `EQ: ${activePresetName().toUpperCase()}` : (loudnessEnabled ? 'LOUD' : 'EQ: OFF');
    topEqDot.style.opacity = (eqEnabled || loudnessEnabled) ? '1' : '0.3';
    if (!audioCtx || eqFilters.length !== 10) return;
    eqFilters.forEach((f, idx) => f.gain.setTargetAtTime(eqEnabled ? bandGains[idx] : 0, audioCtx.currentTime, 0.02));
    if (bassFilter) bassFilter.gain.setTargetAtTime(eqEnabled ? bassBoostDB : 0, audioCtx.currentTime, 0.02);
    if (loudLowFilter) loudLowFilter.gain.setTargetAtTime(loudnessEnabled ? 4.0 : 0, audioCtx.currentTime, 0.02);
    if (loudHighFilter) loudHighFilter.gain.setTargetAtTime(loudnessEnabled ? 3.0 : 0, audioCtx.currentTime, 0.02);
    if (limiter) limiter.ratio.value = antiClip ? 14 : 1;
  }

  // Demo Synth
  function startDemoSynth() {
    ensureAudioContext();
    stopDemoSynth();
    const bassNotes = [55, 55, 65.41, 73.42, 55, 55, 82.41, 73.42];
    demoInterval = setInterval(() => {
      if (!isPlaying || !isDemoMode || !audioCtx) return;
      const now = audioCtx.currentTime;
      const beat = demoStep % 8;

      if (beat % 2 === 0) {
        const osc = audioCtx.createOscillator(), g = audioCtx.createGain();
        osc.type = 'sine'; osc.frequency.setValueAtTime(118, now); osc.frequency.exponentialRampToValueAtTime(38, now + 0.14);
        g.gain.setValueAtTime(0.62, now); g.gain.exponentialRampToValueAtTime(0.001, now + 0.24);
        osc.connect(g); g.connect(eqFilters[0]); osc.start(now); osc.stop(now + 0.25);
      }

      const bassOsc = audioCtx.createOscillator(), bassG = audioCtx.createGain(), pan = audioCtx.createStereoPanner();
      bassOsc.type = 'triangle'; bassOsc.frequency.setValueAtTime(bassNotes[beat], now);
      bassG.gain.setValueAtTime(0.32, now); bassG.gain.exponentialRampToValueAtTime(0.001, now + 0.22);
      pan.pan.value = beat % 2 === 0 ? -0.18 : 0.18;
      bassOsc.connect(bassG); bassG.connect(pan); pan.connect(eqFilters[0]); bassOsc.start(now); bassOsc.stop(now + 0.23);

      const hiOsc = audioCtx.createOscillator(), hiG = audioCtx.createGain(), hiPan = audioCtx.createStereoPanner();
      hiOsc.type = 'square'; hiOsc.frequency.setValueAtTime(beat % 2 === 1 ? 880 : 660, now);
      hiG.gain.setValueAtTime(beat % 2 === 1 ? 0.08 : 0.04, now); hiG.gain.exponentialRampToValueAtTime(0.001, now + 0.09);
      hiPan.pan.value = beat % 2 === 1 ? 0.35 : -0.35;
      hiOsc.connect(hiG); hiG.connect(hiPan); hiPan.connect(eqFilters[0]); hiOsc.start(now); hiOsc.stop(now + 0.1);

      demoStep++;
      demoElapsed = Math.min(DEMO_DURATION, demoElapsed + 0.24);
      if (demoElapsed >= DEMO_DURATION) demoElapsed = 0;
      updateScrubberUI(demoElapsed, DEMO_DURATION);
    }, 240);
  }

  function stopDemoSynth() { if (demoInterval) { clearInterval(demoInterval); demoInterval = null; } }

  // 60fps VU + Peak Hold + Optional 20-Band FFT Loop
  const bufL = new Float32Array(512);
  const bufR = new Float32Array(512);
  const fftBytes = new Uint8Array(256);
  const baseHeights = [24, 42, 56, 38, 22];

  function computeChannelNorm(analyser, buf) {
    if (!analyser || !isPlaying || isMuted) return 0;
    analyser.getFloatTimeDomainData(buf);
    let sum = 0;
    for (let i = 0; i < buf.length; i++) sum += buf[i] * buf[i];
    const rms = Math.sqrt(sum / buf.length);
    const db = 20 * Math.log10(Math.max(rms, 0.0001));
    return Math.max(0, Math.min(1, (db + 40) / 44));
  }

  function hexToRgb(hex) {
    const n = parseInt(hex.replace('#', ''), 16);
    return [(n >> 16) & 255, (n >> 8) & 255, n & 255];
  }

  function lerpColor(hex1, hex2, t) {
    const a = hexToRgb(hex1), b = hexToRgb(hex2);
    const r = Math.round(a[0] + (b[0] - a[0]) * t);
    const g = Math.round(a[1] + (b[1] - a[1]) * t);
    const bl = Math.round(a[2] + (b[2] - a[2]) * t);
    return `rgb(${r}, ${g}, ${bl})`;
  }

  function paintVUStrip(leds, norm, peakNorm) {
    const litCount = Math.round(norm * VU_SEGMENTS);
    const peakIdx = peakNorm > 0.03 ? Math.min(VU_SEGMENTS - 1, Math.max(0, Math.round(peakNorm * VU_SEGMENTS) - 1)) : -1;
    for (let i = 0; i < VU_SEGMENTS; i++) {
      const el = leds[i];
      el.className = 'vu-led';
      el.style.background = '';
      el.style.boxShadow = '';
      const ratio = i / (VU_SEGMENTS - 1);

      if (i === peakIdx && i >= litCount) {
        el.classList.add(ratio > 0.85 ? 'lit-red' : 'peak-white');
      } else if (i < litCount) {
        if (vuStyle === 'fire_amber') {
          if (ratio > 0.88) el.classList.add('lit-red');
          else if (ratio > 0.62) el.classList.add('lit-amber');
          else el.classList.add('lit-fire');
        } else if (vuStyle === 'sport_spectrum') {
          if (ratio > 0.88) el.classList.add('lit-red');
          else if (ratio > 0.72) el.classList.add('lit-gold');
          else if (ratio > 0.45) el.classList.add('lit-amber');
          else el.classList.add('lit-fire');
        } else if (vuStyle === 'studio_classic') {
          const c = ratio > 0.85 ? '#ff383d' : (ratio > 0.62 ? '#ffd614' : '#1ae65c');
          el.style.background = c;
          el.style.boxShadow = `0 0 6px ${c}`;
        } else if (vuStyle === 'rainbow_static') {
          const hue = ((0.62 - ratio * 0.62 + 1) % 1) * 360;
          const c = `hsl(${hue.toFixed(0)}, 96%, 54%)`;
          el.style.background = c;
          el.style.boxShadow = `0 0 6px ${c}`;
        } else if (vuStyle === 'rainbow_flow') {
          const hue = (((ratio * 0.85 - rainbowPhase) % 1) + 1) % 1 * 360;
          const c = `hsl(${hue.toFixed(0)}, 96%, 54%)`;
          el.style.background = c;
          el.style.boxShadow = `0 0 6px ${c}`;
        } else if (vuStyle === 'custom_colors') {
          const c = ratio < 0.5
            ? lerpColor(vuCustomLow, vuCustomMid, ratio * 2)
            : lerpColor(vuCustomMid, vuCustomHigh, (ratio - 0.5) * 2);
          el.style.background = c;
          el.style.boxShadow = `0 0 6px ${c}`;
        }
      }
    }
  }

  function computeFFTBarColor(ratio, level) {
    if (fftStyle === 'fire_amber') return '';
    if (fftStyle === 'sport_spectrum') {
      if (level > 0.85) return '#ff383d';
      const theme = COLOR_THEMES.find((x) => x.id === activeThemeId) || COLOR_THEMES[0];
      return lerpColor(theme.fire, theme.gold, ratio);
    }
    if (fftStyle === 'studio_classic') {
      return level > 0.82 ? '#ff383d' : (level > 0.55 ? '#ffd614' : '#1ae65c');
    }
    if (fftStyle === 'rainbow_static') {
      const hue = ((0.68 - ratio * 0.68 + 1) % 1) * 360;
      return `hsl(${hue.toFixed(0)}, 96%, 54%)`;
    }
    if (fftStyle === 'rainbow_flow') {
      const hue = (((ratio * 0.85 - rainbowPhase) % 1) + 1) % 1 * 360;
      return `hsl(${hue.toFixed(0)}, 96%, 54%)`;
    }
    if (fftStyle === 'custom_colors') {
      return ratio < 0.5
        ? lerpColor(fftCustomLow, fftCustomMid, ratio * 2)
        : lerpColor(fftCustomMid, fftCustomHigh, (ratio - 0.5) * 2);
    }
    return '';
  }

  function renderVisualLoop() {
    if (vuStyle === 'rainbow_flow' || (showSpectrumFFT && fftStyle === 'rainbow_flow')) {
      rainbowPhase = (rainbowPhase + 0.008) % 1;
    }

    const targetL = computeChannelNorm(analyserL, bufL);
    const targetR = computeChannelNorm(analyserR, bufR);
    smoothL += (targetL - smoothL) * (targetL > smoothL ? 0.55 : 0.2);
    smoothR += (targetR - smoothR) * (targetR > smoothR ? 0.55 : 0.2);

    if (smoothL >= peakL) { peakL = smoothL; peakHoldL = 28; }
    else if (peakHoldL > 0) peakHoldL--;
    else peakL = Math.max(smoothL, peakL - 0.015);

    if (smoothR >= peakR) { peakR = smoothR; peakHoldR = 28; }
    else if (peakHoldR > 0) peakHoldR--;
    else peakR = Math.max(smoothR, peakR - 0.015);

    paintVUStrip(ledsL, smoothL, peakL);
    paintVUStrip(ledsR, smoothR, peakR);
    if (activeTab === 'config') {
      paintVUStrip(ledsMini, 0.86, 0.96);
    }

    const energy = (smoothL + smoothR) * 0.5;
    ambientGlow.style.opacity = String(0.55 + energy * 0.65);

    if (showSpectrumFFT) {
      if (analyserL && isPlaying && !isMuted) {
        analyserL.getByteFrequencyData(fftBytes);
        for (let b = 0; b < FFT_BANDS; b++) {
          const start = Math.floor(Math.pow(255, b / FFT_BANDS));
          const end = Math.max(start + 1, Math.floor(Math.pow(255, (b + 1) / FFT_BANDS)));
          let sum = 0;
          for (let k = start; k < Math.min(256, end); k++) sum += fftBytes[k];
          const avg = sum / Math.max(1, end - start);
          const level = avg / 255;
          const pct = Math.max(8, Math.min(100, level * 100));
          const ratio = b / (FFT_BANDS - 1);
          const c = computeFFTBarColor(ratio, level);
          fftBars[b].style.height = `${pct}%`;
          fftBars[b].style.background = c;
          fftBars[b].style.boxShadow = c ? `0 0 7px ${c}` : '';
        }
      } else {
        fftBars.forEach((bar, b) => {
          const c = computeFFTBarColor(b / (FFT_BANDS - 1), 0.1);
          bar.style.height = '8%';
          bar.style.background = c;
          bar.style.boxShadow = '';
        });
      }
    } else {
      emblemBars.forEach((bar, idx) => {
        const boost = isPlaying ? energy * (idx === 2 ? 28 : 20) : 0;
        bar.style.height = `${Math.min(74, baseHeights[idx] + boost)}px`;
      });
    }

    requestAnimationFrame(renderVisualLoop);
  }
  requestAnimationFrame(renderVisualLoop);

  // Clean Pro Master Volume Deck (0% - 100%, max 0 dB) with animated LED strip
  function updateFaderUI() {
    const pct = Math.max(0, Math.min(100, Math.round(volumePercent)));
    const db = Math.round(-40 + (pct / 100) * 40);
    const theme = COLOR_THEMES.find((x) => x.id === activeThemeId) || COLOR_THEMES[0];

    faderKnob.style.left = `${pct}%`;
    faderFill.style.width = `${pct}%`;
    faderFill.style.opacity = isMuted ? '0.18' : '1';
    gainDot.classList.toggle('muted', isMuted);
    btnMute.classList.toggle('muted', isMuted);
    btnMaxVol.classList.toggle('active', !isMuted && pct === 100);
    volDbBadge.textContent = (isMuted || pct === 0) ? '-∞ dB' : (db >= 0 ? '0 dB' : `${db} dB`);

    // Paint animated 20-segment LED volume strip
    const litCount = isMuted ? 0 : Math.round((pct / 100) * VOL_LED_COUNT);
    volLedSegs.forEach((seg, idx) => {
      const lit = idx < litCount;
      seg.classList.toggle('lit', lit);
      if (lit) {
        const c = lerpColor(theme.fire, theme.gold, idx / (VOL_LED_COUNT - 1));
        seg.style.background = c;
        seg.style.boxShadow = `0 0 6px ${c}`;
      } else {
        seg.style.background = '';
        seg.style.boxShadow = '';
      }
    });

    if (isMuted) {
      dbValueEl.textContent = 'SILENCIADO'; dbValueEl.className = 'muted-text'; dbUnitEl.hidden = true;
    } else {
      dbValueEl.textContent = `${pct}`;
      dbValueEl.className = pct >= 95 ? 'boosted' : '';
      dbUnitEl.hidden = false;
    }
    applyFaderToAudio();
  }

  let draggingFader = false;
  function handleFaderPointer(clientX) {
    const rect = faderArea.getBoundingClientRect();
    const pad = 13;
    const clamped = Math.max(rect.left + pad, Math.min(rect.right - pad, clientX));
    const norm = (clamped - (rect.left + pad)) / Math.max(1, rect.width - pad * 2);
    volumePercent = Math.round(norm * 100);
    updateFaderUI();
  }
  faderArea.addEventListener('pointerdown', (e) => { draggingFader = true; faderArea.setPointerCapture(e.pointerId); handleFaderPointer(e.clientX); });
  faderArea.addEventListener('pointermove', (e) => { if (draggingFader) handleFaderPointer(e.clientX); });
  faderArea.addEventListener('pointerup', () => { draggingFader = false; });
  btnMute.addEventListener('click', () => { isMuted = !isMuted; updateFaderUI(); });
  btnMaxVol.addEventListener('click', () => { isMuted = false; volumePercent = 100; updateFaderUI(); });

  // Playback, Favorites & Swipe
  function updatePlayIcon() {
    playIcon.innerHTML = isPlaying ? '<path d="M6 5h4v14H6zm8 0h4v14h-4z"/>' : '<path d="M8 5v14l11-7z"/>';
    updateMiniPlayerVisibility();
  }

  function updateScrubberUI(current, total) {
    const safeTotal = Math.max(total || 0, 1);
    const pct = Math.max(0, Math.min(100, (current / safeTotal) * 100));
    scrubberFill.style.width = `${pct}%`;
    scrubberThumb.style.left = `${pct}%`;
    timeElapsedEl.textContent = formatTime(current);
    timeTotalEl.textContent = formatTime(total || 0);
  }

  function updateFavHeroUI() {
    const cur = queue[currentIndex];
    const isFav = Boolean(cur && favoriteIDs.has(cur.id));
    btnFavHero.classList.toggle('active', isFav);
    btnFavHero.textContent = isFav ? '♥' : '♡';
  }

  btnFavHero.addEventListener('click', () => {
    const cur = queue[currentIndex]; if (!cur) return;
    if (favoriteIDs.has(cur.id)) favoriteIDs.delete(cur.id); else favoriteIDs.add(cur.id);
    updateFavHeroUI();
  });

  let swipeStartX = null;
  heroCard.addEventListener('pointerdown', (e) => { if (!e.target.closest('button')) swipeStartX = e.clientX; });
  heroCard.addEventListener('pointerup', (e) => {
    if (swipeStartX === null) return;
    const dx = e.clientX - swipeStartX; swipeStartX = null;
    if (dx < -55) playNext(); else if (dx > 55) playPrev();
  });

  function playTrack(track, trackQueue) {
    ensureAudioContext();
    stopDemoSynth();
    queue = [...trackQueue];
    currentIndex = Math.max(0, queue.findIndex((t) => t.id === track.id));
    isDemoMode = Boolean(track.isDemo);

    trackFolderChip.textContent = track.folderName.toUpperCase();
    trackTitleEl.textContent = track.title.toUpperCase();
    trackSubtitleEl.textContent = track.folderName;
    updateFavHeroUI();

    if (isDemoMode) {
      audioEl.pause(); isPlaying = true; updatePlayIcon(); startDemoSynth();
    } else {
      audioEl.src = track.objectURL;
      audioEl.play().then(() => { isPlaying = true; updatePlayIcon(); }).catch(() => {});
    }
  }

  btnPlay.addEventListener('click', () => {
    ensureAudioContext();
    if (isDemoMode) {
      isPlaying = !isPlaying;
      if (!isPlaying) { smoothL = 0; smoothR = 0; peakL = 0; peakR = 0; }
      updatePlayIcon();
      if (isPlaying) startDemoSynth(); else stopDemoSynth();
      return;
    }
    if (!audioEl.src && queue.length > 0) { playTrack(queue[0], queue); return; }
    if (isPlaying) {
      audioEl.pause();
      isPlaying = false;
      smoothL = 0; smoothR = 0; peakL = 0; peakR = 0;
    } else {
      audioEl.play();
      isPlaying = true;
    }
    updatePlayIcon();
  });

  function playNext() {
    if (!queue.length) return;
    if (isShuffle && queue.length > 1) {
      let n = currentIndex; while (n === currentIndex) n = Math.floor(Math.random() * queue.length); currentIndex = n;
    } else if (currentIndex + 1 < queue.length) currentIndex++;
    else if (repeatMode === 'all') currentIndex = 0;
    else { isPlaying = false; updatePlayIcon(); return; }
    playTrack(queue[currentIndex], queue);
  }

  function playPrev() {
    if (!queue.length) return;
    if (!isDemoMode && audioEl.currentTime > 3) { audioEl.currentTime = 0; return; }
    if (currentIndex > 0) currentIndex--;
    else if (repeatMode === 'all') currentIndex = queue.length - 1;
    playTrack(queue[currentIndex], queue);
  }

  function switchFolder(step) {
    if (!folders.length) return;
    const cur = queue[currentIndex];
    let idx = cur
      ? folders.findIndex((f) => f.tracks.some((t) => t.id === cur.id) || f.name === cur.folderName)
      : (step > 0 ? -1 : 0);
    const targetIdx = ((idx + step) % folders.length + folders.length) % folders.length;
    const target = folders[targetIdx];
    if (!target || !target.tracks.length) return;
    playTrack(target.tracks[0], target.tracks);
    showToast(`📁 ${target.name}`);
  }

  document.getElementById('btnPrevFolder').addEventListener('click', () => switchFolder(-1));
  document.getElementById('btnNextFolder').addEventListener('click', () => switchFolder(1));

  btnNext.addEventListener('click', playNext);
  btnPrev.addEventListener('click', playPrev);
  btnShuffle.addEventListener('click', () => { isShuffle = !isShuffle; btnShuffle.classList.toggle('active', isShuffle); });
  btnRepeat.addEventListener('click', () => {
    repeatMode = repeatMode === 'off' ? 'all' : repeatMode === 'all' ? 'one' : 'off';
    btnRepeat.classList.toggle('active', repeatMode !== 'off');
    repeatOneBadge.hidden = repeatMode !== 'one';
  });
  audioEl.addEventListener('timeupdate', () => { if (!isDemoMode) updateScrubberUI(audioEl.currentTime, audioEl.duration); });
  audioEl.addEventListener('loadedmetadata', () => { if (!isDemoMode) updateScrubberUI(0, audioEl.duration); });
  audioEl.addEventListener('ended', () => { if (repeatMode === 'one') { audioEl.currentTime = 0; audioEl.play(); } else playNext(); });
  scrubberTrack.addEventListener('click', (e) => {
    const rect = scrubberTrack.getBoundingClientRect();
    const pct = Math.max(0, Math.min(1, (e.clientX - rect.left) / rect.width));
    if (isDemoMode) { demoElapsed = pct * DEMO_DURATION; updateScrubberUI(demoElapsed, DEMO_DURATION); }
    else if (audioEl.duration) audioEl.currentTime = pct * audioEl.duration;
  });

  // Queue Sheet ("A Seguir")
  const queueOverlay = document.getElementById('queueOverlay');
  const queueList = document.getElementById('queueList');
  const queueTitle = document.getElementById('queueTitle');

  function renderQueueSheet() {
    queueTitle.textContent = `Fila de Reprodução (${queue.length})`;
    queueList.innerHTML = '';
    queue.forEach((track, idx) => {
      const isCur = idx === currentIndex;
      const item = document.createElement('button');
      item.className = `list-item${isCur ? ' playing' : ''}`;
      item.innerHTML = `
        <div class="list-badge">${isCur ? '▶' : String(idx + 1).padStart(2, '0')}</div>
        <div class="list-text">
          <div class="list-title">${track.title}</div>
          <div class="list-sub">${track.folderName}</div>
        </div>
        ${isCur ? '<span style="color:var(--amber);font-size:10px;font-weight:900;">TOCANDO</span>' : ''}
      `;
      item.addEventListener('click', () => { currentIndex = idx; playTrack(track, queue); queueOverlay.hidden = true; });
      queueList.appendChild(item);
    });
  }

  // Custom Playlists Sheet & Persistence
  const playlistSheetOverlay = document.getElementById('playlistSheetOverlay');
  const playlistPickerList = document.getElementById('playlistPickerList');
  const newPlInput = document.getElementById('newPlInput');

  function persistPlaylists() {
    localStorage.setItem('pig_user_playlists', JSON.stringify(userPlaylists));
  }

  function resolvePlaylistTracks(pl) {
    const allTracks = new Map();
    folders.forEach((f) => f.tracks.forEach((t) => allTracks.set(t.id, t)));
    return (pl.trackIDs || []).map((id) => allTracks.get(id)).filter(Boolean);
  }

  function openPlaylistView(playlistId) {
    const pl = userPlaylists.find((x) => x.id === playlistId);
    if (!pl) return;
    playlistSheetOverlay.hidden = true;
    activeFolderView = { name: pl.name, tracks: resolvePlaylistTracks(pl), playlistId: pl.id };
    musicSearch.value = '';
    switchTab('folders');
    renderMusicSheet();
  }

  function openAddToPlaylist(track) {
    if (!track) return;
    pendingTrackForPlaylist = track;
    newPlInput.value = '';
    playlistPickerList.innerHTML = '';

    if (!userPlaylists.length) {
      playlistPickerList.innerHTML = '<div style="color:var(--muted);font-size:12px;text-align:center;padding:16px;">Crie sua primeira playlist acima (ex: Churrasco, Viagem).</div>';
    } else {
      userPlaylists.forEach((pl) => {
        const already = pl.trackIDs.includes(track.id);
        const row = document.createElement('div');
        row.className = 'list-item';
        row.innerHTML = `
          <div class="list-badge">♫</div>
          <div class="list-text">
            <div class="list-title">${pl.name}</div>
            <div class="list-sub">${pl.trackIDs.length} música(s) • Clique para abrir</div>
          </div>
          <button class="pl-toggle-pill${already ? ' added' : ''}" data-toggle-pl type="button">${already ? '✓ Adicionada' : '+ Add'}</button>
        `;
        row.addEventListener('click', (e) => {
          if (e.target.closest('[data-toggle-pl]')) {
            if (pl.trackIDs.includes(track.id)) {
              pl.trackIDs = pl.trackIDs.filter((id) => id !== track.id);
              showToast(`Removida de "${pl.name}"`);
            } else {
              pl.trackIDs.push(track.id);
              showToast(`Adicionada em "${pl.name}"`);
            }
            persistPlaylists();
            openAddToPlaylist(track);
            if (activeTab === 'folders') renderMusicSheet();
            return;
          }
          // Clicking the playlist itself OPENS it to view/reorder/add more songs!
          openPlaylistView(pl.id);
        });
        playlistPickerList.appendChild(row);
      });
    }
    playlistSheetOverlay.hidden = false;
  }

  document.getElementById('btnAddPlaylistHero').addEventListener('click', () => openAddToPlaylist(queue[currentIndex]));
  document.getElementById('btnClosePlaylistSheet').addEventListener('click', () => { playlistSheetOverlay.hidden = true; });
  playlistSheetOverlay.addEventListener('click', (e) => { if (e.target === playlistSheetOverlay) playlistSheetOverlay.hidden = true; });
  document.getElementById('btnCreateAndAddPl').addEventListener('click', () => {
    const name = (newPlInput.value || '').trim();
    if (!name) return;
    const pl = { id: String(Date.now()), name, trackIDs: pendingTrackForPlaylist ? [pendingTrackForPlaylist.id] : [] };
    userPlaylists.unshift(pl);
    persistPlaylists();
    showToast(`Playlist "${name}" criada!`);
    if (pendingTrackForPlaylist) openAddToPlaylist(pendingTrackForPlaylist);
    if (activeTab === 'folders') renderMusicSheet();
  });

  // Smart Folder Multi-Select Picker for adding songs into a Playlist
  const plFolderPickerOverlay = document.getElementById('plFolderPickerOverlay');
  const plFolderPickerTitle = document.getElementById('plFolderPickerTitle');
  const plFolderPickerList = document.getElementById('plFolderPickerList');
  const plPickerSearch = document.getElementById('plPickerSearch');
  const btnPickerBack = document.getElementById('btnPickerBack');
  const btnConfirmPickerAdd = document.getElementById('btnConfirmPickerAdd');
  let pickerTargetPlaylistId = null;
  let pickerCurrentFolder = null;
  const pickerSelectedIds = new Set();

  function openPlaylistFolderPicker(playlistId) {
    pickerTargetPlaylistId = playlistId;
    pickerCurrentFolder = null;
    pickerSelectedIds.clear();
    plPickerSearch.value = '';
    renderPlaylistFolderPicker();
    plFolderPickerOverlay.hidden = false;
  }

  function renderPlaylistFolderPicker() {
    const pl = userPlaylists.find((x) => x.id === pickerTargetPlaylistId);
    const existing = new Set(pl ? pl.trackIDs : []);
    const q = (plPickerSearch.value || '').trim().toLowerCase();
    plFolderPickerList.innerHTML = '';

    btnConfirmPickerAdd.hidden = pickerSelectedIds.size === 0;
    btnConfirmPickerAdd.textContent = `Adicionar ${pickerSelectedIds.size} música(s)`;

    if (!pickerCurrentFolder) {
      plFolderPickerTitle.textContent = 'Escolher Pasta';
      btnPickerBack.hidden = true;
      folders.filter((f) => !q || f.name.toLowerCase().includes(q) || f.tracks.some((t) => t.title.toLowerCase().includes(q)))
        .forEach((folder) => {
          const pickedInFolder = folder.tracks.filter((t) => pickerSelectedIds.has(t.id)).length;
          const btn = document.createElement('button');
          btn.className = 'list-item';
          btn.innerHTML = `
            <div class="list-badge">📁</div>
            <div class="list-text"><div class="list-title">${folder.name}</div><div class="list-sub">${folder.tracks.length} música(s)</div></div>
            ${pickedInFolder > 0 ? `<span class="pl-toggle-pill added">+${pickedInFolder}</span>` : '<span style="color:var(--dim);font-size:18px;">›</span>'}
          `;
          btn.addEventListener('click', () => { pickerCurrentFolder = folder; plPickerSearch.value = ''; renderPlaylistFolderPicker(); });
          plFolderPickerList.appendChild(btn);
        });
    } else {
      plFolderPickerTitle.textContent = pickerCurrentFolder.name;
      btnPickerBack.hidden = false;
      const visible = pickerCurrentFolder.tracks.filter((t) => !q || t.title.toLowerCase().includes(q));
      const selectable = visible.filter((t) => !existing.has(t.id));
      if (selectable.length) {
        const allPicked = selectable.every((t) => pickerSelectedIds.has(t.id));
        const selAll = document.createElement('button');
        selAll.className = 'list-item playing';
        selAll.innerHTML = `<div class="list-badge">${allPicked ? '✓' : '◎'}</div><div class="list-text"><div class="list-title" style="color:var(--amber);">${allPicked ? 'Desmarcar todas desta pasta' : `Selecionar todas (${selectable.length})`}</div></div>`;
        selAll.addEventListener('click', () => {
          selectable.forEach((t) => { if (allPicked) pickerSelectedIds.delete(t.id); else pickerSelectedIds.add(t.id); });
          renderPlaylistFolderPicker();
        });
        plFolderPickerList.appendChild(selAll);
      }

      visible.forEach((track) => {
        const already = existing.has(track.id);
        const picked = pickerSelectedIds.has(track.id);
        const btn = document.createElement('button');
        btn.className = `list-item${picked ? ' playing' : ''}`;
        btn.innerHTML = `
          <div class="list-badge" style="color:${already ? '#2ee67a' : (picked ? '#000' : 'var(--dim)')};background:${picked ? 'linear-gradient(135deg,var(--fire),var(--amber))' : ''};">${already ? '✓' : (picked ? '✓' : '○')}</div>
          <div class="list-text"><div class="list-title">${track.title}</div><div class="list-sub">${already ? 'Já está na playlist' : pickerCurrentFolder.name}</div></div>
        `;
        btn.addEventListener('click', () => {
          if (already) return;
          if (picked) pickerSelectedIds.delete(track.id); else pickerSelectedIds.add(track.id);
          renderPlaylistFolderPicker();
        });
        plFolderPickerList.appendChild(btn);
      });
    }
  }

  btnPickerBack.addEventListener('click', () => { pickerCurrentFolder = null; plPickerSearch.value = ''; renderPlaylistFolderPicker(); });
  plPickerSearch.addEventListener('input', renderPlaylistFolderPicker);
  document.getElementById('btnCloseFolderPicker').addEventListener('click', () => { plFolderPickerOverlay.hidden = true; });
  plFolderPickerOverlay.addEventListener('click', (e) => { if (e.target === plFolderPickerOverlay) plFolderPickerOverlay.hidden = true; });
  btnConfirmPickerAdd.addEventListener('click', () => {
    const pl = userPlaylists.find((x) => x.id === pickerTargetPlaylistId);
    if (!pl) return;
    let added = 0;
    pickerSelectedIds.forEach((id) => {
      if (!pl.trackIDs.includes(id)) { pl.trackIDs.push(id); added++; }
    });
    persistPlaylists();
    plFolderPickerOverlay.hidden = true;
    showToast(`+${added} música(s) adicionada(s) em "${pl.name}"`);
    if (activeFolderView && activeFolderView.playlistId === pl.id) {
      activeFolderView.tracks = resolvePlaylistTracks(pl);
      renderMusicSheet();
    }
  });

  document.getElementById('btnOpenQueue').addEventListener('click', () => { renderQueueSheet(); queueOverlay.hidden = false; });
  document.getElementById('btnCloseQueue').addEventListener('click', () => { queueOverlay.hidden = true; });
  queueOverlay.addEventListener('click', (e) => { if (e.target === queueOverlay) queueOverlay.hidden = true; });

  // Sleep Timer (1s interval)
  const sleepStatusRow = document.getElementById('sleepStatusRow');
  const sleepCountdown = document.getElementById('sleepCountdown');

  function setSleepTimer(mins) {
    sleepFadeMult = 1;
    applyFaderToAudio();
    sleepRemaining = mins > 0 ? mins * 60 : 0;
    document.querySelectorAll('.timer-pill').forEach((p) => p.classList.toggle('active', Number(p.dataset.mins) === mins));
    updateSleepUI();
  }

  function updateSleepUI() {
    const active = sleepRemaining > 0;
    sleepStatusRow.hidden = !active;
    topSleepPill.hidden = !active;
    if (active) {
      const txt = formatTime(sleepRemaining);
      sleepCountdown.textContent = txt;
      topSleepText.textContent = txt;
    }
  }

  document.querySelectorAll('.timer-pill').forEach((pill) => {
    pill.addEventListener('click', () => setSleepTimer(Number(pill.dataset.mins)));
  });

  setInterval(() => {
    if (sleepRemaining > 0) {
      sleepRemaining = Math.max(0, sleepRemaining - 1);
      if (sleepRemaining <= 3 && sleepRemaining > 0) {
        sleepFadeMult = sleepRemaining / 3;
        applyFaderToAudio();
      } else if (sleepRemaining === 0) {
        if (isPlaying) btnPlay.click();
        sleepFadeMult = 1;
        applyFaderToAudio();
        document.querySelectorAll('.timer-pill').forEach((p) => p.classList.toggle('active', Number(p.dataset.mins) === 0));
        showToast('🌙 Sleep Timer pausou a música');
      }
      updateSleepUI();
    }
  }, 1000);

  // Folder Library + Recent Sort + Refresh
  const folderInput = document.getElementById('folderInput');
  const folderInputChange = document.getElementById('folderInputChange');
  const configFolderInput = document.getElementById('configFolderInput');
  const musicListContainer = document.getElementById('musicListContainer');
  const musicSheetTitle = document.getElementById('musicSheetTitle');
  const btnFolderBack = document.getElementById('btnFolderBack');
  const btnSortFolders = document.getElementById('btnSortFolders');
  const btnPickFolderTop = document.getElementById('btnPickFolderTop');
  const folderRefreshRow = document.getElementById('folderRefreshRow');
  const refreshBanner = document.getElementById('refreshBanner');
  const rootFolderLabel = document.getElementById('rootFolderLabel');
  const libraryCountLabel = document.getElementById('libraryCountLabel');
  const musicSearch = document.getElementById('musicSearch');
  const AUDIO_EXTS = new Set(['mp3', 'm4a', 'wav', 'aac', 'flac', 'ogg', 'webm']);

  function sortFoldersList() {
    if (folderSortMode === 'recent') {
      folders.sort((a, b) => (b.modified || 0) - (a.modified || 0) || a.name.localeCompare(b.name, 'pt-BR', { numeric: true }));
    } else {
      folders.sort((a, b) => a.name.localeCompare(b.name, 'pt-BR', { numeric: true }));
    }
  }

  function loadDemoLibrary() {
    hasPickedRealFolder = false;
    folders = [
      {
        name: 'Sua Música - Demo Paredão',
        modified: Date.now(),
        tracks: [
          { id: 'demo-1', title: 'PIGPLAYER DEMO BASS', folderName: 'Sua Música - Demo Paredão', isDemo: true },
          { id: 'demo-2', title: 'GRAVE FORTE 02 (DEMO)', folderName: 'Sua Música - Demo Paredão', isDemo: true }
        ]
      },
      {
        name: 'Sua Música - Forró & Piseiro',
        modified: Date.now() - 60000,
        tracks: [
          { id: 'demo-3', title: 'PISEIRO AO VIVO (DEMO)', folderName: 'Sua Música - Forró & Piseiro', isDemo: true }
        ]
      },
      {
        name: 'Sua Música - Sertanejo Mix',
        modified: Date.now() - 120000,
        tracks: [
          { id: 'demo-4', title: 'MODÃO AUTOMOTIVO (DEMO)', folderName: 'Sua Música - Sertanejo Mix', isDemo: true }
        ]
      }
    ];
    queue = [...folders[0].tracks];
    currentIndex = 0;
    isDemoMode = true;
    rootFolderLabel.textContent = 'Modo Demo (Carregue sua pasta)';
    libraryCountLabel.textContent = '3 pastas • 4 faixas demo';
    btnPickFolderTop.hidden = false;
    folderRefreshRow.hidden = true;
    updateFavHeroUI();
    renderMusicSheet();
  }

  function handleFolderFiles(fileList) {
    const files = Array.from(fileList || []);
    if (!files.length) return;
    const map = new Map();
    const modMap = new Map();
    let rootName = 'Pasta Selecionada';

    for (const file of files) {
      const ext = (file.name.split('.').pop() || '').toLowerCase();
      if (!AUDIO_EXTS.has(ext)) continue;
      const rel = file.webkitRelativePath || file.name;
      const parts = rel.split('/');
      if (parts.length > 1) rootName = parts[0];
      const folderName = parts.length >= 3 ? parts[parts.length - 2] : parts.length === 2 ? parts[0] : 'Músicas';
      if (!map.has(folderName)) map.set(folderName, []);
      map.get(folderName).push({
        id: rel,
        title: file.name.replace(/\.[^/.]+$/, ''),
        folderName,
        objectURL: URL.createObjectURL(file),
        isDemo: false
      });
      modMap.set(folderName, Math.max(modMap.get(folderName) || 0, file.lastModified || 0));
    }

    const built = Array.from(map.entries()).map(([name, tracks]) => ({
      name,
      modified: modMap.get(name) || 0,
      tracks: tracks.sort((a, b) => a.title.localeCompare(b.title, 'pt-BR', { numeric: true }))
    }));

    if (!built.length) { alert('Nenhuma música encontrada nesta pasta.'); return; }
    hasPickedRealFolder = true;
    folders = built;
    sortFoldersList();
    activeFolderView = null;
    const totalTracks = folders.reduce((acc, f) => acc + f.tracks.length, 0);
    rootFolderLabel.textContent = rootName;
    libraryCountLabel.textContent = `${folders.length} pasta(s) • ${totalTracks} música(s)`;
    btnPickFolderTop.hidden = true;
    folderRefreshRow.hidden = false;
    renderMusicSheet();
  }

  folderInput.addEventListener('change', (e) => handleFolderFiles(e.target.files));
  folderInputChange.addEventListener('change', (e) => handleFolderFiles(e.target.files));
  configFolderInput.addEventListener('change', (e) => { handleFolderFiles(e.target.files); switchTab('folders'); });
  document.getElementById('btnLoadDemo').addEventListener('click', () => { loadDemoLibrary(); switchTab('player'); });

  document.getElementById('btnRefreshFolders').addEventListener('click', () => {
    const totalTracks = folders.reduce((acc, f) => acc + f.tracks.length, 0);
    refreshBanner.textContent = `✓ Tudo atualizado (${folders.length} pastas • ${totalTracks} músicas)`;
    refreshBanner.hidden = false;
    clearTimeout(refreshBanner._t);
    refreshBanner._t = setTimeout(() => { refreshBanner.hidden = true; }, 3200);
  });

  btnSortFolders.addEventListener('click', () => {
    folderSortMode = folderSortMode === 'recent' ? 'az' : 'recent';
    btnSortFolders.textContent = folderSortMode === 'recent' ? '↕ Recentes' : '↕ A–Z';
    sortFoldersList();
    renderMusicSheet();
  });

  function renderMusicSheet() {
    const q = (musicSearch.value || '').trim().toLowerCase();
    musicListContainer.innerHTML = '';

    if (!activeFolderView) {
      musicSheetTitle.textContent = 'Pastas de Músicas';
      btnFolderBack.hidden = true;
      btnSortFolders.hidden = false;

      if (!q && favoriteIDs.size > 0) {
        const favTracks = folders.flatMap((f) => f.tracks).filter((t) => favoriteIDs.has(t.id));
        if (favTracks.length > 0) {
          const favBtn = document.createElement('button');
          favBtn.className = 'list-item playing';
          favBtn.innerHTML = `
            <div class="list-badge" style="background:linear-gradient(135deg,var(--fire),var(--amber));color:#000;">♥</div>
            <div class="list-text"><div class="list-title" style="color:var(--amber);">Músicas Favoritas</div><div class="list-sub">${favTracks.length} favorita(s)</div></div>
            <span style="color:rgba(255,255,255,.35);font-size:18px;">›</span>
          `;
          favBtn.addEventListener('click', () => { activeFolderView = { name: 'Músicas Favoritas', tracks: favTracks }; renderMusicSheet(); });
          musicListContainer.appendChild(favBtn);
        }
      }

      // Custom Playlists Section
      if (!q) {
        const plTag = document.createElement('div');
        plTag.className = 'pl-section-tag';
        plTag.textContent = 'Minhas Playlists';
        musicListContainer.appendChild(plTag);

        const newPlBtn = document.createElement('button');
        newPlBtn.className = 'list-item';
        newPlBtn.innerHTML = `
          <div class="list-badge">+</div>
          <div class="list-text"><div class="list-title" style="color:var(--amber);">Nova Playlist</div><div class="list-sub">Misture músicas de várias pastas</div></div>
        `;
        newPlBtn.addEventListener('click', () => {
          const name = prompt('Nome da nova playlist (ex: Churrasco, Viagem):');
          if (!name || !name.trim()) return;
          userPlaylists.unshift({ id: String(Date.now()), name: name.trim(), trackIDs: [] });
          persistPlaylists();
          renderMusicSheet();
        });
        musicListContainer.appendChild(newPlBtn);

        userPlaylists.forEach((pl) => {
          const plTracks = resolvePlaylistTracks(pl);
          const row = document.createElement('div');
          row.className = 'list-item';
          row.innerHTML = `
            <div class="list-badge">♫</div>
            <div class="list-text"><div class="list-title">${pl.name}</div><div class="list-sub">${plTracks.length} música(s)</div></div>
            <button class="track-mini-action" data-del-pl title="Apagar Playlist">🗑</button>
          `;
          row.addEventListener('click', (e) => {
            if (e.target.closest('[data-del-pl]')) {
              if (confirm(`Apagar playlist "${pl.name}"?`)) {
                userPlaylists = userPlaylists.filter((x) => x.id !== pl.id);
                persistPlaylists();
                renderMusicSheet();
              }
              return;
            }
            activeFolderView = { name: pl.name, tracks: plTracks, playlistId: pl.id };
            renderMusicSheet();
          });
          musicListContainer.appendChild(row);
        });

        const folderTag = document.createElement('div');
        folderTag.className = 'pl-section-tag';
        folderTag.textContent = 'Pastas de Músicas';
        musicListContainer.appendChild(folderTag);
      }

      folders.filter((f) => !q || f.name.toLowerCase().includes(q) || f.tracks.some((t) => t.title.toLowerCase().includes(q)))
        .forEach((folder) => {
          const btn = document.createElement('button');
          btn.className = 'list-item';
          btn.innerHTML = `
            <div class="list-badge">📁</div>
            <div class="list-text"><div class="list-title">${folder.name}</div><div class="list-sub">${folder.tracks.length} música(s)</div></div>
            <span style="color:rgba(255,255,255,.35);font-size:18px;">›</span>
          `;
          btn.addEventListener('click', () => { activeFolderView = folder; musicSearch.value = ''; renderMusicSheet(); });
          musicListContainer.appendChild(btn);
        });
    } else {
      musicSheetTitle.textContent = activeFolderView.name;
      btnFolderBack.hidden = false;
      btnSortFolders.hidden = true;

      // Smart Playlist Action Deck (Play, Shuffle, + Adicionar por Pasta)
      if (activeFolderView.playlistId) {
        const plObj = userPlaylists.find((x) => x.id === activeFolderView.playlistId);
        if (plObj) activeFolderView.tracks = resolvePlaylistTracks(plObj);

        const deck = document.createElement('div');
        deck.className = 'pl-action-deck';
        deck.innerHTML = `
          <button class="pl-act-btn primary" data-pl-play type="button">▶ Tocar</button>
          <button class="pl-act-btn" data-pl-shuffle type="button">🔀 Aleatório</button>
          <button class="pl-act-btn accent" data-pl-add-folder type="button">📁+ Pastas</button>
        `;
        deck.querySelector('[data-pl-play]').addEventListener('click', () => {
          if (activeFolderView.tracks.length) { playTrack(activeFolderView.tracks[0], activeFolderView.tracks); switchTab('player'); }
        });
        deck.querySelector('[data-pl-shuffle]').addEventListener('click', () => {
          if (activeFolderView.tracks.length) {
            const sh = [...activeFolderView.tracks].sort(() => Math.random() - 0.5);
            playTrack(sh[0], sh);
            switchTab('player');
          }
        });
        deck.querySelector('[data-pl-add-folder]').addEventListener('click', () => openPlaylistFolderPicker(activeFolderView.playlistId));
        musicListContainer.appendChild(deck);
      }

      const filteredTracks = activeFolderView.tracks.filter((t) => !q || t.title.toLowerCase().includes(q));
      if (!filteredTracks.length && activeFolderView.playlistId) {
        const empty = document.createElement('div');
        empty.style.cssText = 'text-align:center;color:var(--muted);font-size:12.5px;padding:26px 14px;';
        empty.textContent = 'Playlist vazia. Clique em "📁+ Pastas" acima para escolher músicas das suas pastas!';
        musicListContainer.appendChild(empty);
      }

      filteredTracks.forEach((track, idx) => {
        const current = queue[currentIndex];
        const isCurrent = current && current.id === track.id;
        const isFav = favoriteIDs.has(track.id);
        const row = document.createElement('div');
        row.className = `list-item${isCurrent ? ' playing' : ''}`;
        row.innerHTML = `
          <div class="list-badge">${String(idx + 1).padStart(2, '0')}</div>
          <div class="list-text"><div class="list-title">${track.title}</div><div class="list-sub">${track.folderName}</div></div>
          ${activeFolderView.playlistId
            ? `<div class="pl-order-btns">
                 <button class="pl-order-btn" data-move-top title="Mover para 1º lugar">⤒</button>
                 <button class="pl-order-btn" data-move-up title="Subir">↑</button>
                 <button class="pl-order-btn" data-move-down title="Descer">↓</button>
                 <button class="pl-order-btn" data-move-bot title="Mover para último lugar">⤓</button>
                 <button class="pl-order-btn" data-rm-pl title="Remover da Playlist">✕</button>
               </div>`
            : `<button class="track-mini-action" data-add-pl title="Adicionar à Playlist">＋</button>
               <button class="track-mini-action" data-next title="Tocar a Seguir">⤵</button>
               <button class="track-mini-action${isFav ? ' fav-on' : ''}" data-fav title="Favoritar">${isFav ? '♥' : '♡'}</button>`}
        `;
        row.addEventListener('click', (e) => {
          if (e.target.closest('[data-add-pl]')) { openAddToPlaylist(track); return; }
          if (activeFolderView.playlistId) {
            const pl = userPlaylists.find((x) => x.id === activeFolderView.playlistId);
            if (pl) {
              const i = pl.trackIDs.indexOf(track.id);
              if (e.target.closest('[data-move-top]') && i > 0) {
                pl.trackIDs.splice(i, 1); pl.trackIDs.unshift(track.id);
                persistPlaylists(); renderMusicSheet(); showToast('Movida para 1º lugar!'); return;
              }
              if (e.target.closest('[data-move-bot]') && i >= 0 && i < pl.trackIDs.length - 1) {
                pl.trackIDs.splice(i, 1); pl.trackIDs.push(track.id);
                persistPlaylists(); renderMusicSheet(); showToast('Movida para último lugar!'); return;
              }
              if (e.target.closest('[data-move-up]') && i > 0) {
                [pl.trackIDs[i - 1], pl.trackIDs[i]] = [pl.trackIDs[i], pl.trackIDs[i - 1]];
                persistPlaylists(); renderMusicSheet(); return;
              }
              if (e.target.closest('[data-move-down]') && i >= 0 && i < pl.trackIDs.length - 1) {
                [pl.trackIDs[i + 1], pl.trackIDs[i]] = [pl.trackIDs[i], pl.trackIDs[i + 1]];
                persistPlaylists(); renderMusicSheet(); return;
              }
              if (e.target.closest('[data-rm-pl]')) {
                pl.trackIDs = pl.trackIDs.filter((id) => id !== track.id);
                persistPlaylists(); renderMusicSheet(); return;
              }
            }
          }
          if (e.target.closest('[data-next]')) {
            const pos = Math.min(queue.length, currentIndex + 1);
            queue.splice(pos, 0, track);
            showToast(`Próxima: ${track.title}`);
            return;
          }
          if (e.target.closest('[data-fav]')) {
            if (favoriteIDs.has(track.id)) favoriteIDs.delete(track.id); else favoriteIDs.add(track.id);
            updateFavHeroUI();
            renderMusicSheet();
            return;
          }
          playTrack(track, activeFolderView.tracks);
          switchTab('player');
        });
        musicListContainer.appendChild(row);
      });
    }
  }

  btnFolderBack.addEventListener('click', () => { activeFolderView = null; musicSearch.value = ''; renderMusicSheet(); });
  musicSearch.addEventListener('input', renderMusicSheet);

  // Equalizer + Loudness + Custom Presets
  const presetChipsEl = document.getElementById('presetChips');
  const eqBandsGrid = document.getElementById('eqBandsGrid');
  const eqEnabledToggle = document.getElementById('eqEnabledToggle');
  const eqPresetLabel = document.getElementById('eqPresetLabel');
  const btnFlat = document.getElementById('btnFlat');
  const btnLoudness = document.getElementById('btnLoudness');
  const btnSavePreset = document.getElementById('btnSavePreset');
  const bassBoostSlider = document.getElementById('bassBoostSlider');
  const bassBoostValue = document.getElementById('bassBoostValue');
  const antiClipToggle = document.getElementById('antiClipToggle');
  const configAntiClip = document.getElementById('configAntiClip');
  const eqSlidersCard = document.getElementById('eqSlidersCard');

  const bandSliderEls = [];
  const bandValEls = [];

  EQ_LABELS.forEach((label, idx) => {
    const col = document.createElement('div');
    col.className = 'eq-band-col';
    col.innerHTML = `<span class="eq-band-val">0</span><div class="eq-band-slider-wrap"><input class="eq-band-slider" type="range" min="-12" max="12" step="1" value="0" /></div><span class="eq-band-label">${label}</span>`;
    const slider = col.querySelector('input');
    const valEl = col.querySelector('.eq-band-val');
    slider.addEventListener('input', () => {
      bandGains[idx] = Number(slider.value);
      activeCustomPresetId = null;
      selectedPreset = 'Personalizado';
      syncEQUI();
    });
    bandSliderEls.push(slider);
    bandValEls.push(valEl);
    eqBandsGrid.appendChild(col);
  });

  function renderPresetChips() {
    presetChipsEl.innerHTML = '';
    customPresets.forEach((cp) => {
      const chip = document.createElement('button');
      chip.type = 'button';
      chip.className = `preset-chip custom${activeCustomPresetId === cp.id ? ' active' : ''}`;
      chip.textContent = `★ ${cp.name}`;
      chip.title = 'Clique para aplicar • Botão direito para apagar';
      chip.addEventListener('click', () => {
        eqEnabled = true;
        bandGains = [...cp.gains];
        bassBoostDB = cp.bassBoostDB;
        loudnessEnabled = cp.loudnessEnabled;
        activeCustomPresetId = cp.id;
        selectedPreset = 'Personalizado';
        syncEQUI();
      });
      chip.addEventListener('contextmenu', (e) => {
        e.preventDefault();
        if (confirm(`Apagar preset "${cp.name}"?`)) {
          customPresets = customPresets.filter((x) => x.id !== cp.id);
          if (activeCustomPresetId === cp.id) activeCustomPresetId = null;
          localStorage.setItem('pig_custom_presets', JSON.stringify(customPresets));
          syncEQUI();
        }
      });
      presetChipsEl.appendChild(chip);
    });

    Object.keys(EQ_PRESETS).forEach((name) => {
      const chip = document.createElement('button');
      chip.type = 'button';
      chip.className = `preset-chip${selectedPreset === name && !activeCustomPresetId ? ' active' : ''}`;
      chip.textContent = name;
      chip.addEventListener('click', () => {
        eqEnabled = true;
        activeCustomPresetId = null;
        selectedPreset = name;
        bandGains = [...EQ_PRESETS[name].gains];
        bassBoostDB = EQ_PRESETS[name].bass;
        syncEQUI();
      });
      presetChipsEl.appendChild(chip);
    });
  }

  function syncEQUI() {
    eqEnabledToggle.checked = eqEnabled;
    eqPresetLabel.textContent = `Preset: ${activePresetName()}`;
    btnFlat.classList.toggle('active', selectedPreset === 'Flat' && !activeCustomPresetId);
    btnLoudness.classList.toggle('active', loudnessEnabled);
    btnLoudness.textContent = loudnessEnabled ? '⚡ LOUDNESS: ON' : '⚡ LOUDNESS';
    eqSlidersCard.style.opacity = eqEnabled ? '1' : '0.45';
    renderPresetChips();
    bandGains.forEach((g, idx) => {
      bandSliderEls[idx].value = g;
      bandSliderEls[idx].disabled = !eqEnabled;
      bandValEls[idx].textContent = g > 0 ? `+${g}` : `${g}`;
    });
    bassBoostSlider.value = bassBoostDB;
    bassBoostSlider.disabled = !eqEnabled;
    bassBoostValue.textContent = `+${bassBoostDB} dB`;
    antiClipToggle.checked = antiClip;
    configAntiClip.checked = antiClip;
    applyEQToAudio();
  }

  eqEnabledToggle.addEventListener('change', () => { eqEnabled = eqEnabledToggle.checked; syncEQUI(); });
  btnFlat.addEventListener('click', () => {
    eqEnabled = true; activeCustomPresetId = null; selectedPreset = 'Flat';
    bandGains = [...EQ_PRESETS['Flat'].gains]; bassBoostDB = 0; loudnessEnabled = false;
    syncEQUI();
  });
  btnLoudness.addEventListener('click', () => { loudnessEnabled = !loudnessEnabled; syncEQUI(); });
  btnSavePreset.addEventListener('click', () => {
    const name = prompt('Nome do seu preset (ex: Meu Carro, Caixa Bob):');
    if (!name || !name.trim()) return;
    const cp = { id: String(Date.now()), name: name.trim(), gains: [...bandGains], bassBoostDB, loudnessEnabled };
    customPresets.push(cp);
    activeCustomPresetId = cp.id;
    selectedPreset = 'Personalizado';
    localStorage.setItem('pig_custom_presets', JSON.stringify(customPresets));
    syncEQUI();
    showToast(`Preset "${cp.name}" salvo!`);
  });
  const reverbMixValue = document.getElementById('reverbMixValue');
  const reverbSliderBlock = document.getElementById('reverbSliderBlock');
  const reverbMixSlider = document.getElementById('reverbMixSlider');

  function syncReverbUI() {
    document.querySelectorAll('.reverb-pill').forEach((p) => p.classList.toggle('active', p.dataset.rev === reverbMode));
    reverbSliderBlock.hidden = reverbMode === 'off';
    reverbMixValue.textContent = reverbMode === 'off' ? 'OFF' : `${reverbMix}%`;
    reverbMixSlider.value = reverbMix;
    applyReverbToAudio();
  }

  document.querySelectorAll('.reverb-pill').forEach((pill) => {
    pill.addEventListener('click', () => {
      reverbMode = pill.dataset.rev;
      syncReverbUI();
    });
  });

  reverbMixSlider.addEventListener('input', () => {
    reverbMix = Number(reverbMixSlider.value);
    syncReverbUI();
  });

  bassBoostSlider.addEventListener('input', () => { bassBoostDB = Number(bassBoostSlider.value); syncEQUI(); });
  antiClipToggle.addEventListener('change', () => { antiClip = antiClipToggle.checked; syncEQUI(); });
  configAntiClip.addEventListener('change', () => { antiClip = configAntiClip.checked; syncEQUI(); });
  document.getElementById('vuStyleSelect').addEventListener('change', (e) => {
    vuStyle = e.target.value;
    vuCustomPickers.hidden = vuStyle !== 'custom_colors';
    paintVUStrip(ledsMini, 0.86, 0.96);
  });
  document.getElementById('vuColorLow').addEventListener('input', (e) => { vuCustomLow = e.target.value; });
  document.getElementById('vuColorMid').addEventListener('input', (e) => { vuCustomMid = e.target.value; });
  document.getElementById('vuColorHigh').addEventListener('input', (e) => { vuCustomHigh = e.target.value; });

  // Init
  applyColorTheme('fire_orange');
  loadDemoLibrary();
  updateFaderUI();
  syncEQUI();
  syncReverbUI();
  updateScrubberUI(0, DEMO_DURATION);
})();
