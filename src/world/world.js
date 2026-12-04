// Сборка мира: рельеф, планирование монументов, растительность, интерактивные объекты
import * as THREE from 'three';
import { mergeGeometries } from 'three/examples/jsm/utils/BufferGeometryUtils.js';
import { RNG } from '../core/noise.js';
import { Terrain, ISLAND_RADIUS } from './terrain.js';
import { Physics } from './physics.js';
import { buildMonument, buildLooseCrate } from './monuments.js';
import { Tex } from '../gfx/textures.js';
import { mat } from '../gfx/models.js';
import { rollLoot } from '../game/items.js';

const VILLAGE_NAMES = ['Деревня Рыбаков', 'Пальмовый Посёлок', 'Тихая Гавань'];

export class World {
  constructor(scene, seed) {
    this.scene = scene;
    this.seed = seed;
    this.rng = new RNG(seed);
    this.terrain = new Terrain(seed);
    this.physics = new Physics(this.terrain);
    this.interactables = [];
    this.fires = [];
    this.beams = [];
    this.blinkers = [];
    this.monuments = [];
    this.bushes = [];

    this.planMonuments();
    for (const m of this.monuments) this.terrain.flatten(m.x, m.z, m.r, m.target, m.blend || 14);
    this.terrainMesh = this.terrain.buildMesh();
    scene.add(this.terrainMesh);
    this.water = this.terrain.buildWater();
    scene.add(this.water);
    for (const m of this.monuments) { m.baseY = this.terrain.getHeight(m.x, m.z); buildMonument(this, m); }
    this.scatterVegetation();
    this.scatterLoose();
    this.mapCanvas = this.terrain.buildMapCanvas(512);
  }

  h(x, z) { return this.terrain.getHeight(x, z); }

  flatness(x, z, r) {
    const h0 = this.h(x, z); let m = 0;
    for (let a = 0; a < 8; a++) for (const rr of [r * 0.5, r]) {
      m = Math.max(m, Math.abs(this.h(x + Math.cos(a * 0.785) * rr, z + Math.sin(a * 0.785) * rr) - h0));
    }
    return m;
  }

  planMonuments() {
    const rng = this.rng; const R = ISLAND_RADIUS;
    const mons = this.monuments;
    const far = (x, z, r, gap) => mons.every(m => Math.hypot(m.x - x, m.z - z) > m.r + r + gap);
    const place = (type, r, cond, opts = {}) => {
      let best = null, bestScore = -Infinity;
      for (let t = 0; t < (opts.tries || 2500); t++) {
        const a = rng.float(0, Math.PI * 2), d = Math.sqrt(rng.next()) * R;
        const x = Math.cos(a) * d, z = Math.sin(a) * d, h = this.h(x, z);
        const relax = t > 1800 ? 2 : 1;
        if (!cond(x, z, h, d, relax)) continue;
        if (!far(x, z, r, (opts.gap ?? 50) / relax)) continue;
        if (opts.flat && this.flatness(x, z, r) > opts.flat * relax) continue;
        const score = opts.score ? opts.score(x, z, h) : 0;
        if (!opts.score) { best = { x, z, h }; break; }
        if (score > bestScore) { bestScore = score; best = { x, z, h }; }
      }
      if (!best) { console.warn('Не удалось разместить', type); return null; }
      const m = { type, r, x: best.x, z: best.z, rot: opts.rot ? opts.rot(best.x, best.z) : rng.float(0, Math.PI * 2), target: Math.max(opts.minH ?? 1.8, best.h), name: type };
      if (opts.target !== undefined) m.target = opts.target;
      Object.assign(m, opts.extra || {});
      mons.push(m); return m;
    };
    const inland = (x, z) => Math.atan2(-x, -z);
    // Корабль у кромки воды; локальная +Z смотрит вглубь острова
    place('wreck', 18, (x, z, h, d) => h > 0.4 && h < 1.6 && d > R * 0.55, { target: 0.45, rot: inland, gap: 0 });
    const wreck = mons[0];
    place('village', 26, (x, z, h, d, rl) => h > 3 && h < 16 * rl && d < R * 0.75 && Math.hypot(x - wreck.x, z - wreck.z) > 140 / rl && Math.hypot(x - wreck.x, z - wreck.z) < 330 * rl, { flat: 5, extra: { villageName: VILLAGE_NAMES[0] } });
    place('village', 26, (x, z, h, d, rl) => h > 3 && h < 18 * rl && d < R * 0.8, { flat: 5, gap: 220, extra: { villageName: VILLAGE_NAMES[1] } });
    // База бандитов — как можно дальше от деревень и корабля
    const villages = mons.filter(m => m.type === 'village');
    place('bandit_base', 30, (x, z, h, d) => h > 3 && h < 26 && d < R * 0.8, {
      flat: 7, tries: 1500, gap: 60,
      score: (x, z) => Math.min(...[wreck, ...villages].map(m => Math.hypot(m.x - x, m.z - z))),
    });
    place('lighthouse', 14, (x, z, h, d) => h > 1.5 && h < 9 && d > R * 0.5, { flat: 6, gap: 80, rot: inland });
    place('radio', 18, (x, z, h) => h > 8, { flat: 7, gap: 80, score: (x, z, h) => h - Math.random() * 10, tries: 400 });
    place('military', 20, (x, z, h) => h > 3 && h < 25, { flat: 6, gap: 70 });
    place('ruins', 20, (x, z, h) => h > 2.5 && h < 25, { flat: 6, gap: 70 });
    place('plane', 18, (x, z, h) => h > 2.5 && h < 25, { flat: 6, gap: 70 });
    for (const m of mons) if (m.type === 'radio') m.target = this.h(m.x, m.z);
  }

  nearMonument(x, z, pad = 0) {
    for (const m of this.monuments) if (Math.hypot(m.x - x, m.z - z) < m.r + pad) return m;
    return null;
  }

  scatterVegetation() {
    const rng = this.rng, R = ISLAND_RADIUS, T = this.terrain, P = this.physics;
    const dummy = new THREE.Object3D();

    // --- Пальмы ---
    const trunkGeos = [];
    let cx = 0, cy = 0;
    for (let i = 0; i < 6; i++) {
      const g = new THREE.CylinderGeometry(0.18 - i * 0.012, 0.24 - i * 0.012, 1.25, 7);
      g.translate(cx, cy + 0.62, 0); trunkGeos.push(g);
      cy += 1.2; cx += 0.08 + i * 0.05;
    }
    const top = new THREE.Vector3(cx, cy, 0);
    for (let i = 0; i < 4; i++) { const s = new THREE.SphereGeometry(0.16, 6, 5); s.translate(cx + Math.cos(i * 1.6) * 0.22, cy - 0.15, Math.sin(i * 1.6) * 0.22); trunkGeos.push(s); }
    const palmTrunk = mergeGeometries(trunkGeos.map(g => g.toNonIndexed()));
    const leafGeos = [];
    for (let i = 0; i < 8; i++) {
      const g = new THREE.PlaneGeometry(1.2, 3.6, 1, 6);
      g.translate(0, 1.8, 0);
      const p = g.attributes.position;
      for (let k = 0; k < p.count; k++) { const y = p.getY(k); p.setZ(k, -y * y * 0.12); }
      g.rotateX(-Math.PI / 2 + 0.35);
      g.rotateY(i / 8 * Math.PI * 2 + (i % 2) * 0.2);
      g.translate(top.x, top.y, top.z);
      leafGeos.push(g);
    }
    const palmLeaves = mergeGeometries(leafGeos); palmLeaves.computeVertexNormals();
    const palmT = new THREE.InstancedMesh(palmTrunk, mat(0xffffff, 'bark'), 420);
    const palmL = new THREE.InstancedMesh(palmLeaves, new THREE.MeshLambertMaterial({ map: Tex.palmLeaf(), alphaTest: 0.5, side: THREE.DoubleSide }), 420);

    // --- Лиственные деревья ---
    const tg = [new THREE.CylinderGeometry(0.22, 0.35, 4, 7).translate(0, 2, 0).toNonIndexed()];
    const trunkTree = mergeGeometries(tg);
    const canopyGeos = [];
    for (const [x, y, z, r] of [[0, 4.6, 0, 2.0], [1.1, 4.0, 0.4, 1.4], [-0.9, 4.2, -0.6, 1.5], [0.2, 5.6, -0.3, 1.3]]) {
      const g = new THREE.IcosahedronGeometry(r, 1);
      const p = g.attributes.position;
      for (let k = 0; k < p.count; k++) p.setXYZ(k, p.getX(k) * (0.9 + Math.sin(k * 3.1) * 0.12), p.getY(k) * 0.8, p.getZ(k) * (0.9 + Math.cos(k * 2.3) * 0.12));
      g.translate(x, y, z); canopyGeos.push(g);
    }
    const canopy = mergeGeometries(canopyGeos); canopy.computeVertexNormals();
    const treeT = new THREE.InstancedMesh(trunkTree, mat(0xffffff, 'bark'), 900);
    const treeC = new THREE.InstancedMesh(canopy, new THREE.MeshLambertMaterial({ map: Tex.leaves(), flatShading: true }), 900);

    // --- Хвойные ---
    const pineGeos = [];
    for (let i = 0; i < 3; i++) pineGeos.push(new THREE.ConeGeometry(2.2 - i * 0.55, 2.6, 8).translate(0, 2.4 + i * 1.6, 0));
    const pineC = new THREE.InstancedMesh(mergeGeometries(pineGeos), new THREE.MeshLambertMaterial({ color: 0x5f8a4a, map: Tex.leaves(), flatShading: true }), 300);
    const pineT = new THREE.InstancedMesh(new THREE.CylinderGeometry(0.15, 0.25, 2.5, 6).translate(0, 1.25, 0), mat(0xffffff, 'bark'), 300);

    // --- Камни ---
    const rockGeo = new THREE.DodecahedronGeometry(1, 1);
    { const p = rockGeo.attributes.position; for (let k = 0; k < p.count; k++) { const n = 0.75 + ((Math.sin(p.getX(k) * 5.1 + p.getZ(k) * 3.7) + 1) * 0.15); p.setXYZ(k, p.getX(k) * n, p.getY(k) * n * 0.7, p.getZ(k) * n); } rockGeo.computeVertexNormals(); }
    const rocks = new THREE.InstancedMesh(rockGeo, new THREE.MeshLambertMaterial({ map: Tex.rock(), flatShading: true }), 320);

    // --- Кусты ---
    const bushGeo = new THREE.IcosahedronGeometry(0.8, 1); bushGeo.scale(1, 0.7, 1); bushGeo.translate(0, 0.45, 0);
    const bushes = new THREE.InstancedMesh(bushGeo, new THREE.MeshLambertMaterial({ map: Tex.leaves(), color: 0x88aa66, flatShading: true }), 700);
    const berryGeos = [];
    for (let i = 0; i < 9; i++) berryGeos.push(new THREE.SphereGeometry(0.07, 5, 4).translate(Math.cos(i * 2.4) * 0.6, 0.55 + Math.sin(i * 1.7) * 0.25, Math.sin(i * 2.4) * 0.6));
    const berries = new THREE.InstancedMesh(mergeGeometries(berryGeos), new THREE.MeshLambertMaterial({ color: 0xd0182a, emissive: 0x300000 }), 140);

    // --- Трава ---
    const grassGeo = new THREE.BufferGeometry();
    { const v = [], c = [];
      for (let i = 0; i < 5; i++) { const a = i * 1.26, r = 0.12, h = 0.35 + (i % 3) * 0.12; const x = Math.cos(a) * r, z = Math.sin(a) * r;
        v.push(x - 0.04, 0, z, x + 0.04, 0, z, x * 2.5, h, z * 2.5); c.push(0.25, 0.4, 0.12, 0.25, 0.4, 0.12, 0.55, 0.75, 0.3, ); }
      grassGeo.setAttribute('position', new THREE.Float32BufferAttribute(v, 3)); grassGeo.setAttribute('color', new THREE.Float32BufferAttribute(c, 3)); grassGeo.computeVertexNormals(); }
    const grass = new THREE.InstancedMesh(grassGeo, new THREE.MeshLambertMaterial({ vertexColors: true, side: THREE.DoubleSide }), 16000);

    const counts = { palm: 0, tree: 0, pine: 0, rock: 0, bush: 0, berry: 0, grass: 0 };
    const spawnClear = (x, z, pad) => !this.nearMonument(x, z, pad);
    const forest = (x, z) => T.noise.noise(x * 0.008 + 9, z * 0.008) * 0.5 + 0.5;

    for (let t = 0; t < 40000; t++) {
      const a = rng.float(0, Math.PI * 2), d = Math.sqrt(rng.next()) * R;
      const x = Math.cos(a) * d, z = Math.sin(a) * d, h = T.getHeight(x, z);
      if (h < 0.4) continue;
      const slope = T.slope(x, z);
      const r = rng.next();
      if (h < 5.5 && h > 0.9 && counts.palm < 420 && r < 0.07 && spawnClear(x, z, 5)) {
        const s = rng.float(0.8, 1.25);
        dummy.position.set(x, h - 0.1, z); dummy.rotation.set(0, rng.float(0, 6.28), 0); dummy.scale.setScalar(s); dummy.updateMatrix();
        palmT.setMatrixAt(counts.palm, dummy.matrix); palmL.setMatrixAt(counts.palm, dummy.matrix); counts.palm++;
        P.addCircle(x, z, 0.3 * s, h - 1, h + 8);
        if (rng.chance(0.25)) this.addPickup('coconut', x + rng.float(-1.5, 1.5), z + rng.float(-1.5, 1.5));
      } else if (h > 3 && h < 26 && slope < 0.35 && counts.tree < 900 && r < 0.05 + forest(x, z) * 0.25 && spawnClear(x, z, 5)) {
        const s = rng.float(0.75, 1.35);
        dummy.position.set(x, h - 0.2, z); dummy.rotation.set(0, rng.float(0, 6.28), 0); dummy.scale.set(s, s * rng.float(0.85, 1.2), s); dummy.updateMatrix();
        treeT.setMatrixAt(counts.tree, dummy.matrix); treeC.setMatrixAt(counts.tree, dummy.matrix); counts.tree++;
        P.addCircle(x, z, 0.35 * s, h - 1, h + 9);
      } else if (h > 18 && counts.pine < 300 && r < 0.25 && spawnClear(x, z, 4)) {
        const s = rng.float(0.8, 1.4);
        dummy.position.set(x, h - 0.2, z); dummy.rotation.set(0, rng.float(0, 6.28), 0); dummy.scale.setScalar(s); dummy.updateMatrix();
        pineT.setMatrixAt(counts.pine, dummy.matrix); pineC.setMatrixAt(counts.pine, dummy.matrix); counts.pine++;
        P.addCircle(x, z, 0.3 * s, h - 1, h + 8);
      } else if (counts.rock < 320 && r < 0.02 + slope * 0.1 && spawnClear(x, z, 3)) {
        const s = rng.float(0.4, 2.2);
        dummy.position.set(x, h - s * 0.2, z); dummy.rotation.set(rng.float(0, 0.4), rng.float(0, 6.28), rng.float(0, 0.4)); dummy.scale.set(s * rng.float(0.8, 1.4), s, s * rng.float(0.8, 1.4)); dummy.updateMatrix();
        rocks.setMatrixAt(counts.rock, dummy.matrix); counts.rock++;
        if (s > 0.7) P.addCircle(x, z, s * 0.8, h - 1, h + s * 0.5);
      } else if (h > 2.5 && counts.bush < 700 && r < 0.06 && spawnClear(x, z, 2)) {
        const s = rng.float(0.6, 1.3);
        dummy.position.set(x, h - 0.1, z); dummy.rotation.set(0, rng.float(0, 6.28), 0); dummy.scale.setScalar(s); dummy.updateMatrix();
        bushes.setMatrixAt(counts.bush, dummy.matrix); counts.bush++;
        if (counts.berry < 140 && rng.chance(0.25)) {
          berries.setMatrixAt(counts.berry, dummy.matrix);
          this.bushes.push({ type: 'bush', index: counts.berry, matrix: dummy.matrix.clone(), pos: new THREE.Vector3(x, h + 0.5, z), has: true, timer: 0, mesh: berries });
          counts.berry++;
        }
      }
      if (h > 2.6 && slope < 0.3 && counts.grass < 16000 && spawnClear(x, z, 0)) {
        for (let k = 0; k < 2 && counts.grass < 16000; k++) {
          const gx = x + rng.float(-3, 3), gz = z + rng.float(-3, 3), gh = T.getHeight(gx, gz);
          if (gh < 2.6) continue;
          dummy.position.set(gx, gh - 0.02, gz); dummy.rotation.set(0, rng.float(0, 6.28), 0); dummy.scale.setScalar(rng.float(0.7, 1.5)); dummy.updateMatrix();
          grass.setMatrixAt(counts.grass++, dummy.matrix);
        }
      }
    }
    const fin = (m, n, shadow = true) => { m.count = n; m.castShadow = shadow; m.receiveShadow = true; m.instanceMatrix.needsUpdate = true; m.computeBoundingSphere(); this.scene.add(m); };
    fin(palmT, counts.palm); fin(palmL, counts.palm); fin(treeT, counts.tree); fin(treeC, counts.tree);
    fin(pineT, counts.pine); fin(pineC, counts.pine); fin(rocks, counts.rock); fin(bushes, counts.bush); fin(berries, counts.berry);
    fin(grass, counts.grass, false); grass.receiveShadow = false;
    this.interactables.push(...this.bushes);
    this.vegCounts = counts;
  }

  addPickup(item, x, z, count = 1) {
    const h = this.h(x, z);
    if (h < 0.2) return;
    let mesh;
    if (item === 'coconut') { mesh = new THREE.Mesh(new THREE.SphereGeometry(0.16, 7, 5), mat(0x5a3a1a, 'bark')); mesh.position.set(x, h + 0.13, z); }
    else return;
    mesh.castShadow = true; this.scene.add(mesh);
    this.interactables.push({ type: 'pickup', item, count, pos: mesh.position.clone(), mesh, name: item === 'coconut' ? 'Кокос' : item });
  }

  // Бочки/ящики, разбросанные по острову
  scatterLoose() {
    const rng = this.rng; let n = 0;
    for (let t = 0; t < 4000 && n < 36; t++) {
      const a = rng.float(0, Math.PI * 2), d = Math.sqrt(rng.next()) * ISLAND_RADIUS * 0.95;
      const x = Math.cos(a) * d, z = Math.sin(a) * d, h = this.h(x, z);
      if (h < 1 || this.terrain.slope(x, z) > 0.25 || this.nearMonument(x, z, 8)) continue;
      buildLooseCrate(this, x, z, rng.chance(0.6) ? 'barrel' : 'wood'); n++;
    }
  }

  update(dt, hour, elapsed, daylight) {
    for (const it of this.interactables) {
      if (it.type === 'container' && it.respawn && it.empty) {
        it.timer -= dt;
        if (it.timer <= 0) { it.items = rollLoot(it.kind); it.empty = false; }
      } else if (it.type === 'bush' && !it.has) {
        it.timer -= dt;
        if (it.timer <= 0) { it.has = true; it.mesh.setMatrixAt(it.index, it.matrix); it.mesh.instanceMatrix.needsUpdate = true; }
      }
    }
    const night = 1 - daylight;
    for (const b of this.beams) { b.group.rotation.y += dt * 0.6; b.group.visible = night > 0.3; b.glass.emissiveIntensity = 0.3 + night * 1.5; }
    for (const l of this.blinkers) l.visible = Math.sin(elapsed * 3) > 0;
    // лёгкое движение воды
    this.water.material.map.offset.set(elapsed * 0.004, elapsed * 0.002);
  }
}
