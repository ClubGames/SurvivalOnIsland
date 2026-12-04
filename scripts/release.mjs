// Копирует собранную игру в папку game/ — её можно запускать двойным кликом
import { mkdirSync, copyFileSync, statSync } from 'node:fs';
mkdirSync('game', { recursive: true });
copyFileSync('dist/index.html', 'game/SurvivalOnIsland.html');
console.log(`game/SurvivalOnIsland.html готов (${(statSync('game/SurvivalOnIsland.html').size / 1024).toFixed(0)} КБ)`);
