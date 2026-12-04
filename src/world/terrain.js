// Генерация рельефа острова: карта высот, сглаживание под монументы, меш, вода
import * as THREE from 'three';
import { Simplex, clamp, lerp, smoothstep } from '../core/noise.js';
import { Tex } from '../gfx/textures.js';

export const WORLD_SIZE = 1100;   // метров по стороне квадрата карты
export const GRID = 256;          // ячеек
export const CELL = WORLD_SIZE / GRID;
export const ISLAND_RADIUS = 430;
export const SEA_LEVEL = 0;

export class Terrain {
  constructor(seed) {
    this.seed = seed;
    this.noise = new Simplex(seed);
    this.noise2 = new Simplex(seed * 7 + 13);
    const n = GRID + 1;
    this.h = new Float32Array(n * n);
    this.generate();
  }

  baseHeight(x, z) {
    const N = this.noise, N2 = this.noise2;
    const d = Math.hypot(x, z) / ISLAND_RADIUS;
    const coast = N.fbm(x * 0.004, z * 0.004, 4) * 0.22 + N2.noise(x * 0.012, z * 0.012) * 0.05;
    const land = 1 - smoothstep(0.62, 1.02, d + coast);
    const hills = Math.pow(N.fbm(x * 0.0055 + 40, z * 0.0055 - 17, 5) * 0.5 + 0.5, 1.7) * 34;
    const peak = Math.max(0, 1 - Math.hypot(x - 60, z + 40) / 260) ** 2 * 26;
    const detail = N2.fbm(x * 0.03, z * 0.03, 3) * 1.4;
    let h = lerp(-14, 2.2 + hills * land + peak + detail, land);
    if (land > 0.05 && land < 0.6) h = lerp(h, Math.min(h, 1.6 + (land - 0.05) * 8), 0.5); // пологие пляжи
    return h;
  }

  generate() {
    const n = GRID + 1;
    for (let j = 0; j < n; j++) for (let i = 0; i < n; i++) {
      const x = -WORLD_SIZE / 2 + i * CELL, z = -WORLD_SIZE / 2 + j * CELL;
      this.h[j * n + i] = this.baseHeight(x, z);
    }
  }

  // Выравнивание площадки под монумент
  flatten(cx, cz, radius, target, blend = 14) {
    const n = GRID + 1;
    const r2 = radius + blend;
    const i0 = Math.max(0, Math.floor((cx - r2 + WORLD_SIZE / 2) / CELL)), i1 = Math.min(GRID, Math.ceil((cx + r2 + WORLD_SIZE / 2) / CELL));
    const j0 = Math.max(0, Math.floor((cz - r2 + WORLD_SIZE / 2) / CELL)), j1 = Math.min(GRID, Math.ceil((cz + r2 + WORLD_SIZE / 2) / CELL));
    for (let j = j0; j <= j1; j++) for (let i = i0; i <= i1; i++) {
      const x = -WORLD_SIZE / 2 + i * CELL, z = -WORLD_SIZE / 2 + j * CELL;
      const d = Math.hypot(x - cx, z - cz);
      const w = 1 - smoothstep(radius, r2, d);
      const k = j * n + i;
      this.h[k] = lerp(this.h[k], target, w);
    }
  }

  // Точная высота, совпадающая с треугольниками меша
  getHeight(x, z) {
    const n = GRID + 1;
    const gx = (x + WORLD_SIZE / 2) / CELL, gz = (z + WORLD_SIZE / 2) / CELL;
    if (gx < 0 || gz < 0 || gx >= GRID || gz >= GRID) return -14;
    const i = Math.floor(gx), j = Math.floor(gz);
    const fx = gx - i, fz = gz - j;
    const ha = this.h[j * n + i], hb = this.h[j * n + i + 1], hc = this.h[(j + 1) * n + i], hd = this.h[(j + 1) * n + i + 1];
    if (fx + fz <= 1) return ha + (hb - ha) * fx + (hc - ha) * fz;
    return hd + (hc - hd) * (1 - fx) + (hb - hd) * (1 - fz);
  }

  getNormal(x, z) {
    const e = 1.0;
    const hx = this.getHeight(x + e, z) - this.getHeight(x - e, z);
    const hz = this.getHeight(x, z + e) - this.getHeight(x, z - e);
    return new THREE.Vector3(-hx, 2 * e, -hz).normalize();
  }

  slope(x, z) { return 1 - this.getNormal(x, z).y; }

  colorAt(x, z, h, slope) {
    const N = this.noise2;
    const v = N.noise(x * 0.02, z * 0.02) * 0.5 + 0.5;
    const c = new THREE.Color();
    if (h < -1) c.setRGB(0.55, 0.5, 0.36).lerp(new THREE.Color(0.3, 0.32, 0.28), clamp(-h / 12, 0, 1));
    else if (h < 2.0) c.setRGB(0.76, 0.68, 0.48).multiplyScalar(0.92 + v * 0.1);
    else if (h < 2.8) c.setRGB(0.76, 0.68, 0.48).lerp(new THREE.Color(0.42, 0.58, 0.24), (h - 2.0) / 0.8);
    else {
      c.setRGB(0.36 + v * 0.1, 0.55 + v * 0.06, 0.2);
      const forest = N.noise(x * 0.008 + 9, z * 0.008) * 0.5 + 0.5;
      c.lerp(new THREE.Color(0.22, 0.4, 0.15), forest * 0.6);
      if (h > 26) c.lerp(new THREE.Color(0.5, 0.5, 0.45), clamp((h - 26) / 10, 0, 1));
    }
    if (slope > 0.22 && h > 1) c.lerp(new THREE.Color(0.45, 0.43, 0.4), clamp((slope - 0.22) * 4, 0, 1));
    return c;
  }

  buildMesh() {
    const n = GRID + 1;
    const pos = new Float32Array(n * n * 3), col = new Float32Array(n * n * 3), uv = new Float32Array(n * n * 2);
    for (let j = 0; j < n; j++) for (let i = 0; i < n; i++) {
      const k = j * n + i;
      const x = -WORLD_SIZE / 2 + i * CELL, z = -WORLD_SIZE / 2 + j * CELL, h = this.h[k];
      pos[k * 3] = x; pos[k * 3 + 1] = h; pos[k * 3 + 2] = z;
      uv[k * 2] = x / 6; uv[k * 2 + 1] = z / 6;
    }
    const idx = [];
    for (let j = 0; j < GRID; j++) for (let i = 0; i < GRID; i++) {
      const a = j * n + i, b = a + 1, c = a + n, d = c + 1;
      idx.push(a, c, b, b, c, d);
    }
    const geo = new THREE.BufferGeometry();
    geo.setAttribute('position', new THREE.BufferAttribute(pos, 3));
    geo.setAttribute('uv', new THREE.BufferAttribute(uv, 2));
    geo.setIndex(idx);
    geo.computeVertexNormals();
    const nor = geo.attributes.normal.array;
    for (let k = 0; k < n * n; k++) {
      const c = this.colorAt(pos[k * 3], pos[k * 3 + 2], pos[k * 3 + 1], 1 - nor[k * 3 + 1]);
      col[k * 3] = c.r; col[k * 3 + 1] = c.g; col[k * 3 + 2] = c.b;
    }
    geo.setAttribute('color', new THREE.BufferAttribute(col, 3));
    const mat = new THREE.MeshLambertMaterial({ vertexColors: true, map: Tex.ground() });
    const mesh = new THREE.Mesh(geo, mat);
    mesh.receiveShadow = true;
    mesh.name = 'terrain';
    return mesh;
  }

  buildWater() {
    const tex = Tex.water().clone(); tex.needsUpdate = true;
    tex.repeat.set(120, 120);
    const mat = new THREE.MeshPhongMaterial({ map: tex, color: 0x9fd8e8, transparent: true, opacity: 0.82, shininess: 90, specular: 0x88aacc, depthWrite: false });
    const water = new THREE.Mesh(new THREE.PlaneGeometry(6000, 6000), mat);
    water.rotation.x = -Math.PI / 2;
    water.position.y = SEA_LEVEL;
    water.renderOrder = 2;
    // Пена у берега — второе кольцо
    return water;
  }

  // Рисунок карты для миникарты/карты
  buildMapCanvas(size = 512) {
    const c = document.createElement('canvas'); c.width = c.height = size;
    const g = c.getContext('2d'); const img = g.createImageData(size, size);
    for (let y = 0; y < size; y++) for (let x = 0; x < size; x++) {
      const wx = -WORLD_SIZE / 2 + (x / size) * WORLD_SIZE, wz = -WORLD_SIZE / 2 + (y / size) * WORLD_SIZE;
      const h = this.getHeight(wx, wz);
      let r, gg, b;
      if (h < 0) { const t = clamp(-h / 14, 0, 1); r = lerp(70, 20, t); gg = lerp(160, 70, t); b = lerp(190, 120, t); }
      else { const c2 = this.colorAt(wx, wz, h, this.slope(wx, wz)); const shade = 0.8 + clamp(h / 40, 0, 0.4); r = c2.r * 255 * shade; gg = c2.g * 255 * shade; b = c2.b * 255 * shade; }
      const k = (y * size + x) * 4; img.data[k] = r; img.data[k + 1] = gg; img.data[k + 2] = b; img.data[k + 3] = 255;
    }
    g.putImageData(img, 0, 0);
    return c;
  }
}
