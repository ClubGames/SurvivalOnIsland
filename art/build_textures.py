"""Текстуры материалов: art/tex_src/<имя>.jpg (сгенерированные картинки 1024x1024)
-> assets/textures/<имя>.jpg (бесшовная, средний цвет подогнан под палитру игры)
 + assets/textures/<имя>_n.jpg (карта нормалей из яркости).

Запуск: python art/build_textures.py [имена]   (нужны pillow, numpy, scipy)
Бесшовность: картинка смешивается со своей копией, сдвинутой на полпериода узора
(период ищется автокорреляцией, чтобы доски и ряды кирпичей совпадали), смешивание — только у краёв.
"""
import os
import sys

import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "art", "tex_src")
OUT = os.path.join(ROOT, "assets", "textures")
SIZE = 1024

# средний цвет (sRGB 0..1) — как у прежних процедурных текстур, чтобы оттенки материалов в игре не уехали;
# normal — сила карты нормалей; band — ширина зоны смешивания у края (доля размера)
SPEC = {
    "grass": {"mean": (0.33, 0.47, 0.19), "normal": 2.0, "band": 0.22},
    "sand": {"mean": (0.83, 0.75, 0.55), "normal": 1.6, "band": 0.22},
    "rock": {"mean": (0.45, 0.43, 0.41), "normal": 4.0, "band": 0.22},
    "bark": {"mean": (0.31, 0.22, 0.15), "normal": 4.5, "band": 0.14},
    "planks": {"mean": (0.38, 0.26, 0.16), "normal": 3.0, "band": 0.1},
    "brick": {"mean": (0.46, 0.28, 0.21), "normal": 3.5, "band": 0.1},
    "concrete": {"mean": (0.58, 0.57, 0.54), "normal": 2.2, "band": 0.22},
    "rust": {"mean": (0.54, 0.32, 0.17), "normal": 2.5, "band": 0.2},
    # 0.18.1: ткань, мешковина, металл и солома — вместо процедурных (средний цвет как у них: материалы их подкрашивают),
    # кожа шкур и кожица кактуса — новые
    "cloth": {"mean": (0.68, 0.68, 0.68), "normal": 1.2, "band": 0.22},
    "canvas": {"mean": (0.56, 0.49, 0.36), "normal": 2.5, "band": 0.12},
    "metal": {"mean": (0.43, 0.45, 0.48), "normal": 1.6, "band": 0.22},
    "thatch": {"mean": (0.56, 0.45, 0.25), "normal": 3.0, "band": 0.14},
    "leather": {"mean": (0.43, 0.29, 0.18), "normal": 2.2, "band": 0.2},
    "cactus": {"mean": (0.33, 0.5, 0.26), "normal": 3.0, "band": 0.12},
    # 0.21: снег для рельефа (снега, вершины гор) и замена последних процедурных: ящики, бревенчатый частокол,
    # мешки с песком, листва. Ящики — целая грань (не бесшовная): обрезается по краю ящика
    "snow": {"mean": (0.9, 0.92, 0.95), "normal": 1.4, "band": 0.22},
    "crate": {"mean": (0.48, 0.34, 0.19), "normal": 2.5, "band": 0.0, "face": True},
    "military": {"mean": (0.33, 0.34, 0.23), "normal": 2.0, "band": 0.0, "face": True},
    "logwall": {"mean": (0.31, 0.21, 0.13), "normal": 4.0, "band": 0.1},
    "sandbag": {"mean": (0.47, 0.42, 0.3), "normal": 3.5, "band": 0.1},
    "leaves": {"mean": (0.27, 0.47, 0.17), "normal": 2.5, "band": 0.2},
}


def period(profile: np.ndarray, n: int) -> int:
    """Сдвиг около n/2, кратный периоду узора (по автокорреляции профиля яркости)."""
    p = profile - profile.mean()
    ac = np.correlate(np.concatenate([p, p]), p, mode="valid")[:n]
    best, best_v = n // 2, -1e18
    for s in range(n // 2 - n // 6, n // 2 + n // 6):
        if ac[s] > best_v:
            best, best_v = s, ac[s]
    return best


def seamless(a: np.ndarray, band: float) -> np.ndarray:
    n = a.shape[0]
    lum = a.mean(axis=2)
    sy = period(lum.mean(axis=1), n)
    sx = period(lum.mean(axis=0), n)
    rolled = np.roll(np.roll(a, sy, axis=0), sx, axis=1)
    b = max(8, int(n * band))
    d = np.minimum(np.arange(n), n - 1 - np.arange(n)).astype(np.float32)
    w1 = np.clip(d / b, 0.0, 1.0)
    w1 = w1 * w1 * (3 - 2 * w1)
    w = np.minimum(w1[:, None], w1[None, :])[..., None]
    return a * w + rolled * (1 - w)


def normal_map(a: np.ndarray, strength: float) -> np.ndarray:
    h = a @ np.array([0.299, 0.587, 0.114], dtype=np.float32)
    h = ndimage.gaussian_filter(h, 1.2, mode="wrap")
    dx = ndimage.sobel(h, axis=1, mode="wrap") / 8.0
    dy = ndimage.sobel(h, axis=0, mode="wrap") / 8.0
    nx = -dx * strength * 4.0
    ny = dy * strength * 4.0
    nz = np.ones_like(nx)
    ln = np.sqrt(nx * nx + ny * ny + nz * nz)
    nrm = np.stack([nx / ln, ny / ln, nz / ln], axis=2)
    return (nrm * 0.5 + 0.5) * 255.0


def build(name: str) -> None:
    spec = SPEC[name]
    im = Image.open(os.path.join(SRC, name + ".jpg")).convert("RGB")
    if im.width != im.height:
        # широкие картинки обрезаем по центру до квадрата, чтобы узор не растянулся
        m = min(im.size)
        im = im.crop(((im.width - m) // 2, (im.height - m) // 2, (im.width - m) // 2 + m, (im.height - m) // 2 + m))
    if spec.get("face"):
        # грань ящика на белом фоне: обрезаем по самому ящику
        g = np.asarray(im.convert("L")).astype(np.float32)
        ys, xs = np.where(g < 225)
        im = im.crop((int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1))
    im = im.resize((SIZE, SIZE), Image.LANCZOS)
    a = np.asarray(im).astype(np.float32) / 255.0
    if not spec.get("face"):
        a = seamless(a, spec["band"])
    mean = a.reshape(-1, 3).mean(axis=0)
    a = np.clip(a * (np.array(spec["mean"]) / np.maximum(mean, 1e-3)), 0.0, 1.0)
    os.makedirs(OUT, exist_ok=True)
    Image.fromarray((a * 255.0).astype(np.uint8)).save(os.path.join(OUT, name + ".jpg"), quality=88)
    n = normal_map(a, spec["normal"])
    Image.fromarray(n.astype(np.uint8)).resize((SIZE // 2, SIZE // 2), Image.LANCZOS).save(os.path.join(OUT, name + "_n.jpg"), quality=92)
    print("готово:", name)


if __name__ == "__main__":
    names = sys.argv[1:] or list(SPEC)
    for nm in names:
        build(nm)
