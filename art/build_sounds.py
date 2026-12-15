#!/usr/bin/env python3
"""Сборка реальных звуков игры в sounds/*.ogg из открытых библиотек (CC0 / CC BY 4.0).

Источники качаются через GitHub API (gh), режутся по первому событию, сводятся в моно,
нормализуются и кодируются в Ogg Vorbis. Повторный запуск берёт файлы из кэша.
Лицензии и авторы — в sounds/CREDITS.md.

    python3 art/build_sounds.py            # всё
    python3 art/build_sounds.py pistol eat # только эти
"""
import os, subprocess, sys, urllib.parse
import numpy as np
import soundfile as sf
from scipy.signal import resample_poly, butter, sosfilt

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "sounds")
CACHE = "/tmp/sndcache"
SR = 44100

SK = "blkpanfa/sidekick-sounds"                 # CC0: Free Firearm Sound Library, Medieval SFX
FF = "buddingmonkey/FreeFirearmsSFXLibrary"     # CC0: исходные дорожки (перезарядка, затворы)
META = "facebookincubator/Meta-open-sound"      # CC BY 4.0: Oculus Audio Pack 01
KEN = "Boyquotes/kenney-impact-sounds-for-godot"  # CC0: Kenney Impact Sounds
OGA6 = "zuujis-cc0/opengameart-sound-effect-6"  # CC0 (OpenGameArt)
OGA5 = "zuujis-cc0/opengameart-sound-effect-5"
OGA8 = "zuujis-cc0/opengameart-sound-effect-8"


def meta(n):
    return (META, "corpora/oculus-audio-pack/ogg/%s.ogg" % n)


def ken(n):
    return (KEN, "addons/kenney impact sounds/%s.ogg" % n)


def fetch(src):
    repo, path = src
    fn = os.path.join(CACHE, repo.replace("/", "_") + "__" + path.replace("/", "_").replace(" ", "_"))
    if not os.path.exists(fn) or os.path.getsize(fn) < 100:
        os.makedirs(CACHE, exist_ok=True)
        url = "repos/%s/contents/%s" % (repo, urllib.parse.quote(path))
        with open(fn, "wb") as f:
            subprocess.run(["gh", "api", "-H", "Accept: application/vnd.github.raw", url], stdout=f, check=True)
    return fn


def load(src, ch=None):
    x, sr = sf.read(fetch(src), dtype="float32", always_2d=True)
    x = x[:, ch] if ch is not None else x.mean(axis=1)
    if sr != SR:
        g = np.gcd(int(sr), SR)
        x = resample_poly(x, SR // g, int(sr) // g).astype(np.float32)
    return x - np.mean(x)


def env(x, win=0.01):
    n = max(1, int(win * SR))
    return np.sqrt(np.convolve(x * x, np.ones(n) / n, mode="same"))


def events(x, thr=0.12, gap=0.12, floor=0.02):
    """Отрезки «событий»: начало — где огибающая выше thr*пик, конец — где ниже floor*пик дольше gap."""
    e = env(x, 0.005)
    pk = e.max() + 1e-9
    out, i, n = [], 0, len(x)
    g = int(gap * SR)
    while i < n:
        hit = np.nonzero(e[i:] > thr * pk)[0]
        if len(hit) == 0:
            break
        s = i + hit[0]
        # откатываемся к началу атаки
        while s > 0 and e[s - 1] > floor * pk * 0.5 and e[s - 1] < e[s] + 1e-9:
            s -= 1
        j = s
        quiet = 0
        while j < n:
            if e[j] < floor * pk:
                quiet += 1
                if quiet >= g:
                    break
            else:
                quiet = 0
            j += 1
        out.append((max(0, s - int(0.004 * SR)), min(n, j - quiet + int(0.03 * SR))))
        i = j
    return out


def ev(x, k=0, **kw):
    es = events(x, **kw)
    if k == "long":
        s, e = max(es, key=lambda q: q[1] - q[0])
        return x[s:e]
    s, e = es[min(k, len(es) - 1)]
    return x[s:e]


def trim(x, db=-45.0, maxlen=None, fade=0.05):
    e = env(x, 0.01)
    pk = e.max() + 1e-9
    on = np.nonzero(e > pk * 10 ** (db / 20))[0]
    if len(on):
        x = x[max(0, on[0] - int(0.003 * SR)): on[-1] + int(0.02 * SR)]
    if maxlen:
        x = x[: int(maxlen * SR)]
    return fade_out(x, fade)


def fade_out(x, t):
    n = min(len(x), int(t * SR))
    if n > 1:
        x = x.copy()
        x[-n:] *= np.linspace(1, 0, n) ** 2
    return x


def fade_in(x, t=0.003):
    n = min(len(x), int(t * SR))
    if n > 1:
        x = x.copy()
        x[:n] *= np.linspace(0, 1, n)
    return x


def norm(x, peak):
    return (x / (np.abs(x).max() + 1e-9) * peak).astype(np.float32)


def pitch(x, f):
    """f>1 — выше и короче (как ускорение плёнки)."""
    a, b = 100, int(round(100 * f))
    g = np.gcd(a, b)
    return resample_poly(x, a // g, b // g).astype(np.float32)


def lp(x, hz):
    return sosfilt(butter(2, hz, "low", fs=SR, output="sos"), x).astype(np.float32)


def hp(x, hz):
    return sosfilt(butter(2, hz, "high", fs=SR, output="sos"), x).astype(np.float32)


def seq(parts):
    """[(t, x, gain)] → микс по времени."""
    n = max(int(t * SR) + len(x) for t, x, _ in parts)
    out = np.zeros(n, np.float32)
    for t, x, gn in parts:
        s = int(t * SR)
        out[s: s + len(x)] += x * gn
    return out


def loop_xfade(x, t=0.4):
    n = int(t * SR)
    y = x[n:].copy()
    k = np.linspace(0, 1, n)
    y[-n:] = y[-n:] * (1 - k) + x[:n] * k
    return y


def write(name, x, peak=0.9, q=0.45):
    x = fade_in(norm(x, peak))
    os.makedirs(OUT, exist_ok=True)
    fn = os.path.join(OUT, name + ".ogg")
    # длинные файлы пишем кусками: libsndfile падает на больших блоках Vorbis
    with sf.SoundFile(fn, "w", SR, 1, format="OGG", subtype="VORBIS", compression_level=q) as f:
        for i in range(0, len(x), 8192):
            f.write(x[i:i + 8192])
    print("%-16s %5.2fs %6.1fK" % (name, len(x) / SR, os.path.getsize(fn) / 1024))


# ------------------------------------------------------------------ рецепты
def gun(path, maxlen, low=0.0):
    x = trim(load((SK, path)), -50, maxlen, 0.25)
    if low:
        x = x + lp(x, 180) * low
        # мягкий лимитер: выстрел вблизи должен быть самым громким и плотным звуком
        x = norm(x, 1.0)
        x = np.tanh(x * 2.4) / np.tanh(2.4)
    return x


R = {}


def r(fn):
    R[fn.__name__.removeprefix("s_")] = fn
    return fn


@r
def s_pistol():
    for i, p in enumerate(["1911-45-near-shot1", "walther-ppq-near-shot1", "bersa-near-shot1"]):
        write("pistol_%d" % (i + 1), gun("gun/pistol/%s.flac" % p, 0.9, 0.6), 0.9)
    for i, p in enumerate(["1911-45-mid-shot1", "walther-ppq-mid-shot1"]):
        write("pistol_far_%d" % (i + 1), gun("gun/pistol/%s.flac" % p, 1.4), 0.8)


@r
def s_shotgun():
    for i, p in enumerate(["charles-daly-12ga-near-shot1", "nova-near-shot1"]):
        write("shotgun_%d" % (i + 1), gun("gun/shotgun/%s.flac" % p, 1.3, 0.9), 0.9)
    write("shotgun_far_1", gun("gun/shotgun/charles-daly-12ga-mid-shot1.flac", 1.8), 0.85)


@r
def s_rifle():
    for i, p in enumerate(["mosin-nagant-near-shot1", "mosin-nagant-near-shot2"]):
        write("rifle_%d" % (i + 1), gun("gun/rifle/%s.flac" % p, 1.4, 0.8), 0.9)
    write("rifle_far_1", gun("gun/rifle/mosin-nagant-mid-shot1.flac", 2.2), 0.85)


def ffev(path, k=0, maxlen=0.6):
    return trim(ev(load((FF, "Master Tracks/" + path)), k), -40, maxlen, 0.03)


@r
def s_reload():
    # пистолет: магазин вон → магазин в рукоять → затвор (≈1.6 c)
    out = ffev("1911/A_3.wav", 0, 0.45)
    inn = ffev("1911/A_4.wav", 0, 0.5)
    sl = ffev("1911/A_9.wav", 0, 0.4)
    write("reload_pistol", seq([(0.05, out, 0.8), (0.65, inn, 1.0), (1.15, sl, 1.0)]), 0.75)
    # двустволка/помпа: открыть — патрон — патрон — закрыть (≈2.2 c)
    op = ffev("Charles Daly/H_0.wav", 0, 0.5)
    rnd = ffev("Charles Daly/H_7.wav", 0, 0.45)
    cl = ffev("Charles Daly/H_1.wav", 0, 0.5)
    write("reload_shotgun", seq([(0.05, op, 1.0), (0.7, rnd, 0.9), (1.2, rnd, 0.9), (1.75, cl, 1.0)]), 0.6)
    # винтовка: затвор вверх-назад — обойма — вперёд-вниз (≈2.5 c)
    up = ffev("Mosin Nagant/M_2.wav", 0, 0.35)
    bk = ffev("Mosin Nagant/M_3.wav", 0, 0.4)
    ld = ffev("Mosin Nagant/M_1.wav", "long", 0.9)
    fw = ffev("Mosin Nagant/M_6.wav", 0, 0.4)
    dn = ffev("Mosin Nagant/M_7.wav", 0, 0.35)
    write("reload_rifle", seq([(0.05, up, 1.0), (0.3, bk, 1.0), (0.85, ld, 0.9), (1.85, fw, 1.0), (2.15, dn, 1.0)]), 0.6)
    # передёрнуть затвор винтовки после выстрела
    write("bolt", ffev("Mosin Nagant/M_14.wav", 0, 0.9), 0.5)
    write("dry", ffev("1911/A_19.wav", 0, 0.25), 0.45)
    # лук: наложить стрелу
    nock = trim(load((OGA8, "medieval-sound-effects-weapon-textures/medieval_sfx_textures_1_of_2/English Longbow Nock Arrow.wav")), -40, 0.8, 0.1)
    write("reload_bow", nock, 0.45)


@r
def s_bow():
    x = trim(load((OGA8, "medieval-sound-effects-weapon-textures/medieval_sfx_textures_1_of_2/English Longbow Shoot.wav")), -45, 0.9, 0.2)
    write("bow", x, 0.8)
    write("arrow_by", trim(load((SK, "sword/flyby/scythian-recurve-arrow-passby-1.flac")), -40, 0.8, 0.15), 0.5)


@r
def s_swing():
    for i, p in enumerate(["katana-swing-1", "seax-swing-2", "dagger-swing-3", "spear-swing-1"]):
        write("swing_%d" % (i + 1), trim(load((SK, "sword/chop/%s.flac" % p)), -40, 0.45, 0.08), 0.38)


@r
def s_hit():
    for i, p in enumerate(["impact_punch_medium_000", "impact_punch_medium_002", "impact_punch_heavy_001"]):
        write("hit_%d" % (i + 1), trim(load(ken(p)), -45, 0.35), 0.55)
    write("hit_4", trim(load(meta("FGHTImpt_PunchRegular_OS_02")), -45, 0.35), 0.5)


@r
def s_hurt():
    for i, p in enumerate(["VOXMale_Male01Hurt_OS_01", "VOXMale_Male01Hurt_OS_02", "VOXMale_Male02Hurt_OS_03"]):
        write("hurt_%d" % (i + 1), trim(load(meta(p)), -45, 0.8), 0.7)
    write("death", trim(load(meta("VOXMale_Male01Death_OS_02")), -45, 1.5), 0.75)


@r
def s_ui():
    write("click", trim(load(meta("UIClick_WoodConfirm_OS_01")), -45, 0.25), 0.4)
    write("coin", trim(load(meta("OBJCoin_CoinDrop_OS_01")), -45, 0.9), 0.55)
    for i, p in enumerate(["CLOTHMvmt_ClothingMovement_OS_01", "CLOTHMvmt_ClothingMovement_OS_04"]):
        write("pickup_%d" % (i + 1), trim(load(meta(p)), -40, 0.4), 0.5)
    write("open", trim(load(meta("OBJBag_KnapsackLeatherOpen_OS_01")), -40, 0.8), 0.85)
    write("door_open", trim(load(meta("DOORWood_FrontDoorOpen_OS_01")), -45, 1.2), 0.6)
    write("door_close", trim(load(meta("DOORWood_FrontDoorClose_OS_01")), -45, 1.0), 0.65)
    write("craft", seq([(0.0, trim(load(ken("impact_plank_medium_001")), -40, 0.3), 1.0),
                        (0.22, trim(load(ken("impact_wood_light_002")), -40, 0.3), 0.8),
                        (0.36, trim(load(meta("CLOTHMvmt_MovementWithGear_OS_02")), -40, 0.35), 0.6)]), 0.55)
    write("bag", trim(load(meta("OBJBag_ToolBagDrop_OS_01")), -40, 0.8), 0.5)


@r
def s_eat():
    for i, p in enumerate(["crunch_1_0", "crunch_3_0", "crunch_5_0"]):
        write("eat_%d" % (i + 1), trim(load((OGA8, "crunch-sounds-cucumber/%s.ogg" % p)), -40, 0.6), 0.7)


@r
def s_zombie():
    g = []
    for p in ["CREAMnstr_CreatureCreepy_OS_01", "CREAMnstr_CreatureCreepy_OS_02", "CREAMnstr_CreatureCreepy_OS_03", "VOXMale_GroanCreepy_OS_01"]:
        g.append(trim(load(meta(p)), -40, 2.2, 0.3))
    for i, x in enumerate(g):
        write("groan_%d" % (i + 1), pitch(x, 0.82 if i < 3 else 0.92), 0.75)
    write("rise", trim(pitch(load(meta("CREAMnstr_CreatureCreepyReverb_OS_01")), 0.75), -40, 2.0, 0.4), 0.7)
    fire = load((OGA5, "some-sounds-0/all-in-one_0/fire seamless.wav"))
    write("burn", fade_out(fire[int(2.0 * SR): int(3.0 * SR)], 0.4), 0.55)


@r
def s_fire():
    fire = load((OGA5, "some-sounds-0/all-in-one_0/fire seamless.wav"))
    # файл уже бесшовный — просто чуть приглушаем верх
    write("fire_loop", lp(fire, 9000), 0.6, 0.35)
    write("torch_on", trim(load((OGA8, "various-sound-effects/sounds_8/match.wav")), -40, 1.0), 0.6)


@r
def s_steps():
    for kind, src in [("step", "Grass"), ("step_wood", "Wood"), ("step_stone", "Concrete"), ("step_dirt", "Dirt")]:
        for i in range(1, 5):
            write("%s_%d" % (kind, i), trim(load(meta("FEETHmn_Shoe%sWalk_OS_%02d" % (src, i))), -40, 0.35), 0.45)


@r
def s_water():
    sp = load((OGA8, "basic-sound-effects/splash1_0.mp3"))
    write("splash_1", trim(sp, -40, 1.0, 0.3), 0.6)
    write("splash_2", trim(load((OGA8, "basic-sound-effects/splash2_0.mp3")), -40, 1.0, 0.3), 0.6)
    sw = load((OGA6, "various-sound-effects-0/swim_0.wav"))
    for i, (s, e) in enumerate(events(sw, 0.2, 0.06)[:3]):
        write("step_water_%d" % (i + 1), fade_out(sw[s:min(e, s + int(0.35 * SR))], 0.08), 0.3)


@r
def s_ambient():
    write("surf", loop_xfade(load(meta("WATRWave_OceanWaves_LOOP_01")), 0.5), 0.7, 0.3)
    write("forest_day", loop_xfade(load(meta("AMBForst_Forest_LOOP_01")), 0.5), 0.6, 0.3)
    write("forest_night", loop_xfade(load(meta("AMBForst_Night_LOOP_01")), 0.5), 0.6, 0.3)


@r
def s_gather():
    for i in range(3):
        write("mine_%d" % (i + 1), trim(load(ken("impact_mining_%03d" % i)), -45, 0.45), 0.55)
    axe = load(meta("WEAPAxe_WoodCutAxe_OS_01"))
    es = events(axe, 0.25, 0.06)
    n = 0
    for s, e in es:
        if e - s > 0.05 * SR and n < 3:
            n += 1
            write("chop_%d" % n, fade_out(axe[s: min(e, s + int(0.4 * SR))], 0.1), 0.75)
    while n < 3:
        n += 1
        write("chop_%d" % n, trim(load(ken("impact_wood_heavy_%03d" % n)), -45, 0.35), 0.75)
    write("timber", trim(load(meta("WOODFric_CreaksCreepy_OS_01")), -40, 1.6, 0.4), 0.6)
    drop = trim(load(meta("WOODImpt_LargeWoodDrop_OS_01")), -45, 0.9, 0.3)
    write("thud", drop + lp(drop, 140) * 1.5, 0.9)


@r
def s_build():
    for i in range(3):
        write("place_%d" % (i + 1), trim(load(ken("impact_wood_heavy_%03d" % (i + 1))), -45, 0.4), 0.7)
    # удары зомби по постройкам
    for i in range(3):
        x = trim(load(ken("impact_plank_medium_%03d" % (i + 1))), -45, 0.5)
        write("hit_wood_%d" % (i + 1), x + lp(x, 200), 0.6)
    for i in range(3):
        x = trim(load(ken("impact_mining_%03d" % (i + 2))), -45, 0.4)
        write("hit_stone_%d" % (i + 1), pitch(x, 0.7), 0.6)
    for i, p in enumerate(["GOREBone_BonesBreaking_OS_01", "GOREBone_BonesBreaking_OS_03"]):
        x = trim(load(meta(p)), -40, 0.9, 0.2)
        write("crack_%d" % (i + 1), pitch(lp(x, 5000), 0.8), 0.7)
    brk = seq([(0.0, trim(load(meta("GOREBone_BonesBreaking_OS_02")), -40, 0.9), 0.8),
               (0.08, trim(load(meta("WOODImpt_LargeWoodDrop_OS_01")), -45, 0.9), 1.0)])
    write("break_wood", pitch(brk, 0.85), 0.75)
    write("break_stone", trim(load((OGA6, "various-sound-effects-0/break_stone.wav")), -40, 1.6, 0.4), 0.75)
    write("repair", seq([(0.0, trim(load(ken("impact_wood_medium_000")), -40, 0.25), 1.0),
                         (0.28, trim(load(ken("impact_wood_medium_002")), -40, 0.25), 1.0)]), 0.65)


@r
def s_animals():
    for i, p in enumerate(["ANMLFarm_PigSqueal_OS_01", "ANMLFarm_PigSqueal_OS_02"]):
        write("grunt_%d" % (i + 1), trim(pitch(load(meta(p)), 0.72), -40, 0.9, 0.15), 0.6)
    write("growl_1", trim(load((OGA8, "dog-growl/dog-growl.ogg")), -40, 1.4, 0.2), 0.65)
    write("growl_2", trim(pitch(load(meta("ANMLDog_DogBark_OS_01")), 0.85), -40, 0.6), 0.6)
    write("bell_1", trim(load(ken("impact_bell_heavy_000")), -50, 2.0, 0.5), 0.6)
    write("bell_2", trim(load(ken("impact_bell_heavy_001")), -50, 2.0, 0.5), 0.6)
    write("shell_1", trim(load(meta("BLLTShel_ShellCasingGrass_OS_01")), -45, 0.5), 0.3)
    write("shell_2", trim(load(meta("BLLTShel_ShellCasingConcrete_OS_02")), -45, 0.5), 0.3)
    write("tick", trim(load(meta("CLOCKTick_ClockCreepy_OS_01")), -40, 1.0), 0.3)


if __name__ == "__main__":
    want = sys.argv[1:] or list(R)
    for k in want:
        print("==", k)
        R[k]()
