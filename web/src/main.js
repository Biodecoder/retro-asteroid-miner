const canvas = document.getElementById("game");
const ctx = canvas.getContext("2d");
const startButton = document.getElementById("start-btn");

const WORLD = { width: 1280, height: 720 };
const TWO_PI = Math.PI * 2;
const SHOT_SPEED = 720;
const MAX_WAVE = 8;
const UPGRADE_DEFS = [
  { id: "laser", label: "Laser Focus", cost: 22 },
  { id: "mining", label: "Mining Array", cost: 20 },
  { id: "cargo", label: "Cargo Pods", cost: 18 },
  { id: "thrusters", label: "Ion Thrusters", cost: 16 },
  { id: "shield", label: "Shield Weave", cost: 24 },
  { id: "cooling", label: "Reactor Cooling", cost: 20 },
  { id: "pulse", label: "Pulse Capacitors", cost: 22 },
  { id: "tractor", label: "Tractor Beam", cost: 18 },
  { id: "plating", label: "Reactive Plating", cost: 19 },
  { id: "velocity", label: "Velocity Rails", cost: 17 }
];

const assetPaths = {
  ship: "/assets/generated/miner_ship.svg",
  shipThrust: "/assets/generated/miner_ship_thrust.svg",
  asteroid: "/assets/generated/asteroid_ore_01.jpg",
  asteroidRare: "/assets/generated/asteroid_rare_01.jpg",
  enemyRaider: "/assets/generated/enemy_raider.svg",
  enemyFighter: "/assets/generated/enemy_fighter.svg",
  enemyGunship: "/assets/generated/enemy_gunship.svg",
  ore: "/assets/generated/ore_pickup_01.jpg",
  panel: "/assets/generated/hangar_panel_01.jpg",
  badge: "/assets/generated/resource_badges.png"
};

const assets = {};
const spriteCache = new Map();
const audioState = {
  ctx: null,
  master: null,
  unlocked: false,
  lastThrusterAt: 0
};

function clamp(value, min, max) {
  return Math.min(max, Math.max(min, value));
}

function wrapPosition(entity) {
  if (entity.x < 0) entity.x += WORLD.width;
  if (entity.x > WORLD.width) entity.x -= WORLD.width;
  if (entity.y < 0) entity.y += WORLD.height;
  if (entity.y > WORLD.height) entity.y -= WORLD.height;
}

function shortestWrappedDelta(a, b, size) {
  let delta = b - a;
  if (delta > size / 2) delta -= size;
  if (delta < -size / 2) delta += size;
  return delta;
}

function wrappedDistance(a, b) {
  const dx = shortestWrappedDelta(a.x, b.x, WORLD.width);
  const dy = shortestWrappedDelta(a.y, b.y, WORLD.height);
  return Math.hypot(dx, dy);
}

function angleTo(a, b) {
  const dx = shortestWrappedDelta(a.x, b.x, WORLD.width);
  const dy = shortestWrappedDelta(a.y, b.y, WORLD.height);
  return Math.atan2(dy, dx);
}

function rand(min, max) {
  return Math.random() * (max - min) + min;
}

function chooseWeighted(weighted) {
  const total = weighted.reduce((sum, item) => sum + item.weight, 0);
  let value = Math.random() * total;
  for (const item of weighted) {
    value -= item.weight;
    if (value <= 0) return item.value;
  }
  return weighted[weighted.length - 1].value;
}

function formatUpgradeSummary(player) {
  const installed = [];
  if (player.laserLevel > 1) installed.push(`Laser ${player.laserLevel}`);
  if (player.miningLevel > 1) installed.push(`Mining ${player.miningLevel}`);
  if (player.thrusterLevel > 1) installed.push(`Thrusters ${player.thrusterLevel}`);
  if (player.cargoMax > 100) installed.push(`Cargo +${player.cargoMax - 100}`);
  if (player.shieldLevel > 0) installed.push(`Shield ${player.shieldLevel}`);
  if (player.coolingLevel > 0) installed.push(`Cooling ${player.coolingLevel}`);
  if (player.pulseLevel > 0) installed.push(`Pulse ${player.pulseLevel}`);
  if (player.tractorLevel > 0) installed.push(`Tractor ${player.tractorLevel}`);
  if (player.platingLevel > 0) installed.push(`Plating ${player.platingLevel}`);
  if (player.velocityLevel > 0) installed.push(`Rails ${player.velocityLevel}`);
  return installed.length ? installed : ["Base rig"];
}

function round1(value) {
  return Math.round(value * 10) / 10;
}

function getOfferDescription(offer, player) {
  if (offer.id === "laser") {
    const current = (player.laserLevel - 1) * 22;
    const next = player.laserLevel * 22;
    return `Lv ${player.laserLevel}. Damage +${current}% now, +${next}% next`;
  }
  if (offer.id === "mining") {
    const current = (player.miningLevel - 1) * 28;
    const next = player.miningLevel * 28;
    return `Lv ${player.miningLevel}. Ore yield +${current}% now, +${next}% next`;
  }
  if (offer.id === "cargo") {
    return `Cargo ${player.cargoMax} now, ${player.cargoMax + 35} next`;
  }
  if (offer.id === "thrusters") {
    const current = (player.thrusterLevel - 1) * 10;
    const next = player.thrusterLevel * 10;
    return `Lv ${player.thrusterLevel}. Thrust/turn +${current}% now, +${next}% next`;
  }
  if (offer.id === "shield") {
    return `Shield Lv ${player.shieldLevel}. Hull ${player.maxHull} now, ${player.maxHull + 1} next`;
  }
  if (offer.id === "cooling") {
    const current = Math.max(0.08, 0.34 - player.laserLevel * 0.018 - player.coolingLevel * 0.03);
    const next = Math.max(0.08, 0.34 - player.laserLevel * 0.018 - (player.coolingLevel + 1) * 0.03);
    return `Lv ${player.coolingLevel}. Fire cooldown ${round1(current)}s now, ${round1(next)}s next`;
  }
  if (offer.id === "pulse") {
    const currentRadius = 140 + player.miningLevel * 18 + player.pulseLevel * 22;
    const nextRadius = 140 + player.miningLevel * 18 + (player.pulseLevel + 1) * 22;
    return `Lv ${player.pulseLevel}. Pulse radius ${currentRadius} now, ${nextRadius} next`;
  }
  if (offer.id === "tractor") {
    const current = 28 + player.tractorLevel * 18;
    const next = 28 + (player.tractorLevel + 1) * 18;
    return `Lv ${player.tractorLevel}. Pickup range ${current}px now, ${next}px next`;
  }
  if (offer.id === "plating") {
    const current = round1(1.1 + player.platingLevel * 0.25);
    const next = round1(1.1 + (player.platingLevel + 1) * 0.25);
    return `Lv ${player.platingLevel}. Hit recovery ${current}s now, ${next}s next`;
  }
  if (offer.id === "velocity") {
    const current = SHOT_SPEED + player.velocityLevel * 90;
    const next = SHOT_SPEED + (player.velocityLevel + 1) * 90;
    return `Lv ${player.velocityLevel}. Shot speed ${current} now, ${next} next`;
  }
  return "";
}

function loadImage(src) {
  return new Promise((resolve) => {
    const img = new Image();
    img.onload = () => resolve(img);
    img.onerror = () => resolve(null);
    img.src = src;
  });
}

function getAudioContext() {
  const AudioCtor = window.AudioContext || window.webkitAudioContext;
  if (!AudioCtor) return null;
  if (!audioState.ctx) {
    audioState.ctx = new AudioCtor();
    audioState.master = audioState.ctx.createGain();
    audioState.master.gain.value = 0.18;
    audioState.master.connect(audioState.ctx.destination);
  }
  return audioState.ctx;
}

async function unlockAudio() {
  const ctx = getAudioContext();
  if (!ctx) return;
  if (ctx.state !== "running") {
    try {
      await ctx.resume();
    } catch {
      return;
    }
  }
  audioState.unlocked = true;
}

function makeEnvelope(gainNode, now, attack, decay, peak = 1, floor = 0.0001) {
  gainNode.gain.cancelScheduledValues(now);
  gainNode.gain.setValueAtTime(floor, now);
  gainNode.gain.exponentialRampToValueAtTime(peak, now + attack);
  gainNode.gain.exponentialRampToValueAtTime(floor, now + attack + decay);
}

function playOscillatorSound({
  type = "triangle",
  frequency = 440,
  frequencyEnd = frequency,
  attack = 0.01,
  decay = 0.18,
  gain = 0.08,
  detune = 0
}) {
  const ctx = getAudioContext();
  if (!ctx || !audioState.unlocked || ctx.state !== "running") return;
  const now = ctx.currentTime;
  const osc = ctx.createOscillator();
  const amp = ctx.createGain();
  osc.type = type;
  osc.frequency.setValueAtTime(frequency, now);
  osc.frequency.exponentialRampToValueAtTime(Math.max(30, frequencyEnd), now + attack + decay);
  osc.detune.value = detune;
  makeEnvelope(amp, now, attack, decay, gain);
  osc.connect(amp);
  amp.connect(audioState.master);
  osc.start(now);
  osc.stop(now + attack + decay + 0.02);
}

function playNoiseBurst({ attack = 0.005, decay = 0.12, gain = 0.05, highpass = 500, lowpass = 5000 }) {
  const ctx = getAudioContext();
  if (!ctx || !audioState.unlocked || ctx.state !== "running") return;
  const now = ctx.currentTime;
  const length = Math.ceil(ctx.sampleRate * (attack + decay + 0.05));
  const buffer = ctx.createBuffer(1, length, ctx.sampleRate);
  const channel = buffer.getChannelData(0);
  for (let i = 0; i < length; i++) {
    channel[i] = (Math.random() * 2 - 1) * (1 - i / length);
  }
  const source = ctx.createBufferSource();
  source.buffer = buffer;
  const hp = ctx.createBiquadFilter();
  hp.type = "highpass";
  hp.frequency.value = highpass;
  const lp = ctx.createBiquadFilter();
  lp.type = "lowpass";
  lp.frequency.value = lowpass;
  const amp = ctx.createGain();
  makeEnvelope(amp, now, attack, decay, gain);
  source.connect(hp);
  hp.connect(lp);
  lp.connect(amp);
  amp.connect(audioState.master);
  source.start(now);
  source.stop(now + attack + decay + 0.03);
}

function playSound(name) {
  if (name === "shoot") {
    playOscillatorSound({ type: "square", frequency: 760, frequencyEnd: 300, attack: 0.004, decay: 0.08, gain: 0.035 });
    playOscillatorSound({ type: "triangle", frequency: 1120, frequencyEnd: 420, attack: 0.003, decay: 0.07, gain: 0.02, detune: 7 });
    return;
  }
  if (name === "enemyShoot") {
    playOscillatorSound({ type: "sawtooth", frequency: 430, frequencyEnd: 220, attack: 0.004, decay: 0.12, gain: 0.03 });
    return;
  }
  if (name === "thrust") {
    playOscillatorSound({ type: "triangle", frequency: 170, frequencyEnd: 120, attack: 0.004, decay: 0.08, gain: 0.018, detune: rand(-8, 8) });
    return;
  }
  if (name === "impact") {
    playNoiseBurst({ attack: 0.002, decay: 0.09, gain: 0.03, highpass: 1200, lowpass: 5200 });
    playOscillatorSound({ type: "triangle", frequency: 250, frequencyEnd: 100, attack: 0.002, decay: 0.08, gain: 0.02 });
    return;
  }
  if (name === "explosion") {
    playNoiseBurst({ attack: 0.003, decay: 0.26, gain: 0.065, highpass: 180, lowpass: 2600 });
    playOscillatorSound({ type: "sawtooth", frequency: 180, frequencyEnd: 45, attack: 0.004, decay: 0.32, gain: 0.04 });
    return;
  }
  if (name === "pickup") {
    playOscillatorSound({ type: "sine", frequency: 420, frequencyEnd: 860, attack: 0.006, decay: 0.14, gain: 0.03 });
    return;
  }
  if (name === "damage") {
    playNoiseBurst({ attack: 0.002, decay: 0.12, gain: 0.04, highpass: 600, lowpass: 2800 });
    playOscillatorSound({ type: "square", frequency: 220, frequencyEnd: 80, attack: 0.003, decay: 0.18, gain: 0.03 });
    return;
  }
  if (name === "pulse") {
    playOscillatorSound({ type: "sine", frequency: 130, frequencyEnd: 420, attack: 0.01, decay: 0.28, gain: 0.045 });
    playNoiseBurst({ attack: 0.003, decay: 0.12, gain: 0.02, highpass: 900, lowpass: 3800 });
    return;
  }
  if (name === "upgrade") {
    playOscillatorSound({ type: "triangle", frequency: 520, frequencyEnd: 980, attack: 0.008, decay: 0.16, gain: 0.03 });
    return;
  }
  if (name === "waveClear") {
    playOscillatorSound({ type: "triangle", frequency: 340, frequencyEnd: 680, attack: 0.01, decay: 0.24, gain: 0.035 });
    playOscillatorSound({ type: "sine", frequency: 510, frequencyEnd: 1020, attack: 0.015, decay: 0.25, gain: 0.02 });
  }
}

async function loadAssets() {
  const entries = await Promise.all(
    Object.entries(assetPaths).map(async ([key, src]) => [key, await loadImage(src)])
  );
  for (const [key, image] of entries) {
    assets[key] = image;
    if (image && key !== "panel") {
      spriteCache.set(key, prepareSprite(key, image));
    }
  }
}

function prepareSprite(key, image) {
  const offscreen = document.createElement("canvas");
  offscreen.width = image.width;
  offscreen.height = image.height;
  const offCtx = offscreen.getContext("2d");
  offCtx.drawImage(image, 0, 0);
  const frame = offCtx.getImageData(0, 0, offscreen.width, offscreen.height);
  const data = frame.data;
  for (let i = 0; i < data.length; i += 4) {
    const r = data[i];
    const g = data[i + 1];
    const b = data[i + 2];
    const a = data[i + 3];
    const max = Math.max(r, g, b);
    const min = Math.min(r, g, b);
    const saturation = max - min;
    const luma = 0.299 * r + 0.587 * g + 0.114 * b;
    const isBrightNeutral = saturation < 18 && luma > 122;
    const isMidChecker = saturation < 10 && luma > 92 && luma < 122;
    const isDarkNeutral = saturation < 42 && luma < 78;
    const aggressivelyStrip = false;
    if (isBrightNeutral || isMidChecker || aggressivelyStrip) {
      data[i + 3] = 0;
    } else if (a > 0 && saturation < 24 && luma > 100) {
      data[i + 3] = Math.round(a * 0.2);
    }
  }
  offCtx.putImageData(frame, 0, 0);
  return offscreen;
}

function getSprite(key) {
  if (key === "panel") return null;
  return spriteCache.get(key) || assets[key] || null;
}

const state = {
  mode: "title",
  keys: new Set(),
  wave: 1,
  score: 0,
  credits: 0,
  totalOre: 0,
  particles: [],
  shots: [],
  asteroids: [],
  enemies: [],
  pickups: [],
  flashes: [],
  messages: [],
  stars: [],
  shake: 0,
  shopIndex: 0,
  time: 0,
  gameOverAt: 0,
  pendingLaunch: false,
  player: null,
  meta: {
    bestWave: 1,
    bestScore: 0
  }
};

function makePlayer() {
  return {
    x: WORLD.width / 2,
    y: WORLD.height / 2,
    vx: 0,
    vy: 0,
    angle: -Math.PI / 2,
    radius: 24,
    hull: 5,
    maxHull: 5,
    cargo: 0,
    cargoMax: 100,
    laserLevel: 1,
    miningLevel: 1,
    thrusterLevel: 1,
    shieldLevel: 0,
    coolingLevel: 0,
    pulseLevel: 0,
    tractorLevel: 0,
    platingLevel: 0,
    velocityLevel: 0,
    fireCooldown: 0,
    mineCooldown: 0,
    invulnerability: 0,
    thrusting: false
  };
}

function initStars() {
  state.stars = Array.from({ length: 180 }, () => ({
    x: Math.random() * WORLD.width,
    y: Math.random() * WORLD.height,
    size: Math.random() * 2.1 + 0.3,
    depth: Math.random() * 0.8 + 0.2,
    pulse: Math.random() * TWO_PI
  }));
}

function resetRun() {
  state.mode = "title";
  state.wave = 1;
  state.score = 0;
  state.credits = 0;
  state.totalOre = 0;
  state.shopIndex = 0;
  state.particles = [];
  state.shots = [];
  state.asteroids = [];
  state.enemies = [];
  state.pickups = [];
  state.flashes = [];
  state.messages = [];
  state.player = makePlayer();
  state.pendingLaunch = false;
  syncOverlayInteractivity();
  syncDocumentMode();
}

function pushMessage(text, color = "#9ff2ff") {
  state.messages.push({ text, life: 2.5, color });
  if (state.messages.length > 6) {
    state.messages.shift();
  }
}

function spawnParticle(x, y, color, speed = rand(30, 160), life = rand(0.3, 0.9), angle = Math.random() * TWO_PI, size = 2) {
  state.particles.push({
    x,
    y,
    vx: Math.cos(angle) * speed,
    vy: Math.sin(angle) * speed,
    life,
    maxLife: life,
    color,
    size
  });
}

function addFlash(x, y, radius, color) {
  state.flashes.push({ x, y, radius, life: 0.25, color });
}

function spawnBurst(x, y, angle, color, count = 8, spread = 0.55, speedMin = 70, speedMax = 180, size = 2) {
  for (let i = 0; i < count; i++) {
    const sparkAngle = angle + rand(-spread, spread);
    spawnParticle(x, y, color, rand(speedMin, speedMax), rand(0.15, 0.45), sparkAngle, rand(size, size + 1.6));
  }
}

function spawnPickup(entity, amount, rare = false) {
  state.pickups.push({
    x: entity.x,
    y: entity.y,
    vx: rand(-50, 50),
    vy: rand(-50, 50),
    amount,
    rare,
    radius: rare ? 18 : 14,
    life: 12
  });
}

function asteroidTemplate(type) {
  if (type === "rare") {
    return {
      radius: rand(50, 82),
      health: 95,
      ore: rand(18, 26),
      color: "#ffd77d",
      speed: rand(18, 42),
      spins: rand(-0.5, 0.5),
      rare: true
    };
  }
  return {
    radius: rand(34, 64),
    health: 58,
    ore: rand(8, 14),
    color: "#87f4d0",
    speed: rand(30, 62),
    spins: rand(-0.7, 0.7),
    rare: false
  };
}

function enemyTemplate(type) {
  if (type === "gunship") {
    return {
      type,
      radius: 25,
      health: 44,
      fireCooldown: rand(1.7, 2.6),
      thrust: 28
    };
  }
  if (type === "fighter") {
    return {
      type,
      radius: 21,
      health: 34,
      fireCooldown: rand(1.4, 2.2),
      thrust: 40
    };
  }
  return {
    type,
    radius: 18,
    health: 26,
    fireCooldown: rand(1.1, 1.9),
    thrust: 50
  };
}

function spawnWave() {
  state.asteroids.length = 0;
  state.enemies.length = 0;
  state.pickups.length = 0;
  state.shots.length = 0;
  state.particles.length = 0;
  state.flashes.length = 0;
  state.player.x = WORLD.width / 2;
  state.player.y = WORLD.height / 2;
  state.player.vx = 0;
  state.player.vy = 0;
  state.player.angle = -Math.PI / 2;
  state.player.thrusting = false;

  const asteroidCount = Math.min(4 + state.wave, 12);
  const enemyCount = Math.max(0, Math.floor((state.wave - 1) / 2));
  for (let i = 0; i < asteroidCount; i++) {
    const type = chooseWeighted([
      { value: "common", weight: 5 },
      { value: "rare", weight: 1 + state.wave * 0.12 }
    ]);
    const template = asteroidTemplate(type);
    const angle = Math.random() * TWO_PI;
    const distance = rand(220, 420);
    state.asteroids.push({
      ...template,
      x: WORLD.width / 2 + Math.cos(angle) * distance,
      y: WORLD.height / 2 + Math.sin(angle) * distance,
      vx: Math.cos(angle + Math.PI / 2) * template.speed,
      vy: Math.sin(angle + Math.PI / 2) * template.speed,
      rotation: Math.random() * TWO_PI
    });
  }

  for (let i = 0; i < enemyCount; i++) {
    const angle = Math.random() * TWO_PI;
    const distance = rand(240, 500);
    const enemyKind = chooseWeighted([
      { value: "raider", weight: 4 },
      { value: "fighter", weight: 2 + state.wave * 0.15 },
      { value: "gunship", weight: 1 + state.wave * 0.12 }
    ]);
    const template = enemyTemplate(enemyKind);
    state.enemies.push({
      ...template,
      x: WORLD.width / 2 + Math.cos(angle) * distance,
      y: WORLD.height / 2 + Math.sin(angle) * distance,
      vx: rand(-50, 50),
      vy: rand(-50, 50),
      angle: Math.random() * TWO_PI
    });
  }

  state.mode = "playing";
  pushMessage(`Wave ${state.wave} launched`);
  syncOverlayInteractivity();
  syncDocumentMode();
}

function launchGame() {
  if (!state.player) {
    state.player = makePlayer();
  }
  state.player.hull = state.player.maxHull;
  state.player.cargo = 0;
  spawnWave();
}

function applyUpgrade(id) {
  const player = state.player;
  if (id === "laser") {
    player.laserLevel += 1;
  } else if (id === "mining") {
    player.miningLevel += 1;
  } else if (id === "cargo") {
    player.cargoMax += 35;
  } else if (id === "thrusters") {
    player.thrusterLevel += 1;
  } else if (id === "shield") {
    player.shieldLevel += 1;
    player.maxHull += 1;
    player.hull = Math.min(player.maxHull, player.hull + 1);
  } else if (id === "cooling") {
    player.coolingLevel += 1;
  } else if (id === "pulse") {
    player.pulseLevel += 1;
  } else if (id === "tractor") {
    player.tractorLevel += 1;
  } else if (id === "plating") {
    player.platingLevel += 1;
  } else if (id === "velocity") {
    player.velocityLevel += 1;
  }
}

function buyUpgrade(index) {
  const offer = UPGRADE_DEFS[index];
  if (!offer || state.credits < offer.cost) {
    pushMessage("Not enough salvage", "#ff8e8e");
    return;
  }
  state.credits -= offer.cost;
  applyUpgrade(offer.id);
  pushMessage(`${offer.label} installed`, "#7cf0c6");
  playSound("upgrade");
}

function nextWaveFromShop() {
  state.wave += 1;
  if (state.wave > MAX_WAVE) {
    state.wave = MAX_WAVE;
  }
  launchGame();
}

function handlePickup(player, pickup) {
  const gained = Math.round(pickup.amount * (1 + 0.28 * (player.miningLevel - 1)));
  player.cargo = clamp(player.cargo + gained, 0, player.cargoMax);
  state.totalOre += gained;
  state.score += gained * (pickup.rare ? 12 : 7);
  for (let i = 0; i < 8; i++) {
    spawnParticle(pickup.x, pickup.y, pickup.rare ? "#ffd979" : "#87f4d0", rand(45, 110), rand(0.25, 0.65));
  }
  addFlash(pickup.x, pickup.y, pickup.rare ? 46 : 34, pickup.rare ? "#ffd979" : "#87f4d0");
  playSound("pickup");
}

function damagePlayer(amount, source) {
  if (state.player.invulnerability > 0) return;
  state.player.hull -= amount;
  state.player.invulnerability = 1.1 + state.player.platingLevel * 0.25;
  state.shake = 12;
  pushMessage(`${source} hit hull`, "#ff8e8e");
  playSound("damage");
  if (state.player.hull <= 0) {
    state.mode = "gameover";
    state.gameOverAt = state.time;
    state.meta.bestScore = Math.max(state.meta.bestScore, state.score);
    state.meta.bestWave = Math.max(state.meta.bestWave, state.wave);
    pushMessage("Ship lost. Press R to restart.", "#ff8e8e");
    syncOverlayInteractivity();
    syncDocumentMode();
  }
}

function finishWave() {
  const banked = state.player.cargo;
  state.credits += banked;
  state.score += banked * 4 + state.wave * 50;
  state.player.cargo = 0;
  state.mode = "shop";
  state.shopIndex = 0;
  pushMessage(`Wave clear. Banked ${banked} salvage.`, "#ffd979");
  playSound("waveClear");
  syncOverlayInteractivity();
  syncDocumentMode();
}

function shoot(origin, friendly = true, angleOverride = null) {
  const shooter = friendly ? state.player : origin;
  const angle = angleOverride ?? shooter.angle;
  const muzzleOffset = friendly ? shooter.radius + 16 : origin.radius + 8;
  const muzzleX = shooter.x + Math.cos(angle) * muzzleOffset;
  const muzzleY = shooter.y + Math.sin(angle) * muzzleOffset;
  const shotSpeed = friendly ? SHOT_SPEED + state.player.velocityLevel * 90 : SHOT_SPEED;
  state.shots.push({
    x: muzzleX,
    y: muzzleY,
    vx: Math.cos(angle) * shotSpeed + shooter.vx,
    vy: Math.sin(angle) * shotSpeed + shooter.vy,
    life: 1.2,
    friendly,
    radius: friendly ? 4 : 5,
    damage: friendly ? 18 + state.player.laserLevel * 7 : 1,
    length: friendly ? 28 : 22
  });
  addFlash(muzzleX, muzzleY, friendly ? 18 : 14, friendly ? "#9ff2ff" : "#ff8e8e");
  spawnBurst(muzzleX, muzzleY, angle, friendly ? "#9ff2ff" : "#ff8e8e", friendly ? 8 : 6, 0.4, 80, 220, 2.2);
  state.shake = Math.max(state.shake, friendly ? 3 : 2);
  playSound(friendly ? "shoot" : "enemyShoot");
}

function minePulse() {
  const player = state.player;
  if (player.mineCooldown > 0) return;
  player.mineCooldown = Math.max(1.6, 4.8 - Math.min(2.2, (player.miningLevel - 1) * 0.25) - player.pulseLevel * 0.35);
  const radius = 140 + player.miningLevel * 18 + player.pulseLevel * 22;
  addFlash(player.x, player.y, radius, "#7cf0c6");
  spawnBurst(player.x, player.y, player.angle - Math.PI / 2, "#7cf0c6", 24, Math.PI, 90, 260, 2.4);
  for (const asteroid of state.asteroids) {
    if (wrappedDistance(player, asteroid) < radius + asteroid.radius) {
      asteroid.health -= 16 + player.miningLevel * 10;
      asteroid.vx += shortestWrappedDelta(player.x, asteroid.x, WORLD.width) * 0.18;
      asteroid.vy += shortestWrappedDelta(player.y, asteroid.y, WORLD.height) * 0.18;
    }
  }
  pushMessage("Mining pulse fired", "#7cf0c6");
  playSound("pulse");
}

function updatePlaying(dt) {
  const player = state.player;
  const thrusting = state.keys.has("ArrowUp") || state.keys.has("KeyW");
  const left = state.keys.has("ArrowLeft") || state.keys.has("KeyA");
  const right = state.keys.has("ArrowRight") || state.keys.has("KeyD");
  const shooting = state.keys.has("Space");
  const mining = state.keys.has("ShiftLeft") || state.keys.has("ShiftRight");

  const thrustPower = 240 + (player.thrusterLevel - 1) * 25;
  const turnPower = 2.8 + (player.thrusterLevel - 1) * 0.22;

  player.thrusting = thrusting;

  if (left) player.angle -= turnPower * dt;
  if (right) player.angle += turnPower * dt;
  if (thrusting) {
    const exhaustOffset = player.radius + 8;
    player.vx += Math.cos(player.angle) * thrustPower * dt;
    player.vy += Math.sin(player.angle) * thrustPower * dt;
    spawnParticle(
      player.x - Math.cos(player.angle) * exhaustOffset,
      player.y - Math.sin(player.angle) * exhaustOffset,
      "#9ff2ff",
      rand(35, 90),
      rand(0.15, 0.38),
      player.angle + Math.PI + rand(-0.35, 0.35),
      rand(2.2, 4.4)
    );
    if (state.time - audioState.lastThrusterAt > 0.09) {
      playSound("thrust");
      audioState.lastThrusterAt = state.time;
    }
  }

  player.vx *= 0.992;
  player.vy *= 0.992;
  player.x += player.vx * dt;
  player.y += player.vy * dt;
  wrapPosition(player);

  player.fireCooldown -= dt;
  player.mineCooldown -= dt;
  player.invulnerability -= dt;

  if (shooting && player.fireCooldown <= 0) {
    player.fireCooldown = Math.max(0.08, 0.34 - player.laserLevel * 0.018 - player.coolingLevel * 0.03);
    shoot(player, true);
  }
  if (mining) {
    minePulse();
  }

  for (const asteroid of state.asteroids) {
    asteroid.x += asteroid.vx * dt;
    asteroid.y += asteroid.vy * dt;
    asteroid.rotation += asteroid.spins * dt;
    wrapPosition(asteroid);
    if (wrappedDistance(player, asteroid) < asteroid.radius + player.radius) {
      asteroid.health -= 10;
      damagePlayer(1, "Asteroid");
    }
  }

  for (const enemy of state.enemies) {
    const targetAngle = angleTo(enemy, player);
    const delta = Math.atan2(Math.sin(targetAngle - enemy.angle), Math.cos(targetAngle - enemy.angle));
    enemy.angle += delta * dt * 1.2;
    enemy.vx += Math.cos(enemy.angle) * dt * enemy.thrust;
    enemy.vy += Math.sin(enemy.angle) * dt * enemy.thrust;
    enemy.vx *= 0.988;
    enemy.vy *= 0.988;
    enemy.x += enemy.vx * dt;
    enemy.y += enemy.vy * dt;
    wrapPosition(enemy);
    enemy.fireCooldown -= dt;
    if (enemy.fireCooldown <= 0 && wrappedDistance(enemy, player) < 520) {
      enemy.fireCooldown = rand(1.3, 2.3);
      shoot(enemy, false, enemy.angle);
    }
    if (wrappedDistance(player, enemy) < player.radius + enemy.radius + 6) {
      damagePlayer(1, "Pirate ram");
      enemy.health -= 12;
    }
  }

  for (const shot of state.shots) {
    shot.x += shot.vx * dt;
    shot.y += shot.vy * dt;
    shot.life -= dt;
    wrapPosition(shot);
  }
  state.shots = state.shots.filter((shot) => shot.life > 0);

  for (const shot of [...state.shots]) {
    if (shot.friendly) {
      for (const asteroid of state.asteroids) {
        if (wrappedDistance(shot, asteroid) < asteroid.radius + shot.radius) {
          asteroid.health -= shot.damage;
          shot.life = 0;
          spawnBurst(shot.x, shot.y, Math.atan2(shot.vy, shot.vx), asteroid.color, 8, 0.9, 60, 160, 2.3);
          addFlash(shot.x, shot.y, 22, asteroid.color);
          playSound("impact");
          break;
        }
      }
      for (const enemy of state.enemies) {
        if (wrappedDistance(shot, enemy) < enemy.radius + shot.radius) {
          enemy.health -= shot.damage;
          shot.life = 0;
          state.score += 12;
          spawnBurst(shot.x, shot.y, Math.atan2(shot.vy, shot.vx), "#ff8e8e", 9, 0.8, 90, 190, 2.4);
          addFlash(shot.x, shot.y, 24, "#ff8e8e");
          playSound("impact");
          break;
        }
      }
    } else if (wrappedDistance(shot, player) < player.radius + shot.radius) {
      shot.life = 0;
      spawnBurst(shot.x, shot.y, Math.atan2(shot.vy, shot.vx), "#ff8e8e", 9, 0.8, 80, 170, 2.4);
      addFlash(shot.x, shot.y, 26, "#ff8e8e");
      damagePlayer(1, "Blaster");
    }
  }

  const destroyedAsteroids = state.asteroids.filter((asteroid) => asteroid.health <= 0);
  for (const asteroid of destroyedAsteroids) {
    state.score += asteroid.rare ? 80 : 30;
    addFlash(asteroid.x, asteroid.y, asteroid.radius + 22, asteroid.color);
    for (let i = 0; i < 14; i++) {
      spawnParticle(asteroid.x, asteroid.y, asteroid.color, rand(45, 180), rand(0.35, 1), Math.random() * TWO_PI, rand(2, 4));
    }
    spawnPickup(asteroid, asteroid.ore, asteroid.rare);
    playSound("explosion");
  }
  state.asteroids = state.asteroids.filter((asteroid) => asteroid.health > 0);

  const destroyedEnemies = state.enemies.filter((enemy) => enemy.health <= 0);
  for (const enemy of destroyedEnemies) {
    state.score += 90;
    state.credits += 6;
    addFlash(enemy.x, enemy.y, 48, "#ff8e8e");
    spawnPickup(enemy, rand(4, 9), false);
    for (let i = 0; i < 12; i++) {
      spawnParticle(enemy.x, enemy.y, "#ff8e8e", rand(55, 150), rand(0.35, 0.8), Math.random() * TWO_PI, rand(2.2, 4.5));
    }
    playSound("explosion");
  }
  state.enemies = state.enemies.filter((enemy) => enemy.health > 0);

  for (const pickup of state.pickups) {
    pickup.x += pickup.vx * dt;
    pickup.y += pickup.vy * dt;
    pickup.vx *= 0.985;
    pickup.vy *= 0.985;
    pickup.life -= dt;
    wrapPosition(pickup);
    if (wrappedDistance(player, pickup) < player.radius + pickup.radius + 4 + player.tractorLevel * 18) {
      handlePickup(player, pickup);
      pickup.life = 0;
    }
  }
  state.pickups = state.pickups.filter((pickup) => pickup.life > 0);

  if (!state.asteroids.length && !state.enemies.length && !state.pickups.length) {
    finishWave();
  }
}

function updateCommon(dt) {
  state.time += dt;
  state.shake *= 0.88;
  for (const star of state.stars) {
    star.pulse += dt * star.depth;
  }
  for (const particle of state.particles) {
    particle.x += particle.vx * dt;
    particle.y += particle.vy * dt;
    particle.vx *= 0.985;
    particle.vy *= 0.985;
    particle.life -= dt;
    wrapPosition(particle);
  }
  state.particles = state.particles.filter((particle) => particle.life > 0);
  for (const flash of state.flashes) {
    flash.life -= dt;
  }
  state.flashes = state.flashes.filter((flash) => flash.life > 0);
  for (const message of state.messages) {
    message.life -= dt;
  }
  state.messages = state.messages.filter((message) => message.life > 0);
}

function update(dt) {
  updateCommon(dt);
  if (state.mode === "playing") {
    updatePlaying(dt);
  }
}

function drawBackground() {
  ctx.save();
  ctx.fillStyle = "#04111b";
  ctx.fillRect(0, 0, WORLD.width, WORLD.height);

  const haze = ctx.createRadialGradient(WORLD.width * 0.5, WORLD.height * 0.45, 60, WORLD.width * 0.5, WORLD.height * 0.45, 620);
  haze.addColorStop(0, "rgba(26, 116, 124, 0.35)");
  haze.addColorStop(0.45, "rgba(8, 54, 66, 0.18)");
  haze.addColorStop(1, "rgba(0,0,0,0)");
  ctx.fillStyle = haze;
  ctx.fillRect(0, 0, WORLD.width, WORLD.height);

  for (const star of state.stars) {
    const alpha = 0.4 + Math.sin(star.pulse) * 0.2;
    ctx.fillStyle = `rgba(191, 244, 255, ${alpha})`;
    ctx.fillRect(star.x, star.y, star.size, star.size);
  }

  ctx.strokeStyle = "rgba(159, 242, 255, 0.06)";
  ctx.lineWidth = 1;
  for (let x = 0; x <= WORLD.width; x += 80) {
    ctx.beginPath();
    ctx.moveTo(x, 0);
    ctx.lineTo(x, WORLD.height);
    ctx.stroke();
  }
  for (let y = 0; y <= WORLD.height; y += 80) {
    ctx.beginPath();
    ctx.moveTo(0, y);
    ctx.lineTo(WORLD.width, y);
    ctx.stroke();
  }
  ctx.restore();
}

function drawImageSprite(image, x, y, radius, angle = 0, alpha = 1) {
  if (!image) return false;
  ctx.save();
  ctx.translate(x, y);
  ctx.rotate(angle + Math.PI / 2);
  ctx.globalAlpha = alpha;
  ctx.drawImage(image, -radius, -radius, radius * 2, radius * 2);
  ctx.restore();
  return true;
}

function drawVectorShip(player) {
  ctx.save();
  ctx.translate(player.x, player.y);
  ctx.rotate(player.angle + Math.PI / 2);
  ctx.strokeStyle = player.invulnerability > 0 ? "#ffffff" : "#9ff2ff";
  ctx.lineWidth = 2.4;
  ctx.beginPath();
  ctx.moveTo(0, -26);
  ctx.lineTo(17, 16);
  ctx.lineTo(0, 8);
  ctx.lineTo(-17, 16);
  ctx.closePath();
  ctx.stroke();
  ctx.beginPath();
  ctx.moveTo(-7, 8);
  ctx.lineTo(0, -6);
  ctx.lineTo(7, 8);
  ctx.stroke();
  ctx.restore();
}

function drawAsteroid(asteroid) {
  if (!drawImageSprite(asteroid.rare ? getSprite("asteroidRare") : getSprite("asteroid"), asteroid.x, asteroid.y, asteroid.radius, asteroid.rotation, 0.95)) {
    ctx.save();
    ctx.translate(asteroid.x, asteroid.y);
    ctx.rotate(asteroid.rotation);
    ctx.strokeStyle = asteroid.color;
    ctx.lineWidth = 2;
    ctx.beginPath();
    for (let i = 0; i < 8; i++) {
      const angle = (i / 8) * TWO_PI;
      const radius = asteroid.radius * (0.72 + Math.sin(i * 2.73) * 0.14 + Math.random() * 0.08);
      const x = Math.cos(angle) * radius;
      const y = Math.sin(angle) * radius;
      if (i === 0) ctx.moveTo(x, y);
      else ctx.lineTo(x, y);
    }
    ctx.closePath();
    ctx.stroke();
    ctx.restore();
  }
}

function drawEnemy(enemy) {
  const spriteKey =
    enemy.type === "gunship"
      ? "enemyGunship"
      : enemy.type === "fighter"
        ? "enemyFighter"
        : "enemyRaider";
  const spriteRadius = enemy.type === "gunship" ? 34 : enemy.type === "fighter" ? 28 : 24;
  if (!drawImageSprite(getSprite(spriteKey), enemy.x, enemy.y, spriteRadius, enemy.angle, 0.96)) {
    ctx.save();
    ctx.translate(enemy.x, enemy.y);
    ctx.rotate(enemy.angle + Math.PI / 2);
    ctx.strokeStyle = "#ff8e8e";
    ctx.lineWidth = 2;
    ctx.beginPath();
    ctx.moveTo(0, -18);
    ctx.lineTo(14, 10);
    ctx.lineTo(0, 6);
    ctx.lineTo(-14, 10);
    ctx.closePath();
    ctx.stroke();
    ctx.restore();
  }
}

function drawPickup(pickup) {
  if (!drawImageSprite(getSprite("ore"), pickup.x, pickup.y, pickup.radius + 8, state.time * 1.2, 0.92)) {
    ctx.save();
    ctx.translate(pickup.x, pickup.y);
    ctx.rotate(state.time * 1.2);
    ctx.strokeStyle = pickup.rare ? "#ffd979" : "#7cf0c6";
    ctx.lineWidth = 2;
    ctx.beginPath();
    ctx.moveTo(0, -12);
    ctx.lineTo(10, 0);
    ctx.lineTo(0, 12);
    ctx.lineTo(-10, 0);
    ctx.closePath();
    ctx.stroke();
    ctx.restore();
  }
}

function drawPlayingField() {
  drawBackground();
  ctx.save();
  const shakeX = (Math.random() - 0.5) * state.shake;
  const shakeY = (Math.random() - 0.5) * state.shake;
  ctx.translate(shakeX, shakeY);

  for (const flash of state.flashes) {
    ctx.save();
    ctx.globalAlpha = flash.life * 2;
    ctx.strokeStyle = flash.color;
    ctx.lineWidth = 2;
    ctx.beginPath();
    ctx.arc(flash.x, flash.y, flash.radius * (1.3 - flash.life), 0, TWO_PI);
    ctx.stroke();
    ctx.restore();
  }

  for (const particle of state.particles) {
    ctx.fillStyle = particle.color;
    ctx.globalAlpha = particle.life / particle.maxLife;
    ctx.beginPath();
    ctx.arc(particle.x, particle.y, particle.size ?? 2, 0, TWO_PI);
    ctx.fill();
  }
  ctx.globalAlpha = 1;

  for (const asteroid of state.asteroids) drawAsteroid(asteroid);
  for (const enemy of state.enemies) drawEnemy(enemy);
  for (const pickup of state.pickups) drawPickup(pickup);

  for (const shot of state.shots) {
    const trailX = shot.x - Math.cos(Math.atan2(shot.vy, shot.vx)) * shot.length;
    const trailY = shot.y - Math.sin(Math.atan2(shot.vy, shot.vx)) * shot.length;
    ctx.strokeStyle = shot.friendly ? "rgba(72, 228, 255, 0.25)" : "rgba(255, 110, 110, 0.24)";
    ctx.lineWidth = shot.friendly ? 8 : 6;
    ctx.beginPath();
    ctx.moveTo(trailX, trailY);
    ctx.lineTo(shot.x, shot.y);
    ctx.stroke();
    ctx.strokeStyle = shot.friendly ? "#86f7ff" : "#ff9e9e";
    ctx.lineWidth = shot.friendly ? 3 : 2.5;
    ctx.beginPath();
    ctx.moveTo(trailX, trailY);
    ctx.lineTo(shot.x, shot.y);
    ctx.stroke();
    ctx.fillStyle = shot.friendly ? "#f5ffff" : "#fff1f1";
    ctx.beginPath();
    ctx.arc(shot.x, shot.y, shot.friendly ? 2.6 : 2.2, 0, TWO_PI);
    ctx.fill();
  }

  const shipSprite = getSprite(state.player.thrusting ? "shipThrust" : "ship");
  if (!drawImageSprite(shipSprite, state.player.x, state.player.y, 38, state.player.angle, state.player.invulnerability > 0 ? 0.75 : 1)) {
    drawVectorShip(state.player);
  }

  ctx.restore();
}

function drawHud() {
  const panelImage = getSprite("panel");
  ctx.save();
  if (panelImage) {
    ctx.globalAlpha = 0.94;
    ctx.drawImage(panelImage, 18, 18, 300, 184);
  } else {
    ctx.fillStyle = "rgba(3, 10, 20, 0.78)";
    ctx.fillRect(18, 18, 300, 184);
    ctx.strokeStyle = "rgba(159, 242, 255, 0.25)";
    ctx.strokeRect(18, 18, 300, 184);
  }

  ctx.fillStyle = "#e9fff9";
  ctx.font = "600 22px Trebuchet MS";
  ctx.fillText(`Wave ${state.wave}`, 38, 48);
  ctx.font = "18px Trebuchet MS";
  ctx.fillText(`Score ${state.score}`, 38, 76);
  ctx.fillText(`Salvage ${state.credits}`, 38, 100);
  ctx.fillText(`Cargo ${state.player.cargo}/${state.player.cargoMax}`, 38, 124);
  ctx.fillText(`Hull ${state.player.hull}/${state.player.maxHull}`, 38, 148);
  ctx.fillText(`Shield Lv ${state.player.shieldLevel}`, 38, 172);
  ctx.font = "16px Trebuchet MS";
  ctx.fillStyle = "rgba(233,255,249,0.72)";
  ctx.fillText(`Installed: ${formatUpgradeSummary(state.player).join("  |  ")}`, 38, 198);

  ctx.textAlign = "right";
  ctx.fillStyle = "rgba(233,255,249,0.8)";
  ctx.fillText("Space fire  Shift mine  F fullscreen", WORLD.width - 32, 44);
  ctx.fillText(`Best ${state.meta.bestScore} pts`, WORLD.width - 32, 70);
  ctx.textAlign = "left";

  let messageY = WORLD.height - 92;
  for (let i = state.messages.length - 1; i >= 0; i--) {
    const message = state.messages[i];
    ctx.fillStyle = message.color;
    ctx.globalAlpha = clamp(message.life / 0.8, 0, 1);
    ctx.fillText(message.text, 38, messageY);
    messageY -= 24;
  }
  ctx.globalAlpha = 1;
  ctx.restore();
}

function drawTitle() {
  drawBackground();
  ctx.save();
  ctx.textAlign = "center";
  ctx.fillStyle = "#e9fff9";
  ctx.font = "700 62px Trebuchet MS";
  ctx.fillText("RETRO ASTEROID MINER", WORLD.width / 2, 190);
  ctx.font = "22px Trebuchet MS";
  ctx.fillStyle = "rgba(233,255,249,0.78)";
  ctx.fillText("Classic drift shooting with ore harvesting and hangar upgrades.", WORLD.width / 2, 234);
  ctx.fillText("Destroy ore-rich asteroids, scoop salvage, survive pirate drones.", WORLD.width / 2, 266);

  const titleShipSprite = getSprite("shipThrust") || getSprite("ship");
  if (titleShipSprite) {
    ctx.drawImage(titleShipSprite, WORLD.width / 2 - 96, 310, 192, 192);
  } else {
    drawVectorShip({ x: WORLD.width / 2, y: 408, angle: -Math.PI / 2, invulnerability: 0 });
  }

  ctx.strokeStyle = "rgba(159,242,255,0.28)";
  ctx.strokeRect(WORLD.width / 2 - 250, 540, 500, 92);
  ctx.font = "700 30px Trebuchet MS";
  ctx.fillStyle = "#ffd979";
  ctx.fillText("Press Space or Click to Launch", WORLD.width / 2, 592);
  ctx.font = "18px Trebuchet MS";
  ctx.fillStyle = "rgba(233,255,249,0.8)";
  ctx.fillText("W thrust  A/D turn  Space fire  Shift mining pulse", WORLD.width / 2, 626);
  ctx.restore();
}

function drawShop() {
  drawBackground();
  drawHud();
  ctx.save();
  ctx.fillStyle = "rgba(4, 12, 22, 0.92)";
  ctx.fillRect(180, 92, 920, 560);
  ctx.strokeStyle = "rgba(159,242,255,0.24)";
  ctx.strokeRect(180, 92, 920, 560);
  ctx.fillStyle = "#ffd979";
  ctx.font = "700 44px Trebuchet MS";
  ctx.fillText("Hangar Refit", 220, 148);
  ctx.font = "18px Trebuchet MS";
  ctx.fillStyle = "rgba(233,255,249,0.78)";
  ctx.fillText("Spend salvage between waves. Up/Down selects, Enter or B buys, 1-0 quick buys, L or Space launches.", 220, 182);

  UPGRADE_DEFS.forEach((offer, index) => {
    const selected = index === state.shopIndex;
    const y = 222 + index * 38;
    ctx.fillStyle = selected ? "rgba(124,240,198,0.12)" : "rgba(255,255,255,0.03)";
    ctx.fillRect(220, y - 21, 840, 32);
    ctx.strokeStyle = selected ? "#7cf0c6" : "rgba(159,242,255,0.12)";
    ctx.strokeRect(220, y - 21, 840, 32);
    ctx.fillStyle = "#e9fff9";
    ctx.font = "700 18px Trebuchet MS";
    const hotkey = index === 9 ? 0 : index + 1;
    ctx.fillText(`${hotkey}. ${offer.label}`, 236, y);
    ctx.font = "15px Trebuchet MS";
    ctx.fillStyle = "rgba(233,255,249,0.74)";
    ctx.fillText(getOfferDescription(offer, state.player), 438, y);
    ctx.fillStyle = state.credits >= offer.cost ? "#ffd979" : "#ff8e8e";
    ctx.fillText(`${offer.cost} salvage`, 970, y);
  });

  ctx.fillStyle = "#9ff2ff";
  ctx.font = "21px Trebuchet MS";
  ctx.fillText(`Current salvage: ${state.credits}`, 220, 618);
  ctx.fillText(`Current cargo hold: ${state.player.cargoMax}`, 510, 618);
  ctx.fillText(`Shield next wave: Lv ${state.player.shieldLevel}`, 830, 618);
  ctx.font = "17px Trebuchet MS";
  ctx.fillStyle = "rgba(233,255,249,0.78)";
  ctx.fillText(`Installed next wave: ${formatUpgradeSummary(state.player).join(", ")}`, 220, 644);
  ctx.restore();
}

function drawGameOver() {
  drawPlayingField();
  drawHud();
  ctx.save();
  ctx.fillStyle = "rgba(0,0,0,0.62)";
  ctx.fillRect(0, 0, WORLD.width, WORLD.height);
  ctx.textAlign = "center";
  ctx.fillStyle = "#ff9e9e";
  ctx.font = "700 58px Trebuchet MS";
  ctx.fillText("SHIP LOST", WORLD.width / 2, 270);
  ctx.fillStyle = "#e9fff9";
  ctx.font = "24px Trebuchet MS";
  ctx.fillText(`Final score ${state.score}  |  Best ${state.meta.bestScore}`, WORLD.width / 2, 328);
  ctx.fillText("Press R to restart from wave 1", WORLD.width / 2, 370);
  ctx.restore();
}

function render() {
  if (state.mode === "title") {
    drawTitle();
  } else if (state.mode === "playing") {
    drawPlayingField();
    drawHud();
  } else if (state.mode === "shop") {
    drawShop();
  } else if (state.mode === "gameover") {
    drawGameOver();
  }
}

function handleActionKey(code) {
  if (state.mode === "title" && (code === "Space" || code === "Enter")) {
    launchGame();
    return;
  }
  if (state.mode === "shop") {
    if (/Digit[0-9]/.test(code)) {
      const digit = Number(code.slice(-1));
      buyUpgrade(digit === 0 ? 9 : digit - 1);
      return;
    }
    if (code === "ArrowUp") {
      state.shopIndex = (state.shopIndex + UPGRADE_DEFS.length - 1) % UPGRADE_DEFS.length;
      return;
    }
    if (code === "ArrowDown") {
      state.shopIndex = (state.shopIndex + 1) % UPGRADE_DEFS.length;
      return;
    }
    if (code === "Enter" || code === "KeyB") {
      buyUpgrade(state.shopIndex);
      return;
    }
    if (code === "Space" || code === "KeyL") {
      nextWaveFromShop();
      return;
    }
  }
  if (state.mode === "gameover" && code === "KeyR") {
    resetRun();
    launchGame();
  }
  if (code === "KeyF") {
    toggleFullscreen();
  }
}

function syncOverlayInteractivity() {
  startButton.style.pointerEvents = state.mode === "title" ? "auto" : "none";
}

function syncDocumentMode() {
  document.body.dataset.mode = state.mode;
}

function toggleFullscreen() {
  if (document.fullscreenElement) {
    document.exitFullscreen().catch(() => {});
  } else {
    canvas.requestFullscreen?.().catch(() => {});
  }
}

window.render_game_to_text = () =>
  JSON.stringify({
    mode: state.mode,
    note: "origin top-left, x right, y down",
    wave: state.wave,
    score: state.score,
    credits: state.credits,
    player: state.player
      ? {
          x: Math.round(state.player.x),
          y: Math.round(state.player.y),
          angle: Number(state.player.angle.toFixed(2)),
          hull: state.player.hull,
          cargo: state.player.cargo,
          cargoMax: state.player.cargoMax
        }
      : null,
    asteroids: state.asteroids.map((asteroid) => ({
      x: Math.round(asteroid.x),
      y: Math.round(asteroid.y),
      radius: Math.round(asteroid.radius),
      hp: Math.round(asteroid.health),
      rare: asteroid.rare
    })),
    enemies: state.enemies.map((enemy) => ({
      x: Math.round(enemy.x),
      y: Math.round(enemy.y),
      hp: Math.round(enemy.health),
      type: enemy.type
    })),
    pickups: state.pickups.map((pickup) => ({
      x: Math.round(pickup.x),
      y: Math.round(pickup.y),
      amount: Math.round(pickup.amount)
    }))
  });

window.advanceTime = (ms) => {
  const steps = Math.max(1, Math.round(ms / (1000 / 60)));
  const stepDt = ms / 1000 / steps;
  for (let i = 0; i < steps; i++) {
    update(stepDt);
  }
  render();
};

window.addEventListener("keydown", (event) => {
  unlockAudio();
  if (["ArrowUp", "ArrowDown", "ArrowLeft", "ArrowRight", "Space"].includes(event.code)) {
    event.preventDefault();
  }
  state.keys.add(event.code);
  handleActionKey(event.code);
});

window.addEventListener("keyup", (event) => {
  state.keys.delete(event.code);
});

canvas.addEventListener("pointerdown", () => {
  unlockAudio();
  if (state.mode === "title") {
    launchGame();
  } else if (state.mode === "shop") {
    nextWaveFromShop();
  } else if (state.mode === "gameover") {
    resetRun();
    launchGame();
  }
});

startButton.addEventListener("click", () => {
  unlockAudio();
  if (state.mode === "title") {
    launchGame();
  }
});

let lastFrame = performance.now();
function frame(now) {
  const dt = Math.min(0.033, (now - lastFrame) / 1000);
  lastFrame = now;
  update(dt);
  render();
  requestAnimationFrame(frame);
}

await loadAssets();
initStars();
resetRun();
syncDocumentMode();
render();
requestAnimationFrame(frame);
