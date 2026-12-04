// Интерфейс: HUD, сообщения, миникарта, инвентарь, лут, торговля, карта
import { ITEMS, WEAPONS, SHOPS, priceOf, sellPriceOf } from './items.js';
import { WORLD_SIZE } from '../world/terrain.js';
import { audio } from '../core/audio.js';

const $ = (id) => document.getElementById(id);

const MON_ICONS = { wreck: '⚓', lighthouse: '🗼', radio: '📡', ruins: '🏚️', military: '🪖', plane: '✈️', bandit_base: '☠️', village: '🏠' };

export class UI {
  constructor(game) {
    this.game = game;
    this.locked = false;
    this.panel = null;
    this.msgs = $('messages');
    this.mini = $('minimap').getContext('2d');
    this.big = $('bigmap').getContext('2d');
    document.querySelectorAll('.panel-screen .close').forEach(b => b.addEventListener('click', () => this.closePanel()));
    $('loot-all').addEventListener('click', () => this.lootAll());
    this.hitT = 0;
  }

  // ---------- Сообщения ----------
  message(text, type = 'info', pos = null) {
    if (pos && this.game.player.pos.distanceTo(pos) > 120) return;
    const d = document.createElement('div'); d.className = type; d.textContent = text;
    this.msgs.appendChild(d);
    while (this.msgs.children.length > 7) this.msgs.removeChild(this.msgs.firstChild);
    setTimeout(() => { d.style.opacity = 0; }, 5000);
    setTimeout(() => d.remove(), 6000);
  }

  hurt(amount) {
    const v = $('vignette'); v.style.transition = 'none'; v.style.opacity = Math.min(1, 0.3 + amount / 30);
    requestAnimationFrame(() => { v.style.transition = 'opacity .8s'; v.style.opacity = this.game.player.hp < 30 ? 0.5 : 0; });
  }
  flashNearMiss() { const n = $('nearmiss'); n.style.transition = 'none'; n.style.opacity = 1; requestAnimationFrame(() => { n.style.transition = 'opacity .4s'; n.style.opacity = 0; }); }
  hitMarker(head) { const h = $('hitmarker'); h.className = 'show' + (head ? ' head' : ''); clearTimeout(this._hm); this._hm = setTimeout(() => { h.className = ''; }, 90); }

  // ---------- HUD ----------
  updateHotbar() {
    const p = this.game.player; const hb = $('hotbar'); hb.innerHTML = '';
    for (const id of p.sortedWeapons()) {
      const def = WEAPONS[id];
      const s = document.createElement('div'); s.className = 'slot' + (p.weapon === id ? ' active' : '');
      const icon = id === 'fists' ? '✊' : ITEMS[id].icon;
      s.innerHTML = `<span class="num">${def.slot}</span>${icon}${def.ammo ? `<span class="cnt">${p.mag[id]}/${p.count(def.ammo)}</span>` : ''}`;
      hb.appendChild(s);
    }
    $('scrap').querySelector('b').textContent = p.count('scrap');
    const def = WEAPONS[p.weapon];
    $('wname').textContent = def.name;
    $('wammo').innerHTML = def.ammo ? `${p.mag[p.weapon]}<small> / ${p.count(def.ammo)}</small>` : '';
    $('crosshair').className = def.melee ? 'dot' : '';
  }

  updateHUD(dt) {
    const g = this.game, p = g.player;
    const bars = [['hp', p.hp], ['food', p.food], ['water', p.water], ['stam', p.stamina]];
    for (const [k, v] of bars) {
      const el = document.querySelector('.bar.' + k);
      el.querySelector('i').style.width = Math.max(0, v) + '%';
      el.querySelector('b').textContent = Math.ceil(v);
      el.classList.toggle('low', v < 20 && k !== 'stam');
    }
    const h = g.hour; const hh = Math.floor(h), mm = Math.floor((h - hh) * 60);
    $('time').textContent = `${String(hh).padStart(2, '0')}:${String(mm).padStart(2, '0')}`;
    $('day').textContent = `День ${g.day}`;
    $('phase').textContent = g.isNight ? '🌙' : (h < 7 || h > 18.5) ? '🌅' : '☀️';
    const nw = $('nightwarn');
    if (!g.isNight && h > 18.6 && h < 20.3) { nw.textContent = '⚠ Скоро ночь — мертвецы полезут из земли'; nw.style.opacity = 1; }
    else if (g.isNight && (h > 20.3 && h < 21)) { nw.textContent = '☠ Мертвецы восстали'; nw.style.opacity = 1; }
    else if (h > 5.6 && h < 6.5) { nw.textContent = '☀ Рассвет — мертвецы горят на солнце'; nw.style.opacity = 1; }
    else nw.style.opacity = 0;
    const dirs = ['С', 'СЗ', 'З', 'ЮЗ', 'Ю', 'ЮВ', 'В', 'СВ'];
    let a = ((p.yaw % (Math.PI * 2)) + Math.PI * 2) % (Math.PI * 2);
    $('compass').textContent = '🧭 ' + dirs[Math.round(a / (Math.PI / 4)) % 8];
    this.drawMinimap();
  }

  setPrompt(html) {
    const el = $('prompt');
    if (!html) { el.style.display = 'none'; return; }
    el.innerHTML = html; el.style.display = 'block';
  }

  worldToMap(x, z, size) { return [(x + WORLD_SIZE / 2) / WORLD_SIZE * size, (z + WORLD_SIZE / 2) / WORLD_SIZE * size]; }

  drawMinimap() {
    const g = this.game, p = g.player, c = this.mini, S = 190, zoom = 3.2;
    const src = g.world.mapCanvas; const ms = src.width;
    const [px, py] = this.worldToMap(p.pos.x, p.pos.z, ms);
    c.save(); c.clearRect(0, 0, S, S);
    c.beginPath(); c.arc(S / 2, S / 2, S / 2, 0, Math.PI * 2); c.clip();
    c.fillStyle = '#134a5a'; c.fillRect(0, 0, S, S);
    const view = S / zoom;
    c.drawImage(src, px - view / 2, py - view / 2, view, view, 0, 0, S, S);
    const toMini = (x, z) => { const [mx, my] = this.worldToMap(x, z, ms); return [(mx - px) * zoom + S / 2, (my - py) * zoom + S / 2]; };
    c.font = '14px sans-serif'; c.textAlign = 'center'; c.textBaseline = 'middle';
    for (const m of g.world.monuments) { const [x, y] = toMini(m.x, m.z); if (x > -10 && x < S + 10 && y > -10 && y < S + 10) c.fillText(MON_ICONS[m.type], x, y); }
    for (const a of g.actors) {
      if (!a.alive || a.removed) continue;
      const d = a.distTo(p.pos); if (d > 70) continue;
      const [x, y] = toMini(a.pos.x, a.pos.z);
      c.fillStyle = a.faction === 'zombie' ? '#7aff4a' : a.faction === 'bandit' ? '#ff3a2a' : a.faction === 'trader' ? '#ffd36a' : '#ffffff';
      c.beginPath(); c.arc(x, y, a.faction === 'trader' ? 3.5 : 2.8, 0, Math.PI * 2); c.fill();
    }
    // игрок
    c.translate(S / 2, S / 2); c.rotate(-p.yaw);
    c.fillStyle = '#ffe080'; c.strokeStyle = '#000'; c.lineWidth = 1.5;
    c.beginPath(); c.moveTo(0, -8); c.lineTo(5.5, 6); c.lineTo(0, 3); c.lineTo(-5.5, 6); c.closePath(); c.fill(); c.stroke();
    c.restore();
    c.fillStyle = '#fff'; c.font = 'bold 12px sans-serif'; c.textAlign = 'center'; c.fillText('С', S / 2, 10);
  }

  drawBigMap() {
    const g = this.game, c = this.big, S = 700, src = g.world.mapCanvas;
    c.drawImage(src, 0, 0, S, S);
    c.strokeStyle = 'rgba(255,255,255,0.08)'; c.lineWidth = 1;
    for (let i = 0; i <= 10; i++) { c.beginPath(); c.moveTo(i * S / 10, 0); c.lineTo(i * S / 10, S); c.stroke(); c.beginPath(); c.moveTo(0, i * S / 10); c.lineTo(S, i * S / 10); c.stroke(); }
    c.textAlign = 'center'; c.textBaseline = 'middle';
    for (const m of g.world.monuments) {
      const [x, y] = this.worldToMap(m.x, m.z, S);
      c.font = '24px sans-serif'; c.fillText(MON_ICONS[m.type], x, y);
      c.font = 'bold 13px sans-serif'; c.fillStyle = m.type === 'bandit_base' ? '#ff8a7a' : '#fff';
      c.strokeStyle = '#000'; c.lineWidth = 3; c.strokeText(m.name, x, y + 22); c.fillText(m.name, x, y + 22);
      c.fillStyle = '#fff';
    }
    const p = g.player; const [x, y] = this.worldToMap(p.pos.x, p.pos.z, S);
    c.save(); c.translate(x, y); c.rotate(-p.yaw);
    c.fillStyle = '#ffe080'; c.strokeStyle = '#000'; c.lineWidth = 2;
    c.beginPath(); c.moveTo(0, -12); c.lineTo(8, 9); c.lineTo(0, 4); c.lineTo(-8, 9); c.closePath(); c.fill(); c.stroke();
    c.restore();
    c.font = 'bold 16px sans-serif'; c.fillStyle = '#fff'; c.fillText('С', S / 2, 14);
  }

  // ---------- Панели ----------
  openPanel(id) {
    this.closePanel(true);
    this.panel = id;
    $(id).classList.remove('hidden');
    document.exitPointerLock?.();
    $('click-resume').classList.add('hidden');
  }
  closePanel(silent = false) {
    if (!this.panel) return;
    $(this.panel).classList.add('hidden');
    const was = this.panel; this.panel = null; this.lootTarget = null; this.trader = null;
    if (!silent && was !== 'pause' && this.game.running) this.game.requestLock();
  }

  openInventory() { this.openPanel('inventory'); this.renderInventory(); }
  renderInventory() {
    const p = this.game.player;
    const grid = $('inv-items'); grid.innerHTML = '';
    const ids = Object.keys(p.inv).filter(id => p.inv[id] > 0);
    if (!ids.length) grid.innerHTML = '<p class="hint">Пусто</p>';
    for (const id of ids) {
      const it = ITEMS[id]; const d = document.createElement('div'); d.className = 'item';
      d.title = it.desc; d.innerHTML = `<div class="ic">${it.icon}</div><div class="nm">${it.name}</div><div class="ct">${p.inv[id]}</div>`;
      d.addEventListener('click', () => { if (it.use) { p.useItem(id); this.renderInventory(); } });
      grid.appendChild(d);
    }
    const wl = $('inv-weapons'); wl.innerHTML = '';
    for (const id of p.sortedWeapons()) {
      const def = WEAPONS[id]; const r = document.createElement('div'); r.className = 'row' + (p.weapon === id ? ' equipped' : '');
      r.innerHTML = `<span class="ic">${id === 'fists' ? '✊' : ITEMS[id].icon}</span><span class="nm">${def.name}<small>Урон ${def.damage}${def.pellets > 1 ? '×' + def.pellets : ''} · слот ${def.slot}</small></span>`;
      const b = document.createElement('button'); b.textContent = p.weapon === id ? 'В руках' : 'Взять';
      b.addEventListener('click', () => { p.setWeapon(id); this.renderInventory(); }); r.appendChild(b); wl.appendChild(r);
    }
    const g = this.game;
    $('inv-stats').innerHTML = `
      <div class="row"><span class="ic">🦺</span><span class="nm">Броня: ${p.armor ? 'надета (−35% урона)' : 'нет'}</span></div>
      <div class="row"><span class="ic">📅</span><span class="nm">Дней прожито: ${g.day - 1}</span></div>
      <div class="row"><span class="ic">🧟</span><span class="nm">Убито зомби: ${g.stats.zombies}</span></div>
      <div class="row"><span class="ic">💀</span><span class="nm">Убито бандитов: ${g.stats.bandits}</span></div>
      <div class="row"><span class="ic">🤝</span><span class="nm">Спасено жителей: ${g.stats.rescued}</span></div>`;
  }

  openLoot(cont) {
    this.openPanel('loot'); this.lootTarget = cont; audio.open();
    $('loot-title').textContent = cont.name; this.renderLoot();
  }
  renderLoot() {
    const cont = this.lootTarget; if (!cont) return;
    const list = $('loot-items'); list.innerHTML = '';
    const ids = Object.keys(cont.items).filter(id => cont.items[id] > 0);
    if (!ids.length) { list.innerHTML = '<p class="hint">Пусто</p>'; }
    for (const id of ids) {
      const it = ITEMS[id]; const r = document.createElement('div'); r.className = 'row';
      r.innerHTML = `<span class="ic">${it.icon}</span><span class="nm">${it.name}<small>${it.desc}</small></span><span class="pr">×${cont.items[id]}</span>`;
      const b = document.createElement('button'); b.textContent = 'Взять';
      b.addEventListener('click', () => { this.takeLoot(id); this.renderLoot(); });
      r.appendChild(b); list.appendChild(r);
    }
  }
  takeLoot(id) {
    const cont = this.lootTarget; const n = cont.items[id]; if (!n) return;
    this.game.player.give(id, n); delete cont.items[id];
    if (id === 'scrap') audio.coin(); else audio.pickup();
    this.message(`+${n} ${ITEMS[id].name}`, 'good');
    this.game.onContainerChanged(cont);
  }
  lootAll() {
    const cont = this.lootTarget; if (!cont) return;
    for (const id of Object.keys(cont.items)) this.takeLoot(id);
    this.closePanel();
  }

  openTrade(trader) {
    this.openPanel('trade'); this.trader = trader;
    const shop = SHOPS[trader.shop];
    $('trade-title').textContent = shop.title; $('trade-greet').textContent = '«' + shop.greet + '»';
    this.renderTrade();
  }
  renderTrade() {
    const p = this.game.player; const shop = SHOPS[this.trader.shop];
    $('trade-scrap').textContent = p.count('scrap');
    const buy = $('trade-buy'); buy.innerHTML = '';
    for (const [id, n] of shop.stock) {
      const it = ITEMS[id]; const price = priceOf(id, n);
      const owned = it.weapon && p.weapons.includes(id);
      const r = document.createElement('div'); r.className = 'row';
      r.innerHTML = `<span class="ic">${it.icon}</span><span class="nm">${it.name}${n > 1 ? ' ×' + n : ''}<small>${it.desc}</small></span><span class="pr">⚙️${price}</span>`;
      const b = document.createElement('button'); b.textContent = owned ? 'Есть' : 'Купить';
      b.disabled = owned || p.count('scrap') < price;
      b.addEventListener('click', () => {
        if (p.count('scrap') < price) return;
        p.take('scrap', price); p.give(id, n, true); audio.coin();
        this.message(`Куплено: ${it.name}${n > 1 ? ' ×' + n : ''}`, 'good');
        this.renderTrade();
      });
      r.appendChild(b); buy.appendChild(r);
    }
    const sell = $('trade-sell'); sell.innerHTML = '';
    const ids = Object.keys(p.inv).filter(id => id !== 'scrap' && p.inv[id] > 0);
    if (!ids.length) sell.innerHTML = '<p class="hint">Нечего продать</p>';
    for (const id of ids) {
      const it = ITEMS[id]; const unit = it.ammo ? Math.min(p.inv[id], 5) : 1; const price = sellPriceOf(id, unit);
      const r = document.createElement('div'); r.className = 'row';
      r.innerHTML = `<span class="ic">${it.icon}</span><span class="nm">${it.name} ×${unit}<small>в наличии: ${p.inv[id]}</small></span><span class="pr">⚙️${price}</span>`;
      const b = document.createElement('button'); b.textContent = 'Продать';
      b.addEventListener('click', () => { if (p.take(id, unit)) { p.give('scrap', price); audio.coin(); this.renderTrade(); } });
      r.appendChild(b); sell.appendChild(r);
    }
  }

  openMap() { this.openPanel('mapscreen'); this.drawBigMap(); }
}
