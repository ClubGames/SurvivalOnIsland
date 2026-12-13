"""Превращает лог Godot в аннотации GitHub Actions (их можно читать через API без доступа к логам)."""
import sys

path, title = sys.argv[1], sys.argv[2]
code = int(sys.argv[3]) if len(sys.argv) > 3 else 0
try:
    lines = open(path, encoding="utf-8", errors="replace").read().splitlines()
except FileNotFoundError:
    lines = []


def esc(s):
    return s.replace("%", "%25").replace("\r", "").replace("\n", "%0A")


errors, info = [], []
for i, l in enumerate(lines):
    low = l.lower()
    if "script error" in low or "parse error" in low or l.startswith("ERROR") or "shader error" in low or "error:" in low:
        ctx = " | ".join(x.strip() for x in lines[i:i + 3])
        if ctx not in errors:
            errors.append(ctx)
    elif l.lstrip().startswith(("at:", "GDScript backtrace", "[0]", "[1]", "[2]", "[3]", "[4]", "[5]", "[6]")):
        continue
    elif l.startswith(("[autotest]", "[net]", "Запуск", "Звук", "Интерфейс", "Старт", "Небо", "Мир", "Игрок", "  ", "WARNING")) or "Остров сгенерирован" in l:
        info.append(l)

secondary = ("could not resolve class", "failed to compile depended", "cannot infer the type", "failed to load script")
errors = [e for e in errors if not any(x in e.lower() for x in secondary)] + [e for e in errors if any(x in e.lower() for x in secondary)]
# первичные ошибки по файлам (вторичные «не удалось разобрать класс X» прячут причину)
prim, cur = [], ""
for i, l in enumerate(lines):
    if l.startswith("== "):
        cur = l[3:]
        continue
    low = l.lower()
    if ("error" in low) and not any(x in low for x in ("because of a parser error", "failed to compile depended", "cannot infer the type", "failed to load script")):
        at = lines[i + 1].strip() if i + 1 < len(lines) else ""
        item = f"{cur}: {l.strip()} {at}"
        if item not in prim:
            prim.append(item)
sec = [l for l in lines if l.startswith("== scripts/caves")]
if sec:
    k = lines.index(sec[0])
    print(f"::warning title={title} caves.gd::" + esc("\n".join(lines[k:k + 14]))[:3000])
if prim:
    print(f"::error title={title} первичные ошибки::" + esc("\n".join(prim[:40]))[:3500])
chunk = 60
for k in range(0, min(len(errors), chunk * 6), chunk):
    print(f"::error title={title} ошибки ({k + 1}-{min(len(errors), k + chunk)} из {len(errors)})::" + esc("\n".join(errors[k:k + chunk]))[:60000])
diag = [l for l in lines if "NOCOL" in l or "[diag]" in l]
if diag:
    print(f"::warning title={title} диагностика::" + esc("\n".join(diag[:150]))[:60000])
if info:
    print(f"::warning title={title} лог::" + esc("\n".join(info[-80:]))[:60000])
fails = [l for l in lines if "ОШИБКА" in l or " ERR" in l or "FAIL" in l]
if fails:
    print(f"::error title={title} сбои проверок::" + esc("\n".join(fails[:60]))[:8000])
tail = "\n".join(lines[-25:])
print(f"::notice title={title} код {code}, хвост лога::" + esc(tail)[:30000])
if code != 0 or any("parse error" in e.lower() or "script error" in e.lower() for e in errors):
    sys.exit(1)
