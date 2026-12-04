// Процедурные низкополигональные модели: люди, зомби, оружие, ящики
import * as THREE from 'three';
import { Tex } from './textures.js';

const matCache = new Map();
export function mat(color, texName = null, opts = {}) {
  const key = color + '|' + texName + '|' + JSON.stringify(opts);
  if (matCache.has(key)) return matCache.get(key);
  const m = new THREE.MeshLambertMaterial({ color, map: texName ? Tex[texName]() : null, ...opts });
  matCache.set(key, m);
  return m;
}

const boxGeoCache = new Map();
export function boxGeo(w, h, d) {
  const k = `${w},${h},${d}`;
  if (!boxGeoCache.has(k)) boxGeoCache.set(k, new THREE.BoxGeometry(w, h, d));
  return boxGeoCache.get(k);
}

function part(geo, material, x = 0, y = 0, z = 0, parent = null) {
  const m = new THREE.Mesh(geo, material);
  m.position.set(x, y, z);
  m.castShadow = true;
  if (parent) parent.add(m);
  return m;
}

// ---------- Персонажи ----------
const PALETTES = {
  villager: () => ({ skin: 0xc58c5c, shirt: [0xd8c79a, 0x7fa0b8, 0xa6c48a, 0xd9a07a][Math.floor(Math.random() * 4)], pants: 0x6a5a40, face: 'villager' }),
  trader: () => ({ skin: 0xb07a4e, shirt: 0x5a7d9a, pants: 0x4b3d2a, face: 'trader' }),
  bandit: () => ({ skin: 0xd2a07a, shirt: [0x2b2b2b, 0x3a3226, 0x403030][Math.floor(Math.random() * 3)], pants: 0x29303a, face: 'bandit' }),
  zombie: () => ({ skin: 0x6f8f5a, shirt: [0x5a5248, 0x4a5a6a, 0x6a4a3a, 0x787060][Math.floor(Math.random() * 4)], pants: 0x3a3a44, face: 'zombie' }),
};

export function createHumanoid(kind, opts = {}) {
  const pal = PALETTES[kind]();
  const root = new THREE.Group();
  const body = new THREE.Group(); // для анимации падения
  root.add(body);
  const skinM = mat(pal.skin);
  const shirtM = mat(pal.shirt, 'cloth');
  const pantsM = mat(pal.pants, 'cloth');
  const faceM = new THREE.MeshLambertMaterial({ map: Tex.face(pal.face) });

  const hips = new THREE.Group(); hips.position.y = 0.95; body.add(hips);
  const torso = part(boxGeo(0.5, 0.66, 0.28), shirtM, 0, 0.33, 0, hips);
  if (kind === 'zombie') torso.rotation.z = 0.05;
  const headPivot = new THREE.Group(); headPivot.position.y = 0.7; hips.add(headPivot);
  const head = part(boxGeo(0.32, 0.34, 0.32), [skinM, skinM, skinM, skinM, faceM, skinM], 0, 0.17, 0, headPivot);

  const mkArm = (side) => {
    const p = new THREE.Group(); p.position.set(side * 0.33, 0.62, 0); hips.add(p);
    part(boxGeo(0.15, 0.36, 0.15), shirtM, 0, -0.16, 0, p);
    part(boxGeo(0.13, 0.32, 0.13), skinM, 0, -0.48, 0, p);
    return p;
  };
  const mkLeg = (side) => {
    const p = new THREE.Group(); p.position.set(side * 0.13, 0.95, 0); body.add(p);
    part(boxGeo(0.19, 0.88, 0.2), pantsM, 0, -0.44, 0, p);
    part(boxGeo(0.2, 0.1, 0.3), mat(0x2a1f17), 0, -0.88, 0.04, p);
    return p;
  };
  const armL = mkArm(1), armR = mkArm(-1), legL = mkLeg(1), legR = mkLeg(-1);

  // Аксессуары
  if (kind === 'villager') {
    if (Math.random() < 0.7) {
      const hatM = mat(0xd8c070, 'thatch');
      part(new THREE.CylinderGeometry(0.34, 0.36, 0.03, 10), hatM, 0, 0.35, 0, headPivot);
      part(new THREE.ConeGeometry(0.2, 0.18, 10), hatM, 0, 0.44, 0, headPivot);
    } else part(boxGeo(0.34, 0.08, 0.34), mat(0x2a1a10), 0, 0.36, 0, headPivot);
  } else if (kind === 'trader') {
    const hatM = mat(0x6b4a2a, 'cloth');
    part(new THREE.CylinderGeometry(0.32, 0.32, 0.03, 12), hatM, 0, 0.35, 0, headPivot);
    part(new THREE.CylinderGeometry(0.19, 0.2, 0.18, 12), hatM, 0, 0.44, 0, headPivot);
    part(boxGeo(0.42, 0.5, 0.22), mat(0x5a4022, 'canvas'), 0, 0.35, -0.25, hips); // рюкзак
    part(boxGeo(0.52, 0.06, 0.3), mat(0x8a6a3a), 0, 0.05, 0, hips); // пояс
  } else if (kind === 'bandit') {
    part(boxGeo(0.35, 0.1, 0.35), mat(0x8e1a1a, 'cloth'), 0, 0.33, 0, headPivot); // бандана
    part(boxGeo(0.12, 0.08, 0.2), mat(0x8e1a1a, 'cloth'), 0, 0.3, -0.22, headPivot);
    part(boxGeo(0.54, 0.08, 0.32), mat(0x3a2a1a), 0, 0.05, 0, hips);
    const strap = part(boxGeo(0.08, 0.75, 0.31), mat(0x4a3a2a), 0, 0.33, 0, hips); strap.rotation.z = 0.7;
  } else if (kind === 'zombie') {
    // рваная одежда
    part(boxGeo(0.2, 0.15, 0.02), skinM, 0.1, 0.2, 0.145, hips);
    part(boxGeo(0.12, 0.2, 0.02), mat(0x5a1a1a), -0.12, 0.45, 0.145, hips);
  }

  // Оружие в руке
  let weaponMesh = null;
  if (opts.weapon) {
    weaponMesh = createWeaponModel(opts.weapon, false);
    weaponMesh.position.set(0, -0.62, 0.05);
    weaponMesh.rotation.x = Math.PI / 2;
    armR.add(weaponMesh);
  }

  root.traverse(o => { if (o.isMesh) o.castShadow = true; });
  root.userData = { body, hips, headPivot, head, armL, armR, legL, legR, torso, weaponMesh };
  return root;
}

// Процедурная анимация гуманоида
export function animateHumanoid(model, st) {
  const u = model.userData;
  const { phase = 0, speed = 0, pose = 'normal', attack = 0, dead = 0, aim = false } = st;
  const sw = Math.sin(phase) * Math.min(1, speed / 3) * 0.8;
  u.legL.rotation.x = sw; u.legR.rotation.x = -sw;
  u.hips.position.y = 0.95 + Math.abs(Math.cos(phase)) * Math.min(1, speed / 3) * 0.05;
  if (pose === 'zombie') {
    u.armL.rotation.set(-1.45 + Math.sin(phase * 0.5) * 0.15, 0, 0.1);
    u.armR.rotation.set(-1.35 - Math.sin(phase * 0.5) * 0.15 - attack * 0.8, 0, -0.1);
    u.headPivot.rotation.z = Math.sin(phase * 0.3) * 0.2;
    u.hips.rotation.x = 0.15;
  } else if (pose === 'captive') {
    u.armL.rotation.set(0.5, 0, -0.35); u.armR.rotation.set(0.5, 0, 0.35);
    u.hips.rotation.x = 0.2; u.headPivot.rotation.x = 0.35;
  } else if (pose === 'sit') {
    u.legL.rotation.x = -1.4; u.legR.rotation.x = -1.4; u.hips.position.y = 0.45;
    u.armL.rotation.set(0.5, 0, -0.35); u.armR.rotation.set(0.5, 0, 0.35);
    u.headPivot.rotation.x = 0.4;
  } else {
    u.hips.rotation.x = 0; u.headPivot.rotation.set(0, 0, 0);
    u.armL.rotation.set(-sw * 0.8, 0, 0.05);
    if (aim) u.armR.rotation.set(-1.5, 0, 0);
    else u.armR.rotation.set(sw * 0.8 - attack * 2.2, 0, -0.05);
    if (aim) u.armL.rotation.set(-1.3, 0, -0.5);
  }
  if (dead > 0) {
    u.body.rotation.x = -Math.min(1, dead * 2.5) * Math.PI / 2;
    u.body.position.y = Math.min(1, dead * 2.5) * 0.15;
  }
}

// ---------- Оружие ----------
export function createWeaponModel(id, viewmodel = true) {
  const g = new THREE.Group();
  const wood = mat(0x7a5230, 'planks'), metal = mat(0x555a60, 'metal'), dark = mat(0x2a2a2a), rust = mat(0x8a5a3a, 'rust');
  const add = (geo, m, x, y, z, rx = 0, ry = 0, rz = 0) => { const p = part(geo, m, x, y, z, g); p.rotation.set(rx, ry, rz); return p; };
  switch (id) {
    case 'fists': break;
    case 'club':
      add(new THREE.CylinderGeometry(0.03, 0.05, 0.75, 6), wood, 0, 0, -0.3, Math.PI / 2);
      add(new THREE.CylinderGeometry(0.05, 0.05, 0.2, 6), rust, 0, 0, -0.55, Math.PI / 2);
      for (let i = 0; i < 4; i++) add(boxGeo(0.015, 0.015, 0.06), metal, Math.cos(i * 1.57) * 0.06, Math.sin(i * 1.57) * 0.06, -0.55, 0, 0, i * 1.57);
      break;
    case 'machete':
      add(boxGeo(0.04, 0.05, 0.16), dark, 0, 0, 0);
      add(boxGeo(0.01, 0.07, 0.55), mat(0xa0a4a8, 'metal'), 0, 0.01, -0.35);
      add(boxGeo(0.012, 0.03, 0.1), mat(0xa0a4a8), 0, 0.03, -0.62);
      break;
    case 'pistol':
      add(boxGeo(0.045, 0.06, 0.24), rust, 0, 0.03, -0.1);
      add(new THREE.CylinderGeometry(0.018, 0.018, 0.12, 8), metal, 0, 0.045, -0.26, Math.PI / 2);
      add(boxGeo(0.04, 0.13, 0.06), wood, 0, -0.06, 0.0, 0.25);
      add(boxGeo(0.01, 0.03, 0.04), dark, 0, -0.01, -0.04);
      break;
    case 'shotgun':
      add(new THREE.CylinderGeometry(0.022, 0.022, 0.7, 8), metal, 0.022, 0.03, -0.45, Math.PI / 2);
      add(new THREE.CylinderGeometry(0.022, 0.022, 0.7, 8), metal, -0.022, 0.03, -0.45, Math.PI / 2);
      add(boxGeo(0.07, 0.07, 0.25), rust, 0, 0.0, -0.05);
      add(boxGeo(0.06, 0.1, 0.35), wood, 0, -0.04, 0.22, 0.2);
      break;
    case 'rifle':
      add(new THREE.CylinderGeometry(0.016, 0.016, 0.6, 8), metal, 0, 0.04, -0.55, Math.PI / 2);
      add(boxGeo(0.06, 0.08, 0.55), wood, 0, 0, -0.15);
      add(boxGeo(0.05, 0.12, 0.3), wood, 0, -0.04, 0.25, 0.15);
      add(new THREE.CylinderGeometry(0.025, 0.025, 0.2, 8), dark, 0, 0.1, -0.12, Math.PI / 2);
      add(boxGeo(0.03, 0.08, 0.05), dark, 0, -0.06, -0.08);
      break;
  }
  if (!viewmodel) g.scale.setScalar(1.0);
  return g;
}

// ---------- Предметы мира ----------
export function createCrate(kind = 'wood') {
  const g = new THREE.Group();
  if (kind === 'wood') {
    part(boxGeo(1.0, 0.7, 0.7), mat(0xffffff, 'crate'), 0, 0.35, 0, g);
  } else if (kind === 'military') {
    part(boxGeo(1.2, 0.55, 0.6), mat(0xffffff, 'military'), 0, 0.275, 0, g);
    part(boxGeo(1.22, 0.06, 0.62), mat(0x2d3820), 0, 0.56, 0, g);
  } else if (kind === 'barrel') {
    const b = part(new THREE.CylinderGeometry(0.35, 0.35, 0.95, 12), mat(0x9a5a2a, 'rust'), 0, 0.475, 0, g);
    part(new THREE.CylinderGeometry(0.36, 0.36, 0.05, 12), mat(0x444444), 0, 0.2, 0, g);
    part(new THREE.CylinderGeometry(0.36, 0.36, 0.05, 12), mat(0x444444), 0, 0.75, 0, g);
    b.castShadow = true;
  } else if (kind === 'bag') {
    part(new THREE.SphereGeometry(0.3, 8, 6), mat(0x5a4a30, 'canvas'), 0, 0.2, 0, g).scale.y = 0.7;
    part(new THREE.CylinderGeometry(0.06, 0.1, 0.15, 6), mat(0x5a4a30, 'canvas'), 0, 0.42, 0, g);
  }
  g.traverse(o => { if (o.isMesh) { o.castShadow = true; o.receiveShadow = true; } });
  return g;
}
