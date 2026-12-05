"""Иконки-варианты, полученные перекраской готовых исходников (пока для них нет своих картинок).
Запуск: python art/derive_icons.py && python art/build_icons.py hatchet pickaxe workbench2 charcoal sulfur box
"""
import os
import shutil

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "art", "icons_src")


def load(name):
    return np.asarray(Image.open(os.path.join(SRC, name + ".jpg")).convert("RGB")).astype(np.float32) / 255.0


def save(a, name):
    Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)).save(os.path.join(SRC, name + ".jpg"), quality=95)


def masks(a):
    mx, mn = a.max(axis=2), a.min(axis=2)
    sat = (mx - mn) / np.maximum(mx, 1e-4)
    bg = (mn > 0.93)                      # белый фон не трогаем
    return mx, sat, bg


def steel(src, dst):
    """Серый камень -> блестящая сталь (рукоять и верёвка остаются)."""
    a = load(src)
    lum, sat, bg = masks(a)
    m = (sat < 0.16) & ~bg & (lum > 0.12)
    l = a.mean(axis=2)
    l2 = np.clip((l - 0.35) * 1.7 + 0.5, 0, 1) ** 0.9
    col = np.stack([l2 * 0.86, l2 * 0.92, l2 * 1.0], axis=2)
    out = a.copy()
    out[m] = col[m]
    save(out, dst)


def metal_bench(src, dst):
    """Дерево -> окрашенный металл."""
    a = load(src)
    lum, sat, bg = masks(a)
    m = ~bg & (sat > 0.15)
    l = a.mean(axis=2)
    l2 = np.clip(l * 1.25, 0, 1)
    col = np.stack([l2 * 0.62, l2 * 0.7, l2 * 0.78], axis=2)
    out = a.copy()
    out[m] = col[m]
    save(out, dst)


def char(src, dst):
    """Дрова -> обугленные поленья с тлеющими краями."""
    a = load(src)
    lum, sat, bg = masks(a)
    m = ~bg
    l = a.mean(axis=2)
    dark = np.stack([l * 0.28, l * 0.26, l * 0.25], axis=2)
    ember = np.clip((l - 0.55) * 2.5, 0, 1)[..., None] * np.array([1.0, 0.45, 0.1])
    out = a.copy()
    out[m] = (dark + ember * 0.6)[m]
    save(out, dst)


def tint(src, dst, rgb, keep_bg=True):
    """Перекраска в цвет rgb с сохранением светотени."""
    a = load(src)
    lum, sat, bg = masks(a)
    m = ~bg & (lum > 0.1)
    l = a.mean(axis=2)
    l2 = np.clip(l * 1.15, 0, 1)
    col = l2[..., None] * np.array(rgb)
    out = a.copy()
    out[m] = col[m]
    save(out, dst)


steel("stone_hatchet", "hatchet")
steel("stone_pickaxe", "pickaxe")
metal_bench("workbench1", "workbench2")
char("wood", "charcoal")
tint("metal_frag", "sulfur", (1.0, 0.86, 0.22))
shutil.copy(os.path.join(SRC, "chest.jpg"), os.path.join(SRC, "box.jpg"))
print("ok")
