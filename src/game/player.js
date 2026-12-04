// Игрок: управление от первого лица, физика, характеристики, оружие и вьюмодель
import * as THREE from 'three';
import { WEAPONS, ITEMS } from './items.js';
import { createWeaponModel, mat } from '../gfx/models.js';
import { audio } from '../core/audio.js';
import { ISLAND_RADIUS } from '../world/terrain.js';

const EYE = 1.65, EYE_CROUCH = 1.05, GRAV = 20;

export class Player {
  constructor(game, camera) {
    this.game = game; this.camera = camera;
    this.pos = new THREE.Vector3(); this.velY = 0; this.yaw = 0; this.pitch = 0;
    this.onGround = true; this.crouch = false; this.swimming = false; this.speedNow = 0;
    this.hp = 100; this.food = 85; this.water = 80; this.stamina = 100;
    this.alive = true; this.faction = 'player';
    this.inv = {};
    this.weapons = ['fists'];
    this.weapon = 'fists';
    this.mag = { pistol: 0, shotgun: 0, rifle: 0 };
    this.cool = 0; this.reloading = 0; this.swingT = 0; this.recoil = 0; this.bob = 0; this.stepT = 0;
    this.keys = {}; this.mouseDown = false;
    this.radius = 0.35;
    this.eye = new THREE.Vector3();
    this.hurtT = 0;

    // вьюмодель
    this.vm = new THREE.Group();
    camera.add(this.vm);
    this.vmBase = new THREE.Vector3(0.2, -0.2, -0.36);
    this.vm.scale.setScalar(0.6);
    this.buildViewmodel();

    // фонарик
    this.flashlight = new THREE.SpotLight(0xfff2d0, 0, 40, 0.5, 0.6, 1.5);
    this.flashlight.position.set(0.2, -0.1, 0);
    this.flashlight.target.position.set(0, 0, -5);
    camera.add(this.flashlight); camera.add(this.flashlight.target);
    this.flashOn = false;
  }

  get eyeHeight() { return this.crouch ? EYE_CROUCH : EYE; }
  get armor() { return (this.inv.armor || 0) > 0; }

  buildViewmodel() {
    while (this.vm.children.length) this.vm.remove(this.vm.children[0]);
    const skin = mat(0xd9a77d), sleeve = mat(0x4a5a6a, 'cloth');
    const arm = (x, z, rx) => {
      const g = new THREE.Group();
      const s = new THREE.Mesh(new THREE.BoxGeometry(0.09, 0.09, 0.4), sleeve); s.position.z = 0.18; g.add(s);
      const h = new THREE.Mesh(new THREE.BoxGeometry(0.085, 0.085, 0.12), skin); h.position.z = -0.06; g.add(h);
      g.position.set(x, 0, z); g.rotation.x = rx; return g;
    };
    if (this.weapon === 'fists') {
      const r = arm(0.06, -0.3, 0.25); r.position.y = -0.08; r.rotation.y = 0.25; r.scale.setScalar(0.8); this.vm.add(r);
      const l = arm(-0.58, -0.3, 0.25); l.position.y = -0.08; l.rotation.y = -0.25; l.scale.setScalar(0.8); this.vm.add(l); this.leftFist = l;
    } else {
      const w = createWeaponModel(this.weapon, true);
      this.vm.add(w);
      const r = arm(0, 0.12, 0.2); r.position.y = -0.06; this.vm.add(r);
      const def = WEAPONS[this.weapon];
      if (!def.melee) { const l = arm(-0.08, -0.25, 0.4); l.position.y = -0.05; l.rotation.y = 0.5; this.vm.add(l); }
      this.muzzleZ = { pistol: -0.33, shotgun: -0.8, rifle: -0.85 }[this.weapon] || -0.5;
    }
    this.vm.traverse(o => { if (o.isMesh) { o.castShadow = false; o.renderOrder = 10; } });
  }

  setWeapon(id) {
    if (!this.weapons.includes(id) || this.weapon === id) return;
    this.weapon = id; this.reloading = 0; this.cool = 0.3; this.swingT = 0;
    this.buildViewmodel();
    audio.click();
    this.game.ui.updateHotbar();
  }
  cycleWeapon(dir) {
    const list = this.sortedWeapons(); const i = list.indexOf(this.weapon);
    this.setWeapon(list[(i + dir + list.length) % list.length]);
  }
  sortedWeapons() { return [...this.weapons].sort((a, b) => WEAPONS[a].slot - WEAPONS[b].slot); }

  give(id, n = 1, silent = false) {
    if (ITEMS[id] && ITEMS[id].weapon) {
      if (!this.weapons.includes(id)) { this.weapons.push(id); if (!silent) this.game.ui.message(`Новое оружие: ${ITEMS[id].name}`, 'good'); this.game.ui.updateHotbar(); }
      else { this.inv.scrap = (this.inv.scrap || 0) + Math.floor(ITEMS[id].price * 0.3); if (!silent) this.game.ui.message(`Дубликат ${ITEMS[id].name} разобран на компоненты`, 'info'); }
      return;
    }
    this.inv[id] = (this.inv[id] || 0) + n;
    this.game.ui.updateHotbar();
  }
  take(id, n = 1) { if ((this.inv[id] || 0) < n) return false; this.inv[id] -= n; if (this.inv[id] <= 0) delete this.inv[id]; this.game.ui.updateHotbar(); return true; }
  count(id) { return this.inv[id] || 0; }

  useItem(id) {
    const it = ITEMS[id]; if (!it || !it.use || !this.take(id)) return false;
    if (it.use.hp) { this.hp = Math.min(100, this.hp + it.use.hp); audio.pickup(); }
    if (it.use.food) { this.food = Math.min(100, this.food + it.use.food); audio.eat(); }
    if (it.use.water) { this.water = Math.min(100, this.water + it.use.water); audio.eat(); }
    this.game.ui.message(`Использовано: ${it.name}`, 'info');
    return true;
  }
  quickHeal() { if (this.hp >= 100) return; if (!(this.hp < 50 && this.useItem('medkit')) && !this.useItem('bandage') && !this.useItem('medkit')) this.game.ui.message('Нет бинтов и аптечек', 'warn'); }
  quickEat() { for (const id of ['fish', 'canned', 'coconut', 'berries']) if (this.count(id)) return this.useItem(id); this.game.ui.message('Нет еды', 'warn'); }
  quickDrink() { for (const id of ['water', 'coconut', 'berries']) if (this.count(id)) return this.useItem(id); this.game.ui.message('Нет воды', 'warn'); }

  damage(amount, dir) {
    if (!this.alive) return;
    if (this.armor) amount *= 0.65;
    this.hp -= amount; this.hurtT = 0.4;
    audio.hurt();
    this.game.ui.hurt(amount, dir);
    if (this.hp <= 0) { this.hp = 0; this.alive = false; this.game.onPlayerDeath(); }
  }

  reload() {
    const def = WEAPONS[this.weapon]; if (def.melee || this.reloading > 0) return;
    if (this.mag[this.weapon] >= def.mag) return;
    if (!this.count(def.ammo)) { this.game.ui.message('Нет патронов', 'warn'); audio.click(); return; }
    this.reloading = def.reload; audio.reload();
  }

  update(dt) {
    const g = this.game, W = g.world, P = W.physics;
    if (!this.alive) return;
    // --- характеристики ---
    this.food = Math.max(0, this.food - dt * 100 / 1300);
    this.water = Math.max(0, this.water - dt * 100 / 950);
    if (this.food <= 0 || this.water <= 0) { this.hp -= dt * 0.8; if (this.hp <= 0) { this.hp = 0; this.alive = false; g.onPlayerDeath(); return; } }
    else if (this.food > 50 && this.water > 50 && this.hp < 100) this.hp = Math.min(100, this.hp + dt * 0.35);
    this.hurtT = Math.max(0, this.hurtT - dt);

    // --- движение ---
    const k = this.keys;
    let fx = 0, fz = 0;
    if (k.KeyW) fz += 1; if (k.KeyS) fz -= 1; if (k.KeyA) fx -= 1; if (k.KeyD) fx += 1;
    this.crouch = !!(k.ControlLeft || k.KeyC) && !this.swimming;
    const moving = fx || fz;
    let sprint = k.ShiftLeft && moving && fz > 0 && this.stamina > 1 && !this.crouch;
    let speed = this.swimming ? 2.6 : this.crouch ? 2.2 : sprint ? 7.2 : 4.4;
    if (sprint) this.stamina = Math.max(0, this.stamina - dt * 16); else this.stamina = Math.min(100, this.stamina + dt * (this.swimming ? 4 : 14));
    if (this.swimming) this.stamina = Math.max(0, this.stamina - dt * 3);
    if (this.food < 10 || this.water < 10) speed *= 0.8;
    const len = Math.hypot(fx, fz) || 1;
    const sin = Math.sin(this.yaw), cos = Math.cos(this.yaw);
    // forward = (-sin, -cos), right = (cos, -sin)
    const vx = (fx * cos - fz * sin) / len * speed, vz = (-fx * sin - fz * cos) / len * speed;
    this.pos.x += (moving ? vx : 0) * dt; this.pos.z += (moving ? vz : 0) * dt;
    this.speedNow = moving ? speed : 0;
    P.resolve(this.pos, this.radius, this.eyeHeight + 0.15);
    // граница мира
    const dc = Math.hypot(this.pos.x, this.pos.z), lim = ISLAND_RADIUS + 90;
    if (dc > lim) { this.pos.x *= lim / dc; this.pos.z *= lim / dc; if (Math.random() < dt) g.ui.message('Слишком далеко в открытом море — течение не пускает', 'warn'); }

    // вертикаль
    const ground = P.groundAt(this.pos.x, this.pos.z, this.pos.y);
    const waterY = -1.25;
    this.swimming = ground < waterY - 0.1;
    if (this.swimming) {
      this.velY = 0; this.pos.y += (waterY - this.pos.y) * Math.min(1, dt * 4);
      this.onGround = false;
      if (this.stamina <= 0) { this.hp -= dt * 4; if (this.hp <= 0) { this.alive = false; g.onPlayerDeath(); } }
    } else {
      this.velY -= GRAV * dt;
      this.pos.y += this.velY * dt;
      if (this.pos.y <= ground) {
        if (!this.onGround && this.velY < -13) this.damage((-this.velY - 13) * 6);
        this.pos.y = ground; this.velY = 0; this.onGround = true;
      } else if (this.pos.y - ground > 0.05) this.onGround = false;
      if (k.Space && this.onGround && this.stamina > 5) { this.velY = 6.2; this.onGround = false; this.stamina -= 5; }
    }
    // шаги
    if (moving && (this.onGround || this.swimming)) {
      this.bob += dt * speed * 1.6;
      this.stepT -= dt * speed;
      if (this.stepT <= 0) { this.stepT = 2.2; audio.step(this.swimming || ground < 0.1); }
    }

    // камера
    const eyeY = this.pos.y + this.eyeHeight + (this.onGround && moving ? Math.sin(this.bob * 2) * 0.04 : 0);
    this.eye.set(this.pos.x, eyeY, this.pos.z);
    this.camera.position.copy(this.eye);
    this.camera.rotation.set(this.pitch + this.recoil * 0.05, this.yaw, 0, 'YXZ');

    // --- оружие ---
    this.cool -= dt; this.recoil = Math.max(0, this.recoil - dt * 6); this.swingT = Math.max(0, this.swingT - dt * 3.5);
    const def = WEAPONS[this.weapon];
    if (this.meleeT > 0) { this.meleeT -= dt; if (this.meleeT <= 0) g.playerMelee(this.meleeDef); }
    if (this.autoReloadT > 0) { this.autoReloadT -= dt; if (this.autoReloadT <= 0) this.reload(); }
    if (this.reloading > 0) {
      this.reloading -= dt;
      if (this.reloading <= 0) {
        const need = def.mag - this.mag[this.weapon]; const have = this.count(def.ammo); const n = Math.min(need, have);
        this.take(def.ammo, n); this.mag[this.weapon] += n; audio.click(); g.ui.updateHotbar();
      }
    } else if (this.mouseDown && this.cool <= 0 && g.ui.locked) {
      if (def.melee) { this.cool = def.rate; this.swingT = 1; audio.swing(); this.meleeT = 0.12; this.meleeDef = def; }
      else if (this.mag[this.weapon] > 0) {
        this.cool = def.rate; this.mag[this.weapon]--; this.recoil = 1;
        g.playerShoot(def, this.weapon);
        if (this.weapon !== 'pistol') this.mouseDown = false; // полуавтомат
        g.ui.updateHotbar();
        if (this.mag[this.weapon] === 0 && this.count(def.ammo)) this.autoReloadT = 0.3;
      } else { this.mouseDown = false; this.reload(); }
    }

    // анимация вьюмодели
    const vb = this.vmBase;
    const bobX = Math.cos(this.bob) * 0.012 * (moving ? 1 : 0), bobY = Math.abs(Math.sin(this.bob)) * 0.015 * (moving ? 1 : 0);
    const sprintT = sprint ? 1 : 0;
    this.vm.position.set(vb.x + bobX, vb.y - bobY - (this.reloading > 0 ? 0.15 : 0) - sprintT * 0.05, vb.z + this.recoil * 0.06);
    if (def.melee) {
      const s = Math.sin(this.swingT * Math.PI);
      this.vm.rotation.set(-0.3 + s * -1.0 + sprintT * 0.3, s * 0.6, s * 0.5);
      if (this.weapon === 'fists') this.vm.position.z -= s * 0.2;
    } else {
      this.vm.rotation.set(this.recoil * 0.25 + sprintT * -0.4 + (this.reloading > 0 ? 0.6 : 0), sprintT * 0.6, 0);
    }
    this.flashlight.intensity = this.flashOn ? 22 : 0;
  }

  muzzleWorld() {
    const v = new THREE.Vector3(this.vmBase.x, this.vmBase.y + 0.03, this.vmBase.z + (this.muzzleZ || -0.5) * 0.6);
    return this.camera.localToWorld(v);
  }
}
