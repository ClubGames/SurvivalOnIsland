"""Обработка иконок: art/icons_src/*.png|jpg (картинки на светлом фоне) -> assets/icons/<id>.png (128x128, прозрачный фон)
и общий лист art/icons_sheet.png (сетка 8x5 по 128 px) для справки.

Запуск: python art/build_icons.py   (нужны pillow, numpy, scipy)
Фон удаляется заливкой от краёв картинки: у иконок толстая тёмная обводка, поэтому заливка до неё не доходит.
"""
import os
import sys

import numpy as np
from PIL import Image, ImageFilter
from scipy import ndimage

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "art", "icons_src")
OUT = os.path.join(ROOT, "assets", "icons")
SHEET = os.path.join(ROOT, "art", "icons_sheet.png")
CELL = 128
WORK = 512

# порядок ячеек листа (8 x 5)
ORDER = [
    "fists", "club", "machete", "pistol", "shotgun", "rifle", "ammo_pistol", "ammo_shell",
    "ammo_rifle", "bandage", "medkit", "canned", "coconut", "berries", "fish", "water",
    "scrap", "armor", "rope", "gears", "watch", "ui_health", "ui_food", "ui_thirst",
    "ui_stamina", "ui_day", "ui_night", "ui_save", "ui_close", "ui_dice", "map_wreck", "map_village",
    "map_bandit_base", "map_lighthouse", "map_radio", "map_military", "map_ruins", "map_plane", "map_player", "chest",
    # предметы для добычи и крафта
    "wood", "stones", "metal_ore", "sulfur_ore", "metal_frag", "sulfur", "charcoal", "gunpowder", "cloth",
    "pipe", "spring", "rock", "stone_hatchet", "stone_pickaxe", "hatchet", "pickaxe",
    "burlap_hood", "burlap_shirt", "burlap_pants", "helmet", "wood_armor", "box", "furnace", "workbench1", "workbench2",
    "mushroom",
    # строительство
    "building_plan", "hammer", "door_wood", "lock", "b_foundation", "b_wall", "b_doorway", "b_window", "b_floor", "b_stairs",
    # спальные места
    "sleeping_bag", "bed",
    # лук, стрелы, меч
    "bow", "arrow", "sword",
    # животные, рыбалка, костёр
    "raw_fish", "raw_meat", "cooked_meat", "hide", "fishing_rod", "campfire", "hide_vest", "quiver",
    # факел и часы
    "torch", "wristwatch",
    # колючки и контейнеры
    "wall_spikes", "cont_barrel", "cont_crate", "cont_chest", "cont_military",
    # ключ-карты монументов
    "keycard_green", "keycard_blue", "keycard_red",
    # фонарик, обвесы на оружие, кейс и элитный ящик
    "flashlight", "att_silencer", "att_laser", "att_flashlight", "att_holo", "att_extmag", "cont_case", "cont_elite",
    # шкаф строителя
    "cupboard",
    # 0.18: еда биомов, разделка, топливо, светильники, одежда из шкур
    "banana", "cactus_fruit", "pine_nuts", "herbs", "fish_meat", "fat", "resin", "turpentine", "lamp_oil",
    "oil_lamp", "wall_lamp", "hide_hood", "hide_pants",
    # 0.20: лодки, бочка для дождя, радиолампы (сюжет), островок на карте
    "raft", "motor_boat", "rain_barrel", "radio_tubes", "map_islet",
    # 0.22: фермерство — семена, урожай, блюда, удобрения, ведро, грядка и компостер
    "seed_potato", "seed_corn", "seed_pumpkin", "seed_berry", "seed_cotton", "seed_flax", "seed_herbs",
    "seed_healberry", "seed_sweetcorn", "seed_silkcotton", "potato", "corn", "pumpkin", "flax_fiber", "heal_berry", "sweet_corn",
    "baked_potato", "grilled_corn", "baked_pumpkin", "veg_stew", "pumpkin_soup", "corn_bread", "berry_mors",
    "compost", "manure", "bucket", "bucket_fresh", "bucket_salt", "planter", "composter",
    # 0.28: транспорт и нефть
    "crude_oil", "gasoline", "engine", "motorbike", "car", "refinery", "pumpjack",
    # 0.31: подводный мир
    "pearl", "coral", "seaweed", "flippers", "diving_mask", "pearl_necklace", "ui_air",
    # 0.32: детали и заготовки
    "planks", "nails", "tanned_leather", "glue", "metal_sheet", "wire", "blade", "glass", "battery", "circuit",
    # 0.33: пещеры
    "crystal", "glow_mushroom", "cave_fish", "lens", "crystal_lamp", "map_cave", "map_grotto",
    # 0.35: редкие находки в глубине пещер
    "fossil", "metal_nugget", "ancient_idol",
    # 0.36: редактор персонажа
    "mirror",
]


def cut(path: str) -> Image.Image:
    im = Image.open(path).convert("RGB")
    if im.width != im.height:
        # широкие картинки дополняем белым до квадрата, чтобы не сплющить
        side = max(im.size)
        sq = Image.new("RGB", (side, side), (255, 255, 255))
        sq.paste(im, ((side - im.width) // 2, (side - im.height) // 2))
        im = sq
    im = im.resize((WORK, WORK), Image.LANCZOS)
    a = np.asarray(im).astype(np.int16)
    border = np.concatenate([a[0], a[-1], a[:, 0], a[:, -1]])
    bg = np.median(border, axis=0)
    dist = np.abs(a - bg).max(axis=2)
    cand = dist < 34
    lab, _ = ndimage.label(cand)
    edge = np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))
    edge = edge[edge != 0]
    bgmask = np.isin(lab, edge)
    # замкнутые «окошки» фона внутри контура (петля ремня, спусковая скоба): ровные по цвету и почти как фон
    strict = dist < 16
    lab_s, n_s = ndimage.label(strict & ~bgmask)
    for i in range(1, n_s + 1):
        reg = lab_s == i
        cnt = int(reg.sum())
        if cnt < 30:
            continue
        px = a[reg]
        if px.std(axis=0).max() < 4.0 and dist[reg].mean() < 9.0:
            bgmask |= ndimage.binary_dilation(reg, iterations=1) & cand
    fg = ~bgmask
    # мелкие дырки внутри предмета (блики того же цвета, что фон) остаются непрозрачными — они не связаны с краем.
    # убираем светлую кайму: сжимаем маску на 1 px и сглаживаем край
    fg = ndimage.binary_erosion(fg, iterations=1)
    fg = ndimage.binary_opening(fg, iterations=1)
    # оставляем только заметные куски (без пылинок)
    lab2, n2 = ndimage.label(fg)
    if n2 > 1:
        sizes = ndimage.sum(fg, lab2, range(1, n2 + 1))
        keep = [i + 1 for i, s in enumerate(sizes) if s >= max(60, sizes.max() * 0.01)]
        fg = np.isin(lab2, keep)
    alpha = Image.fromarray((fg * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.7))
    rgba = im.copy()
    rgba.putalpha(alpha)
    bbox = alpha.point(lambda v: 255 if v > 24 else 0).getbbox()
    if bbox is None:
        raise RuntimeError("пустая иконка: " + path)
    rgba = rgba.crop(bbox)
    # вписываем в квадрат с полями
    side = int(max(rgba.size) * 1.1)
    sq = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    sq.paste(rgba, ((side - rgba.width) // 2, (side - rgba.height) // 2), rgba)
    return sq.resize((CELL, CELL), Image.LANCZOS)


def src_of(name: str):
    for ext in (".png", ".jpg"):
        f = os.path.join(SRC, name + ext)
        if os.path.exists(f):
            return f
    return None


def shrink_sources() -> None:
    """Сгенерированные картинки (PNG 1024+) ужимаются до 512 px JPEG — обработка всё равно идёт в 512."""
    for f in os.listdir(SRC):
        if f.endswith(".png"):
            path = os.path.join(SRC, f)
            im = Image.open(path).convert("RGB")
            if im.width != im.height:
                # широкие картинки сначала дополняем белым до квадрата: раньше они сплющивались (ключ-карты)
                side = max(im.size)
                sq = Image.new("RGB", (side, side), (255, 255, 255))
                sq.paste(im, ((side - im.width) // 2, (side - im.height) // 2))
                im = sq
            im.resize((WORK, WORK), Image.LANCZOS).save(path[:-4] + ".jpg", quality=93)
            os.remove(path)


def main() -> None:
    os.makedirs(OUT, exist_ok=True)
    only = set(sys.argv[1:])
    sheet = Image.new("RGBA", (CELL * 8, CELL * ((len(ORDER) + 7) // 8)), (0, 0, 0, 0))
    missing = []
    for k, name in enumerate(ORDER):
        src = src_of(name)
        dst = os.path.join(OUT, name + ".png")
        if src and (not only or name in only or not os.path.exists(dst)):
            cut(src).save(dst, optimize=True)
        if os.path.exists(dst):
            sheet.paste(Image.open(dst).convert("RGBA"), ((k % 8) * CELL, (k // 8) * CELL))
        else:
            missing.append(name)
    sheet.save(SHEET, optimize=True)
    shrink_sources()
    print("готово: %d/%d" % (len(ORDER) - len(missing), len(ORDER)))
    if missing:
        print("нет исходников:", ", ".join(missing))


if __name__ == "__main__":
    main()
