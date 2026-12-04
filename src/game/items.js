// Предметы, оружие, таблицы лута, ассортимент торговцев

export const ITEMS = {
  scrap:      { name: 'Ржавые компоненты', icon: '⚙️', desc: 'Главная валюта острова.', stack: true },
  bandage:    { name: 'Бинт', icon: '🩹', desc: 'Восстанавливает 25 здоровья.', use: { hp: 25 }, price: 6 },
  medkit:     { name: 'Аптечка', icon: '💊', desc: 'Восстанавливает 70 здоровья.', use: { hp: 70 }, price: 30 },
  canned:     { name: 'Консервы', icon: '🥫', desc: 'Сытость +40.', use: { food: 40 }, price: 8 },
  coconut:    { name: 'Кокос', icon: '🥥', desc: 'Сытость +12, жажда +15.', use: { food: 12, water: 15 }, price: 3 },
  berries:    { name: 'Ягоды', icon: '🍒', desc: 'Сытость +8, жажда +4.', use: { food: 8, water: 4 }, price: 2 },
  fish:       { name: 'Жареная рыба', icon: '🐟', desc: 'Сытость +35.', use: { food: 35 }, price: 7 },
  water:      { name: 'Бутылка воды', icon: '💧', desc: 'Жажда +45.', use: { water: 45 }, price: 5 },
  ammo_pistol:{ name: 'Патроны (пистолет)', icon: '🔸', desc: 'Для самодельного пистолета.', price: 1.2, ammo: true },
  ammo_shell: { name: 'Дробь', icon: '🔴', desc: 'Для двустволки.', price: 2.5, ammo: true },
  ammo_rifle: { name: 'Патроны (винтовка)', icon: '🔶', desc: 'Для винтовки.', price: 2.5, ammo: true },
  armor:      { name: 'Самодельная броня', icon: '🦺', desc: 'Снижает урон на 35%. Надевается автоматически.', price: 120 },
  rope:       { name: 'Верёвка', icon: '🪢', desc: 'Пригодится в хозяйстве. Ценится у жителей.', price: 6 },
  gears:      { name: 'Шестерёнки', icon: '🔩', desc: 'Старый механизм. Можно продать.', price: 10 },
  watch:      { name: 'Золотые часы', icon: '⌚', desc: 'Ценная вещь. Можно продать.', price: 35 },
  // оружие (предметы-оружие)
  club:       { name: 'Дубина', icon: '🏏', desc: 'Палка с ржавыми гвоздями.', weapon: true, price: 15 },
  machete:    { name: 'Мачете', icon: '🔪', desc: 'Быстрое и смертоносное.', weapon: true, price: 45 },
  pistol:     { name: 'Самодельный пистолет', icon: '🔫', desc: 'Ненадёжный, но стреляет.', weapon: true, price: 90 },
  shotgun:    { name: 'Двустволка', icon: '💥', desc: 'Разносит всё вблизи.', weapon: true, price: 170 },
  rifle:      { name: 'Винтовка', icon: '🎯', desc: 'Точная и дальнобойная.', weapon: true, price: 280 },
};

export const WEAPONS = {
  fists:   { name: 'Кулаки', melee: true, damage: 9, range: 2.0, rate: 0.5, slot: 1 },
  club:    { name: 'Дубина', melee: true, damage: 24, range: 2.5, rate: 0.75, slot: 2 },
  machete: { name: 'Мачете', melee: true, damage: 38, range: 2.6, rate: 0.55, slot: 3 },
  pistol:  { name: 'Самодельный пистолет', melee: false, damage: 28, range: 80, rate: 0.35, mag: 8, reload: 1.6, ammo: 'ammo_pistol', spread: 0.02, pellets: 1, slot: 4 },
  shotgun: { name: 'Двустволка', melee: false, damage: 16, range: 30, rate: 0.9, mag: 2, reload: 2.2, ammo: 'ammo_shell', spread: 0.09, pellets: 8, slot: 5 },
  rifle:   { name: 'Винтовка', melee: false, damage: 70, range: 200, rate: 1.1, mag: 5, reload: 2.5, ammo: 'ammo_rifle', spread: 0.004, pellets: 1, slot: 6 },
};

// Таблицы лута: [id, вес, мин, макс]
const TABLES = {
  common: [
    ['bandage', 10, 1, 2], ['canned', 10, 1, 2], ['water', 10, 1, 2], ['rope', 6, 1, 2], ['gears', 5, 1, 1],
    ['ammo_pistol', 6, 4, 10], ['ammo_shell', 3, 2, 5], ['club', 3, 1, 1], ['berries', 4, 2, 4],
  ],
  rare: [
    ['medkit', 8, 1, 1], ['ammo_pistol', 10, 8, 16], ['ammo_shell', 8, 4, 8], ['ammo_rifle', 6, 4, 10],
    ['machete', 4, 1, 1], ['pistol', 4, 1, 1], ['shotgun', 2, 1, 1], ['rifle', 1, 1, 1], ['watch', 4, 1, 1], ['armor', 2, 1, 1],
  ],
  bandit: [
    ['ammo_pistol', 10, 3, 9], ['ammo_shell', 5, 2, 4], ['bandage', 8, 1, 2], ['canned', 6, 1, 1], ['water', 6, 1, 1],
    ['rope', 6, 1, 2], ['watch', 2, 1, 1], ['machete', 1, 1, 1], ['pistol', 1, 1, 1],
  ],
};

function rollTable(t, rng) {
  const tot = t.reduce((s, e) => s + e[1], 0);
  let r = rng() * tot;
  for (const e of t) { r -= e[1]; if (r <= 0) return [e[0], e[2] + Math.floor(rng() * (e[3] - e[2] + 1))]; }
  const e = t[0]; return [e[0], e[2]];
}

export function rollLoot(kind, rng = Math.random) {
  const items = {};
  const add = (id, n) => { items[id] = (items[id] || 0) + n; };
  if (kind === 'wood') {
    add('scrap', 3 + Math.floor(rng() * 9));
    const n = 1 + Math.floor(rng() * 2.4);
    for (let i = 0; i < n; i++) add(...rollTable(TABLES.common, rng));
  } else if (kind === 'barrel') {
    add('scrap', 2 + Math.floor(rng() * 6));
    if (rng() < 0.35) add(...rollTable(TABLES.common, rng));
  } else if (kind === 'military') {
    add('scrap', 10 + Math.floor(rng() * 18));
    add(...rollTable(TABLES.rare, rng));
    if (rng() < 0.6) add(...rollTable(TABLES.rare, rng));
    add(...rollTable(TABLES.common, rng));
  } else if (kind === 'bandit') {
    add('scrap', 2 + Math.floor(rng() * 9));
    if (rng() < 0.8) add(...rollTable(TABLES.bandit, rng));
  } else if (kind === 'zombie') {
    if (rng() < 0.35) add('scrap', 1 + Math.floor(rng() * 3));
  } else if (kind === 'wreck') {
    add('scrap', 5); add('club', 1); add('bandage', 2); add('water', 1); add('canned', 1);
  }
  return items;
}

// Ассортимент торговцев: [id, количество за покупку]
export const SHOPS = {
  weapons: { title: 'Оружейник', greet: 'Железо не врёт, друг. Компоненты есть?', stock: [['club', 1], ['machete', 1], ['pistol', 1], ['shotgun', 1], ['rifle', 1], ['ammo_pistol', 10], ['ammo_shell', 6], ['ammo_rifle', 5], ['armor', 1]] },
  medic:   { title: 'Знахарка', greet: 'Опять ранен? Садись, подлатаем.', stock: [['bandage', 1], ['medkit', 1], ['water', 1]] },
  food:    { title: 'Рыбак', greet: 'Свежий улов! Ну... почти свежий.', stock: [['fish', 1], ['canned', 1], ['coconut', 1], ['water', 1], ['rope', 1]] },
};

export function priceOf(id, count = 1) { return Math.max(1, Math.round((ITEMS[id].price || 1) * count)); }
export function sellPriceOf(id, count = 1) { return Math.max(1, Math.floor((ITEMS[id].price || 1) * count * 0.4)); }
