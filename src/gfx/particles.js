// Система частиц на одном Points (огонь, кровь, земля, дым) + трассеры выстрелов
import * as THREE from 'three';

const vert = `
attribute float size; attribute float alpha; attribute vec3 pcolor;
varying float vAlpha; varying vec3 vColor;
void main(){
  vAlpha = alpha; vColor = pcolor;
  vec4 mv = modelViewMatrix * vec4(position,1.0);
  gl_PointSize = size * (420.0 / -mv.z);
  gl_Position = projectionMatrix * mv;
}`;
const frag = `
varying float vAlpha; varying vec3 vColor;
void main(){
  vec2 c = gl_PointCoord - 0.5; float d = length(c);
  if (d > 0.5) discard;
  float a = vAlpha * smoothstep(0.5, 0.1, d);
  gl_FragColor = vec4(vColor, a);
}`;

class PointPool {
  constructor(scene, max, additive) {
    this.max = max;
    this.pos = new Float32Array(max * 3); this.col = new Float32Array(max * 3);
    this.size = new Float32Array(max); this.alpha = new Float32Array(max);
    this.vel = new Float32Array(max * 3); this.life = new Float32Array(max); this.maxLife = new Float32Array(max);
    this.grav = new Float32Array(max); this.baseSize = new Float32Array(max); this.grow = new Float32Array(max);
    this.cursor = 0;
    const g = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.BufferAttribute(this.pos, 3).setUsage(THREE.DynamicDrawUsage));
    g.setAttribute('pcolor', new THREE.BufferAttribute(this.col, 3).setUsage(THREE.DynamicDrawUsage));
    g.setAttribute('size', new THREE.BufferAttribute(this.size, 1).setUsage(THREE.DynamicDrawUsage));
    g.setAttribute('alpha', new THREE.BufferAttribute(this.alpha, 1).setUsage(THREE.DynamicDrawUsage));
    this.geo = g;
    const m = new THREE.ShaderMaterial({ vertexShader: vert, fragmentShader: frag, transparent: true, depthWrite: false, blending: additive ? THREE.AdditiveBlending : THREE.NormalBlending });
    this.points = new THREE.Points(g, m); this.points.frustumCulled = false; this.points.renderOrder = 5;
    scene.add(this.points);
  }
  spawn(x, y, z, vx, vy, vz, r, g, b, size, life, grav = 0, grow = 0) {
    const i = this.cursor; this.cursor = (this.cursor + 1) % this.max;
    this.pos[i * 3] = x; this.pos[i * 3 + 1] = y; this.pos[i * 3 + 2] = z;
    this.vel[i * 3] = vx; this.vel[i * 3 + 1] = vy; this.vel[i * 3 + 2] = vz;
    this.col[i * 3] = r; this.col[i * 3 + 1] = g; this.col[i * 3 + 2] = b;
    this.baseSize[i] = size; this.size[i] = size; this.life[i] = life; this.maxLife[i] = life; this.grav[i] = grav; this.grow[i] = grow;
  }
  update(dt) {
    for (let i = 0; i < this.max; i++) {
      if (this.life[i] <= 0) { this.alpha[i] = 0; continue; }
      this.life[i] -= dt;
      const t = Math.max(0, this.life[i] / this.maxLife[i]);
      this.vel[i * 3 + 1] -= this.grav[i] * dt;
      this.pos[i * 3] += this.vel[i * 3] * dt; this.pos[i * 3 + 1] += this.vel[i * 3 + 1] * dt; this.pos[i * 3 + 2] += this.vel[i * 3 + 2] * dt;
      this.alpha[i] = t;
      this.size[i] = this.baseSize[i] * (1 + (1 - t) * this.grow[i]);
    }
    for (const k of ['position', 'pcolor', 'size', 'alpha']) this.geo.attributes[k].needsUpdate = true;
  }
}

export class Particles {
  constructor(scene) {
    this.scene = scene;
    this.add = new PointPool(scene, 1500, true);
    this.norm = new PointPool(scene, 1500, false);
    this.tracers = [];
    this.tracerMat = new THREE.LineBasicMaterial({ color: 0xffe9a0, transparent: true, opacity: 0.9 });
  }
  fire(p, intensity = 1) {
    for (let i = 0; i < 2 * intensity; i++) {
      this.add.spawn(p.x + (Math.random() - 0.5) * 0.5, p.y + Math.random() * 1.6, p.z + (Math.random() - 0.5) * 0.5,
        (Math.random() - 0.5) * 0.4, 1.5 + Math.random() * 1.5, (Math.random() - 0.5) * 0.4, 1, 0.45 + Math.random() * 0.3, 0.1, 0.35 + Math.random() * 0.3, 0.5 + Math.random() * 0.4, -0.5, -0.6);
    }
    if (Math.random() < 0.4 * intensity) this.norm.spawn(p.x, p.y + 1.7, p.z, (Math.random() - 0.5) * 0.4, 1.4, (Math.random() - 0.5) * 0.4, 0.15, 0.15, 0.15, 0.6, 1.6, -0.2, 2.0);
  }
  campfire(p) {
    this.add.spawn(p.x + (Math.random() - 0.5) * 0.5, p.y + 0.1, p.z + (Math.random() - 0.5) * 0.5, (Math.random() - 0.5) * 0.2, 1 + Math.random(), (Math.random() - 0.5) * 0.2, 1, 0.5 + Math.random() * 0.3, 0.1, 0.4, 0.6 + Math.random() * 0.3, -0.3, -0.5);
    if (Math.random() < 0.15) this.norm.spawn(p.x, p.y + 1.0, p.z, (Math.random() - 0.5) * 0.3, 1.0, (Math.random() - 0.5) * 0.3, 0.3, 0.3, 0.3, 0.5, 2.5, -0.1, 3);
  }
  blood(p, dir, n = 10, green = false) {
    for (let i = 0; i < n; i++) {
      const s = 2 + Math.random() * 3;
      this.norm.spawn(p.x, p.y, p.z, (dir ? dir.x * 2 : 0) + (Math.random() - 0.5) * s, Math.random() * s, (dir ? dir.z * 2 : 0) + (Math.random() - 0.5) * s,
        green ? 0.25 : 0.55, green ? 0.35 : 0.02, green ? 0.1 : 0.02, 0.12 + Math.random() * 0.1, 0.5 + Math.random() * 0.4, 9.8);
    }
  }
  dirt(p, n = 14) {
    for (let i = 0; i < n; i++) {
      this.norm.spawn(p.x + (Math.random() - 0.5) * 0.8, p.y, p.z + (Math.random() - 0.5) * 0.8, (Math.random() - 0.5) * 2, 2 + Math.random() * 3, (Math.random() - 0.5) * 2,
        0.35, 0.25, 0.15, 0.18 + Math.random() * 0.15, 0.7 + Math.random() * 0.5, 9.8);
    }
  }
  impact(p) {
    for (let i = 0; i < 5; i++) this.norm.spawn(p.x, p.y, p.z, (Math.random() - 0.5) * 2, Math.random() * 2, (Math.random() - 0.5) * 2, 0.5, 0.45, 0.4, 0.1, 0.4, 6);
    this.add.spawn(p.x, p.y, p.z, 0, 0, 0, 1, 0.8, 0.4, 0.25, 0.08);
  }
  flash(p) {
    this.add.spawn(p.x, p.y, p.z, 0, 0, 0, 1, 0.8, 0.4, 0.6, 0.05);
    this.norm.spawn(p.x, p.y, p.z, (Math.random() - 0.5) * 0.3, 0.5, (Math.random() - 0.5) * 0.3, 0.6, 0.6, 0.6, 0.3, 0.6, -0.3, 2);
  }
  sparkle(p) {
    this.add.spawn(p.x + (Math.random() - 0.5) * 0.6, p.y + Math.random() * 0.5, p.z + (Math.random() - 0.5) * 0.6, 0, 0.5, 0, 1, 0.9, 0.4, 0.12, 0.8);
  }
  tracer(a, b) {
    const g = new THREE.BufferGeometry().setFromPoints([a.clone(), b.clone()]);
    const l = new THREE.Line(g, this.tracerMat.clone());
    this.scene.add(l);
    this.tracers.push({ l, t: 0.08 });
  }
  update(dt) {
    this.add.update(dt); this.norm.update(dt);
    for (let i = this.tracers.length - 1; i >= 0; i--) {
      const tr = this.tracers[i]; tr.t -= dt; tr.l.material.opacity = Math.max(0, tr.t / 0.08);
      if (tr.t <= 0) { this.scene.remove(tr.l); tr.l.geometry.dispose(); tr.l.material.dispose(); this.tracers.splice(i, 1); }
    }
  }
}
