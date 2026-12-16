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

  const VU_SEGMENTS = 26;
  const MIN_DB = -40;
  const MAX_DB = 15;

  let folders = [];
  let activeFolderView = null;
  let queue = [];
  let currentIndex = 0;
  let isPlaying = false;
  let isDemoMode = true;
  let demoElapsed = 0;
  const DEMO_DURATION = 180;

  let faderDB = 0;
  let isMuted = false;
  let isShuffle = false;
  let repeatMode = 'all';
  let eqEnabled = true;
  let selectedPreset = 'Flat';
  let bandGains = [...EQ_PRESETS['Flat'].gains];
  let bassBoostDB = 0;
  let antiClip = true;
  let vuStyle = 'fire_amber';

  let audioCtx = null;
  let mediaSource = null;
  let eqFilters = [];
  let bassFilter = null;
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

  const heroCard = document.getElementById('heroCard');
  const btnFavHero = document.getElementById('btnFavHero');

  const audioEl = document.getElementById('audioPlayer');
  const vuLeftEl = document.getElementById('vuLeft');
  const vuRightEl = document.getElementById('vuRight');
  const emblemBars = Array.from(document.querySelectorAll('#emblemBars span'));
  const ambientGlow = document.getElementById('ambientGlow');
  const dbValueEl = document.getElementById('dbValue');
  const dbUnitEl = document.getElementById('dbUnit');
  const gainDeck = document.getElementById('gainDeck');
  const overdriveAlert = document.getElementById('overdriveAlert');
  const overdriveAlertText = document.getElementById('overdriveAlertText');
  const gainDot = document.getElementById('gainDot');
  const faderArea = document.getElementById('faderArea');
  const faderKnob = document.getElementById('faderKnob');
  const faderFill = document.getElementById('faderFill');
  const btnMute = document.getElementById('btnMute');
  const btnZeroDB = document.getElementById('btnZeroDB');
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

  // Tabs Navigation
  function switchTab(name) {
    document.querySelectorAll('.tab-view').forEach((v) => v.classList.toggle('active', v.id === `tab-${name}`));
    document.querySelectorAll('.tab-btn').forEach((b) => b.classList.toggle('active', b.dataset.tab === name));
    if (name === 'folders') renderMusicSheet();
    if (name === 'eq') syncEQUI();
  }

  document.querySelectorAll('.tab-btn').forEach((btn) => {
    btn.addEventListener('click', () => switchTab(btn.dataset.tab));
  });
  document.getElementById('topEqPill').addEventListener('click', () => switchTab('eq'));
  document.getElementById('folderChipBtn').addEventListener('click', () => switchTab('folders'));

  // Build Horizontal VU LEDs
  const ledsL = [];
  const ledsR = [];
  for (let i = 0; i < VU_SEGMENTS; i++) {
    const l = document.createElement('div');
    l.className = 'vu-led';
    vuLeftEl.appendChild(l);
    ledsL.push(l);

    const r = document.createElement('div');
    r.className = 'vu-led';
    vuRightEl.appendChild(r);
    ledsR.push(r);
  }

  function formatTime(sec) {
    if (!Number.isFinite(sec) || sec < 0) return '00:00';
    const total = Math.floor(sec);
    const m = String(Math.floor(total / 60)).padStart(2, '0');
    const s = String(total % 60).padStart(2, '0');
    return `${m}:${s}`;
  }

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
      f.type = 'peaking';
      f.frequency.value = freq;
      f.Q.value = 1.4;
      f.gain.value = 0;
      return f;
    });

    bassFilter = audioCtx.createBiquadFilter();
    bassFilter.type = 'lowshelf';
    bassFilter.frequency.value = 70;
    bassFilter.gain.value = 0;

    faderGain = audioCtx.createGain();
    limiter = audioCtx.createDynamicsCompressor();
    limiter.threshold.value = -2;
    limiter.knee.value = 4;
    limiter.ratio.value = 14;
    limiter.attack.value = 0.002;
    limiter.release.value = 0.08;

    const splitter = audioCtx.createChannelSplitter(2);
    analyserL = audioCtx.createAnalyser();
    analyserR = audioCtx.createAnalyser();
    analyserL.fftSize = 512;
    analyserR.fftSize = 512;

    let node = mediaSource;
    for (const f of eqFilters) {
      node.connect(f);
      node = f;
    }
    node.connect(bassFilter);
    bassFilter.connect(faderGain);
    faderGain.connect(limiter);
    limiter.connect(audioCtx.destination);

    limiter.connect(splitter);
    splitter.connect(analyserL, 0);
    splitter.connect(analyserR, 1);

    applyFaderToAudio();
    applyEQToAudio();
  }

  function applyFaderToAudio() {
    if (!faderGain) return;
    if (isMuted || faderDB <= MIN_DB + 0.1) {
      faderGain.gain.setTargetAtTime(0, audioCtx.currentTime, 0.015);
    } else {
      faderGain.gain.setTargetAtTime(Math.pow(10, faderDB / 20), audioCtx.currentTime, 0.015);
    }
  }

  function applyEQToAudio() {
    topEqText.textContent = eqEnabled ? `EQ: ${selectedPreset.toUpperCase()}` : 'EQ: OFF';
    topEqDot.style.opacity = eqEnabled ? '1' : '0.3';
    if (!audioCtx || eqFilters.length !== 10) return;
    eqFilters.forEach((f, idx) => {
      f.gain.setTargetAtTime(eqEnabled ? bandGains[idx] : 0, audioCtx.currentTime, 0.02);
    });
    if (bassFilter) bassFilter.gain.setTargetAtTime(eqEnabled ? bassBoostDB : 0, audioCtx.currentTime, 0.02);
    if (limiter) limiter.ratio.value = antiClip ? 14 : 1;
  }

  function startDemoSynth() {
    ensureAudioContext();
    stopDemoSynth();
    const bassNotes = [55, 55, 65.41, 73.42, 55, 55, 82.41, 73.42];
    demoInterval = setInterval(() => {
      if (!isPlaying || !isDemoMode || !audioCtx) return;
      const now = audioCtx.currentTime;
      const beat = demoStep % 8;

      if (beat % 2 === 0) {
        const osc = audioCtx.createOscillator();
        const g = audioCtx.createGain();
        osc.type = 'sine';
        osc.frequency.setValueAtTime(118, now);
        osc.frequency.exponentialRampToValueAtTime(38, now + 0.14);
        g.gain.setValueAtTime(0.62, now);
        g.gain.exponentialRampToValueAtTime(0.001, now + 0.24);
        osc.connect(g);
        g.connect(eqFilters[0]);
        osc.start(now);
        osc.stop(now + 0.25);
      }

      const bassOsc = audioCtx.createOscillator();
      const bassG = audioCtx.createGain();
      const pan = audioCtx.createStereoPanner();
      bassOsc.type = 'triangle';
      bassOsc.frequency.setValueAtTime(bassNotes[beat], now);
      bassG.gain.setValueAtTime(0.32, now);
      bassG.gain.exponentialRampToValueAtTime(0.001, now + 0.22);
      pan.pan.value = beat % 2 === 0 ? -0.18 : 0.18;
      bassOsc.connect(bassG);
      bassG.connect(pan);
      pan.connect(eqFilters[0]);
      bassOsc.start(now);
      bassOsc.stop(now + 0.23);

      const hiOsc = audioCtx.createOscillator();
      const hiG = audioCtx.createGain();
      const hiPan = audioCtx.createStereoPanner();
      hiOsc.type = 'square';
      hiOsc.frequency.setValueAtTime(beat % 2 === 1 ? 880 : 660, now);
      hiG.gain.setValueAtTime(beat % 2 === 1 ? 0.08 : 0.04, now);
      hiG.gain.exponentialRampToValueAtTime(0.001, now + 0.09);
      hiPan.pan.value = beat % 2 === 1 ? 0.35 : -0.35;
      hiOsc.connect(hiG);
      hiG.connect(hiPan);
      hiPan.connect(eqFilters[0]);
      hiOsc.start(now);
      hiOsc.stop(now + 0.1);

      demoStep++;
      demoElapsed = Math.min(DEMO_DURATION, demoElapsed + 0.24);
      if (demoElapsed >= DEMO_DURATION) demoElapsed = 0;
      updateScrubberUI(demoElapsed, DEMO_DURATION);
    }, 240);
  }

  function stopDemoSynth() {
    if (demoInterval) {
      clearInterval(demoInterval);
      demoInterval = null;
    }
  }

  // Real-time 60fps Horizontal Stereo VU Meter + Emblem Reactive Pulse
  const bufL = new Float32Array(512);
  const bufR = new Float32Array(512);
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

  function paintVUStrip(leds, norm, peakNorm) {
    const litCount = Math.round(norm * VU_SEGMENTS);
    const peakIdx = peakNorm > 0.03 ? Math.min(VU_SEGMENTS - 1, Math.max(0, Math.round(peakNorm * VU_SEGMENTS) - 1)) : -1;
    for (let i = 0; i < VU_SEGMENTS; i++) {
      const el = leds[i];
      el.className = 'vu-led';
      if (i === peakIdx && i >= litCount) {
        el.classList.add(i / (VU_SEGMENTS - 1) > 0.85 ? 'lit-red' : 'peak-white');
      } else if (i < litCount) {
        const ratio = i / (VU_SEGMENTS - 1);
        if (ratio > 0.88) el.classList.add('lit-red');
        else if (vuStyle === 'sport_spectrum' && ratio > 0.72) el.classList.add('lit-gold');
        else if (ratio > 0.62) el.classList.add('lit-amber');
        else el.classList.add('lit-fire');
      }
    }
  }

  function renderVULoop() {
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

    const energy = (smoothL + smoothR) * 0.5;
    ambientGlow.style.opacity = String(0.55 + energy * 0.65);
    emblemBars.forEach((bar, idx) => {
      const boost = isPlaying ? energy * (idx === 2 ? 28 : 20) : 0;
      bar.style.height = `${Math.min(74, baseHeights[idx] + boost)}px`;
    });

    requestAnimationFrame(renderVULoop);
  }
  requestAnimationFrame(renderVULoop);

  // Horizontal Gain Deck Interaction
  function updateFaderUI() {
    const pct = ((faderDB - MIN_DB) / (MAX_DB - MIN_DB)) * 100;
    const isOver = !isMuted && faderDB > 0;
    const isExtreme = !isMuted && faderDB >= 8;

    faderKnob.style.left = `${pct}%`;
    faderFill.style.width = `${pct}%`;
    faderFill.style.opacity = isMuted ? '0.22' : '1';
    faderFill.style.background = isExtreme
      ? 'linear-gradient(90deg, #ff5a00, #ff2a32)'
      : 'linear-gradient(90deg, #ff5a00, #ff951e)';

    gainDot.classList.toggle('muted', isMuted || isOver);
    btnMute.classList.toggle('muted', isMuted);
    btnZeroDB.classList.toggle('active', Math.round(faderDB) === 0);

    gainDeck.classList.toggle('overdrive', isOver && !isExtreme);
    gainDeck.classList.toggle('extreme', isExtreme);
    overdriveAlert.hidden = !isOver;
    overdriveAlert.classList.toggle('extreme', isExtreme);
    overdriveAlertText.textContent = isExtreme ? 'CUIDADO!! GANHO EXTREMO' : 'CUIDADO!! ACIMA DE 0 dB';

    if (isMuted) {
      dbValueEl.textContent = 'SILENCIADO';
      dbValueEl.className = 'muted-text';
      dbUnitEl.hidden = true;
    } else {
      const rounded = Math.round(faderDB);
      dbValueEl.textContent = rounded > 0 ? `+${rounded}` : `${rounded}`;
      dbValueEl.className = isExtreme ? 'muted-text' : (rounded > 0 ? 'boosted' : '');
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
    let db = MIN_DB + norm * (MAX_DB - MIN_DB);
    if (Math.abs(db) < 0.8) db = 0;
    faderDB = Math.round(db);
    updateFaderUI();
  }

  faderArea.addEventListener('pointerdown', (e) => {
    draggingFader = true;
    faderArea.setPointerCapture(e.pointerId);
    handleFaderPointer(e.clientX);
  });
  faderArea.addEventListener('pointermove', (e) => {
    if (draggingFader) handleFaderPointer(e.clientX);
  });
  faderArea.addEventListener('pointerup', () => { draggingFader = false; });

  btnMute.addEventListener('click', () => {
    isMuted = !isMuted;
    updateFaderUI();
  });
  btnZeroDB.addEventListener('click', () => {
    faderDB = 0;
    updateFaderUI();
  });

  // Playback Controls
  function updatePlayIcon() {
    playIcon.innerHTML = isPlaying
      ? '<path d="M6 5h4v14H6zm8 0h4v14h-4z"/>'
      : '<path d="M8 5v14l11-7z"/>';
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
    const cur = queue[currentIndex];
    if (!cur) return;
    if (favoriteIDs.has(cur.id)) favoriteIDs.delete(cur.id);
    else favoriteIDs.add(cur.id);
    updateFavHeroUI();
  });

  // Swipe left/right on Hero Card to skip tracks
  let swipeStartX = null;
  heroCard.addEventListener('pointerdown', (e) => {
    if (e.target.closest('button')) return;
    swipeStartX = e.clientX;
  });
  heroCard.addEventListener('pointerup', (e) => {
    if (swipeStartX === null) return;
    const dx = e.clientX - swipeStartX;
    swipeStartX = null;
    if (dx < -55) playNext();
    else if (dx > 55) playPrev();
  });

  function playTrack(track, trackQueue) {
    ensureAudioContext();
    stopDemoSynth();
    queue = trackQueue;
    currentIndex = Math.max(0, queue.indexOf(track));
    isDemoMode = Boolean(track.isDemo);

    trackFolderChip.textContent = track.folderName.toUpperCase();
    trackTitleEl.textContent = track.title.toUpperCase();
    trackSubtitleEl.textContent = track.folderName;
    updateFavHeroUI();

    if (isDemoMode) {
      audioEl.pause();
      isPlaying = true;
      updatePlayIcon();
      startDemoSynth();
    } else {
      audioEl.src = track.objectURL;
      audioEl.play().then(() => {
        isPlaying = true;
        updatePlayIcon();
      }).catch(() => {});
    }
  }

  btnPlay.addEventListener('click', () => {
    ensureAudioContext();
    if (isDemoMode) {
      isPlaying = !isPlaying;
      updatePlayIcon();
      if (isPlaying) startDemoSynth();
      else stopDemoSynth();
      return;
    }
    if (!audioEl.src && queue.length > 0) {
      playTrack(queue[0], queue);
      return;
    }
    if (isPlaying) {
      audioEl.pause();
      isPlaying = false;
    } else {
      audioEl.play();
      isPlaying = true;
    }
    updatePlayIcon();
  });

  function playNext() {
    if (!queue.length) return;
    if (isShuffle && queue.length > 1) {
      let nextIdx = currentIndex;
      while (nextIdx === currentIndex) nextIdx = Math.floor(Math.random() * queue.length);
      currentIndex = nextIdx;
    } else if (currentIndex + 1 < queue.length) {
      currentIndex++;
    } else if (repeatMode === 'all') {
      currentIndex = 0;
    } else {
      isPlaying = false;
      updatePlayIcon();
      return;
    }
    playTrack(queue[currentIndex], queue);
  }

  function playPrev() {
    if (!queue.length) return;
    if (!isDemoMode && audioEl.currentTime > 3) {
      audioEl.currentTime = 0;
      return;
    }
    if (currentIndex > 0) currentIndex--;
    else if (repeatMode === 'all') currentIndex = queue.length - 1;
    playTrack(queue[currentIndex], queue);
  }

  btnNext.addEventListener('click', playNext);
  btnPrev.addEventListener('click', playPrev);
  btnShuffle.addEventListener('click', () => {
    isShuffle = !isShuffle;
    btnShuffle.classList.toggle('active', isShuffle);
  });
  btnRepeat.addEventListener('click', () => {
    repeatMode = repeatMode === 'off' ? 'all' : repeatMode === 'all' ? 'one' : 'off';
    btnRepeat.classList.toggle('active', repeatMode !== 'off');
    repeatOneBadge.hidden = repeatMode !== 'one';
  });

  audioEl.addEventListener('timeupdate', () => { if (!isDemoMode) updateScrubberUI(audioEl.currentTime, audioEl.duration); });
  audioEl.addEventListener('loadedmetadata', () => { if (!isDemoMode) updateScrubberUI(0, audioEl.duration); });
  audioEl.addEventListener('ended', () => {
    if (repeatMode === 'one') { audioEl.currentTime = 0; audioEl.play(); }
    else playNext();
  });

  scrubberTrack.addEventListener('click', (e) => {
    const rect = scrubberTrack.getBoundingClientRect();
    const pct = Math.max(0, Math.min(1, (e.clientX - rect.left) / rect.width));
    if (isDemoMode) {
      demoElapsed = pct * DEMO_DURATION;
      updateScrubberUI(demoElapsed, DEMO_DURATION);
    } else if (audioEl.duration) {
      audioEl.currentTime = pct * audioEl.duration;
    }
  });

  // Folder Library
  const folderInput = document.getElementById('folderInput');
  const configFolderInput = document.getElementById('configFolderInput');
  const musicListContainer = document.getElementById('musicListContainer');
  const musicSheetTitle = document.getElementById('musicSheetTitle');
  const btnFolderBack = document.getElementById('btnFolderBack');
  const rootFolderLabel = document.getElementById('rootFolderLabel');
  const libraryCountLabel = document.getElementById('libraryCountLabel');
  const musicSearch = document.getElementById('musicSearch');
  const AUDIO_EXTS = new Set(['mp3', 'm4a', 'wav', 'aac', 'flac', 'ogg', 'webm']);

  function loadDemoLibrary() {
    folders = [{
      name: 'Sua Música - Demo Paredão',
      tracks: [{
        id: 'demo-1',
        title: 'PIGPLAYER DEMO BASS',
        folderName: 'Sua Música - Demo Paredão',
        isDemo: true
      }]
    }];
    queue = folders[0].tracks;
    currentIndex = 0;
    isDemoMode = true;
    rootFolderLabel.textContent = 'Modo Demo (Carregue sua pasta)';
    libraryCountLabel.textContent = '1 pasta • 1 faixa demo';
    renderMusicSheet();
  }

  function handleFolderFiles(fileList) {
    const files = Array.from(fileList || []);
    if (!files.length) return;
    const map = new Map();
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
    }

    const built = Array.from(map.entries())
      .map(([name, tracks]) => ({
        name,
        tracks: tracks.sort((a, b) => a.title.localeCompare(b.title, 'pt-BR', { numeric: true }))
      }))
      .sort((a, b) => a.name.localeCompare(b.name, 'pt-BR', { numeric: true }));

    if (!built.length) {
      alert('Nenhuma música (MP3/M4A/WAV/FLAC) encontrada nesta pasta.');
      return;
    }

    folders = built;
    activeFolderView = null;
    const totalTracks = folders.reduce((acc, f) => acc + f.tracks.length, 0);
    rootFolderLabel.textContent = rootName;
    libraryCountLabel.textContent = `${folders.length} pasta(s) • ${totalTracks} música(s)`;
    renderMusicSheet();
  }

  folderInput.addEventListener('change', (e) => handleFolderFiles(e.target.files));
  configFolderInput.addEventListener('change', (e) => {
    handleFolderFiles(e.target.files);
    switchTab('folders');
  });
  document.getElementById('btnLoadDemo').addEventListener('click', () => {
    loadDemoLibrary();
    switchTab('player');
  });

  function renderMusicSheet() {
    const q = (musicSearch.value || '').trim().toLowerCase();
    musicListContainer.innerHTML = '';

    if (!activeFolderView) {
      musicSheetTitle.textContent = 'Pastas de Músicas';
      btnFolderBack.hidden = true;

      if (!q && favoriteIDs.size > 0) {
        const favTracks = folders.flatMap((f) => f.tracks).filter((t) => favoriteIDs.has(t.id));
        if (favTracks.length > 0) {
          const favBtn = document.createElement('button');
          favBtn.className = 'list-item playing';
          favBtn.innerHTML = `
            <div class="list-badge" style="background:linear-gradient(135deg,#ff5a00,#ff951e);color:#000;">♥</div>
            <div class="list-text">
              <div class="list-title" style="color:#ff951e;">Músicas Favoritas</div>
              <div class="list-sub">${favTracks.length} favorita(s)</div>
            </div>
            <span style="color:rgba(255,255,255,.35);font-size:18px;">›</span>
          `;
          favBtn.addEventListener('click', () => {
            activeFolderView = { name: 'Músicas Favoritas', tracks: favTracks };
            renderMusicSheet();
          });
          musicListContainer.appendChild(favBtn);
        }
      }

      const visible = folders.filter((f) =>
        !q || f.name.toLowerCase().includes(q) || f.tracks.some((t) => t.title.toLowerCase().includes(q))
      );
      visible.forEach((folder) => {
        const btn = document.createElement('button');
        btn.className = 'list-item';
        btn.innerHTML = `
          <div class="list-badge">📁</div>
          <div class="list-text">
            <div class="list-title">${folder.name}</div>
            <div class="list-sub">${folder.tracks.length} música(s)</div>
          </div>
          <span style="color:rgba(255,255,255,.35);font-size:18px;">›</span>
        `;
        btn.addEventListener('click', () => {
          activeFolderView = folder;
          musicSearch.value = '';
          renderMusicSheet();
        });
        musicListContainer.appendChild(btn);
      });
    } else {
      musicSheetTitle.textContent = activeFolderView.name;
      btnFolderBack.hidden = false;
      const visibleTracks = activeFolderView.tracks.filter((t) => !q || t.title.toLowerCase().includes(q));
      visibleTracks.forEach((track, idx) => {
        const current = queue[currentIndex];
        const isCurrent = current && current.id === track.id;
        const btn = document.createElement('button');
        btn.className = `list-item${isCurrent ? ' playing' : ''}`;
        btn.innerHTML = `
          <div class="list-badge">${String(idx + 1).padStart(2, '0')}</div>
          <div class="list-text">
            <div class="list-title">${track.title}</div>
            <div class="list-sub">${track.folderName}</div>
          </div>
          ${isCurrent ? '<span style="color:#ff951e;font-weight:900;">●</span>' : ''}
        `;
        btn.addEventListener('click', () => {
          playTrack(track, activeFolderView.tracks);
          switchTab('player');
        });
        musicListContainer.appendChild(btn);
      });
    }
  }

  btnFolderBack.addEventListener('click', () => {
    activeFolderView = null;
    musicSearch.value = '';
    renderMusicSheet();
  });
  musicSearch.addEventListener('input', renderMusicSheet);

  // Equalizer UI
  const presetChipsEl = document.getElementById('presetChips');
  const eqBandsGrid = document.getElementById('eqBandsGrid');
  const eqEnabledToggle = document.getElementById('eqEnabledToggle');
  const eqPresetLabel = document.getElementById('eqPresetLabel');
  const btnFlat = document.getElementById('btnFlat');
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
    col.innerHTML = `
      <span class="eq-band-val">0</span>
      <div class="eq-band-slider-wrap">
        <input class="eq-band-slider" type="range" min="-12" max="12" step="1" value="0" />
      </div>
      <span class="eq-band-label">${label}</span>
    `;
    const slider = col.querySelector('input');
    const valEl = col.querySelector('.eq-band-val');
    slider.addEventListener('input', () => {
      bandGains[idx] = Number(slider.value);
      selectedPreset = 'Personalizado';
      syncEQUI();
      applyEQToAudio();
    });
    bandSliderEls.push(slider);
    bandValEls.push(valEl);
    eqBandsGrid.appendChild(col);
  });

  Object.keys(EQ_PRESETS).forEach((name) => {
    const chip = document.createElement('button');
    chip.className = 'preset-chip';
    chip.type = 'button';
    chip.textContent = name;
    chip.dataset.preset = name;
    chip.addEventListener('click', () => {
      eqEnabled = true;
      selectedPreset = name;
      bandGains = [...EQ_PRESETS[name].gains];
      bassBoostDB = EQ_PRESETS[name].bass;
      syncEQUI();
      applyEQToAudio();
    });
    presetChipsEl.appendChild(chip);
  });

  function syncEQUI() {
    eqEnabledToggle.checked = eqEnabled;
    eqPresetLabel.textContent = `Preset: ${selectedPreset}`;
    btnFlat.classList.toggle('active', selectedPreset === 'Flat');
    eqSlidersCard.style.opacity = eqEnabled ? '1' : '0.45';
    presetChipsEl.querySelectorAll('.preset-chip').forEach((c) => {
      c.classList.toggle('active', c.dataset.preset === selectedPreset);
    });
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
    eqEnabled = true;
    selectedPreset = 'Flat';
    bandGains = [...EQ_PRESETS['Flat'].gains];
    bassBoostDB = 0;
    syncEQUI();
  });
  bassBoostSlider.addEventListener('input', () => { bassBoostDB = Number(bassBoostSlider.value); syncEQUI(); });
  antiClipToggle.addEventListener('change', () => { antiClip = antiClipToggle.checked; syncEQUI(); });
  configAntiClip.addEventListener('change', () => { antiClip = configAntiClip.checked; syncEQUI(); });
  document.getElementById('vuStyleSelect').addEventListener('change', (e) => { vuStyle = e.target.value; });

  loadDemoLibrary();
  updateFaderUI();
  syncEQUI();
  updateScrubberUI(0, DEMO_DURATION);
})();
