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

  const VU_SEGMENTS = 30;
  const MIN_DB = -40;
  const MAX_DB = 10;

  // State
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
  let repeatMode = 'all'; // off | all | one
  let eqEnabled = true;
  let selectedPreset = 'Flat';
  let bandGains = [...EQ_PRESETS['Flat'].gains];
  let bassBoostDB = 0;
  let antiClip = true;
  let vuStyle = 'classic_blue';

  // Web Audio Graph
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

  // DOM
  const audioEl = document.getElementById('audioPlayer');
  const vuLeftEl = document.getElementById('vuLeft');
  const vuRightEl = document.getElementById('vuRight');
  const dbValueEl = document.getElementById('dbValue');
  const dbUnitEl = document.getElementById('dbUnit');
  const faderArea = document.getElementById('faderArea');
  const faderKnob = document.getElementById('faderKnob');
  const btnMute = document.getElementById('btnMute');
  const btnPlay = document.getElementById('btnPlay');
  const playIcon = document.getElementById('playIcon');
  const btnPrev = document.getElementById('btnPrev');
  const btnNext = document.getElementById('btnNext');
  const btnShuffle = document.getElementById('btnShuffle');
  const btnRepeat = document.getElementById('btnRepeat');
  const repeatOneBadge = document.getElementById('repeatOneBadge');
  const trackSubtitleEl = document.getElementById('trackSubtitle');
  const trackTitleEl = document.getElementById('trackTitle');
  const scrubberTrack = document.getElementById('scrubberTrack');
  const scrubberFill = document.getElementById('scrubberFill');
  const scrubberThumb = document.getElementById('scrubberThumb');
  const timeElapsedEl = document.getElementById('timeElapsed');
  const timeTotalEl = document.getElementById('timeTotal');
  const eqActiveDot = document.getElementById('eqActiveDot');

  // Build VU LEDs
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

  // Initialize Web Audio DSP Chain
  function ensureAudioContext() {
    if (audioCtx) {
      if (audioCtx.state === 'suspended') audioCtx.resume();
      return;
    }
    const Ctx = window.AudioContext || window.webkitAudioContext;
    audioCtx = new Ctx();

    mediaSource = audioCtx.createMediaElementSource(audioEl);

    // 10-band graphic EQ
    eqFilters = EQ_FREQS.map((freq) => {
      const f = audioCtx.createBiquadFilter();
      f.type = 'peaking';
      f.frequency.value = freq;
      f.Q.value = 1.4;
      f.gain.value = 0;
      return f;
    });

    // Sub-bass low-shelf boost
    bassFilter = audioCtx.createBiquadFilter();
    bassFilter.type = 'lowshelf';
    bassFilter.frequency.value = 70;
    bassFilter.gain.value = 0;

    // Master dB fader
    faderGain = audioCtx.createGain();

    // Anti-Clip Dynamics Limiter
    limiter = audioCtx.createDynamicsCompressor();
    limiter.threshold.value = -2;
    limiter.knee.value = 4;
    limiter.ratio.value = 14;
    limiter.attack.value = 0.002;
    limiter.release.value = 0.08;

    // Stereo L/R Metering
    const splitter = audioCtx.createChannelSplitter(2);
    analyserL = audioCtx.createAnalyser();
    analyserR = audioCtx.createAnalyser();
    analyserL.fftSize = 512;
    analyserR.fftSize = 512;

    // Connect Chain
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
      const linear = Math.pow(10, faderDB / 20);
      faderGain.gain.setTargetAtTime(linear, audioCtx.currentTime, 0.015);
    }
  }

  function applyEQToAudio() {
    if (!audioCtx || eqFilters.length !== 10) return;
    eqFilters.forEach((f, idx) => {
      const g = eqEnabled ? bandGains[idx] : 0;
      f.gain.setTargetAtTime(g, audioCtx.currentTime, 0.02);
    });
    if (bassFilter) {
      bassFilter.gain.setTargetAtTime(eqEnabled ? bassBoostDB : 0, audioCtx.currentTime, 0.02);
    }
    if (limiter) {
      limiter.ratio.value = antiClip ? 14 : 1;
    }
    eqActiveDot.hidden = !(eqEnabled && (selectedPreset !== 'Flat' || bassBoostDB > 0));
  }

  // Synthesized Paredão Demo Groove (so user can hear fader, EQ, Bass Boost, and VU right away!)
  function startDemoSynth() {
    ensureAudioContext();
    stopDemoSynth();
    const bassNotes = [55, 55, 65.41, 73.42, 55, 55, 82.41, 73.42]; // A1 / C2 / D2 / E2
    demoInterval = setInterval(() => {
      if (!isPlaying || !isDemoMode || !audioCtx) return;
      const now = audioCtx.currentTime;
      const beat = demoStep % 8;

      // Punchy Sub Kick on 0, 2, 4, 6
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

      // Bassline Groove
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

      // Hi-hat / Piseiro groove sparkle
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

  // Real-time 60fps Stereo VU Meter Loop
  const bufL = new Float32Array(512);
  const bufR = new Float32Array(512);

  function computeChannelNorm(analyser, buf) {
    if (!analyser || !isPlaying || isMuted) return 0;
    analyser.getFloatTimeDomainData(buf);
    let sum = 0;
    for (let i = 0; i < buf.length; i++) sum += buf[i] * buf[i];
    const rms = Math.sqrt(sum / buf.length);
    const db = 20 * Math.log10(Math.max(rms, 0.0001));
    return Math.max(0, Math.min(1, (db + 40) / 44));
  }

  function paintVUColumn(leds, norm) {
    const litCount = Math.round(norm * VU_SEGMENTS);
    for (let topIdx = 0; topIdx < VU_SEGMENTS; topIdx++) {
      const bottomIdx = (VU_SEGMENTS - 1) - topIdx;
      const el = leds[topIdx];
      el.className = 'vu-led';
      if (bottomIdx < litCount) {
        const ratio = bottomIdx / (VU_SEGMENTS - 1);
        if (vuStyle === 'pro_gradient') {
          if (ratio > 0.88) el.classList.add('lit-red');
          else if (ratio > 0.72) el.classList.add('lit-cyan');
          else el.classList.add('lit-blue');
        } else {
          el.classList.add(ratio > 0.85 ? 'lit-cyan' : 'lit-blue');
        }
      }
    }
  }

  function renderVULoop() {
    const targetL = computeChannelNorm(analyserL, bufL);
    const targetR = computeChannelNorm(analyserR, bufR);
    smoothL += (targetL - smoothL) * (targetL > smoothL ? 0.55 : 0.2);
    smoothR += (targetR - smoothR) * (targetR > smoothR ? 0.55 : 0.2);
    paintVUColumn(ledsL, smoothL);
    paintVUColumn(ledsR, smoothR);
    requestAnimationFrame(renderVULoop);
  }
  requestAnimationFrame(renderVULoop);

  // Fader Interaction
  function updateFaderUI() {
    const pct = (faderDB - MIN_DB) / (MAX_DB - MIN_DB);
    const topPct = 90 - pct * 80; // Keeps knob comfortably inside track
    faderKnob.style.top = `${topPct}%`;

    if (isMuted) {
      dbValueEl.textContent = 'MUTE';
      dbValueEl.classList.add('muted-text');
      dbUnitEl.hidden = true;
      btnMute.classList.add('muted');
    } else {
      const rounded = Math.round(faderDB);
      dbValueEl.textContent = rounded > 0 ? `+${rounded}` : `${rounded}`;
      dbValueEl.classList.remove('muted-text');
      dbUnitEl.hidden = false;
      btnMute.classList.remove('muted');
    }
    applyFaderToAudio();
  }

  let draggingFader = false;
  function handleFaderPointer(clientY) {
    const rect = faderArea.getBoundingClientRect();
    const pad = 27;
    const clamped = Math.max(rect.top + pad, Math.min(rect.bottom - pad, clientY));
    const norm = 1 - (clamped - (rect.top + pad)) / Math.max(1, rect.height - pad * 2);
    let db = MIN_DB + norm * (MAX_DB - MIN_DB);
    if (Math.abs(db) < 0.8) db = 0;
    faderDB = Math.round(db);
    updateFaderUI();
  }

  faderArea.addEventListener('pointerdown', (e) => {
    draggingFader = true;
    faderArea.setPointerCapture(e.pointerId);
    handleFaderPointer(e.clientY);
  });
  faderArea.addEventListener('pointermove', (e) => {
    if (draggingFader) handleFaderPointer(e.clientY);
  });
  faderArea.addEventListener('pointerup', () => { draggingFader = false; });
  faderArea.addEventListener('dblclick', () => {
    faderDB = 0;
    updateFaderUI();
  });

  btnMute.addEventListener('click', () => {
    isMuted = !isMuted;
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

  function playTrack(track, trackQueue) {
    ensureAudioContext();
    stopDemoSynth();
    queue = trackQueue;
    currentIndex = Math.max(0, queue.indexOf(track));
    isDemoMode = Boolean(track.isDemo);

    trackSubtitleEl.textContent = track.folderName.toUpperCase();
    trackTitleEl.textContent = track.title.toUpperCase();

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

    if ('mediaSession' in navigator) {
      navigator.mediaSession.metadata = new MediaMetadata({
        title: track.title,
        artist: track.folderName,
        album: 'PIGPLAYER'
      });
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
    if (queue.length === 0) return;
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
    if (queue.length === 0) return;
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

  audioEl.addEventListener('timeupdate', () => {
    if (!isDemoMode) updateScrubberUI(audioEl.currentTime, audioEl.duration);
  });
  audioEl.addEventListener('loadedmetadata', () => {
    if (!isDemoMode) updateScrubberUI(0, audioEl.duration);
  });
  audioEl.addEventListener('ended', () => {
    if (repeatMode === 'one') {
      audioEl.currentTime = 0;
      audioEl.play();
    } else {
      playNext();
    }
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

  // Folder Library Scanner (Groups all nested subfolders!)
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
        title: 'ECLIPSE TOTAL (BATIDA DEMO)',
        folderName: 'WESLEY SAFADÃO - PAREDÃO DEMO',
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

      const folderName = parts.length >= 3
        ? parts[parts.length - 2]
        : parts.length === 2 ? parts[0] : 'Músicas';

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
    closeSheet('configSheet');
    openSheet('musicSheet');
  });

  document.getElementById('btnLoadDemo').addEventListener('click', () => {
    loadDemoLibrary();
    closeSheet('configSheet');
  });

  function renderMusicSheet() {
    const q = (musicSearch.value || '').trim().toLowerCase();
    musicListContainer.innerHTML = '';

    if (!activeFolderView) {
      musicSheetTitle.textContent = 'Pastas de Músicas';
      btnFolderBack.hidden = true;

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

      const visibleTracks = activeFolderView.tracks.filter((t) =>
        !q || t.title.toLowerCase().includes(q)
      );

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
          ${isCurrent ? '<span style="color:#4994ff;font-weight:800;">●</span>' : ''}
        `;
        btn.addEventListener('click', () => {
          playTrack(track, activeFolderView.tracks);
          closeSheet('musicSheet');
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

  // Equalizer Sheet UI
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
      <span class="eq-band-val" id="eqVal${idx}">0</span>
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

    presetChipsEl.querySelectorAll('.preset-chip').forEach((chip) => {
      chip.classList.toggle('active', chip.dataset.preset === selectedPreset);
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
  }

  eqEnabledToggle.addEventListener('change', () => {
    eqEnabled = eqEnabledToggle.checked;
    syncEQUI();
    applyEQToAudio();
  });

  btnFlat.addEventListener('click', () => {
    eqEnabled = true;
    selectedPreset = 'Flat';
    bandGains = [...EQ_PRESETS['Flat'].gains];
    bassBoostDB = 0;
    syncEQUI();
    applyEQToAudio();
  });

  bassBoostSlider.addEventListener('input', () => {
    bassBoostDB = Number(bassBoostSlider.value);
    syncEQUI();
    applyEQToAudio();
  });

  function setAntiClip(val) {
    antiClip = val;
    syncEQUI();
    applyEQToAudio();
  }
  antiClipToggle.addEventListener('change', () => setAntiClip(antiClipToggle.checked));
  configAntiClip.addEventListener('change', () => setAntiClip(configAntiClip.checked));

  document.getElementById('vuStyleSelect').addEventListener('change', (e) => {
    vuStyle = e.target.value;
  });

  // Sheets Open/Close
  function openSheet(id) {
    document.getElementById(id).hidden = false;
  }
  function closeSheet(id) {
    document.getElementById(id).hidden = true;
  }

  document.getElementById('btnMusic').addEventListener('click', () => {
    renderMusicSheet();
    openSheet('musicSheet');
  });
  document.getElementById('btnEQ').addEventListener('click', () => {
    syncEQUI();
    openSheet('eqSheet');
  });
  document.getElementById('btnConfig').addEventListener('click', () => {
    syncEQUI();
    openSheet('configSheet');
  });

  document.querySelectorAll('[data-close]').forEach((btn) => {
    btn.addEventListener('click', () => closeSheet(btn.dataset.close));
  });
  document.querySelectorAll('.sheet-overlay').forEach((overlay) => {
    overlay.addEventListener('click', (e) => {
      if (e.target === overlay) overlay.hidden = true;
    });
  });

  // Init
  loadDemoLibrary();
  updateFaderUI();
  syncEQUI();
  updateScrubberUI(0, DEMO_DURATION);
})();
