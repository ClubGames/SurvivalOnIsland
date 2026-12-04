// Процедурные текстуры, рисуемые на canvas. Никаких внешних файлов.
import * as THREE from 'three';
import { mulberry32 } from '../core/noise.js';

const cache = new Map();

function make(name, size, draw, repeat = true) {
  if (cache.has(name)) return cache.get(name);
  const c = document.createElement('canvas');
  c.width = c.height = size;
  const g = c.getContext('2d');
  draw(g, size, mulberry32(hash(name)));
  const t = new THREE.CanvasTexture(c);
  t.colorSpace = THREE.SRGBColorSpace;
  if (repeat) { t.wrapS = t.wrapT = THREE.RepeatWrapping; }
  t.anisotropy = 4;
  cache.set(name, t);
  return t;
}

function hash(s) { let h = 2166136261; for (let i = 0; i < s.length; i++) { h ^= s.charCodeAt(i); h = Math.imul(h, 16777619); } return h >>> 0; }

function noiseFill(g, s, r, base, vari, count = 4000, sz = 2) {
  g.fillStyle = base; g.fillRect(0, 0, s, s);
  for (let i = 0; i < count; i++) {
    const v = (r() - 0.5) * vari;
    g.fillStyle = v > 0 ? `rgba(255,255,255,${v})` : `rgba(0,0,0,${-v})`;
    g.fillRect(r() * s, r() * s, sz * (0.5 + r()), sz * (0.5 + r()));
  }
}

export const Tex = {
  // Детальная текстура земли (серая, умножается на цвет вершин)
  ground: () => make('ground', 256, (g, s, r) => {
    noiseFill(g, s, r, '#c8c8c8', 0.35, 9000, 2);
    for (let i = 0; i < 600; i++) { // травинки
      g.strokeStyle = `rgba(${r() > 0.5 ? 255 : 60},${r() > 0.5 ? 255 : 60},${r() > 0.5 ? 255 : 60},0.12)`;
      const x = r() * s, y = r() * s;
      g.beginPath(); g.moveTo(x, y); g.lineTo(x + (r() - 0.5) * 4, y - 3 - r() * 5); g.stroke();
    }
  }),
  sand: () => make('sand', 256, (g, s, r) => noiseFill(g, s, r, '#e3d2a2', 0.25, 12000, 1.5)),
  rock: () => make('rock', 256, (g, s, r) => {
    noiseFill(g, s, r, '#8a8780', 0.3, 5000, 4);
    for (let i = 0; i < 40; i++) {
      g.strokeStyle = 'rgba(40,38,35,0.35)'; g.lineWidth = 1 + r();
      g.beginPath(); let x = r() * s, y = r() * s; g.moveTo(x, y);
      for (let k = 0; k < 5; k++) { x += (r() - 0.5) * 40; y += (r() - 0.5) * 40; g.lineTo(x, y); }
      g.stroke();
    }
  }),
  bark: () => make('bark', 128, (g, s, r) => {
    g.fillStyle = '#6b4f35'; g.fillRect(0, 0, s, s);
    for (let i = 0; i < 70; i++) {
      g.fillStyle = `rgba(${r() > 0.5 ? '30,20,10' : '140,110,80'},${0.2 + r() * 0.3})`;
      g.fillRect(r() * s, 0, 1 + r() * 3, s);
    }
    for (let y = 0; y < s; y += 10 + r() * 6) { g.fillStyle = 'rgba(30,20,10,0.35)'; g.fillRect(0, y, s, 2); }
  }),
  palmLeaf: () => make('palmLeaf', 128, (g, s, r) => {
    g.clearRect(0, 0, s, s);
    g.fillStyle = '#3f8a2e';
    g.beginPath(); g.moveTo(s / 2, 0);
    for (let y = 0; y <= s; y += 8) { const w = Math.sin((y / s) * Math.PI) * s * 0.48; g.lineTo(s / 2 + w, y + 4); g.lineTo(s / 2 + w * 0.6, y + 6); }
    for (let y = s; y >= 0; y -= 8) { const w = Math.sin((y / s) * Math.PI) * s * 0.48; g.lineTo(s / 2 - w * 0.6, y + 6); g.lineTo(s / 2 - w, y + 4); }
    g.closePath(); g.fill();
    g.strokeStyle = '#a8c85a'; g.lineWidth = 3; g.beginPath(); g.moveTo(s / 2, 0); g.lineTo(s / 2, s); g.stroke();
    for (let i = 0; i < 500; i++) { g.fillStyle = `rgba(0,0,0,${r() * 0.15})`; g.fillRect(r() * s, r() * s, 2, 2); }
  }, false),
  leaves: () => make('leaves', 128, (g, s, r) => {
    g.fillStyle = '#2f6b25'; g.fillRect(0, 0, s, s);
    for (let i = 0; i < 400; i++) {
      g.fillStyle = `hsl(${90 + r() * 40},${40 + r() * 30}%,${15 + r() * 25}%)`;
      g.beginPath(); g.ellipse(r() * s, r() * s, 3 + r() * 5, 2 + r() * 3, r() * 3, 0, Math.PI * 2); g.fill();
    }
  }),
  planks: () => make('planks', 256, (g, s, r) => {
    const n = 6, h = s / n;
    for (let i = 0; i < n; i++) {
      g.fillStyle = `hsl(28,${35 + r() * 15}%,${28 + r() * 12}%)`; g.fillRect(0, i * h, s, h);
      for (let k = 0; k < 40; k++) { g.fillStyle = `rgba(0,0,0,${r() * 0.15})`; g.fillRect(0, i * h + r() * h, s, 1); }
      g.fillStyle = 'rgba(0,0,0,0.5)'; g.fillRect(0, i * h, s, 2);
      g.fillStyle = '#222'; g.fillRect(8, i * h + h / 2, 3, 3); g.fillRect(s - 12, i * h + h / 2, 3, 3);
    }
  }),
  crate: () => make('crate', 128, (g, s, r) => {
    g.fillStyle = '#8a6136'; g.fillRect(0, 0, s, s);
    for (let i = 0; i < 4; i++) { g.fillStyle = `hsl(30,40%,${30 + r() * 10}%)`; g.fillRect(0, i * 32 + 2, s, 28); }
    g.strokeStyle = '#4a3018'; g.lineWidth = 12; g.strokeRect(6, 6, s - 12, s - 12);
    g.lineWidth = 10; g.beginPath(); g.moveTo(10, 10); g.lineTo(s - 10, s - 10); g.stroke();
    for (let i = 0; i < 300; i++) { g.fillStyle = `rgba(0,0,0,${r() * 0.2})`; g.fillRect(r() * s, r() * s, 3, 1); }
  }),
  military: () => make('military', 128, (g, s, r) => {
    noiseFill(g, s, r, '#4b5a32', 0.2, 1500, 3);
    g.strokeStyle = '#2d3820'; g.lineWidth = 6; g.strokeRect(3, 3, s - 6, s - 6);
    g.fillStyle = '#d8d0a0'; g.font = 'bold 26px monospace'; g.textAlign = 'center'; g.fillText('AMMO', s / 2, s / 2 + 8);
    g.fillStyle = '#c9b000'; for (let i = 0; i < 6; i++) g.fillRect(14 + i * 18, s - 22, 9, 8);
  }),
  rust: () => make('rust', 256, (g, s, r) => {
    noiseFill(g, s, r, '#7d4a2a', 0.4, 6000, 4);
    for (let i = 0; i < 60; i++) {
      g.fillStyle = `rgba(${150 + r() * 60},${70 + r() * 30},20,${r() * 0.4})`;
      g.beginPath(); g.arc(r() * s, r() * s, 4 + r() * 18, 0, Math.PI * 2); g.fill();
    }
    for (let i = 0; i < 25; i++) { g.fillStyle = `rgba(90,95,100,${r() * 0.5})`; g.fillRect(r() * s, r() * s, 10 + r() * 40, 4 + r() * 20); }
  }),
  metal: () => make('metal', 128, (g, s, r) => {
    noiseFill(g, s, r, '#6e747a', 0.15, 2000, 2);
    for (let i = 0; i < 15; i++) { g.fillStyle = `rgba(130,70,30,${r() * 0.4})`; g.fillRect(r() * s, r() * s, 4 + r() * 10, 10 + r() * 30); }
  }),
  concrete: () => make('concrete', 256, (g, s, r) => {
    noiseFill(g, s, r, '#9a9893', 0.25, 9000, 2);
    for (let i = 0; i < 30; i++) {
      g.fillStyle = `rgba(60,70,40,${r() * 0.25})`; g.beginPath(); g.arc(r() * s, r() * s, 5 + r() * 30, 0, 7); g.fill();
    }
    g.strokeStyle = 'rgba(0,0,0,0.25)'; g.lineWidth = 2;
    g.strokeRect(0, 0, s, s / 2); g.strokeRect(0, s / 2, s, s / 2);
  }),
  brick: () => make('brick', 256, (g, s, r) => {
    g.fillStyle = '#6d625a'; g.fillRect(0, 0, s, s);
    const bh = 16, bw = 40;
    for (let y = 0; y < s; y += bh) for (let x = -(y / bh % 2) * bw / 2; x < s; x += bw) {
      g.fillStyle = `hsl(${10 + r() * 15},${30 + r() * 20}%,${30 + r() * 15}%)`; g.fillRect(x + 1, y + 1, bw - 2, bh - 2);
    }
    for (let i = 0; i < 2000; i++) { g.fillStyle = `rgba(0,0,0,${r() * 0.2})`; g.fillRect(r() * s, r() * s, 2, 2); }
  }),
  thatch: () => make('thatch', 128, (g, s, r) => {
    g.fillStyle = '#a88a4a'; g.fillRect(0, 0, s, s);
    for (let i = 0; i < 900; i++) {
      g.strokeStyle = `hsla(${38 + r() * 12},${40 + r() * 30}%,${30 + r() * 35}%,0.8)`;
      const x = r() * s, y = r() * s; g.beginPath(); g.moveTo(x, y); g.lineTo(x + (r() - 0.5) * 3, y + 10 + r() * 14); g.stroke();
    }
  }),
  canvas: () => make('canvas', 128, (g, s, r) => {
    noiseFill(g, s, r, '#8c7a58', 0.2, 3000, 2);
    for (let i = 0; i < s; i += 4) { g.fillStyle = 'rgba(0,0,0,0.06)'; g.fillRect(i, 0, 1, s); g.fillRect(0, i, s, 1); }
    for (let i = 0; i < 6; i++) { g.fillStyle = `rgba(60,40,20,${r() * 0.3})`; g.beginPath(); g.arc(r() * s, r() * s, 6 + r() * 14, 0, 7); g.fill(); }
  }),
  logwall: () => make('logwall', 128, (g, s, r) => {
    const n = 4, w = s / n;
    for (let i = 0; i < n; i++) {
      const grd = g.createLinearGradient(i * w, 0, (i + 1) * w, 0);
      const l = 26 + r() * 8;
      grd.addColorStop(0, `hsl(28,35%,${l - 14}%)`); grd.addColorStop(0.4, `hsl(28,35%,${l + 6}%)`); grd.addColorStop(1, `hsl(28,35%,${l - 16}%)`);
      g.fillStyle = grd; g.fillRect(i * w, 0, w, s);
      for (let k = 0; k < 30; k++) { g.fillStyle = `rgba(0,0,0,${r() * 0.2})`; g.fillRect(i * w + r() * w, r() * s, 1, 6 + r() * 20); }
    }
  }),
  sandbag: () => make('sandbag', 128, (g, s, r) => {
    g.fillStyle = '#5a5238'; g.fillRect(0, 0, s, s);
    const bh = 21;
    for (let y = 0; y < s; y += bh) for (let x = -((y / bh) % 2) * 20; x < s; x += 40) {
      g.fillStyle = `hsl(45,${22 + r() * 10}%,${40 + r() * 10}%)`;
      g.beginPath(); g.ellipse(x + 20, y + bh / 2, 19, bh / 2 - 1, 0, 0, 7); g.fill();
    }
    for (let i = 0; i < 1500; i++) { g.fillStyle = `rgba(0,0,0,${r() * 0.12})`; g.fillRect(r() * s, r() * s, 2, 1); }
  }),
  cloth: () => make('cloth', 64, (g, s, r) => {
    noiseFill(g, s, r, '#bbbbbb', 0.25, 800, 2);
    for (let i = 0; i < s; i += 3) { g.fillStyle = 'rgba(0,0,0,0.07)'; g.fillRect(i, 0, 1, s); }
  }),
  water: () => make('water', 256, (g, s, r) => {
    const grd = g.createLinearGradient(0, 0, s, s); grd.addColorStop(0, '#2a7f9e'); grd.addColorStop(1, '#1f6a8c');
    g.fillStyle = grd; g.fillRect(0, 0, s, s);
    for (let i = 0; i < 260; i++) {
      g.strokeStyle = `rgba(255,255,255,${0.04 + r() * 0.12})`; g.lineWidth = 1 + r() * 1.5;
      const x = r() * s, y = r() * s, w = 6 + r() * 20;
      g.beginPath(); g.moveTo(x, y); g.quadraticCurveTo(x + w / 2, y - 3, x + w, y); g.stroke();
    }
  }),
  glow: () => make('glow', 64, (g, s) => {
    const grd = g.createRadialGradient(s / 2, s / 2, 0, s / 2, s / 2, s / 2);
    grd.addColorStop(0, 'rgba(255,255,255,1)'); grd.addColorStop(0.35, 'rgba(255,255,255,0.6)'); grd.addColorStop(1, 'rgba(255,255,255,0)');
    g.fillStyle = grd; g.fillRect(0, 0, s, s);
  }, false),
  // Лица персонажей
  face: (type) => make('face_' + type, 64, (g, s, r) => {
    const skins = { villager: '#c58c5c', bandit: '#d2a07a', zombie: '#6f8f5a', trader: '#b07a4e', player: '#d9a77d' };
    noiseFill(g, s, r, skins[type] || '#c58c5c', 0.12, 300, 2);
    if (type === 'zombie') {
      for (let i = 0; i < 12; i++) { g.fillStyle = `rgba(90,20,20,${0.3 + r() * 0.4})`; g.fillRect(r() * s, r() * s, 3 + r() * 8, 2 + r() * 6); }
      g.fillStyle = '#fff23a'; g.fillRect(14, 22, 10, 7); g.fillRect(40, 22, 10, 7);
      g.fillStyle = '#ff2a00'; g.fillRect(17, 24, 4, 3); g.fillRect(43, 24, 4, 3);
      g.fillStyle = '#2a0e0e'; g.fillRect(18, 42, 28, 9);
      g.fillStyle = '#e8e0c0'; for (let i = 0; i < 6; i++) g.fillRect(20 + i * 4.5, 42, 2.5, 4);
    } else {
      g.fillStyle = '#fff'; g.fillRect(14, 24, 11, 6); g.fillRect(39, 24, 11, 6);
      g.fillStyle = '#2b1d10'; g.fillRect(18, 24, 5, 6); g.fillRect(43, 24, 5, 6);
      g.fillStyle = '#3a2412'; g.fillRect(12, 18, 14, 3); g.fillRect(38, 18, 14, 3);
      g.fillStyle = '#7a3a2a'; g.fillRect(22, 46, 20, 3);
      if (type === 'bandit') { // бандана-маска на лице
        g.fillStyle = '#8e1a1a'; g.fillRect(0, 36, s, 28);
        g.fillStyle = 'rgba(255,255,255,0.4)'; for (let i = 0; i < 10; i++) g.fillRect(r() * s, 38 + r() * 24, 3, 3);
        g.fillStyle = '#5a2a1a'; g.fillRect(16, 31, 6, 2);
      }
      if (type === 'trader' || type === 'villager') { g.fillStyle = 'rgba(60,30,10,0.6)'; for (let i = 0; i < 30; i++) g.fillRect(16 + r() * 32, 50 + r() * 12, 2, 2); }
    }
  }, false),
};
