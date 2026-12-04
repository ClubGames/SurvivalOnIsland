// Простая физика: статические коллайдеры (повёрнутые боксы и цилиндры), пространственная сетка, лучи
import * as THREE from 'three';

const CELLSZ = 16;

export class Physics {
  constructor(terrain) {
    this.terrain = terrain;
    this.grid = new Map();
    this.colliders = [];
    this._stamp = 0;
  }

  _key(i, j) { return i * 73856093 ^ j * 19349663; }

  _insert(c, bound) {
    const i0 = Math.floor((c.x - bound) / CELLSZ), i1 = Math.floor((c.z - bound) / CELLSZ);
    const i2 = Math.floor((c.x + bound) / CELLSZ), i3 = Math.floor((c.z + bound) / CELLSZ);
    for (let i = i0; i <= i2; i++) for (let j = i1; j <= i3; j++) {
      const k = this._key(i, j);
      let arr = this.grid.get(k); if (!arr) { arr = []; this.grid.set(k, arr); }
      arr.push(c);
    }
    c.stamp = 0;
    this.colliders.push(c);
    return c;
  }

  // Бокс: центр (x,z), полуразмеры hw/hd, поворот rot (как у Object3D.rotation.y), высоты y0..y1
  addBox(x, z, hw, hd, rot, y0, y1, tag = null) {
    return this._insert({ type: 'box', x, z, hw, hd, rot, c: Math.cos(rot), s: Math.sin(rot), y0, y1, tag }, Math.hypot(hw, hd));
  }
  addCircle(x, z, r, y0, y1, tag = null) {
    return this._insert({ type: 'circle', x, z, r, y0, y1, tag }, r);
  }

  query(x, z, radius) {
    const out = [];
    this._stamp++;
    const i0 = Math.floor((x - radius) / CELLSZ), i2 = Math.floor((x + radius) / CELLSZ);
    const j0 = Math.floor((z - radius) / CELLSZ), j2 = Math.floor((z + radius) / CELLSZ);
    for (let i = i0; i <= i2; i++) for (let j = j0; j <= j2; j++) {
      const arr = this.grid.get(this._key(i, j)); if (!arr) continue;
      for (const c of arr) if (c.stamp !== this._stamp) { c.stamp = this._stamp; out.push(c); }
    }
    return out;
  }

  // Мировая -> локальная система бокса
  _toLocal(c, x, z) {
    const dx = x - c.x, dz = z - c.z;
    return [c.c * dx - c.s * dz, c.s * dx + c.c * dz];
  }
  _toWorldDir(c, lx, lz) { return [c.c * lx + c.s * lz, -c.s * lx + c.c * lz]; }

  // Высота опоры под точкой: рельеф или верх бокса, на который можно встать
  groundAt(x, z, feetY, step = 0.6) {
    let g = this.terrain.getHeight(x, z);
    const list = this.query(x, z, 0.5);
    for (const c of list) {
      if (c.noStand) continue;
      if (c.y1 > feetY + step || c.y1 <= g) continue;
      if (c.type === 'box') {
        const [lx, lz] = this._toLocal(c, x, z);
        if (Math.abs(lx) <= c.hw + 0.2 && Math.abs(lz) <= c.hd + 0.2) g = c.y1;
      } else if (Math.hypot(x - c.x, z - c.z) <= c.r) g = c.y1;
    }
    return g;
  }

  // Выталкивание круга радиуса r из коллайдеров. pos — Vector3 (y — ступни)
  resolve(pos, r, height = 1.8, step = 0.6) {
    let hit = false;
    const list = this.query(pos.x, pos.z, r + 1);
    for (const c of list) {
      if (c.y1 <= pos.y + step || c.y0 >= pos.y + height) continue;
      if (c.type === 'circle') {
        const dx = pos.x - c.x, dz = pos.z - c.z; const d = Math.hypot(dx, dz); const m = c.r + r;
        if (d < m && d > 1e-5) { pos.x += dx / d * (m - d); pos.z += dz / d * (m - d); hit = true; }
      } else {
        const [lx, lz] = this._toLocal(c, pos.x, pos.z);
        const cx = Math.max(-c.hw, Math.min(c.hw, lx)), cz = Math.max(-c.hd, Math.min(c.hd, lz));
        let dx = lx - cx, dz = lz - cz; let d = Math.hypot(dx, dz);
        if (d < r) {
          let px, pz;
          if (d > 1e-5) { px = dx / d * (r - d); pz = dz / d * (r - d); }
          else { // центр внутри бокса — выталкиваем по кратчайшей оси
            const ox = c.hw - Math.abs(lx), oz = c.hd - Math.abs(lz);
            if (ox < oz) { px = Math.sign(lx || 1) * (ox + r); pz = 0; } else { px = 0; pz = Math.sign(lz || 1) * (oz + r); }
          }
          const [wx, wz] = this._toWorldDir(c, px, pz);
          pos.x += wx; pos.z += wz; hit = true;
        }
      }
    }
    return hit;
  }

  // Луч против статических коллайдеров и рельефа. Возвращает дистанцию или Infinity
  raycast(origin, dir, maxDist, terrainToo = true) {
    let best = maxDist;
    // Собираем коллайдеры вдоль луча
    const steps = Math.ceil(maxDist / CELLSZ) + 1;
    const seen = new Set();
    for (let s = 0; s <= steps; s++) {
      const t = Math.min(maxDist, s * CELLSZ);
      const px = origin.x + dir.x * t, pz = origin.z + dir.z * t;
      for (const c of this.query(px, pz, CELLSZ * 0.75)) {
        if (seen.has(c)) continue; seen.add(c);
        const d = c.type === 'box' ? this._rayBox(c, origin, dir) : this._rayCircle(c, origin, dir);
        if (d >= 0 && d < best) best = d;
      }
    }
    if (terrainToo) {
      const td = this.rayTerrain(origin, dir, best);
      if (td < best) best = td;
    }
    return best < maxDist ? best : Infinity;
  }

  rayTerrain(origin, dir, maxDist) {
    const stepLen = 0.8;
    let prevT = 0;
    for (let t = 0; t <= maxDist; t += stepLen) {
      const y = origin.y + dir.y * t;
      const h = this.terrain.getHeight(origin.x + dir.x * t, origin.z + dir.z * t);
      if (y < h) {
        let a = prevT, b = t;
        for (let k = 0; k < 6; k++) {
          const m = (a + b) / 2;
          const ym = origin.y + dir.y * m;
          if (ym < this.terrain.getHeight(origin.x + dir.x * m, origin.z + dir.z * m)) b = m; else a = m;
        }
        return b;
      }
      prevT = t;
    }
    return Infinity;
  }

  _rayBox(c, o, d) {
    const [ox, oz] = this._toLocal(c, o.x, o.z);
    const dx = c.c * d.x - c.s * d.z, dz = c.s * d.x + c.c * d.z;
    let tmin = 0, tmax = Infinity;
    const slab = (orig, dir, lo, hi) => {
      if (Math.abs(dir) < 1e-8) return orig >= lo && orig <= hi;
      let t1 = (lo - orig) / dir, t2 = (hi - orig) / dir;
      if (t1 > t2) [t1, t2] = [t2, t1];
      tmin = Math.max(tmin, t1); tmax = Math.min(tmax, t2);
      return tmin <= tmax;
    };
    if (!slab(ox, dx, -c.hw, c.hw)) return -1;
    if (!slab(oz, dz, -c.hd, c.hd)) return -1;
    if (!slab(o.y, d.y, c.y0, c.y1)) return -1;
    return tmin;
  }

  _rayCircle(c, o, d) {
    const fx = o.x - c.x, fz = o.z - c.z;
    const a = d.x * d.x + d.z * d.z; if (a < 1e-8) return -1;
    const b = 2 * (fx * d.x + fz * d.z), cc = fx * fx + fz * fz - c.r * c.r;
    const disc = b * b - 4 * a * cc; if (disc < 0) return -1;
    const t = (-b - Math.sqrt(disc)) / (2 * a);
    if (t < 0) return -1;
    const y = o.y + d.y * t;
    if (y < c.y0 || y > c.y1) return -1;
    return t;
  }

  lineOfSight(a, b) {
    const dir = new THREE.Vector3().subVectors(b, a); const len = dir.length();
    if (len < 0.01) return true; dir.divideScalar(len);
    return this.raycast(a, dir, len - 0.3) === Infinity;
  }
}
