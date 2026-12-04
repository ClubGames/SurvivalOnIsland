// Точка входа: игровой цикл, управление, директор событий (зомби, банды, жители)
import * as THREE from 'three';
import { World } from './world/world.js';
import { Sky, NIGHT_START, NIGHT_END } from './world/sky.js';
import { Particles } from './gfx/particles.js';
import { Player } from './game/player.js';
import { UI } from './game/ui.js';
import { Zombie, Villager, Trader, Bandit, Gang } from './game/entities.js';
import { ITEMS, WEAPONS, rollLoot } from './game/items.js';
import { createCrate } from './gfx/models.js';
import { audio } from './core/audio.js';

const params = new URLSearchParams(location.search);
const TEST = params.has('test');
const $ = (id) => document.getElementById(id);

class Game {
  constructor() {
    this.settings = JSON.parse(localStorage.getItem('soi_settings') || '{"sens":1,"vol":0.6,"quality":"med"}');
    this.renderer = new THREE.WebGLRenderer({ antialias: this.settings.quality !== 'low', powerPreference: 'high-performance', preserveDrawingBuffer: TEST });
    this.renderer.outputColorSpace = THREE.SRGBColorSpace;
    this.renderer.toneMapping = THREE.ACESFilmicToneMapping;
    this.renderer.toneMappingExposure = 1.05;
    $('game').appendChild(this.renderer.domElement);
    this.running = false;
    this.clock = new THREE.Clock();
    this.setupMenu();
    window.addEventListener('resize', () => this.resize());
    this.loop = this.loop.bind(this);
    requestAnimationFrame(this.loop);
    const auto = sessionStorage.getItem('soi_autostart');
    if (auto) { sessionStorage.removeItem('soi_autostart'); $('seed').value = auto; this.start(); }
    else if (TEST) { $('seed').value = params.get('seed') || '12345'; this.start(); }
  }

  applyQuality() {
    const q = this.settings.quality;
    this.renderer.setPixelRatio(q === 'high' ? Math.min(2, devicePixelRatio) : q === 'low' ? 0.75 : Math.min(1.25, devicePixelRatio));
    this.renderer.shadowMap.enabled = q !== 'low';
    this.renderer.shadowMap.type = q === 'high' ? THREE.PCFSoftShadowMap : THREE.PCFShadowMap;
    if (this.sky) { const s = q === 'high' ? 4096 : 2048; this.sky.sun.shadow.mapSize.set(s, s); }
    this.resize();
  }

  resize() {
    this.renderer.setSize(innerWidth, innerHeight);
    if (this.camera) { this.camera.aspect = innerWidth / innerHeight; this.camera.updateProjectionMatrix(); }
  }

  setupMenu() {
    const s = this.settings;
    $('seed').value = Math.floor(Math.random() * 99999);
    $('btn-seed').onclick = () => { $('seed').value = Math.floor(Math.random() * 99999); };
    $('sens').value = s.sens; $('vol').value = s.vol; $('quality').value = s.quality;
    const save = () => { s.sens = +$('sens').value; s.vol = +$('vol').value; s.quality = $('quality').value; localStorage.setItem('soi_settings', JSON.stringify(s)); if (audio.master) audio.master.gain.value = s.vol; };
    ['sens', 'vol', 'quality'].forEach(id => $(id).addEventListener('change', save));
    $('btn-new').onclick = () => { audio.init(); if (audio.master) audio.master.gain.value = s.vol; this.start(); };
    $('btn-resume').onclick = () => { this.ui.closePanel(true); this.requestLock(); };
    $('btn-quit').onclick = () => location.reload();
    $('btn-menu2').onclick = () => location.reload();
    $('btn-restart').onclick = () => { sessionStorage.setItem('soi_autostart', String(Math.floor(Math.random() * 99999))); location.reload(); };
  }

  start() {
    $('loading').classList.remove('hidden');
    setTimeout(() => this.init(), 30);
  }

  init() {
    const seedStr = String($('seed').value || '1');
    let seed = parseInt(seedStr, 10); if (isNaN(seed)) { seed = 0; for (const ch of seedStr) seed = (seed * 31 + ch.charCodeAt(0)) >>> 0; }
    this.seed = seed;
    this.scene = new THREE.Scene();
    this.camera = new THREE.PerspectiveCamera(72, innerWidth / innerHeight, 0.05, 3500);
    this.scene.add(this.camera);
    this.sky = new Sky(this.scene);
    this.applyQuality();
    this.world = new World(this.scene, seed);
    this.particles = new Particles(this.scene);
    this.ui = new UI(this);
    this.player = new Player(this, this.camera);
    this.actors = [];
    this.gangs = [];
    this.stats = { zombies: 0, bandits: 0, rescued: 0 };
    this.hour = TEST && params.get('hour') ? +params.get('hour') : 8; this.day = 1; this.elapsed = 0;
    this.wasNight = false;
    this.zombieTimer = 0; this.gangTimer = 30; this.villTimer = 0; this.guardTimer = 0;

    // игрок у обломков корабля
    const wreck = this.world.monuments.find(m => m.type === 'wreck');
    const sp = wreck.spawn || new THREE.Vector3(wreck.x, 2, wreck.z);
    this.player.pos.set(sp.x, this.world.h(sp.x, sp.z) + 0.1, sp.z);
    this.player.yaw = Math.atan2(-(wreck.x - sp.x), -(wreck.z - sp.z)); // смотрим на корабль
    this.player.give('bandage', 1, true); this.player.give('water', 1, true);

    // жители и торговцы
    for (const v of this.world.monuments.filter(m => m.type === 'village')) {
      for (const t of v.traders) this.actors.push(new Trader(this, t, v));
      for (let i = 0; i < 5; i++) this.actors.push(new Villager(this, v, v.homePoints[i % v.homePoints.length].clone()));
    }
    // бандиты
    this.baseMon = this.world.monuments.find(m => m.type === 'bandit_base');
    this.cageUsed = [false, false, false, false];
    if (this.baseMon) {
      for (const gp of this.baseMon.guards) this.actors.push(new Bandit(this, gp, null, gp.clone()));
      // пара пленников уже сидит в клетке
      const vill = this.world.monuments.find(m => m.type === 'village');
      for (let i = 0; i < 2; i++) {
        const v = new Villager(this, vill, this.baseMon.cage[i].clone());
        v.state = 'caged'; v.cagePos = this.baseMon.cage[i].clone(); v.cageSlot = i; this.cageUsed[i] = true;
        this.actors.push(v);
      }
      this.spawnGang();
    }

    this.bindInput();
    this.ui.updateHotbar();
    $('menu').classList.add('hidden');
    $('hud').classList.remove('hidden');
    this.running = true;
    this.clock.getDelta();
    setTimeout(() => {
      this.ui.message('Вы очнулись на берегу после кораблекрушения...', 'info');
      setTimeout(() => this.ui.message('Обыщите обломки корабля — там может быть что-то полезное.', 'info'), 1800);
      setTimeout(() => this.ui.message('Найдите деревню жителей (🏠 на карте, клавиша M), чтобы торговать.', 'info'), 4200);
    }, 300);
    if (!TEST) this.showClickResume();
    window.game = this;
  }

  // ---------- Управление ----------
  bindInput() {
    const p = this.player, canvas = this.renderer.domElement;
    document.addEventListener('pointerlockchange', () => {
      this.ui.locked = document.pointerLockElement === canvas;
      if (this.ui.locked) { $('click-resume').classList.add('hidden'); $('pause').classList.add('hidden'); if (this.ui.panel === 'pause') this.ui.panel = null; }
      else if (this.running && !this.ui.panel && p.alive) { this.ui.openPanel('pause'); }
    });
    canvas.addEventListener('click', () => { if (this.running && !this.ui.panel && p.alive) this.requestLock(); });
    $('click-resume').addEventListener('click', () => this.requestLock());
    document.addEventListener('mousemove', (e) => {
      if (!this.ui.locked) return;
      const s = 0.0022 * this.settings.sens;
      p.yaw -= e.movementX * s; p.pitch -= e.movementY * s;
      p.pitch = Math.max(-1.5, Math.min(1.5, p.pitch));
    });
    document.addEventListener('mousedown', (e) => { if (this.ui.locked && e.button === 0) p.mouseDown = true; });
    document.addEventListener('mouseup', (e) => { if (e.button === 0) p.mouseDown = false; });
    document.addEventListener('wheel', (e) => { if (this.ui.locked) p.cycleWeapon(e.deltaY > 0 ? 1 : -1); });
    document.addEventListener('keydown', (e) => {
      if (!this.running) return;
      if (e.code === 'Tab') e.preventDefault();
      const panel = this.ui.panel;
      if (panel && panel !== 'pause') {
        if ((e.code === 'Tab' || e.code === 'KeyI') && panel === 'inventory') this.ui.closePanel();
        else if (e.code === 'KeyM' && panel === 'mapscreen') this.ui.closePanel();
        else if (e.code === 'KeyE' && panel === 'loot') this.ui.lootAll();
        else if (e.code === 'KeyE' && panel === 'trade') this.ui.closePanel();
        else if (e.code === 'Escape') this.ui.closePanel();
        return;
      }
      if (!p.alive) return;
      p.keys[e.code] = true;
      if (!this.ui.locked && !TEST) return;
      switch (e.code) {
        case 'KeyE': this.interact(); break;
        case 'KeyR': p.reload(); break;
        case 'KeyF': p.flashOn = !p.flashOn; audio.click(); break;
        case 'KeyH': p.quickHeal(); break;
        case 'KeyQ': p.quickEat(); break;
        case 'KeyV': p.quickDrink(); break;
        case 'Tab': case 'KeyI': this.ui.openInventory(); break;
        case 'KeyM': this.ui.openMap(); break;
        default:
          if (e.code.startsWith('Digit')) {
            const n = +e.code.slice(5);
            const id = p.weapons.find(w => WEAPONS[w].slot === n); if (id) p.setWeapon(id);
          }
      }
    });
    document.addEventListener('keyup', (e) => { p.keys[e.code] = false; });
    window.addEventListener('blur', () => { p.keys = {}; p.mouseDown = false; });
  }

  requestLock() {
    audio.init();
    if (audio.master) audio.master.gain.value = this.settings.vol;
    if (TEST) return;
    const c = this.renderer.domElement;
    try {
      const r = c.requestPointerLock({ unadjustedMovement: false });
      if (r && r.catch) r.catch(() => this.showClickResume());
    } catch (e) { this.showClickResume(); }
    setTimeout(() => { if (!this.ui.locked && !this.ui.panel && this.player.alive) this.showClickResume(); }, 400);
  }
  showClickResume() { $('click-resume').classList.remove('hidden'); }

  get isNight() { return this.hour >= NIGHT_START || this.hour < NIGHT_END; }

  // ---------- Бой ----------
  findTarget(self, factions, range) {
    let best = null, bd = range;
    const p = this.player;
    if (factions.includes('player') && p.alive) { const d = self.distTo(p.pos); if (d < bd) { bd = d; best = p; } }
    for (const a of this.actors) {
      if (a === self || !a.alive || a.removed || !factions.includes(a.faction)) continue;
      if (a.faction === 'zombie' && a.state === 'rising') continue;
      if (a.faction === 'villager' && (a.state === 'caged')) continue;
      const d = self.distTo(a.pos); if (d < bd) { bd = d; best = a; }
    }
    return best;
  }

  damageActor(target, amount, source, dir) {
    if (target === this.player) {
      const d = source ? new THREE.Vector3().subVectors(source.pos, this.player.pos).normalize() : null;
      this.player.damage(amount, d);
    } else if (target.takeDamage) target.takeDamage(amount, source, dir);
  }

  raycastShot(o, d, range) {
    const tStatic = this.world.physics.raycast(o, d, range);
    let best = { t: Math.min(range, tStatic), actor: null, head: false, static: tStatic < range };
    for (const a of this.actors) {
      if (!a.alive || a.removed || a.distTo(o) > range + 2) continue;
      const h = a.hitTest(o, d);
      if (h && h.t < best.t) best = { t: h.t, actor: a, head: h.head, static: false };
    }
    best.point = o.clone().addScaledVector(d, best.t);
    return best;
  }

  playerShoot(def, id) {
    const cam = this.camera; const o = this.player.eye.clone();
    const fwd = new THREE.Vector3(0, 0, -1).applyQuaternion(cam.quaternion);
    const muzzle = this.player.muzzleWorld();
    this.particles.flash(muzzle);
    audio.shot(id);
    let spread = def.spread * (this.player.speedNow > 5 ? 2.2 : this.player.speedNow > 0 ? 1.4 : 1) * (this.player.crouch ? 0.6 : 1);
    let anyHit = false, head = false;
    for (let i = 0; i < def.pellets; i++) {
      const d = fwd.clone().add(new THREE.Vector3((Math.random() - 0.5) * spread * 2, (Math.random() - 0.5) * spread * 2, (Math.random() - 0.5) * spread * 2)).normalize();
      const r = this.raycastShot(o, d, def.range);
      if (i < 3) this.particles.tracer(muzzle, r.point);
      if (r.actor) {
        let dmg = def.damage * (r.head ? 2 : 1);
        if (id === 'shotgun') dmg *= Math.max(0.3, 1 - r.t / def.range);
        if (r.actor.faction === 'villager' || r.actor.faction === 'trader') { if (i === 0) this.ui.message('Житель: «Эй! Не стреляй в своих!»', 'warn'); continue; }
        this.damageActor(r.actor, dmg, this.player, d);
        anyHit = true; head = head || r.head;
      } else if (r.static) this.particles.impact(r.point);
    }
    if (anyHit) { this.ui.hitMarker(head); audio.hit(); }
    // выстрел слышно издалека
    for (const gg of this.gangs) { const L = gg.leader(); if (L && L.distTo(this.player.pos) < 70) gg.alert(this.player); }
    if (this.baseMon && Math.hypot(this.baseMon.x - this.player.pos.x, this.baseMon.z - this.player.pos.z) < 80) this.alertGuards(this.player);
  }

  playerMelee(def) {
    const p = this.player; const fwd = new THREE.Vector3(-Math.sin(p.yaw), 0, -Math.cos(p.yaw));
    let best = null, bd = def.range + 0.4;
    for (const a of this.actors) {
      if (!a.alive || a.removed || a.faction === 'trader' || a.faction === 'villager') continue;
      const dx = a.pos.x - p.pos.x, dz = a.pos.z - p.pos.z; const d = Math.hypot(dx, dz);
      if (d > bd || Math.abs(a.pos.y - p.pos.y) > 2) continue;
      if ((dx * fwd.x + dz * fwd.z) / (d || 1) < 0.55) continue;
      best = a; bd = d;
    }
    if (best) {
      const dmg = def.damage * (0.9 + Math.random() * 0.2);
      this.damageActor(best, dmg, p, fwd); audio.hit(); this.ui.hitMarker(false);
    }
  }

  alertGuards(target) {
    for (const a of this.actors) if (a instanceof Bandit && !a.gang && a.alive) { a.target = target; a.alertT = 20; }
  }

  onKill(actor, src) {
    const byPlayer = src === this.player;
    if (actor.faction === 'zombie') {
      if (byPlayer) this.stats.zombies++;
      const loot = rollLoot('zombie');
      if (Object.keys(loot).length && !actor.burning) this.dropBag(actor.pos, loot, 'Останки зомби');
    } else if (actor.faction === 'bandit') {
      if (byPlayer) { this.stats.bandits++; this.ui.message('Бандит убит', 'good'); }
      this.dropBag(actor.pos, rollLoot('bandit'), 'Сумка бандита');
    } else if (actor.faction === 'villager') {
      this.ui.message(`Житель ${actor.name} погиб`, 'warn', actor.pos);
      if (actor.cageSlot !== undefined) this.cageUsed[actor.cageSlot] = false;
    }
  }

  dropBag(pos, items, name) {
    const mesh = createCrate('bag');
    const y = this.world.physics.groundAt(pos.x, pos.z, pos.y + 0.5);
    mesh.position.set(pos.x, y, pos.z); this.scene.add(mesh);
    this.world.interactables.push({ type: 'container', kind: 'bag', name, mesh, pos: new THREE.Vector3(pos.x, y + 0.3, pos.z), items, respawn: 0, removeOnEmpty: true, life: 300 });
  }

  onContainerChanged(cont) {
    if (Object.values(cont.items).some(n => n > 0)) return;
    cont.empty = true; cont.timer = cont.respawn;
    if (cont.removeOnEmpty) this.removeInteractable(cont);
  }
  removeInteractable(it) {
    if (it.mesh && it.type !== 'bush') this.scene.remove(it.mesh);
    const i = this.world.interactables.indexOf(it); if (i >= 0) this.world.interactables.splice(i, 1);
  }

  onPlayerDeath() {
    document.exitPointerLock?.();
    this.ui.closePanel(true);
    setTimeout(() => {
      $('death-stats').innerHTML = `Вы продержались <b>${this.day - 1}</b> дн. и ${Math.floor(this.hour)} ч.<br>Зомби убито: ${this.stats.zombies} · Бандитов: ${this.stats.bandits} · Спасено жителей: ${this.stats.rescued}`;
      this.ui.panel = 'death';
      $('death').classList.remove('hidden');
    }, 1200);
  }

  // ---------- Взаимодействие ----------
  findInteract() {
    const p = this.player; const eye = p.eye;
    const fwd = new THREE.Vector3(0, 0, -1).applyQuaternion(this.camera.quaternion);
    let best = null, bs = -Infinity;
    const consider = (obj, pos, maxD = 2.6) => {
      const d = pos.distanceTo(eye); if (d > maxD) return;
      const dir = pos.clone().sub(eye).normalize(); const dot = dir.dot(fwd);
      if (dot < 0.75 && d > 1.3) return;
      const s = dot * 2 - d * 0.4; if (s > bs) { bs = s; best = obj; }
    };
    for (const it of this.world.interactables) {
      if (Math.abs(it.pos.x - eye.x) > 4 || Math.abs(it.pos.z - eye.z) > 4) continue;
      if (it.type === 'bush' && !it.has) continue;
      consider(it, it.pos);
    }
    for (const a of this.actors) if (a.alive && !a.removed && a.interactable && a.distTo(eye) < 4) consider(a, a.chestPos, 3);
    return best;
  }

  promptFor(it) {
    if (!it) return null;
    if (it instanceof Trader) return `<kbd>E</kbd>Торговать`;
    if (it instanceof Villager) return `<kbd>E</kbd>Освободить пленника (${it.name})`;
    if (it.type === 'container') return it.empty || !Object.keys(it.items).length ? `${it.name} — пусто` : `<kbd>E</kbd>Обыскать: ${it.name}`;
    if (it.type === 'pickup') return `<kbd>E</kbd>Подобрать: ${it.name}`;
    if (it.type === 'bush') return `<kbd>E</kbd>Собрать ягоды`;
    return null;
  }

  interact() {
    const it = this.findInteract(); if (!it) return;
    const p = this.player;
    if (it instanceof Trader) { this.ui.openTrade(it); return; }
    if (it instanceof Villager) {
      it.free(); this.stats.rescued++;
      const reward = 12 + Math.floor(Math.random() * 18);
      p.give('scrap', reward); audio.coin();
      const bonus = ['bandage', 'canned', 'water', 'ammo_pistol'][Math.floor(Math.random() * 4)];
      p.give(bonus, bonus === 'ammo_pistol' ? 6 : 1);
      this.ui.message(`${it.name}: «Спасибо, что освободил! Возьми это.» (+${reward} ⚙️, ${ITEMS[bonus].name})`, 'good');
      return;
    }
    if (it.type === 'container') {
      if (it.empty || !Object.keys(it.items).length) { this.ui.message('Пусто. Позже здесь может появиться новый лут.', 'info'); return; }
      this.ui.openLoot(it); return;
    }
    if (it.type === 'pickup') { p.give(it.item, it.count); audio.pickup(); this.ui.message(`+${it.count} ${ITEMS[it.item].name}`, 'good'); this.removeInteractable(it); return; }
    if (it.type === 'bush') {
      const n = 2 + Math.floor(Math.random() * 3); p.give('berries', n); audio.pickup();
      this.ui.message(`+${n} Ягоды`, 'good');
      it.has = false; it.timer = 300;
      it.mesh.setMatrixAt(it.index, new THREE.Matrix4().makeScale(0, 0, 0)); it.mesh.instanceMatrix.needsUpdate = true;
    }
  }

  // ---------- Директор ----------
  spawnGang() {
    if (!this.baseMon) return;
    const size = 3 + Math.floor(Math.random() * 5);
    const g = new Gang(this, this.baseMon, size);
    this.gangs.push(g); this.actors.push(...g.members);
  }

  spawnZombie() {
    const p = this.player;
    for (let t = 0; t < 12; t++) {
      const a = Math.random() * Math.PI * 2, d = 22 + Math.random() * 38;
      const x = p.pos.x + Math.cos(a) * d, z = p.pos.z + Math.sin(a) * d;
      const h = this.world.h(x, z);
      if (h < 0.8) continue;
      const test = new THREE.Vector3(x, h, z);
      if (this.world.physics.resolve(test, 0.5, 1.8)) continue;
      if (this.baseMon && Math.hypot(x - this.baseMon.x, z - this.baseMon.z) < 24) continue;
      this.actors.push(new Zombie(this, test, this.day));
      return true;
    }
    return false;
  }

  director(dt) {
    const p = this.player;
    const night = this.isNight;
    if (night && !this.wasNight) { this.ui.message(`Наступила ночь ${this.day}. Из земли лезут мертвецы!`, 'warn'); audio.groan(10); }
    if (!night && this.wasNight) { this.ui.message('Рассвет! Мертвецы сгорают на солнце.', 'good'); }
    this.wasNight = night;

    const zombies = this.actors.filter(a => a.faction === 'zombie' && a.alive);
    if (night) {
      const max = Math.min(30, 7 + this.day * 3);
      this.zombieTimer -= dt;
      if (this.zombieTimer <= 0 && zombies.length < max && p.alive) {
        this.zombieTimer = Math.max(1.5, 5 - this.day * 0.4) * (0.6 + Math.random() * 0.8);
        this.spawnZombie();
      }
    }
    for (const z of zombies) if (z.distTo(p.pos) > 150) z.remove();

    // банды
    this.gangs = this.gangs.filter(g => g.alive());
    if (this.gangs.length < 2) { this.gangTimer -= dt; if (this.gangTimer <= 0) { this.spawnGang(); this.gangTimer = 200 + Math.random() * 120; } }
    for (const g of this.gangs) g.update(dt);

    // охрана базы
    if (this.baseMon) {
      const guards = this.actors.filter(a => a instanceof Bandit && !a.gang && a.alive).length;
      if (guards < 4) { this.guardTimer -= dt; if (this.guardTimer <= 0 && Math.hypot(p.pos.x - this.baseMon.x, p.pos.z - this.baseMon.z) > 90) {
        const gp = this.baseMon.guards[Math.floor(Math.random() * this.baseMon.guards.length)];
        this.actors.push(new Bandit(this, gp, null, gp.clone())); this.guardTimer = 120; } }
    }
    // население деревень
    this.villTimer -= dt;
    if (this.villTimer <= 0) {
      this.villTimer = 90;
      for (const v of this.world.monuments.filter(m => m.type === 'village')) {
        const n = this.actors.filter(a => a instanceof Villager && a.village === v && a.alive && a.state !== 'caged' && a.state !== 'captive').length;
        if (n < 5 && Math.hypot(p.pos.x - v.x, p.pos.z - v.z) > 60) this.actors.push(new Villager(this, v, v.homePoints[0].clone()));
      }
    }
    // сумки исчезают со временем
    for (const it of [...this.world.interactables]) if (it.life !== undefined) { it.life -= dt; if (it.life <= 0) this.removeInteractable(it); }
    this.actors = this.actors.filter(a => !a.removed);
  }

  // ---------- Огни ----------
  updateFires(dt) {
    if (!this.fireLights) {
      this.fireLights = [];
      for (let i = 0; i < 3; i++) { const l = new THREE.PointLight(0xff9a40, 0, 22, 1.6); this.scene.add(l); this.fireLights.push(l); }
    }
    const p = this.player.pos;
    const near = this.world.fires.map(f => [f, f.distanceTo(p)]).sort((a, b) => a[1] - b[1]);
    const nightK = 1 - this.sky.daylight * 0.8;
    this.fireLights.forEach((l, i) => {
      const f = near[i];
      if (f && f[1] < 90) { l.position.set(f[0].x, f[0].y + 1.0, f[0].z); l.intensity = (25 + Math.random() * 8) * nightK; }
      else l.intensity = 0;
    });
    for (const [f, d] of near) if (d < 80) this.particles.campfire(f);
  }

  // ---------- Цикл ----------
  loop() {
    requestAnimationFrame(this.loop);
    const dt = Math.min(0.05, this.clock.getDelta());
    if (!this.running) return;
    const active = (this.ui.locked || TEST) && (!this.ui.panel) || (this.ui.panel === 'death');
    if (active) this.update(dt);
    if (this.debugCam) { this.camera.position.copy(this.debugCam.pos); this.camera.lookAt(this.debugCam.look); }
    this.renderer.render(this.scene, this.camera);
  }

  update(dt) {
    this.elapsed += dt;
    const rate = this.isNight ? 9.3 / 240 : 14.7 / 430;
    this.hour += dt * rate;
    if (this.hour >= 24) { this.hour -= 24; }
    if (this.hour >= 6 && this.hour - dt * rate < 6) this.day++;
    this.player.update(dt);
    this.sky.update(this.hour, this.player.pos, this.elapsed);
    this.world.update(dt, this.hour, this.elapsed, this.sky.daylight);
    this.director(dt);
    const pp = this.player.pos;
    for (const a of this.actors) {
      const d = a.distTo(pp);
      const far = d > 160;
      a.model.visible = !far;
      if (far && Math.random() > 0.25) continue; // дальние NPC обновляются реже
      a.update(far ? dt * 4 : dt);
    }
    // взаимное расталкивание
    for (let i = 0; i < this.actors.length; i++) {
      const a = this.actors[i]; if (!a.alive) continue;
      for (let j = i + 1; j < this.actors.length; j++) {
        const b = this.actors[j]; if (!b.alive) continue;
        const dx = b.pos.x - a.pos.x, dz = b.pos.z - a.pos.z; const d2 = dx * dx + dz * dz;
        if (d2 < 0.56 && d2 > 1e-6) { const d = Math.sqrt(d2), push = (0.75 - d) * 0.5; a.pos.x -= dx / d * push; a.pos.z -= dz / d * push; b.pos.x += dx / d * push; b.pos.z += dz / d * push; }
      }
      if (this.player.alive) {
        const dx = pp.x - a.pos.x, dz = pp.z - a.pos.z; const d2 = dx * dx + dz * dz;
        if (d2 < 0.55 && d2 > 1e-6) { const d = Math.sqrt(d2); a.pos.x -= dx / d * (0.74 - d); a.pos.z -= dz / d * (0.74 - d); }
      }
    }
    this.updateFires(dt);
    this.particles.update(dt);
    const it = this.findInteract();
    this.ui.setPrompt(this.ui.panel ? null : this.promptFor(it));
    this.ui.updateHUD(dt);
    // звук моря
    if (audio.ctx) audio.setAmbience(Math.max(0, 1 - Math.max(0, this.world.h(pp.x, pp.z)) / 10));
  }
}

new Game();
