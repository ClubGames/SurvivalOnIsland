// Монументы острова: каждый собирается из примитивов, со своими коллайдерами и ящиками лута
import * as THREE from 'three';
import { mergeGeometries } from 'three/examples/jsm/utils/BufferGeometryUtils.js';
import { mat, createCrate } from '../gfx/models.js';
import { rollLoot } from '../game/items.js';

// Геометрия бокса с UV, масштабированными по реальному размеру (текстура не растягивается)
const uvBoxCache = new Map();
function uvBox(w, h, d, scale = 2) {
  const k = `${w},${h},${d},${scale}`;
  if (uvBoxCache.has(k)) return uvBoxCache.get(k);
  const g = new THREE.BoxGeometry(w, h, d);
  const uv = g.attributes.uv;
  const dims = [[d, h], [d, h], [w, d], [w, d], [w, h], [w, h]];
  for (let f = 0; f < 6; f++) for (let v = 0; v < 4; v++) {
    const i = f * 4 + v; uv.setXY(i, uv.getX(i) * dims[f][0] / scale, uv.getY(i) * dims[f][1] / scale);
  }
  uvBoxCache.set(k, g);
  return g;
}

const M = {
  planks: () => mat(0xffffff, 'planks'),
  rust: () => mat(0xffffff, 'rust'),
  hull: () => mat(0x9a4a3a, 'rust'),
  concrete: () => mat(0xffffff, 'concrete'),
  brick: () => mat(0xffffff, 'brick'),
  thatch: () => mat(0xffffff, 'thatch'),
  canvas: () => mat(0xffffff, 'canvas', { side: THREE.DoubleSide }),
  metal: () => mat(0xffffff, 'metal'),
  logs: () => mat(0xffffff, 'logwall'),
  sandbag: () => mat(0xffffff, 'sandbag'),
  dark: () => mat(0x1a1a1a),
  white: () => mat(0xeeeeee, 'concrete'),
  red: () => mat(0xb02020, 'concrete'),
  stone: () => mat(0x8a8a85, 'rock'),
};

class Builder {
  constructor(world, mon) {
    this.world = world; this.mon = mon; this.ph = world.physics;
    this.g = new THREE.Group();
    this.g.position.set(mon.x, mon.baseY, mon.z);
    this.g.rotation.y = mon.rot;
    this.c = Math.cos(mon.rot); this.s = Math.sin(mon.rot);
    world.scene.add(this.g);
  }
  toWorld(lx, lz) { return [this.mon.x + this.c * lx + this.s * lz, this.mon.z - this.s * lx + this.c * lz]; }
  wpos(lx, ly, lz) { const [x, z] = this.toWorld(lx, lz); return new THREE.Vector3(x, this.mon.baseY + ly, z); }
  // ly — низ объекта
  box(w, h, d, lx, ly, lz, material, o = {}) {
    const m = new THREE.Mesh(uvBox(w, h, d, o.uv || 2), material);
    m.position.set(lx, ly + h / 2, lz);
    m.rotation.set(o.rx || 0, o.ry || 0, o.rz || 0);
    m.castShadow = o.shadow !== false; m.receiveShadow = true;
    (o.parent || this.g).add(m);
    if (o.collide !== false && (!o.rx && !o.rz || o.forceCollide)) {
      const [wx, wz] = this.toWorld(lx, lz);
      const c = this.ph.addBox(wx, wz, w / 2, d / 2, this.mon.rot + (o.ry || 0), this.mon.baseY + ly, this.mon.baseY + ly + h);
      if (o.noStand) c.noStand = true;
    }
    return m;
  }
  cyl(rt, rb, h, lx, ly, lz, material, o = {}) {
    const m = new THREE.Mesh(new THREE.CylinderGeometry(rt, rb, h, o.seg || 12, 1, o.open || false), material);
    m.position.set(lx, ly + h / 2, lz); m.rotation.set(o.rx || 0, o.ry || 0, o.rz || 0);
    m.castShadow = o.shadow !== false; m.receiveShadow = true;
    (o.parent || this.g).add(m);
    if (o.collide !== false && !o.rx && !o.rz) {
      const [wx, wz] = this.toWorld(lx, lz);
      this.ph.addCircle(wx, wz, Math.max(rt, rb), this.mon.baseY + ly, this.mon.baseY + ly + h);
    }
    return m;
  }
  // Стена вдоль оси X (длина L) с проёмом посередине шириной gap
  wallX(L, h, t, lx, ly, lz, material, gap = 0, gapH = 2.3) {
    if (!gap) return this.box(L, h, t, lx, ly, lz, material);
    const side = (L - gap) / 2;
    this.box(side, h, t, lx - gap / 2 - side / 2, ly, lz, material);
    this.box(side, h, t, lx + gap / 2 + side / 2, ly, lz, material);
    if (h > gapH) this.box(gap, h - gapH, t, lx, ly + gapH, lz, material);
  }
  wallZ(L, h, t, lx, ly, lz, material, gap = 0, gapH = 2.3) {
    if (!gap) return this.box(t, h, L, lx, ly, lz, material);
    const side = (L - gap) / 2;
    this.box(t, h, side, lx, ly, lz - gap / 2 - side / 2, material);
    this.box(t, h, side, lx, ly, lz + gap / 2 + side / 2, material);
    if (h > gapH) this.box(t, h - gapH, gap, lx, ly + gapH, lz, material);
  }
  // Ящик с лутом
  crate(kind, lx, lz, ly = 0, ry = 0, opts = {}) {
    const mesh = createCrate(kind);
    mesh.position.set(lx, ly, lz); mesh.rotation.y = ry;
    this.g.add(mesh);
    const [wx, wz] = this.toWorld(lx, lz);
    const size = kind === 'barrel' ? [0.35, 0.35] : kind === 'military' ? [0.6, 0.3] : [0.5, 0.35];
    const h = kind === 'barrel' ? 0.95 : kind === 'military' ? 0.6 : 0.7;
    if (kind === 'barrel') this.ph.addCircle(wx, wz, 0.38, this.mon.baseY + ly, this.mon.baseY + ly + h);
    else this.ph.addBox(wx, wz, size[0], size[1], this.mon.rot + ry, this.mon.baseY + ly, this.mon.baseY + ly + h);
    const names = { wood: 'Деревянный ящик', military: 'Военный ящик', barrel: 'Ржавая бочка', wreck: 'Ящик с корабля' };
    const lootKind = opts.loot || kind;
    const cont = {
      type: 'container', kind: lootKind, name: names[opts.loot || kind] || 'Ящик', mesh,
      pos: new THREE.Vector3(wx, this.mon.baseY + ly + h * 0.6, wz),
      items: rollLoot(lootKind, this.world.rng.next), respawn: opts.noRespawn ? 0 : (kind === 'military' ? 600 : 420), timer: 0, monument: this.mon,
    };
    this.world.interactables.push(cont);
    return cont;
  }
  fire(lx, lz, ly = 0) {
    const stones = M.stone();
    for (let i = 0; i < 8; i++) { const a = i / 8 * Math.PI * 2; this.box(0.3, 0.22, 0.3, lx + Math.cos(a) * 0.65, ly, lz + Math.sin(a) * 0.65, stones, { collide: false, ry: a }); }
    const logM = mat(0x5a3a20, 'bark');
    for (let i = 0; i < 3; i++) this.cyl(0.08, 0.08, 1.0, lx, ly - 0.38, lz, logM, { rz: Math.PI / 2, ry: i * 1.05, collide: false });
    const p = this.wpos(lx, ly, lz);
    this.world.fires.push(p);
    this.ph.addCircle(p.x, p.z, 0.7, p.y - 1, p.y + 0.4).noStand = true;
    return p;
  }
  tent(lx, lz, ry = 0, color = 0xffffff) {
    const geo = new THREE.CylinderGeometry(1.6, 1.6, 3.5, 3, 1, false);
    geo.rotateY(Math.PI / 2); geo.rotateZ(Math.PI / 2);
    const m = new THREE.Mesh(geo, mat(color, 'canvas'));
    m.rotation.set(0, ry, 0);
    m.position.set(lx, 0.8, lz); m.castShadow = true; m.receiveShadow = true;
    this.g.add(m);
    const [wx, wz] = this.toWorld(lx, lz);
    this.ph.addBox(wx, wz, 1.75, 1.3, this.mon.rot + ry, this.mon.baseY, this.mon.baseY + 2.2);
  }
  // Сторожевая вышка
  tower(lx, lz, h = 4.5) {
    const wood = M.planks();
    for (const [dx, dz] of [[-1.2, -1.2], [1.2, -1.2], [-1.2, 1.2], [1.2, 1.2]]) this.box(0.2, h + 2, 0.2, lx + dx, 0, lz + dz, wood);
    this.box(2.8, 0.2, 2.8, lx, h, lz, wood, { collide: false });
    this.box(2.8, 0.9, 0.1, lx, h + 0.2, lz - 1.35, wood, { collide: false });
    this.box(2.8, 0.9, 0.1, lx, h + 0.2, lz + 1.35, wood, { collide: false });
    this.box(0.1, 0.9, 2.8, lx - 1.35, h + 0.2, lz, wood, { collide: false });
    this.box(3.2, 0.15, 3.2, lx, h + 2, lz, M.thatch(), { collide: false });
  }
  label(name) { this.mon.name = name; }
}

// ---------- Конкретные монументы ----------
const BUILD = {
  wreck(b) {
    b.label('Обломки корабля');
    const hull = M.hull(), deck = M.planks(), rust = M.rust();
    // корма
    b.box(14, 0.3, 8, -8, 0, 0, deck);
    b.box(14, 4.5, 0.4, -8, 0, -4, hull); b.box(14, 4.5, 0.4, -8, 0, 4, hull);
    b.wallZ(8, 4.5, 0.4, -15, 0, 0, hull, 1.8, 2.4);
    b.box(6, 3, 6, -11, 4.5, 0, rust, { collide: false });
    b.box(6.4, 0.25, 6.4, -11, 7.5, 0, hull, { collide: false });
    b.cyl(0.25, 0.25, 3, -11, 7.7, 0, M.metal(), { collide: false });
    // рваные края кормы
    for (let i = 0; i < 4; i++) b.box(0.4, 1 + i * 0.7, 0.8 + (i % 2), -0.8, 0, -3.5 + i * 2.3, hull, { rz: 0.2 * (i % 2 ? 1 : -1) });
    // нос (развёрнут и наклонён)
    const bow = new THREE.Group(); bow.position.set(9, 0, 1); bow.rotation.set(0, 0.35, 0.06); b.g.add(bow);
    const bc = Math.cos(b.mon.rot + 0.35), bs = Math.sin(b.mon.rot + 0.35);
    const bowBox = (w, h, d, x, y, z, m, rx = 0, ry = 0) => {
      const mm = new THREE.Mesh(uvBox(w, h, d), m); mm.position.set(x, y + h / 2, z); mm.rotation.set(rx, ry, 0); mm.castShadow = mm.receiveShadow = true; bow.add(mm);
      const [ox, oz] = b.toWorld(9, 1);
      const wx = ox + bc * x + bs * z, wz = oz - bs * x + bc * z;
      b.ph.addBox(wx, wz, w / 2, d / 2, b.mon.rot + 0.35 + ry, b.mon.baseY + y, b.mon.baseY + y + h);
    };
    bowBox(9, 0.3, 8, 0, 0, 0, deck);
    bowBox(9, 5, 0.4, 0, 0, -4, hull); bowBox(9, 5, 0.4, 0, 0, 4, hull);
    bowBox(5.5, 5, 0.4, 6.2, 0, -2.1, hull, 0, 0.75); bowBox(5.5, 5, 0.4, 6.2, 0, 2.1, hull, 0, -0.75);
    // упавшая мачта
    b.cyl(0.25, 0.3, 16, 2, 0.3, 9, deck, { rz: Math.PI / 2 - 0.06, ry: 0.3, collide: false }).position.set(2, 0.7, 9);
    for (let i = -6; i <= 6; i += 3) { const [wx, wz] = b.toWorld(2 + Math.cos(0.3) * i, 9 - Math.sin(0.3) * i); b.ph.addCircle(wx, wz, 0.35, b.mon.baseY, b.mon.baseY + 1.2); }
    // спасательная шлюпка
    b.box(3.5, 0.6, 1.4, -6, 0, 9, mat(0xd8752a, 'planks'), { ry: 0.5 });
    // лут
    b.crate('wood', -10, -2, 0.3, 0.2, { loot: 'wreck', noRespawn: true });
    b.crate('wood', -5, 2.5, 0.3, 0.4);
    b.crate('barrel', -13, 2.5, 0.3);
    b.crate('barrel', 6, -8);
    b.crate('wood', 10, 1, 0.3, -0.3);
    b.mon.spawn = b.wpos(-4, 0.5, 9 + 6);
  },

  lighthouse(b) {
    b.label('Маяк');
    for (let i = 0; i < 6; i++) {
      const r0 = 3.2 - i * 0.15, r1 = 3.2 - (i + 1) * 0.15;
      b.cyl(r1, r0, 3.5, 0, i * 3.5, 0, i % 2 ? M.white() : M.red(), { seg: 16, collide: i === 0 });
    }
    b.ph.addCircle(b.mon.x, b.mon.z, 3.2, b.mon.baseY, b.mon.baseY + 26);
    b.cyl(3.2, 3.2, 0.3, 0, 21, 0, M.dark(), { collide: false });
    const glass = new THREE.MeshLambertMaterial({ color: 0xfff2b0, emissive: 0xffd060, emissiveIntensity: 0.6 });
    b.cyl(1.8, 1.8, 2.4, 0, 21.3, 0, glass, { collide: false });
    b.cyl(0, 2.4, 1.8, 0, 23.7, 0, M.red(), { collide: false });
    b.box(1.2, 2.2, 0.3, 0, 0, 3.15, M.dark(), { collide: false });
    // вращающийся луч
    const beamMat = new THREE.MeshBasicMaterial({ color: 0xfff0a0, transparent: true, opacity: 0.12, blending: THREE.AdditiveBlending, depthWrite: false, side: THREE.DoubleSide, fog: false });
    const beam = new THREE.Group(); beam.position.set(0, 22.5, 0); b.g.add(beam);
    for (const s of [1, -1]) {
      const cone = new THREE.Mesh(new THREE.ConeGeometry(6, 70, 16, 1, true), beamMat);
      cone.rotation.z = s * Math.PI / 2; cone.position.x = s * 35; beam.add(cone);
    }
    b.world.beams.push({ group: beam, glass });
    // домик смотрителя
    const hx = 9;
    b.wallX(8, 3, 0.3, hx, 0, -3, M.brick()); b.wallX(8, 3, 0.3, hx, 0, 3, M.brick(), 1.4);
    b.wallZ(6, 3, 0.3, hx - 4, 0, 0, M.brick()); b.wallZ(6, 3, 0.3, hx + 4, 0, 0, M.brick());
    b.box(8.6, 0.25, 6.6, hx, 3, 0, M.planks(), { collide: false });
    b.box(8.4, 0.1, 6.4, hx, 0, 0, M.planks(), { collide: false });
    b.crate('wood', hx - 2.5, -1.8, 0, 0.1);
    b.crate('wood', hx + 2.5, -1.8, 0, -0.2);
    b.crate('barrel', hx + 5, 3);
    b.crate('barrel', -4, -4);
  },

  radio(b) {
    b.label('Радиовышка');
    const metal = mat(0x9a3020, 'metal');
    const H = 5, levels = 6;
    for (let k = 0; k < levels; k++) {
      const w = 2.6 - k * 0.35, w2 = 2.6 - (k + 1) * 0.35;
      for (const [sx, sz] of [[-1, -1], [1, -1], [-1, 1], [1, 1]]) {
        b.box(0.15, H, 0.15, sx * (w + w2) / 2, k * H, sz * (w + w2) / 2, metal, { collide: k === 0 });
      }
      for (const s of [-1, 1]) {
        b.box(w2 * 2, 0.12, 0.12, 0, (k + 1) * H, s * w2, metal, { collide: false });
        b.box(0.12, 0.12, w2 * 2, s * w2, (k + 1) * H, 0, metal, { collide: false });
        b.box(Math.hypot(w * 2, H), 0.08, 0.08, 0, k * H + H / 2, s * w, metal, { collide: false, rz: Math.atan2(H, w * 2) * (k % 2 ? 1 : -1) });
      }
    }
    const red = new THREE.MeshBasicMaterial({ color: 0xff2020 });
    const lamp = new THREE.Mesh(new THREE.SphereGeometry(0.3, 8, 6), red); lamp.position.set(0, levels * H + 0.3, 0); b.g.add(lamp);
    b.world.blinkers.push(lamp);
    b.cyl(1.2, 1.2, 0.15, 0.9, 18, 0.9, M.metal(), { rx: 1.1, collide: false });
    // бункер
    const bx = 10;
    b.wallX(10, 3.5, 0.5, bx, 0, -3.5, M.concrete()); b.wallX(10, 3.5, 0.5, bx, 0, 3.5, M.concrete(), 1.6);
    b.wallZ(7, 3.5, 0.5, bx - 5, 0, 0, M.concrete()); b.wallZ(7, 3.5, 0.5, bx + 5, 0, 0, M.concrete());
    b.box(10.8, 0.4, 7.8, bx, 3.5, 0, M.concrete(), { collide: true });
    b.box(1.5, 1.0, 0.6, bx + 2.5, 0, -2.6, M.metal()); // приборы
    b.box(2.2, 0.9, 0.6, bx - 2.5, 0, -2.6, M.metal());
    b.crate('military', bx - 2.5, 1.5, 0, 0.2);
    b.crate('wood', bx + 3, 1.5, 0, -0.3);
    // бетонные блоки
    for (let i = 0; i < 6; i++) b.box(2, 0.9, 0.7, -8 + i * 3.5 * (i % 2 ? 1 : 0.6), 0, -9 + (i % 3) * 1.5, M.concrete(), { ry: i * 0.7 });
    b.crate('barrel', -5, 6); b.crate('barrel', -4.2, 6.6); b.crate('wood', 4, -7, 0, 0.6);
  },

  ruins(b) {
    b.label('Заброшенная деревня');
    const houses = [[-10, -8, 0], [9, -9, 0.3], [-9, 10, -0.2], [10, 9, 0.1]];
    houses.forEach(([hx, hz], idx) => {
      const br = M.brick();
      const h1 = 2.8, h2 = 1.2 + (idx % 2) * 1.4;
      b.wallX(7, h1, 0.35, hx, 0, hz - 2.5, br);
      b.wallX(7, h2, 0.35, hx, 0, hz + 2.5, br, 1.6);
      b.wallZ(5, idx % 2 ? h2 : h1, 0.35, hx - 3.5, 0, hz, br);
      if (idx !== 2) b.wallZ(5, 1.0 + idx * 0.4, 0.35, hx + 3.5, 0, hz, br, idx === 1 ? 1.4 : 0);
      if (idx === 0) b.box(7.4, 0.2, 3, hx, h1, hz - 1.3, M.planks(), { rx: 0.15, collide: false });
      // мусор
      for (let i = 0; i < 4; i++) b.box(0.6 + Math.random(), 0.3 + Math.random() * 0.4, 0.5 + Math.random(), hx + (Math.random() - 0.5) * 8, 0, hz + 3.5 + Math.random() * 2, M.brick(), { ry: Math.random() * 3, collide: false });
      b.crate(idx === 3 ? 'military' : 'wood', hx - 1.5, hz - 1, 0, 0.3 * idx);
    });
    b.crate('barrel', 0, 0); b.crate('barrel', 1, 0.7); b.crate('wood', -2, 2, 0, 1);
    // колодец
    b.cyl(1.0, 1.1, 0.9, 2, 0, -2, M.stone(), { seg: 10 });
  },

  military(b) {
    b.label('Военный блокпост');
    const sb = M.sandbag();
    const S = 17;
    for (const [lx, lz, horiz] of [[0, -S, 1], [0, S, 1], [-S, 0, 0], [S, 0, 0]]) {
      if (horiz) b.wallX(S * 2, 1.3, 1.0, lx, 0, lz, sb, lz > 0 ? 4 : 0, 5);
      else b.wallZ(S * 2, 1.3, 1.0, lx, 0, lz, sb, lx > 0 ? 4 : 0, 5);
    }
    // контейнеры (открыты с одного торца)
    const container = (cx, cz, color, ry) => {
      const grp = new THREE.Group(); grp.position.set(cx, 0, cz); grp.rotation.y = ry; b.g.add(grp);
      const m = mat(color, 'rust');
      const c = Math.cos(b.mon.rot + ry), s = Math.sin(b.mon.rot + ry);
      const [ox, oz] = b.toWorld(cx, cz);
      const piece = (w, h, d, x, y, z, col = true) => {
        const mm = new THREE.Mesh(uvBox(w, h, d), m); mm.position.set(x, y + h / 2, z); mm.castShadow = mm.receiveShadow = true; grp.add(mm);
        if (col) b.ph.addBox(ox + c * x + s * z, oz - s * x + c * z, w / 2, d / 2, b.mon.rot + ry, b.mon.baseY + y, b.mon.baseY + y + h);
      };
      piece(6, 2.6, 0.12, 0, 0, -1.2); piece(6, 2.6, 0.12, 0, 0, 1.2); piece(0.12, 2.6, 2.4, -3, 0, 0);
      piece(6, 0.12, 2.5, 0, 2.6, 0); piece(6, 0.1, 2.4, 0, 0, 0, false);
    };
    container(-9, -9, 0x4a6a4a, 0); container(9, -10, 0x3a5a8a, Math.PI);
    container(-10, 8, 0x8a4a2a, Math.PI / 2);
    b.tower(10, 10, 4.5);
    b.tent(0, -4, 0, 0x6a7a4a);
    b.crate('military', -10.5, -9, 0.1, 0); b.crate('military', 10.5, -10, 0.1, 0);
    b.crate('wood', -10, 7, 0.1, 0.4); b.crate('wood', 4, 3, 0, 0.8); b.crate('barrel', -3, 6); b.crate('barrel', -2.3, 6.5);
    // флагшток
    b.cyl(0.06, 0.06, 7, 3, 0, -2, M.metal(), { collide: true });
    b.box(1.6, 0.9, 0.02, 3.8, 6, -2, mat(0x3a5a2a, 'cloth', { side: THREE.DoubleSide }), { collide: false });
  },

  plane(b) {
    b.label('Разбившийся самолёт');
    const al = mat(0xb8bcc0, 'metal');
    const f1 = b.cyl(1.8, 1.8, 9, -5, 1.7, 0, al, { rz: Math.PI / 2, seg: 14, collide: false });
    f1.position.set(-5, 1.7, 0);
    b.cyl(1.8, 0.6, 4, -11.5, 1.7, 0, al, { rz: Math.PI / 2, seg: 14, collide: false }).position.set(-11.5, 2.0, 0);
    const [ax, az] = b.toWorld(-7, 0); b.ph.addBox(ax, az, 6.5, 1.8, b.mon.rot, b.mon.baseY, b.mon.baseY + 3.5);
    const f2 = b.cyl(1.8, 1.8, 7, 6, 1.5, 1.5, al, { rz: Math.PI / 2 - 0.1, ry: 0.4, seg: 14, collide: false });
    f2.position.set(6, 1.6, 1.5);
    const [bx, bz] = b.toWorld(6, 1.5); b.ph.addBox(bx, bz, 3.5, 1.8, b.mon.rot + 0.4, b.mon.baseY, b.mon.baseY + 3.4);
    b.cyl(1.8, 0.3, 2.5, 10.5, 1.4, 3.2, al, { rz: -Math.PI / 2, ry: 0.4, collide: false }).position.set(10.3, 1.8, 3.3);
    b.box(3, 0.25, 16, -5, 0.6, 0, al, { rx: 0.05, collide: false });
    const [wx, wz] = b.toWorld(-5, 0); b.ph.addBox(wx, wz, 1.5, 8, b.mon.rot, b.mon.baseY, b.mon.baseY + 1.0);
    b.box(0.2, 3, 2.2, -12.8, 2.6, 0, al, { collide: false });
    b.box(5, 0.2, 2.5, 3, 0, -9, al, { ry: 0.7, rz: 0.2, collide: false });
    // груз высыпался
    b.crate('military', 1, -3.3, 0, 0.5); b.crate('wood', -1, 4, 0, 0.2); b.crate('wood', 3, 5, 0, 1.0);
    b.crate('barrel', -14, 4); b.crate('wood', 13, -3, 0, -0.3);
    for (let i = 0; i < 8; i++) b.box(0.5 + Math.random(), 0.1, 0.5 + Math.random(), (Math.random() - 0.5) * 24, 0, (Math.random() - 0.5) * 16, al, { ry: Math.random() * 3, collide: false });
  },

  bandit_base(b) {
    b.label('База разбойников');
    const logs = M.logs(); const S = 22, H = 4.5;
    const spikes = (L, lx, lz, alongX) => {
      const geos = [];
      for (let i = -L / 2 + 0.3; i < L / 2; i += 0.6) {
        const g = new THREE.ConeGeometry(0.3, 0.8, 5); g.translate(alongX ? i : 0, H + 0.4, alongX ? 0 : i); geos.push(g);
      }
      const m = new THREE.Mesh(mergeGeometries(geos), mat(0x6a4a2a, 'bark')); m.position.set(lx, 0, lz); m.castShadow = true; b.g.add(m);
    };
    // стены с воротами со стороны +Z
    b.box(S * 2, H, 0.7, 0, 0, -S, logs, { uv: 4 }); spikes(S * 2, 0, -S, true);
    b.box(0.7, H, S * 2, -S, 0, 0, logs, { uv: 4 }); spikes(S * 2, -S, 0, false);
    b.box(0.7, H, S * 2, S, 0, 0, logs, { uv: 4 }); spikes(S * 2, S, 0, false);
    const side = S - 3.5;
    b.box(side, H, 0.7, -S + side / 2, 0, S, logs, { uv: 4 }); spikes(side, -S + side / 2, S, true);
    b.box(side, H, 0.7, S - side / 2, 0, S, logs, { uv: 4 }); spikes(side, S - side / 2, S, true);
    b.box(7.6, 0.6, 0.8, 0, H, S, logs, { collide: false });
    // вышки
    b.tower(-S + 3, -S + 3, 4.5); b.tower(S - 3, S - 3.5, 4.5); b.tower(-S + 3, S - 3.5, 4.5);
    // палатки
    b.tent(-12, -12, 0.3, 0x7a5a3a); b.tent(-4, -14, 0, 0x5a3a2a); b.tent(12, -6, Math.PI / 2, 0x6a4a3a); b.tent(12, 4, Math.PI / 2, 0x7a5a3a);
    b.fire(0, 0);
    // клетка для пленников
    const cx = -11, cz = 6, bars = mat(0x3a3a3a, 'metal');
    const cage = (L, lx, lz, alongX, gap = 0) => {
      for (let i = -L / 2; i <= L / 2 + 0.01; i += 0.4) { if (gap && Math.abs(i) < gap / 2) continue; b.box(0.06, 2.4, 0.06, lx + (alongX ? i : 0), 0, lz + (alongX ? 0 : i), bars, { collide: false, shadow: false }); }
      b.box(alongX ? L : 0.08, 0.08, alongX ? 0.08 : L, lx, 1.2, lz, bars, { collide: false });
    };
    const cw = 6;
    for (const [lx, lz, ax, gap] of [[cx, cz - cw / 2, true, 0], [cx, cz + cw / 2, true, 1.4], [cx - cw / 2, cz, false, 0], [cx + cw / 2, cz, false, 0]]) {
      cage(cw, lx, lz, ax, gap);
      if (gap) { const sideL = (cw - gap) / 2; for (const s of [-1, 1]) { const [wx, wz] = b.toWorld(lx + s * (gap / 2 + sideL / 2), lz); b.ph.addBox(wx, wz, sideL / 2, 0.1, b.mon.rot, b.mon.baseY, b.mon.baseY + 2.4).noStand = true; } }
      else { const [wx, wz] = b.toWorld(lx, lz); b.ph.addBox(wx, wz, ax ? cw / 2 : 0.1, ax ? 0.1 : cw / 2, b.mon.rot, b.mon.baseY, b.mon.baseY + 2.4).noStand = true; }
    }
    b.box(cw + 0.2, 0.1, cw + 0.2, cx, 2.4, cz, bars, { collide: false });
    b.mon.cage = [b.wpos(cx - 1.5, 0, cz - 1.5), b.wpos(cx + 1.5, 0, cz - 1.5), b.wpos(cx - 1.5, 0, cz + 1), b.wpos(cx + 1.5, 0, cz + 1), b.wpos(cx, 0, cz)];
    // флаг банды
    b.cyl(0.08, 0.08, 8, 5, 0, -5, M.planks());
    b.box(2.2, 1.3, 0.02, 6.1, 6.5, -5, mat(0x111111, 'cloth', { side: THREE.DoubleSide }), { collide: false });
    b.box(0.5, 0.5, 0.03, 6.1, 6.9, -5, mat(0xaa1111), { collide: false });
    // лут
    b.crate('military', 14, -16, 0, 0); b.crate('military', -16, -16, 0, 0.3); b.crate('military', 16, 16, 0, 0);
    b.crate('wood', 5, -16, 0, 0.1); b.crate('wood', -6, 12, 0, 0.6); b.crate('barrel', 17, -2); b.crate('barrel', 17, -1.2);
    b.mon.guards = [b.wpos(-3, 0, 17), b.wpos(3, 0, 17), b.wpos(-8, 0, -8), b.wpos(8, 0, 0), b.wpos(0, 0, -10), b.wpos(-14, 0, 2)];
    b.mon.gate = b.wpos(0, 0, S + 6);
    b.mon.gateIn = b.wpos(0, 0, S - 4);
    b.mon.cageDoor = b.wpos(cx, 0, cz + cw / 2 + 1.6);
  },

  village(b) {
    b.label(b.mon.villageName || 'Деревня');
    const hut = (hx, hz, ry) => {
      const grp = new THREE.Group(); grp.position.set(hx, 0, hz); grp.rotation.y = ry; b.g.add(grp);
      const c = Math.cos(b.mon.rot + ry), s = Math.sin(b.mon.rot + ry); const [ox, oz] = b.toWorld(hx, hz);
      const piece = (w, h, d, x, y, z, m, col = true) => {
        const mm = new THREE.Mesh(uvBox(w, h, d), m); mm.position.set(x, y + h / 2, z); mm.castShadow = mm.receiveShadow = true; grp.add(mm);
        if (col) b.ph.addBox(ox + c * x + s * z, oz - s * x + c * z, w / 2, d / 2, b.mon.rot + ry, b.mon.baseY + y, b.mon.baseY + y + h);
      };
      const pl = M.planks();
      piece(5, 2.6, 0.2, 0, 0, -2.5, pl); piece(0.2, 2.6, 5, -2.5, 0, 0, pl); piece(0.2, 2.6, 5, 2.5, 0, 0, pl);
      piece(1.8, 2.6, 0.2, -1.6, 0, 2.5, pl); piece(1.8, 2.6, 0.2, 1.6, 0, 2.5, pl);
      piece(5, 0.1, 5, 0, 0.0, 0, pl, false);
      const roof = new THREE.Mesh(new THREE.ConeGeometry(4.3, 2.4, 4), M.thatch());
      roof.position.set(0, 3.8, 0); roof.rotation.y = Math.PI / 4; roof.castShadow = true; grp.add(roof);
      piece(0.6, 0.5, 1.6, -1.6, 0, -1.3, pl); // кровать
    };
    hut(-12, -10, 0.3); hut(12, -11, -0.3); hut(-14, 8, Math.PI / 2 + 0.2); hut(14, 9, -Math.PI / 2); hut(0, -18, 0);
    b.fire(0, 0);
    // прилавки торговцев
    const stall = (sx, sz, ry, color) => {
      const grp = new THREE.Group(); grp.position.set(sx, 0, sz); grp.rotation.y = ry; b.g.add(grp);
      const pl = M.planks();
      for (const [px, pz] of [[-1.4, -0.6], [1.4, -0.6], [-1.4, 0.9], [1.4, 0.9]]) { const p = new THREE.Mesh(uvBox(0.12, 2.4, 0.12), pl); p.position.set(px, 1.2, pz); grp.add(p); }
      const t = new THREE.Mesh(uvBox(3, 0.9, 0.7), pl); t.position.set(0, 0.45, 0.9); t.castShadow = true; grp.add(t);
      const roof = new THREE.Mesh(uvBox(3.4, 0.05, 2.2), mat(color, 'canvas')); roof.position.set(0, 2.45, 0.15); roof.rotation.x = -0.15; roof.castShadow = true; grp.add(roof);
      const c = Math.cos(b.mon.rot + ry), s = Math.sin(b.mon.rot + ry); const [ox, oz] = b.toWorld(sx, sz);
      b.ph.addBox(ox + s * 0.9, oz + c * 0.9, 1.5, 0.35, b.mon.rot + ry, b.mon.baseY, b.mon.baseY + 0.9);
      // торговец стоит за прилавком
      return { pos: b.wpos(sx - Math.sin(ry) * 0.2, 0, sz - Math.cos(ry) * 0.2), facing: b.mon.rot + ry };
    };
    b.mon.traders = [
      { ...stall(-6, 6, 0.5, 0xa03030), shop: 'weapons' },
      { ...stall(0, 9, 0, 0x3060a0), shop: 'medic' },
      { ...stall(6, 6, -0.5, 0x30a050), shop: 'food' },
    ];
    // колодец и забор
    b.cyl(1.0, 1.1, 0.9, -5, 0, -4, M.stone(), { seg: 10 });
    b.box(2.4, 0.1, 0.1, -5, 2, -4, M.planks(), { collide: false });
    for (let i = 0; i < 30; i++) {
      const a = (i / 30) * Math.PI * 2; if (Math.abs(Math.cos(a)) > 0.96) continue; // два прохода
      b.box(5.0, 1.0, 0.12, Math.cos(a) * 24, 0, Math.sin(a) * 24, M.planks(), { ry: -a + Math.PI / 2 });
      b.box(0.15, 1.3, 0.15, Math.cos(a + 0.105) * 24, 0, Math.sin(a + 0.105) * 24, M.planks(), { collide: false });
    }
    b.crate('barrel', 9, -3); b.crate('wood', -9, 0, 0, 0.5);
    b.mon.homePoints = [];
    for (let i = 0; i < 8; i++) b.mon.homePoints.push(b.wpos((Math.random() - 0.5) * 26, 0, (Math.random() - 0.5) * 26));
  },
};

export function buildMonument(world, mon) {
  const b = new Builder(world, mon);
  BUILD[mon.type](b);
  return b;
}

// Одиночный ящик/бочка в дикой местности
export function buildLooseCrate(world, x, z, kind) {
  const mon = { type: 'loose', x, z, rot: Math.random() * 6.28, baseY: world.terrain.getHeight(x, z) - 0.05 };
  const b = new Builder(world, mon);
  b.crate(kind, 0, 0, 0, 0);
}
