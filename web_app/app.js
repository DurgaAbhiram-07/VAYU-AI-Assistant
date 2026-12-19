(() => {
  'use strict';

  const STORAGE_KEY = 'vayu_gemini_api_key';
  const STORAGE_MODEL = 'vayu_gemini_model';
  const STORAGE_THEME = 'vayu_theme';
  const AVAILABLE_MODELS = [
    'gemini-3.1-flash-lite',
    'gemini-3.1-flash-lite-preview',
    'gemini-3-flash-preview',
    'gemini-3.5-flash',
  ];

  const APP_WEB_URLS = {
    youtube: 'https://www.youtube.com',
    whatsapp: 'https://web.whatsapp.com',
    instagram: 'https://www.instagram.com',
    spotify: 'https://open.spotify.com',
    chrome: 'https://www.google.com',
    maps: 'https://maps.google.com',
    'google maps': 'https://maps.google.com',
    gmail: 'https://mail.google.com',
    calendar: 'https://calendar.google.com',
  };

  const ANDROID_PACKAGES = {
    youtube: 'com.google.android.youtube',
    whatsapp: 'com.whatsapp',
    instagram: 'com.instagram.android',
    spotify: 'com.spotify.music',
    chrome: 'com.android.chrome',
    maps: 'com.google.android.apps.maps',
    'google maps': 'com.google.android.apps.maps',
    settings: 'com.android.settings',
    calculator: 'com.google.android.calculator',
    camera: 'com.android.camera2',
    gmail: 'com.google.android.gm',
    clock: 'com.google.android.deskclock',
    calendar: 'com.google.android.calendar',
  };

  const storedModel = localStorage.getItem(STORAGE_MODEL);
  const initialModel = AVAILABLE_MODELS.includes(storedModel)
    ? storedModel
    : AVAILABLE_MODELS[0];

  const state = {
    isDark: (localStorage.getItem(STORAGE_THEME) || 'dark') === 'dark',
    reactorState: 'ready', // ready | listening | thinking | speaking
    isMuted: false,
    torchOn: false,
    remainingSeconds: 0,
    timerInterval: null,
    messages: [],
    history: [],
    isSending: false,
    apiKey: localStorage.getItem(STORAGE_KEY) || '',
    model: initialModel,
    selectedImage: null, // { base64, mimeType, dataUrl }
    recognition: null,
    isListening: false,
    lastRecognized: '',
  };

  // DOM References
  const el = {
    html: document.documentElement,
    torchGlow: document.getElementById('torchGlow'),
    torchPill: document.getElementById('torchPill'),
    miniReactorBtn: document.getElementById('miniReactorBtn'),
    miniReactorCanvas: document.getElementById('miniReactorCanvas'),
    heroReactorBtn: document.getElementById('heroReactorBtn'),
    heroReactorCanvas: document.getElementById('heroReactorCanvas'),
    statusLabel: document.getElementById('statusLabel'),
    modeBadge: document.getElementById('modeBadge'),
    timerPill: document.getElementById('timerPill'),
    timerPillText: document.getElementById('timerPillText'),
    clearChatBtn: document.getElementById('clearChatBtn'),
    diagnosticsBtn: document.getElementById('diagnosticsBtn'),
    timerBtn: document.getElementById('timerBtn'),
    muteBtn: document.getElementById('muteBtn'),
    iconVolumeOn: document.getElementById('iconVolumeOn'),
    iconVolumeOff: document.getElementById('iconVolumeOff'),
    themeBtn: document.getElementById('themeBtn'),
    iconSun: document.getElementById('iconSun'),
    iconMoon: document.getElementById('iconMoon'),
    settingsBtn: document.getElementById('settingsBtn'),
    heroView: document.getElementById('heroView'),
    chatStream: document.getElementById('chatStream'),
    chatInput: document.getElementById('chatInput'),
    opticalBtn: document.getElementById('opticalBtn'),
    micBtn: document.getElementById('micBtn'),
    sendBtn: document.getElementById('sendBtn'),
    toast: document.getElementById('toast'),
    // Modals
    timerModal: document.getElementById('timerModal'),
    modalTimerDisplay: document.getElementById('modalTimerDisplay'),
    customTimerInput: document.getElementById('customTimerInput'),
    startCustomTimerBtn: document.getElementById('startCustomTimerBtn'),
    stopTimerBtn: document.getElementById('stopTimerBtn'),
    opticalModal: document.getElementById('opticalModal'),
    scanPreviewBox: document.getElementById('scanPreviewBox'),
    scanPreviewImg: document.getElementById('scanPreviewImg'),
    imageFileInput: document.getElementById('imageFileInput'),
    cameraFileInput: document.getElementById('cameraFileInput'),
    opticalPromptInput: document.getElementById('opticalPromptInput'),
    analyzeScanBtn: document.getElementById('analyzeScanBtn'),
    settingsModal: document.getElementById('settingsModal'),
    apiKeyInput: document.getElementById('apiKeyInput'),
    modelSelect: document.getElementById('modelSelect'),
    keyWarning: document.getElementById('keyWarning'),
    saveSettingsBtn: document.getElementById('saveSettingsBtn'),
    clearKeyBtn: document.getElementById('clearKeyBtn'),
    diagnosticsModal: document.getElementById('diagnosticsModal'),
  };

  // --- Theme ---
  function applyTheme() {
    el.html.setAttribute('data-theme', state.isDark ? 'dark' : 'light');
    el.iconSun.classList.toggle('hidden', !state.isDark);
    el.iconMoon.classList.toggle('hidden', state.isDark);
    localStorage.setItem(STORAGE_THEME, state.isDark ? 'dark' : 'light');
  }

  // --- Engine Mode Badge ---
  function updateModeBadge() {
    const key = state.apiKey.trim();
    if (key && key !== 'YOUR_GEMINI_API_KEY_HERE') {
      el.modeBadge.textContent = 'GEMINI LIVE';
      el.modeBadge.classList.add('live');
    } else {
      el.modeBadge.textContent = 'SIMULATOR';
      el.modeBadge.classList.remove('live');
    }
  }

  // --- Reactor State ---
  function setReactorState(next) {
    state.reactorState = next;
    el.statusLabel.textContent = next.toUpperCase();
    document.querySelectorAll('.state-btn').forEach((btn) => {
      btn.classList.toggle('active', btn.dataset.state === next);
    });
  }

  // --- Toast ---
  let toastTimeout = null;
  function showToast(msg) {
    el.toast.textContent = msg;
    el.toast.classList.remove('hidden');
    clearTimeout(toastTimeout);
    toastTimeout = setTimeout(() => el.toast.classList.add('hidden'), 2600);
  }

  // --- Procedural Voice Wave 60fps Canvas Renderer (mirrors lib/widgets/procedural_voice_wave.dart) ---
  const WAVE_RIBBONS = [
    { freq1: 2.2, freq2: 4.1, speedMult: 0.72, phaseOffset: 0.0, ampScale: 0.85, fillAlpha: 0.08, strokeAlpha: 0.28, strokeWidth: 1.2, slot: 0 },
    { freq1: 3.1, freq2: 5.3, speedMult: -0.95, phaseOffset: 1.4, ampScale: 0.95, fillAlpha: 0.11, strokeAlpha: 0.42, strokeWidth: 1.4, slot: 1 },
    { freq1: 2.7, freq2: 6.2, speedMult: 1.18, phaseOffset: 2.6, ampScale: 1.0, fillAlpha: 0.14, strokeAlpha: 0.62, strokeWidth: 1.7, slot: 1 },
    { freq1: 3.8, freq2: 7.4, speedMult: -1.35, phaseOffset: 3.9, ampScale: 0.76, fillAlpha: 0.10, strokeAlpha: 0.75, strokeWidth: 1.6, slot: 2 },
    { freq1: 4.6, freq2: 8.5, speedMult: 1.58, phaseOffset: 5.1, ampScale: 0.62, fillAlpha: 0.07, strokeAlpha: 0.92, strokeWidth: 2.0, slot: 2 },
  ];

  const waveAnim = {
    phase: 0,
    amp: 0.26,
    speed: 1.0,
    spread: 0.45,
    lastTs: performance.now(),
  };

  function drawProceduralWave(canvas, compact) {
    const dpr = Math.min(window.devicePixelRatio || 1, 2);
    const rect = canvas.getBoundingClientRect();
    const w = rect.width || (compact ? 46 : 360);
    const h = rect.height || (compact ? 22 : 180);
    const pxW = Math.round(w * dpr);
    const pxH = Math.round(h * dpr);
    if (canvas.width !== pxW || canvas.height !== pxH) {
      canvas.width = pxW;
      canvas.height = pxH;
    }

    const ctx = canvas.getContext('2d');
    if (!ctx) return;
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    ctx.clearRect(0, 0, w, h);

    const midY = h / 2;
    const maxWaveH = h * (compact ? 0.38 : 0.4) * waveAnim.amp;

    const primaryRgb = state.isDark ? '34, 255, 102' : '5, 150, 59';
    const secondaryRgb = state.isDark ? '134, 255, 170' : '34, 197, 94';
    const tealRgb = state.isDark ? '0, 229, 163' : '13, 148, 136';

    const rgbForSlot = (slot) =>
      slot === 0 ? tealRgb : slot === 1 ? primaryRgb : secondaryRgb;

    // 1. Soft Ambient Volumetric Aura
    if (!compact) {
      ctx.save();
      ctx.translate(w / 2, midY);
      ctx.scale(1, (h * (0.65 + 0.25 * waveAnim.spread)) / (w * 0.92));
      const rAura = (w * 0.92) / 2;
      const auraGrad = ctx.createRadialGradient(0, 0, 0, 0, 0, rAura);
      auraGrad.addColorStop(0, `rgba(${primaryRgb}, ${state.isDark ? 0.18 * waveAnim.amp + 0.05 : 0.12 * waveAnim.amp + 0.03})`);
      auraGrad.addColorStop(0.55, `rgba(${tealRgb}, ${state.isDark ? 0.07 * waveAnim.amp : 0.05 * waveAnim.amp})`);
      auraGrad.addColorStop(1, `rgba(${primaryRgb}, 0)`);
      ctx.fillStyle = auraGrad;
      ctx.beginPath();
      ctx.arc(0, 0, rAura, 0, Math.PI * 2);
      ctx.fill();
      ctx.restore();
    }

    // 2. Luminous Baseline Filament
    const baseGrad = ctx.createLinearGradient(0, midY, w, midY);
    baseGrad.addColorStop(0, `rgba(${primaryRgb}, 0)`);
    baseGrad.addColorStop(0.25, `rgba(${primaryRgb}, ${state.isDark ? 0.26 : 0.2})`);
    baseGrad.addColorStop(0.5, `rgba(${secondaryRgb}, ${state.isDark ? 0.35 : 0.25})`);
    baseGrad.addColorStop(0.75, `rgba(${primaryRgb}, ${state.isDark ? 0.26 : 0.2})`);
    baseGrad.addColorStop(1, `rgba(${primaryRgb}, 0)`);
    ctx.strokeStyle = baseGrad;
    ctx.lineWidth = compact ? 0.8 : 1.0;
    ctx.beginPath();
    ctx.moveTo(w * 0.05, midY);
    ctx.lineTo(w * 0.95, midY);
    ctx.stroke();

    // 3. Layered Translucent Ribbons
    const steps = compact ? 36 : 96;
    const ribbons = compact ? WAVE_RIBBONS.slice(2) : WAVE_RIBBONS;

    for (const r of ribbons) {
      const rgb = rgbForSlot(r.slot);
      const pts = [];
      for (let i = 0; i <= steps; i++) {
        const u = i / steps;
        const x = u * w;
        const env = Math.pow(Math.sin(Math.PI * u), 1.65);
        const p = waveAnim.phase * r.speedMult + r.phaseOffset;
        const h1 = Math.sin(u * Math.PI * r.freq1 + p);
        const h2 = Math.cos(u * Math.PI * r.freq2 - p * 0.72);
        const shimmer =
          state.reactorState === 'thinking'
            ? 0.35 * Math.sin(u * Math.PI * 11 + waveAnim.phase * 3.2)
            : state.reactorState === 'speaking'
              ? 0.25 * Math.sin(u * Math.PI * 9 - waveAnim.phase * 2.4)
              : 0;
        const yOff =
          (h1 * 0.62 + h2 * 0.38 + shimmer) * maxWaveH * r.ampScale * env;
        pts.push({ x, y: midY + yOff });
      }

      const traceTop = () => {
        ctx.beginPath();
        ctx.moveTo(pts[0].x, pts[0].y);
        for (let i = 1; i < pts.length; i++) {
          const prev = pts[i - 1];
          const curr = pts[i];
          ctx.quadraticCurveTo(prev.x, prev.y, (prev.x + curr.x) / 2, (prev.y + curr.y) / 2);
        }
        ctx.lineTo(pts[pts.length - 1].x, pts[pts.length - 1].y);
      };

      // Translucent membrane fill
      if (!compact) {
        traceTop();
        for (let i = pts.length - 1; i >= 0; i--) {
          const mirrorY = midY - (pts[i].y - midY) * 0.55;
          ctx.lineTo(pts[i].x, mirrorY);
        }
        ctx.closePath();
        const fillGrad = ctx.createLinearGradient(0, midY - maxWaveH, 0, midY + maxWaveH);
        fillGrad.addColorStop(0, `rgba(${rgb}, ${r.fillAlpha * (state.isDark ? 1.2 : 0.9)})`);
        fillGrad.addColorStop(0.6, `rgba(${tealRgb}, ${r.fillAlpha * 0.35})`);
        fillGrad.addColorStop(1, `rgba(${rgb}, 0)`);
        ctx.fillStyle = fillGrad;
        ctx.fill();
      }

      // Bloom + Crisp Spine
      ctx.save();
      traceTop();
      ctx.lineCap = 'round';
      if (!compact) {
        ctx.shadowColor = `rgba(${rgb}, ${state.isDark ? 0.65 : 0.35})`;
        ctx.shadowBlur = 10;
      }
      const strokeGrad = ctx.createLinearGradient(0, 0, w, 0);
      strokeGrad.addColorStop(0, `rgba(${rgb}, 0)`);
      strokeGrad.addColorStop(0.2, `rgba(${rgb}, ${r.strokeAlpha})`);
      strokeGrad.addColorStop(
        0.5,
        state.isDark
          ? `rgba(255, 255, 255, ${Math.min(1, r.strokeAlpha * 0.95)})`
          : `rgba(${secondaryRgb}, ${Math.min(1, r.strokeAlpha * 0.85)})`
      );
      strokeGrad.addColorStop(0.8, `rgba(${rgb}, ${r.strokeAlpha})`);
      strokeGrad.addColorStop(1, `rgba(${rgb}, 0)`);
      ctx.strokeStyle = strokeGrad;
      ctx.lineWidth = compact ? Math.max(1.1, r.strokeWidth * 0.72) : r.strokeWidth;
      ctx.stroke();
      ctx.restore();
    }

    // 4. Procedural Luminous Nodes
    if (!compact) {
      const nodeCount = 14;
      for (let i = 0; i < nodeCount; i++) {
        const u = (i / nodeCount + waveAnim.phase * 0.045) % 1;
        const x = u * w;
        const env = Math.pow(Math.sin(Math.PI * u), 1.4);
        const y =
          midY +
          Math.sin(u * Math.PI * 4.2 + waveAnim.phase * (i % 2 === 0 ? 1.2 : -1.1) + i) *
          maxWaveH *
          0.78 *
          env;
        const r = (1.3 + (i % 3) * 0.6) * (0.65 + 0.35 * waveAnim.amp);
        const rgb = i % 2 === 0 ? secondaryRgb : primaryRgb;
        ctx.fillStyle = `rgba(${rgb}, ${(0.28 + 0.45 * waveAnim.amp) * env})`;
        ctx.beginPath();
        ctx.arc(x, y, r, 0, Math.PI * 2);
        ctx.fill();
      }
    }
  }

  function animateWaves(now) {
    const dt = Math.min(0.05, Math.max(0.001, (now - waveAnim.lastTs) / 1000));
    waveAnim.lastTs = now;

    let targetAmp = 0.26;
    let targetSpeed = 1.0;
    let targetSpread = 0.45;
    if (state.reactorState === 'listening') {
      targetAmp = 0.72;
      targetSpeed = 2.1;
      targetSpread = 0.85;
    } else if (state.reactorState === 'thinking') {
      targetAmp = 0.56;
      targetSpeed = 3.6;
      targetSpread = 0.65;
    } else if (state.reactorState === 'speaking') {
      targetAmp = 0.94;
      targetSpeed = 2.7;
      targetSpread = 1.0;
    }

    waveAnim.amp += (targetAmp - waveAnim.amp) * 0.08;
    waveAnim.speed += (targetSpeed - waveAnim.speed) * 0.08;
    waveAnim.spread += (targetSpread - waveAnim.spread) * 0.08;
    waveAnim.phase += dt * waveAnim.speed * 2.4;

    if (state.messages.length === 0) {
      drawProceduralWave(el.heroReactorCanvas, false);
    } else {
      drawProceduralWave(el.miniReactorCanvas, true);
    }
    requestAnimationFrame(animateWaves);
  }
  requestAnimationFrame(animateWaves);

  // --- Voice (TTS + Web Speech STT) ---
  function cleanForSpeech(text) {
    return text
      .replace(/```[\s\S]*?```/g, ' code snippet ')
      .replace(/[*_`#>-]/g, '')
      .replace(/\s+/g, ' ')
      .trim();
  }

  function speak(rawText, force = false) {
    if ((state.isMuted && !force) || !('speechSynthesis' in window)) return;
    const clean = cleanForSpeech(rawText);
    if (!clean) return;
    window.speechSynthesis.cancel();
    const utter = new SpeechSynthesisUtterance(clean);
    const hasTelugu = /[\u0C00-\u0C7F]/.test(clean);
    utter.lang = hasTelugu ? 'te-IN' : 'en-IN';
    utter.rate = 1.02;
    utter.onstart = () => setReactorState('speaking');
    utter.onend = () => {
      if (state.reactorState === 'speaking') setReactorState('ready');
    };
    utter.onerror = () => {
      if (state.reactorState === 'speaking') setReactorState('ready');
    };
    window.speechSynthesis.speak(utter);
  }

  function stopSpeaking() {
    if ('speechSynthesis' in window) {
      window.speechSynthesis.cancel();
    }
    if (state.reactorState === 'speaking') {
      setReactorState('ready');
    }
  }

  function toggleListening() {
    if (state.reactorState === 'speaking') {
      stopSpeaking();
      return;
    }
    if (state.isListening && state.recognition) {
      state.recognition.stop();
      return;
    }

    const SpeechRecognition = window.SpeechRecognition || window.webkitSpeechRecognition;
    if (!SpeechRecognition) {
      showToast('Voice input is not supported in this browser. Type your command below.');
      return;
    }

    stopSpeaking();
    const rec = new SpeechRecognition();
    rec.lang = 'en-IN';
    rec.interimResults = true;
    rec.maxAlternatives = 1;
    state.recognition = rec;
    state.isListening = true;
    state.lastRecognized = '';
    setReactorState('listening');
    el.micBtn.classList.add('listening');

    rec.onresult = (event) => {
      let transcript = '';
      let isFinal = false;
      for (let i = event.resultIndex; i < event.results.length; i++) {
        transcript += event.results[i][0].transcript;
        if (event.results[i].isFinal) isFinal = true;
      }
      el.chatInput.value = transcript;
      if (isFinal && transcript.trim() && transcript.trim() !== state.lastRecognized) {
        state.lastRecognized = transcript.trim();
        rec.stop();
        handleSend(transcript.trim());
      }
    };

    rec.onerror = (e) => {
      showToast(`Mic error: ${e.error}`);
    };

    rec.onend = () => {
      state.isListening = false;
      el.micBtn.classList.remove('listening');
      if (state.reactorState === 'listening') {
        setReactorState('ready');
      }
    };

    rec.start();
  }

  // --- Timer ---
  function formatTimer(secs) {
    const m = Math.floor(secs / 60).toString().padStart(2, '0');
    const s = (secs % 60).toString().padStart(2, '0');
    return `${m}:${s}`;
  }

  function playChime() {
    try {
      const AudioCtx = window.AudioContext || window.webkitAudioContext;
      const ctx = new AudioCtx();
      const osc = ctx.createOscillator();
      const gain = ctx.createGain();
      osc.type = 'sine';
      osc.frequency.setValueAtTime(880, ctx.currentTime);
      osc.frequency.exponentialRampToValueAtTime(1320, ctx.currentTime + 0.18);
      gain.gain.setValueAtTime(0.14, ctx.currentTime);
      gain.gain.exponentialRampToValueAtTime(0.001, ctx.currentTime + 0.65);
      osc.connect(gain);
      gain.connect(ctx.destination);
      osc.start();
      osc.stop(ctx.currentTime + 0.65);
    } catch (_) { }
  }

  function updateTimerUI() {
    const active = state.remainingSeconds > 0;
    el.timerPill.classList.toggle('hidden', !active);
    el.modalTimerDisplay.classList.toggle('hidden', !active);
    el.stopTimerBtn.classList.toggle('hidden', !active);
    if (active) {
      const text = formatTimer(state.remainingSeconds);
      el.timerPillText.textContent = text;
      el.modalTimerDisplay.textContent = text;
    }
  }

  function startTimer(minutes) {
    const safeMinutes = Math.max(1, Math.min(180, Math.round(minutes)));
    clearInterval(state.timerInterval);
    state.remainingSeconds = safeMinutes * 60;
    updateTimerUI();
    state.timerInterval = setInterval(() => {
      state.remainingSeconds -= 1;
      if (state.remainingSeconds <= 0) {
        clearInterval(state.timerInterval);
        state.remainingSeconds = 0;
        updateTimerUI();
        playChime();
        speak('Timer complete.');
        showToast('Countdown timer complete!');
      } else {
        updateTimerUI();
      }
    }, 1000);
    return {
      success: true,
      summary: `Started a ${safeMinutes} minute countdown timer.`,
      chip: { label: `Timer ${safeMinutes}m` },
    };
  }

  function cancelTimer() {
    clearInterval(state.timerInterval);
    state.remainingSeconds = 0;
    updateTimerUI();
  }

  // --- Device Actions (Simulated on Web, mirrored from DeviceActionService) ---
  function toggleFlashlight(enable) {
    state.torchOn = Boolean(enable);
    el.torchGlow.classList.toggle('hidden', !state.torchOn);
    el.torchPill.classList.toggle('hidden', !state.torchOn);
    return {
      success: true,
      summary: state.torchOn
        ? 'Flashlight turned ON (simulated screen torch active on web).'
        : 'Flashlight turned OFF.',
      chip: { label: state.torchOn ? 'Flashlight ON' : 'Flashlight OFF' },
    };
  }

  function openApp(appName) {
    const raw = (appName || '').trim();
    const key = raw.toLowerCase();
    const pkg = ANDROID_PACKAGES[key];
    const webUrl = APP_WEB_URLS[key];
    const display = raw ? raw[0].toUpperCase() + raw.slice(1) : 'App';

    if (!pkg) {
      return {
        success: false,
        summary: `No Android package mapping found for "${raw}".`,
        chip: { label: `App not mapped: ${raw}` },
      };
    }

    return {
      success: true,
      summary: `Android intent ready for ${display} (${pkg}).`,
      chip: {
        label: `Opening ${display}`,
        url: webUrl || null,
      },
    };
  }

  function setAlarm(hour, minute, label = 'V.A.Y.U. Alarm') {
    const h = Math.max(0, Math.min(23, Number(hour) || 7));
    const m = Math.max(0, Math.min(59, Number(minute) || 0));
    const hh = String(h).padStart(2, '0');
    const mm = String(m).padStart(2, '0');
    return {
      success: true,
      summary: `Native Android alarm configured for ${hh}:${mm} (${label}).`,
      chip: { label: `Alarm ${hh}:${mm}` },
    };
  }

  // --- Gemini API + Model Fallback + Smart Local Simulator ---
  const GEMINI_TOOLS = [
    {
      functionDeclarations: [
        {
          name: 'toggle_flashlight',
          description: 'Turn the device flashlight/torch ON or OFF.',
          parameters: {
            type: 'OBJECT',
            properties: {
              enable: { type: 'BOOLEAN', description: 'true to turn ON, false to turn OFF' },
            },
            required: ['enable'],
          },
        },
        {
          name: 'open_app',
          description:
            'Open an installed Android application by friendly name (YouTube, WhatsApp, Instagram, Spotify, Chrome, Maps, Settings, Calculator, Camera, Gmail, Clock, Calendar).',
          parameters: {
            type: 'OBJECT',
            properties: {
              app_name: { type: 'STRING', description: 'Friendly name of the app to open' },
            },
            required: ['app_name'],
          },
        },
        {
          name: 'set_alarm',
          description: 'Set a native Android alarm at a specific 24-hour time.',
          parameters: {
            type: 'OBJECT',
            properties: {
              hour: { type: 'INTEGER', description: 'Hour in 24-hour format (0-23)' },
              minute: { type: 'INTEGER', description: 'Minute (0-59)' },
              label: { type: 'STRING', description: 'Optional alarm label' },
            },
            required: ['hour', 'minute'],
          },
        },
        {
          name: 'start_timer',
          description: 'Start the in-app countdown timer for a given number of minutes.',
          parameters: {
            type: 'OBJECT',
            properties: {
              minutes: { type: 'INTEGER', description: 'Duration in minutes' },
            },
            required: ['minutes'],
          },
        },
      ],
    },
  ];

  const SYSTEM_PROMPT =
    'You are V.A.Y.U. (Virtual Assistant for Your Universe), a calm, intelligent, witty personal AI assistant inspired by J.A.R.V.I.S. ' +
    "Match the user's language naturally: reply in crisp English, Telugu, or Tenglish depending on how the user speaks. " +
    'Keep responses concise and conversational since they are spoken aloud. ' +
    'Always call the provided device tools when the user asks to control the flashlight, open apps, set an alarm, or start a timer.';

  function executeToolCall(name, args) {
    const cleanName = name && name.includes(':') ? name.split(':').pop() : name;
    switch (cleanName) {
      case 'toggle_flashlight':
        return toggleFlashlight(args?.enable === true);
      case 'open_app':
        return openApp(args?.app_name || '');
      case 'set_alarm':
        return setAlarm(args?.hour, args?.minute, args?.label || 'V.A.Y.U. Alarm');
      case 'start_timer':
        return startTimer(args?.minutes ?? 5);
      default:
        return {
          success: false,
          summary: `Unknown tool: ${name}`,
          chip: { label: 'Unknown action' },
        };
    }
  }

  async function postToModel(model, workingContents, timeoutMs = 25000) {
    const url = `https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(
      model
    )}:generateContent?key=${encodeURIComponent(state.apiKey.trim())}`;

    const ctrl = new AbortController();
    const timer = setTimeout(() => ctrl.abort(), timeoutMs);
    try {
      const resp = await fetch(url, {
        method: 'POST',
        signal: ctrl.signal,
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          systemInstruction: { parts: [{ text: SYSTEM_PROMPT }] },
          contents: workingContents,
          tools: GEMINI_TOOLS,
        }),
      });
      const data = await resp.json();
      if (resp.ok) {
        return { model, data };
      }
      const err = new Error(data?.error?.message || `HTTP ${resp.status}`);
      err.status = resp.status;
      throw err;
    } finally {
      clearTimeout(timer);
    }
  }

  async function postGenerateContent(workingContents, pinnedModel = null) {
    if (pinnedModel) {
      return postToModel(pinnedModel, workingContents, 35000);
    }

    const candidates = [
      state.model,
      ...AVAILABLE_MODELS.filter((m) => m !== state.model),
    ];
    let lastError = null;

    for (let i = 0; i < candidates.length; i++) {
      const model = candidates[i];
      const isLast = i === candidates.length - 1;
      try {
        const res = await postToModel(model, workingContents, isLast ? 35000 : 18000);
        if (model !== state.model) {
          state.model = model;
          localStorage.setItem(STORAGE_MODEL, model);
        }
        return res;
      } catch (err) {
        lastError = err;
        const retryable =
          err.name === 'AbortError' ||
          err.status === 404 ||
          err.status === 503 ||
          err.status === 429 ||
          String(err.message).includes('no longer available');
        if (!retryable) throw err;
      }
    }

    throw lastError || new Error('Gemini API request failed');
  }

  function saveTrimmedHistory(workingContents) {
    const sanitized = workingContents.map((turn) => {
      if (turn.role === 'user' && Array.isArray(turn.parts)) {
        const filtered = turn.parts.filter((p) => !p.inlineData);
        return {
          role: 'user',
          parts: filtered.length > 0 ? filtered : [{ text: '[Image analyzed]' }],
        };
      }
      return turn;
    });

    let startIdx = sanitized.length > 16 ? sanitized.length - 16 : 0;
    while (startIdx < sanitized.length && sanitized[startIdx].role !== 'user') {
      startIdx++;
    }
    state.history = sanitized.slice(startIdx);
  }

  async function callGeminiLive(prompt, imageObj) {
    const userParts = [
      {
        text: prompt || 'Analyze this image clearly and concisely.',
      },
    ];
    if (imageObj) {
      userParts.push({
        inlineData: {
          mimeType: imageObj.mimeType || 'image/jpeg',
          data: imageObj.base64,
        },
      });
    }

    const workingContents = [...state.history, { role: 'user', parts: userParts }];
    const chips = [];
    const summaries = [];
    let pinnedModel = null;

    for (let hop = 0; hop < 4; hop++) {
      let res;
      try {
        res = await postGenerateContent(workingContents, pinnedModel);
      } catch (err) {
        if (summaries.length > 0) {
          return { text: summaries.join(' '), chips };
        }
        throw err;
      }

      pinnedModel = pinnedModel || res.model;
      const candidate = res.data?.candidates?.[0];
      const parts = candidate?.content?.parts || [];
      workingContents.push({ role: 'model', parts });

      const fnCalls = parts.filter((p) => p.functionCall);
      if (fnCalls.length === 0) {
        const text = parts
          .map((p) => p.text || '')
          .join('')
          .trim();
        saveTrimmedHistory(workingContents);
        return { text: text || summaries.join(' ') || 'Done.', chips };
      }

      const fnResponseParts = fnCalls.map((p) => {
        const call = p.functionCall;
        const result = executeToolCall(call.name, call.args || {});
        chips.push(result.chip);
        summaries.push(result.summary);
        const fnResp = {
          name: call.name,
          response: {
            success: result.success,
            message: result.summary,
          },
        };
        if (call.id) fnResp.id = call.id;
        return { functionResponse: fnResp };
      });

      workingContents.push({ role: 'function', parts: fnResponseParts });
    }

    saveTrimmedHistory(workingContents);
    return { text: summaries.join(' ') || 'Action completed.', chips };
  }

  async function runSimulator(prompt, imageObj) {
    await new Promise((r) => setTimeout(r, 420));
    const lower = (prompt || '').toLowerCase();
    const isTenglish = /\b(cheyi|chey|pettu|on cheyi|off cheyi|open cheyi|ela|enti|nenu|bro|yar|anna)\b/i.test(
      lower
    );

    if (imageObj) {
      return {
        text: isTenglish
          ? 'Optical Scan image receive ayyindi! Simulator mode lo unnam kabatti live vision kosam Settings lo Gemini API key add cheyi.'
          : 'Optical Scan image received! You are currently in **Local Simulator** mode — add your Gemini API key in Settings for live Gemini Vision analysis.',
        chips: [{ label: 'Optical Scan Ready' }],
      };
    }

    // Flashlight
    if (/(flash\s*light|torch|light)/i.test(lower)) {
      const turnOff = /\b(off|disable|stop|bandh|aapey)\b/i.test(lower);
      const res = toggleFlashlight(!turnOff);
      return {
        text: isTenglish
          ? turnOff
            ? 'Sare, flashlight off chesanu.'
            : 'Done! Flashlight on chesanu — screen glow chudu, APK lo hardware torch on avthundi.'
          : turnOff
            ? 'Flashlight turned off.'
            : 'Flashlight engaged. Screen torch preview is active here; on Android it triggers the hardware LED.',
        chips: [res.chip],
      };
    }

    // Timer
    const timerMatch = lower.match(/(\d+)\s*(min|minute|minutes|m)\b/);
    if (/timer/i.test(lower) || timerMatch) {
      const mins = timerMatch ? Number(timerMatch[1]) : 5;
      const res = startTimer(mins);
      return {
        text: isTenglish
          ? `${mins} minutes timer start chesanu! Top bar lo live countdown chudochu.`
          : `Started a **${mins}-minute** countdown timer. You can track or cancel it from the header pill.`,
        chips: [res.chip],
      };
    }

    // Alarm
    if (/alarm/i.test(lower)) {
      const timeMatch = lower.match(/(\d{1,2})(?::(\d{2}))?\s*(am|pm)?/i);
      let hour = 7;
      let minute = 0;
      if (timeMatch) {
        hour = Number(timeMatch[1]);
        minute = timeMatch[2] ? Number(timeMatch[2]) : 0;
        const mer = (timeMatch[3] || '').toLowerCase();
        if (mer === 'pm' && hour < 12) hour += 12;
        else if (mer === 'am' && hour === 12) hour = 0;
        else if (!mer && /evening|night|pm/i.test(lower) && hour < 12) hour += 12;
      }
      const res = setAlarm(hour, minute);
      const hh = String(hour).padStart(2, '0');
      const mm = String(minute).padStart(2, '0');
      return {
        text: isTenglish
          ? `${hh}:${mm} ki alarm set chesanu (Android APK lo native Clock intent open avthundi).`
          : `Alarm scheduled for **${hh}:${mm}**. On Android this dispatches \`android.intent.action.SET_ALARM\`.`,
        chips: [res.chip],
      };
    }

    // Open App
    for (const appKey of Object.keys(ANDROID_PACKAGES)) {
      if (lower.includes(appKey)) {
        const res = openApp(appKey);
        return {
          text: isTenglish
            ? `${appKey[0].toUpperCase() + appKey.slice(1)} launch command ready! Chip meeda click chesi browser lo kuda open cheyachu.`
            : `${appKey[0].toUpperCase() + appKey.slice(1)} launch command prepared (${ANDROID_PACKAGES[appKey]}). Click the chip above to open its web version.`,
          chips: [res.chip],
        };
      }
    }

    return {
      text: isTenglish
        ? 'Hey! Nenu V.A.Y.U. — currently **Local Simulator** mode lo unnanu. Flashlight, Timer, Alarm, App launch commands test cheyachu, leda Settings icon lo mee Gemini API key pedithe full live AI replies vasthayi.'
        : 'V.A.Y.U. online in **Local Simulator** mode. Try commands like *"Flashlight on cheyi"*, *"5 min timer pettu"*, *"YouTube open cheyi"*, or add your Gemini API key in Settings for live AI chat & Optical Scan.',
      chips: [],
    };
  }

  // --- Safe Minimal Markdown Formatter ---
  function escapeHtml(str) {
    return str
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;');
  }

  function renderMarkdown(raw) {
    const escaped = escapeHtml(raw);
    const lines = escaped.split('\n');
    let html = '';
    let inList = false;

    for (const line of lines) {
      const formatted = line
        .replace(/`([^`]+)`/g, '<code>$1</code>')
        .replace(/\*\*([^*]+)\*\*/g, '<strong>$1</strong>')
        .replace(/\*([^*]+)\*/g, '<em>$1</em>');

      if (/^\s*[-*]\s+/.test(line)) {
        if (!inList) {
          html += '<ul>';
          inList = true;
        }
        html += `<li>${formatted.replace(/^\s*[-*]\s+/, '')}</li>`;
      } else {
        if (inList) {
          html += '</ul>';
          inList = false;
        }
        if (formatted.trim()) {
          html += `<p>${formatted}</p>`;
        }
      }
    }
    if (inList) html += '</ul>';
    return html || `<p>${escaped}</p>`;
  }

  // --- Chat Rendering ---
  function renderMessages() {
    const hasMessages = state.messages.length > 0;
    el.heroView.classList.toggle('hidden', hasMessages);
    el.chatStream.classList.toggle('hidden', !hasMessages);
    el.miniReactorBtn.classList.toggle('hidden', !hasMessages);
    el.clearChatBtn.classList.toggle('hidden', !hasMessages);

    el.chatStream.innerHTML = '';
    for (const msg of state.messages) {
      const row = document.createElement('div');
      row.className = `msg-row ${msg.role}`;

      const bubble = document.createElement('div');
      bubble.className = 'msg-bubble';

      if (msg.chips && msg.chips.length > 0) {
        const chipsWrap = document.createElement('div');
        chipsWrap.className = 'chips-wrap';
        for (const chip of msg.chips) {
          if (chip.url) {
            const a = document.createElement('a');
            a.className = 'action-chip';
            a.href = chip.url;
            a.target = '_blank';
            a.rel = 'noopener noreferrer';
            a.textContent = `${chip.label} ↗`;
            chipsWrap.appendChild(a);
          } else {
            const span = document.createElement('span');
            span.className = 'action-chip';
            span.textContent = chip.label;
            chipsWrap.appendChild(span);
          }
        }
        bubble.appendChild(chipsWrap);
      }

      if (msg.imageUrl) {
        const img = document.createElement('img');
        img.className = 'msg-image';
        img.src = msg.imageUrl;
        img.alt = 'Optical Scan upload';
        bubble.appendChild(img);
      }

      const textEl = document.createElement('div');
      textEl.className = 'msg-text';
      if (msg.role === 'user') {
        textEl.textContent = msg.text;
      } else {
        textEl.innerHTML = renderMarkdown(msg.text);
      }
      bubble.appendChild(textEl);

      if (msg.role === 'assistant') {
        const actions = document.createElement('div');
        actions.className = 'msg-actions';

        const speakBtn = document.createElement('button');
        speakBtn.className = 'mini-action-btn';
        speakBtn.title = 'Speak aloud';
        speakBtn.textContent = 'Speak';
        speakBtn.onclick = () => speak(msg.text, true);

        const copyBtn = document.createElement('button');
        copyBtn.className = 'mini-action-btn';
        copyBtn.title = 'Copy text';
        copyBtn.textContent = 'Copy';
        copyBtn.onclick = async () => {
          try {
            await navigator.clipboard.writeText(msg.text);
            showToast('Copied to clipboard');
          } catch (_) {
            showToast('Copy failed');
          }
        };

        actions.append(speakBtn, copyBtn);
        bubble.appendChild(actions);
      }

      row.appendChild(bubble);
      el.chatStream.appendChild(row);
    }

    el.chatStream.scrollTop = el.chatStream.scrollHeight;
  }

  async function handleSend(overrideText = null, imageObj = null) {
    if (state.isSending) return;
    const text = (overrideText !== null ? overrideText : el.chatInput.value).trim();
    if (!text && !imageObj) return;

    if (overrideText === null) el.chatInput.value = '';
    state.isSending = true;
    el.sendBtn.disabled = true;

    state.messages.push({
      role: 'user',
      text: text || 'Optical Scan',
      imageUrl: imageObj?.dataUrl || null,
      chips: [],
    });
    setReactorState('thinking');
    renderMessages();

    try {
      const trimmedKey = state.apiKey.trim();
      const hasLiveKey = Boolean(trimmedKey) && trimmedKey !== 'YOUR_GEMINI_API_KEY_HERE';
      const reply = hasLiveKey
        ? await callGeminiLive(text, imageObj)
        : await runSimulator(text, imageObj);

      state.messages.push({
        role: 'assistant',
        text: reply.text,
        chips: reply.chips || [],
      });
      setReactorState('ready');
      renderMessages();
      speak(reply.text);
    } catch (err) {
      state.messages.push({
        role: 'assistant',
        text: `Gemini connection error: ${err.message}\n\nTip: Check your API key or model in Settings, or click **Use Simulator** to test offline.`,
        chips: [{ label: 'API Error' }],
      });
      setReactorState('ready');
      renderMessages();
    } finally {
      state.isSending = false;
      el.sendBtn.disabled = false;
    }
  }

  // --- Modals ---
  function openModal(modal) {
    modal.classList.remove('hidden');
  }

  function closeModal(modal) {
    modal.classList.add('hidden');
  }

  function handleSelectedImage(file) {
    if (!file) return;
    const reader = new FileReader();
    reader.onload = () => {
      const dataUrl = String(reader.result || '');
      const commaIdx = dataUrl.indexOf(',');
      const base64 = commaIdx >= 0 ? dataUrl.slice(commaIdx + 1) : '';
      state.selectedImage = {
        base64,
        mimeType: file.type || 'image/jpeg',
        dataUrl,
      };
      el.scanPreviewImg.src = dataUrl;
      el.scanPreviewBox.classList.remove('hidden');
      el.analyzeScanBtn.disabled = false;
    };
    reader.readAsDataURL(file);
  }

  // --- Event Wiring ---
  el.themeBtn.addEventListener('click', () => {
    state.isDark = !state.isDark;
    applyTheme();
  });

  el.muteBtn.addEventListener('click', () => {
    state.isMuted = !state.isMuted;
    el.iconVolumeOn.classList.toggle('hidden', state.isMuted);
    el.iconVolumeOff.classList.toggle('hidden', !state.isMuted);
    el.muteBtn.classList.toggle('accent-icon', !state.isMuted);
    el.muteBtn.classList.toggle('muted-icon', state.isMuted);
    if (state.isMuted) stopSpeaking();
  });

  el.torchPill.addEventListener('click', () => toggleFlashlight(false));
  el.timerBtn.addEventListener('click', () => openModal(el.timerModal));
  el.timerPill.addEventListener('click', () => openModal(el.timerModal));
  el.diagnosticsBtn.addEventListener('click', () => openModal(el.diagnosticsModal));

  el.settingsBtn.addEventListener('click', () => {
    el.apiKeyInput.value = state.apiKey;
    el.modelSelect.value = state.model;
    el.keyWarning.classList.add('hidden');
    openModal(el.settingsModal);
  });

  el.saveSettingsBtn.addEventListener('click', () => {
    state.apiKey = el.apiKeyInput.value.trim();
    state.model = el.modelSelect.value;
    state.history = [];
    localStorage.setItem(STORAGE_KEY, state.apiKey);
    localStorage.setItem(STORAGE_MODEL, state.model);
    updateModeBadge();
    closeModal(el.settingsModal);
    showToast(state.apiKey ? `Connected (${state.model})` : 'Switched to Local Simulator');
  });

  el.clearKeyBtn.addEventListener('click', () => {
    state.apiKey = '';
    state.history = [];
    el.apiKeyInput.value = '';
    localStorage.removeItem(STORAGE_KEY);
    updateModeBadge();
    closeModal(el.settingsModal);
    showToast('Using Local Simulator mode');
  });

  el.opticalBtn.addEventListener('click', () => {
    state.selectedImage = null;
    el.scanPreviewBox.classList.add('hidden');
    el.opticalPromptInput.value = '';
    el.analyzeScanBtn.disabled = true;
    openModal(el.opticalModal);
  });

  el.imageFileInput.addEventListener('change', (e) => handleSelectedImage(e.target.files?.[0]));
  el.cameraFileInput.addEventListener('change', (e) => handleSelectedImage(e.target.files?.[0]));

  el.analyzeScanBtn.addEventListener('click', () => {
    if (!state.selectedImage) return;
    const img = state.selectedImage;
    const prompt = el.opticalPromptInput.value.trim();
    closeModal(el.opticalModal);
    handleSend(prompt, img);
  });

  document.querySelectorAll('.timer-preset').forEach((btn) => {
    btn.addEventListener('click', () => {
      startTimer(Number(btn.dataset.mins));
      closeModal(el.timerModal);
      showToast(`Timer started for ${btn.dataset.mins}m`);
    });
  });

  el.startCustomTimerBtn.addEventListener('click', () => {
    const mins = parseInt(el.customTimerInput.value, 10);
    if (mins > 0) {
      startTimer(mins);
      el.customTimerInput.value = '';
      closeModal(el.timerModal);
      showToast(`Timer started for ${mins}m`);
    }
  });

  el.stopTimerBtn.addEventListener('click', () => {
    cancelTimer();
    closeModal(el.timerModal);
    showToast('Timer stopped');
  });

  document.querySelectorAll('.close-modal').forEach((btn) => {
    btn.addEventListener('click', () => closeModal(document.getElementById(btn.dataset.close)));
  });

  document.querySelectorAll('.modal-backdrop').forEach((backdrop) => {
    backdrop.addEventListener('click', (e) => {
      if (e.target === backdrop) closeModal(backdrop);
    });
  });

  el.heroReactorBtn.addEventListener('click', toggleListening);
  el.miniReactorBtn.addEventListener('click', toggleListening);
  el.micBtn.addEventListener('click', toggleListening);
  el.sendBtn.addEventListener('click', () => handleSend());
  el.chatInput.addEventListener('keydown', (e) => {
    if (e.key === 'Enter' && !e.shiftKey) {
      e.preventDefault();
      handleSend();
    }
  });

  el.clearChatBtn.addEventListener('click', () => {
    state.messages = [];
    state.history = [];
    stopSpeaking();
    setReactorState('ready');
    renderMessages();
  });

  document.querySelectorAll('.quick-chip').forEach((chip) => {
    chip.addEventListener('click', () => handleSend(chip.dataset.prompt));
  });

  document.querySelectorAll('.state-btn').forEach((btn) => {
    btn.addEventListener('click', () => {
      setReactorState(btn.dataset.state);
    });
  });

  // Init
  applyTheme();
  updateModeBadge();
  updateTimerUI();
})();
