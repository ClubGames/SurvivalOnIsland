// NPC: зомби, жители, торговцы, бандиты. Простой ИИ на конечных автоматах
import * as THREE from 'three';
import { createHumanoid, animateHumanoid } from '../gfx/models.js';
import { audio } from '../core/audio.js';

const tmp = new THREE.Vector3(), tmp2 = new THREE.Vector3();
let NEXT_ID = 1;

const BANDIT_WEAPONS = {
  machete: { melee: true, damage: 14, range: 1.8, rate: 0.9 },
  club: { melee: true, damage: 11, range: 1.8, rate: 0.8 },
  pistol: { melee: false, damage: 9, range: 38, rate: 1.2, acc: 0.42, sound: 'pistol' },
  shotgun: { melee: false, damage: 22, range: 16, rate: 2.0, acc: 0.55, sound: 'shotgun' },
  rifle: { melee: false, damage: 20, range: 70, rate: 2.6, acc: 0.5, sound: 'rifle' },
};

export class Actor {
  constructor(game, kind, pos, opts = {}) {
    this.id = NEXT_ID++;
    this.game = game; this.kind = kind;
    this.model = createHumanoid(kind === 'trader' ? 'trader' : kind, { weapon: opts.weapon });
    this.pos = pos.clone();
    this.pos.y = game.world.physics.groundAt(pos.x, pos.z, pos.y + 1);
    this.yaw = opts.yaw ?? Math.random() * Math.PI * 2;
    this.radius = 0.38;
    this.maxHp = this.hp = opts.hp || 60;
    this.alive = true; this.deadT = 0;
    this.phase = Math.random() * 10; this.speedNow = 0;
    this.attackAnim = 0; this.cool = 0; this.think = Math.random() * 0.5;
    this.target = null; this.avoid = 0; this.avoidT = 0; this.stuckT = 0; this.lastPos = this.pos.clone();
    this.pose = 'normal';
    this.yOffset = 0;
    this.model.position.copy(this.pos);
    game.scene.add(this.model);
  }

  get headPos() { return tmp2.set(this.pos.x, this.pos.y + 1.75 + this.yOffset, this.pos.z); }
  get chestPos() { return new THREE.Vector3(this.pos.x, this.pos.y + 1.25 + this.yOffset, this.pos.z); }

  // Попадание лучом: возвращает {t, head} или null
  hitTest(o, d) {
    if (!this.alive) return null;
    const by = this.pos.y + this.yOffset;
    let best = null;
    const sph = (cy, r, head) => {
      tmp.set(this.pos.x - o.x, by + cy - o.y, this.pos.z - o.z);
      const b = tmp.dot(d); const c = tmp.lengthSq() - r * r;
      const disc = b * b - c; if (disc < 0) return;
      const t = b - Math.sqrt(disc); if (t < 0) return;
      if (!best || t < best.t) best = { t, head };
    };
    sph(1.78, 0.22, true); sph(1.3, 0.33, false); sph(0.95, 0.32, false); sph(0.5, 0.26, false);
    return best;
  }

  distTo(p) { return Math.hypot(p.x - this.pos.x, p.z - this.pos.z); }

  faceTo(p, dt, rate = 8) {
    const want = Math.atan2(p.x - this.pos.x, p.z - this.pos.z);
    let d = want - this.yaw; while (d > Math.PI) d -= Math.PI * 2; while (d < -Math.PI) d += Math.PI * 2;
    this.yaw += d * Math.min(1, dt * rate);
  }

  // Движение к точке с обходом препятствий и воды
  moveTo(p, speed, dt, stopDist = 0.5, avoidWater = true) {
    const dx = p.x - this.pos.x, dz = p.z - this.pos.z; const dist = Math.hypot(dx, dz);
    if (dist < stopDist) { this.speedNow = 0; return true; }
    let ang = Math.atan2(dx, dz);
    if (this.avoidT > 0) { this.avoidT -= dt; ang += this.avoid; }
    const W = this.game.world;
    if (avoidWater) {
      const probe = (a) => W.h(this.pos.x + Math.sin(a) * 2.5, this.pos.z + Math.cos(a) * 2.5) > 0.25;
      if (!probe(ang)) { for (const off of [0.6, -0.6, 1.2, -1.2, 2, -2]) if (probe(ang + off)) { ang += off; break; } }
    }
    const step = Math.min(speed * dt, dist);
    const nx = this.pos.x + Math.sin(ang) * step, nz = this.pos.z + Math.cos(ang) * step;
    if (avoidWater && W.h(nx, nz) < 0.15 && W.h(this.pos.x, this.pos.z) >= 0.15) { this.speedNow = 0; return false; }
    this.pos.x = nx; this.pos.z = nz;
    W.physics.resolve(this.pos, this.radius, 1.8);
    this.pos.y = W.physics.groundAt(this.pos.x, this.pos.z, this.pos.y);
    this.speedNow = speed;
    // застревание
    this.stuckT += dt;
    if (this.stuckT > 0.8) {
      const moved = this.pos.distanceTo(this.lastPos);
      if (moved < speed * 0.8 * 0.25) { this.avoid = (Math.random() < 0.5 ? 1 : -1) * (0.9 + Math.random() * 0.9); this.avoidT = 1.0 + Math.random(); }
      this.lastPos.copy(this.pos); this.stuckT = 0;
    }
    let want = ang, d = want - this.yaw; while (d > Math.PI) d -= Math.PI * 2; while (d < -Math.PI) d += Math.PI * 2;
    this.yaw += d * Math.min(1, dt * 8);
    return false;
  }

  takeDamage(amount, source, dir) {
    if (!this.alive) return;
    this.hp -= amount;
    this.game.particles.blood(this.chestPos, dir, 8, this.kind === 'zombie');
    if (this.hp <= 0) this.die(source);
    else this.onHurt(source);
  }
  onHurt() {}
  die() {
    this.alive = false; this.deadT = 0;
  }

  updateModel(dt) {
    this.phase += dt * (this.speedNow * 2.4 + 0.5);
    this.attackAnim = Math.max(0, this.attackAnim - dt * 4);
    this.model.position.set(this.pos.x, this.pos.y + this.yOffset, this.pos.z);
    this.model.rotation.y = this.yaw;
    animateHumanoid(this.model, { phase: this.phase, speed: this.speedNow, pose: this.pose, attack: this.attackAnim, dead: this.alive ? 0 : this.deadT, aim: this.aiming });
  }

  remove() { this.game.scene.remove(this.model); this.removed = true; }

  update(dt) {
    if (!this.alive) {
      this.deadT += dt;
      if (this.deadT > 1.5) this.yOffset -= dt * 0.3;
      this.updateModel(dt);
      if (this.deadT > 8) this.remove();
      return;
    }
    this.cool -= dt;
    this.think -= dt;
    if (this.pending) { this.pending.t -= dt; if (this.pending.t <= 0) { const ph = this.pending; this.pending = null; ph.fn(); } }
    this.ai(dt);
    this.updateModel(dt);
  }
  ai() {}
}

// ---------------- Зомби ----------------
export class Zombie extends Actor {
  constructor(game, pos, day) {
    super(game, 'zombie', pos, { hp: 55 + day * 6 });
    this.speed = 2.6 + Math.random() * 0.9 + Math.min(1.2, day * 0.12);
    this.damage = 6 + Math.min(8, Math.floor(day * 0.8));
    this.state = 'rising'; this.riseT = 0; this.yOffset = -1.9;
    this.burning = false; this.groanT = 2 + Math.random() * 6;
    this.faction = 'zombie';
    this.pose = 'zombie';
    audio.rise();
  }
  ai(dt) {
    const g = this.game;
    if (this.state === 'rising') {
      this.riseT += dt;
      this.yOffset = -1.9 + Math.min(1, this.riseT / 2.2) * 1.9;
      if (Math.random() < 0.5) g.particles.dirt(this.pos, 2);
      if (this.riseT >= 2.2) { this.state = 'hunt'; this.yOffset = 0; }
      return;
    }
    // Солнце сжигает зомби
    if (g.sky.daylight > 0.3) {
      if (!this.burning) { this.burning = true; this.model.traverse(o => { if (o.isMesh && o.material && !Array.isArray(o.material)) { o.material = o.material.clone(); o.material.emissive = new THREE.Color(0xff4400); o.material.emissiveIntensity = 0.5; } }); audio.burn(); }
      g.particles.fire(this.pos, 2);
      this.hp -= dt * (10 + g.sky.daylight * 18);
      if (this.hp <= 0) { this.die(null); return; }
    }
    this.groanT -= dt;
    if (this.groanT <= 0) { this.groanT = 4 + Math.random() * 8; audio.groan(this.distTo(g.player.pos)); }

    if (this.think <= 0) {
      this.think = 0.4 + Math.random() * 0.3;
      this.target = g.findTarget(this, ['player', 'villager', 'bandit'], 45);
      if (!this.target && this.distTo(g.player.pos) < 90 && g.player.alive) this.target = g.player;
    }
    const t = this.target;
    if (t && t.alive !== false) {
      const tp = t.pos; const d = this.distTo(tp);
      if (d > 1.3) this.moveTo(tp, this.burning ? this.speed * 1.2 : this.speed, dt, 1.2, true);
      else {
        this.speedNow = 0; this.faceTo(tp, dt);
        if (this.cool <= 0) {
          this.cool = 1.3; this.attackAnim = 1;
          this.pending = { t: 0.25, fn: () => { if (this.alive && t.alive !== false && this.distTo(t.pos) < 1.9) g.damageActor(t, this.damage, this, null); } };
        }
      }
    } else {
      this.speedNow = 0;
    }
  }
  die(src) {
    super.die(src);
    audio.groan(this.distTo(this.game.player.pos) + 5);
    this.game.onKill(this, src);
  }
}

// ---------------- Жители ----------------
export class Villager extends Actor {
  constructor(game, village, pos) {
    super(game, 'villager', pos, { hp: 50 });
    this.village = village; this.faction = 'villager';
    this.state = 'wander'; this.goal = null; this.waitT = Math.random() * 3; this.speed = 1.6;
    this.captor = null; this.rewarded = false;
    this.name = ['Ману', 'Кеони', 'Лейла', 'Тамаш', 'Ной', 'Аро', 'Мия', 'Кай', 'Тевита', 'Луа', 'Ранги', 'Иоа'][Math.floor(Math.random() * 12)];
  }
  get interactable() { return this.alive && (this.state === 'caged' || this.state === 'abandoned'); }
  ai(dt) {
    const g = this.game;
    if (this.state === 'captive') {
      const gang = this.captor;
      const leader = gang && gang.leader();
      if (!leader) { this.state = 'abandoned'; this.pose = 'captive'; return; }
      tmp.set(leader.pos.x - Math.sin(leader.yaw) * 2.2 + (this.id % 3 - 1), 0, leader.pos.z - Math.cos(leader.yaw) * 2.2);
      this.moveTo(tmp, gang.speed * 1.15, dt, 0.8);
      return;
    }
    if (this.state === 'caged' || this.state === 'abandoned') {
      this.speedNow = 0; this.pose = this.state === 'caged' ? 'sit' : 'captive';
      if (this.path && this.path.length) { this.pose = 'captive'; if (this.moveTo(this.path[0], 1.6, dt, 0.5)) this.path.shift(); }
      else if (this.cagePos && this.distTo(this.cagePos) > 0.4) { this.pose = 'captive'; this.moveTo(this.cagePos, 1.2, dt, 0.3); }
      return;
    }
    this.pose = 'normal';
    // бегство от угроз
    if (this.think <= 0) {
      this.think = 0.5;
      this.threat = g.findTarget(this, ['zombie', 'bandit'], 16);
    }
    if (this.threat && this.threat.alive) {
      tmp.subVectors(this.pos, this.threat.pos).setY(0).normalize().multiplyScalar(10).add(this.pos);
      this.moveTo(tmp, 4.2, dt, 0.3);
      return;
    }
    if (this.state === 'returning') {
      if (this.path && this.path.length) { if (this.moveTo(this.path[0], 3.0, dt, 0.8)) this.path.shift(); return; }
      if (this.moveTo(this.village, 3.2, dt, 10)) this.state = 'wander';
      return;
    }
    // блуждание по деревне
    if (!this.goal) {
      this.waitT -= dt; this.speedNow = 0;
      if (this.waitT <= 0) { const hp = this.village.homePoints; this.goal = hp[Math.floor(Math.random() * hp.length)].clone(); }
    } else if (this.moveTo(this.goal, this.speed, dt, 0.8)) { this.goal = null; this.waitT = 3 + Math.random() * 8; }
  }
  free() {
    const b = this.game.baseMon;
    this.path = (this.state === 'caged' && b) ? [b.cageDoor.clone(), b.gateIn.clone(), b.gate.clone()] : [];
    this.state = 'returning'; this.captor = null; this.pose = 'normal';
    if (this.cageSlot !== undefined && this.game.baseMon) this.game.cageUsed[this.cageSlot] = false;
    this.cagePos = null; this.cageSlot = undefined;
  }
  die(src) { super.die(src); if (this.captor) this.captor.captives = this.captor.captives.filter(c => c !== this); this.game.onKill(this, src); }
}

// ---------------- Торговец ----------------
export class Trader extends Actor {
  constructor(game, info, village) {
    super(game, 'trader', info.pos, { hp: 9999, yaw: info.facing });
    this.shop = info.shop; this.village = village; this.faction = 'trader'; this.home = info.pos.clone(); this.homeYaw = info.facing;
  }
  get interactable() { return true; }
  takeDamage() { /* торговцы неуязвимы */ }
  ai(dt) {
    const p = this.game.player;
    if (this.distTo(this.home) > 0.5) this.moveTo(this.home, 2, dt, 0.3);
    else {
      this.speedNow = 0;
      if (this.distTo(p.pos) < 6) this.faceTo(p.pos, dt, 4);
      else { let d = this.homeYaw - this.yaw; while (d > Math.PI) d -= Math.PI * 2; while (d < -Math.PI) d += Math.PI * 2; this.yaw += d * dt * 2; }
    }
  }
}

// ---------------- Бандиты ----------------
export class Bandit extends Actor {
  constructor(game, pos, gang, guardPos = null) {
    const wid = ['machete', 'machete', 'club', 'pistol', 'pistol', 'pistol', 'shotgun', 'rifle'][Math.floor(Math.random() * 8)];
    super(game, 'bandit', pos, { hp: 85, weapon: wid });
    this.wid = wid; this.w = BANDIT_WEAPONS[wid];
    this.gang = gang; this.guardPos = guardPos; this.faction = 'bandit';
    this.speed = 3.0; this.runSpeed = 5.2;
    this.alertT = 0; this.strafe = Math.random() < 0.5 ? 1 : -1; this.strafeT = 0;
    this.burstCool = 0;
  }
  onHurt(src) {
    if (src) { this.target = src; this.alertT = 20; if (this.gang) this.gang.alert(src); else this.game.alertGuards(src); }
  }
  die(src) {
    super.die(src);
    if (this.gang) this.gang.members = this.gang.members.filter(m => m !== this);
    this.game.onKill(this, src);
  }
  ai(dt) {
    const g = this.game;
    this.aiming = false;
    if (this.think <= 0) {
      this.think = 0.45 + Math.random() * 0.2;
      const night = g.sky.daylight < 0.4;
      const p = g.player;
      // замечаем игрока
      if (p.alive && !(this.target && this.target.alive && this.alertT > 0)) {
        const d = this.distTo(p.pos);
        const range = (night ? 20 : 38) * (p.crouch ? 0.6 : 1);
        if (d < range && g.world.physics.lineOfSight(this.headPos.clone(), p.eye)) { this.target = p; this.alertT = 15; if (this.gang) this.gang.alert(p); else g.alertGuards(p); }
      }
      if (!this.target || !this.target.alive) {
        this.target = g.findTarget(this, ['zombie'], 22);
        if (this.target) this.alertT = 8;
      }
    }
    this.alertT -= dt;
    if (this.target && this.target.alive !== false && this.alertT > 0) { this.combat(dt); return; }
    this.target = null;
    // мирное поведение
    if (this.gang) {
      const slot = this.gang.slotFor(this);
      const hunting = this.gang.state === 'hunt';
      if (slot) this.moveTo(slot, hunting ? this.runSpeed : this === this.gang.leader() ? this.gang.speed : this.gang.speed * 1.25, dt, hunting ? 0.3 : 0.7);
      else this.speedNow = 0;
    } else if (this.guardPos) {
      if (this.moveTo(this.guardPos, 2, dt, 1)) { this.speedNow = 0; this.yaw += Math.sin(g.elapsed * 0.3 + this.id) * dt * 0.4; }
    }
  }
  combat(dt) {
    const g = this.game; const t = this.target;
    const tp = t.pos; const d = this.distTo(tp);
    if (this.w.melee) {
      if (d > this.w.range) this.moveTo(tp, this.runSpeed, dt, this.w.range * 0.8);
      else {
        this.speedNow = 0; this.faceTo(tp, dt);
        if (this.cool <= 0) {
          this.cool = this.w.rate; this.attackAnim = 1; audio.swing();
          this.pending = { t: 0.22, fn: () => { if (this.alive && t.alive !== false && this.distTo(t.pos) < this.w.range + 0.6) g.damageActor(t, this.w.damage, this, null); } };
        }
      }
      return;
    }
    // стрелок: держит дистанцию, стрейфится
    const ideal = Math.min(this.w.range * 0.55, 18);
    const eye = this.headPos.clone();
    const tEye = t === g.player ? g.player.eye.clone() : t.chestPos;
    const los = g.world.physics.lineOfSight(eye, tEye);
    if (d > this.w.range * 0.9 || !los) this.moveTo(tp, this.runSpeed, dt, 3);
    else if (d < ideal * 0.5) { tmp.subVectors(this.pos, tp).setY(0).normalize().multiplyScalar(5).add(this.pos); this.moveTo(tmp, this.speed, dt, 0.3); this.faceTo(tp, dt); }
    else {
      this.strafeT -= dt; if (this.strafeT <= 0) { this.strafe *= -1; this.strafeT = 1.5 + Math.random() * 2; }
      const a = Math.atan2(tp.x - this.pos.x, tp.z - this.pos.z) + Math.PI / 2 * this.strafe;
      tmp.set(this.pos.x + Math.sin(a) * 3, 0, this.pos.z + Math.cos(a) * 3);
      this.moveTo(tmp, this.speed * 0.6, dt, 0.2);
      this.faceTo(tp, dt, 12);
    }
    if (los && d < this.w.range) {
      this.aiming = true;
      if (this.cool <= 0) {
        this.cool = this.w.rate * (0.8 + Math.random() * 0.6);
        const muzzle = this.chestPos.add(new THREE.Vector3(Math.sin(this.yaw) * 0.6, 0.2, Math.cos(this.yaw) * 0.6));
        g.particles.flash(muzzle);
        audio.shot(this.w.sound, this.distTo(g.player.pos));
        let acc = this.w.acc * (1 - d / (this.w.range * 1.3));
        if (t === g.player) { if (g.player.speedNow > 5) acc *= 0.6; if (g.player.crouch) acc *= 0.8; }
        const hit = Math.random() < acc;
        const miss = new THREE.Vector3((Math.random() - 0.5) * 2, (Math.random() - 0.3), (Math.random() - 0.5) * 2);
        const end = hit ? tEye.clone().add(new THREE.Vector3(0, -0.3, 0)) : tEye.clone().add(miss);
        g.particles.tracer(muzzle, end);
        if (hit) g.damageActor(t, this.w.damage * (0.8 + Math.random() * 0.4), this, null);
        else if (t === g.player && d < 30) g.ui.flashNearMiss();
      }
    }
  }
}

// ---------------- Банда ----------------
export class Gang {
  constructor(game, base, size) {
    this.game = game; this.base = base; this.members = []; this.captives = [];
    this.speed = 2.6; this.state = 'patrol'; this.wp = null; this.timer = 0; this.huntTarget = null;
    this.id = NEXT_ID++;
    for (let i = 0; i < size; i++) {
      const p = base.gate.clone().add(new THREE.Vector3((Math.random() - 0.5) * 6, 0, (Math.random() - 0.5) * 6));
      this.members.push(new Bandit(game, p, this));
    }
    this.pickWaypoint();
  }
  leader() { return this.members.find(m => m.alive) || null; }
  alive() { return this.members.some(m => m.alive); }
  alert(target) { for (const m of this.members) if (m.alive) { if (!m.target || !m.target.alive || m.alertT <= 0) { m.target = target; } m.alertT = 15; } }

  pickWaypoint() {
    const g = this.game; const r = Math.random();
    const vill = g.world.monuments.filter(m => m.type === 'village');
    let p;
    if (r < 0.35 && vill.length) { const v = vill[Math.floor(Math.random() * vill.length)]; const a = Math.random() * 6.28; p = new THREE.Vector3(v.x + Math.cos(a) * 45, 0, v.z + Math.sin(a) * 45); }
    else if (r < 0.6 && g.player.alive) { const a = Math.random() * 6.28; p = g.player.pos.clone().add(new THREE.Vector3(Math.cos(a) * 70, 0, Math.sin(a) * 70)); }
    else { const m = g.world.monuments[Math.floor(Math.random() * g.world.monuments.length)]; p = new THREE.Vector3(m.x + 30, 0, m.z + 30); }
    for (let i = 0; i < 20 && g.world.h(p.x, p.z) < 1; i++) p.multiplyScalar(0.9);
    this.wp = p; this.timer = 70;
  }

  slotFor(m) {
    const L = this.leader(); if (!L) return null;
    if (m === L) return this.state === 'hunt' && this.huntTarget ? this.huntTarget.pos : this.wp;
    const i = this.members.indexOf(m);
    const row = Math.ceil(i / 2), side = i % 2 ? 1 : -1;
    const bx = -Math.sin(L.yaw) * row * 1.8, bz = -Math.cos(L.yaw) * row * 1.8;
    const sx = Math.cos(L.yaw) * side * 1.6, sz = -Math.sin(L.yaw) * side * 1.6;
    return tmp.set(L.pos.x + bx + sx, 0, L.pos.z + bz + sz);
  }

  update(dt) {
    const g = this.game; const L = this.leader();
    if (!L) { for (const c of this.captives) if (c.alive) { c.state = 'abandoned'; c.captor = null; } this.captives = []; return; }
    this.timer -= dt;
    if (this.state === 'patrol') {
      if (L.distTo(this.wp) < 4 || this.timer <= 0) {
        if (this.captives.length >= 1 + Math.floor(Math.random() * 2)) { this.state = 'return'; this.wp = this.base.gate.clone(); this.timer = 200; }
        else this.pickWaypoint();
      }
      // ищем жителей для захвата
      this.huntCool = (this.huntCool || 0) - dt;
      if (this.huntCool <= 0 && Math.random() < dt * 0.5 && this.captives.length < 3) {
        const v = g.actors.find(a => a instanceof Villager && a.alive && (a.state === 'wander' || a.state === 'returning' || a.state === 'abandoned') && a.distTo(L.pos) < 45);
        if (v) { this.state = 'hunt'; this.huntTarget = v; this.timer = 40; }
      }
    } else if (this.state === 'hunt') {
      const v = this.huntTarget;
      if (!v || !v.alive || v.state === 'captive' || v.state === 'caged' || this.timer <= 0) { this.state = 'patrol'; this.huntTarget = null; this.huntCool = 45; this.pickWaypoint(); }
      else {
        for (const m of this.members) if (m.alive && m.distTo(v.pos) < 1.7) {
          v.state = 'captive'; v.captor = this; v.pose = 'captive'; this.captives.push(v);
          g.ui.message(`Бандиты схватили жителя ${v.name}!`, 'warn', v.pos);
          this.state = 'patrol'; this.huntTarget = null; this.pickWaypoint();
          break;
        }
      }
    } else if (this.state === 'return') {
      if (L.distTo(this.wp) < 5) {
        if (this.wp === this.base.gate || this.wp.equals(this.base.gate)) {
          // доставляем пленников в клетку
          for (const c of this.captives) if (c.alive) {
            const slot = g.cageUsed.findIndex(u => !u);
            c.state = 'caged'; c.captor = null;
            if (slot >= 0) { g.cageUsed[slot] = true; c.cageSlot = slot; c.cagePos = this.base.cage[slot].clone(); }
            else c.cagePos = this.base.cage[4].clone();
            c.path = [this.base.gateIn.clone(), this.base.cageDoor.clone()];
          }
          this.captives = []; this.state = 'patrol'; this.pickWaypoint();
        }
      }
      if (this.timer <= 0) { this.state = 'patrol'; this.pickWaypoint(); }
    }
    // пленники за пределами базы застревают в тюрьме: ведём их внутрь при возвращении
  }
}
