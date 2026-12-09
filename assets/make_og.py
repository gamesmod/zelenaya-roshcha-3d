"""Генерация OG-изображения для страницы о Computer Use и «Терминале»."""

from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
OUT = Path(__file__).resolve().parent / "og-terminal.png"
FONT_DIR = ROOT / "fonts"
REGULAR = str(FONT_DIR / "DejaVuSans.ttf")
BOLD = str(FONT_DIR / "DejaVuSans-Bold.ttf")
MONO = "C:/Windows/Fonts/consola.ttf"

W, H = 1200, 630
INK = "#0c100e"
INK_2 = "#111712"
PAPER = "#f2efe3"
MUTED = "#98a196"
LIME = "#d8ff5a"
PEACH = "#ffb27a"
LINE = "#2a352d"


def font(path: str, size: int) -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(path, size)


def fit_font(draw: ImageDraw.ImageDraw, text: str, path: str, start: int, limit: int) -> ImageFont.FreeTypeFont:
    size = start
    while size > 20:
        candidate = font(path, size)
        if draw.textlength(text, font=candidate) <= limit:
            return candidate
        size -= 2
    return font(path, 20)


image = Image.new("RGB", (W, H), INK)
draw = ImageDraw.Draw(image)

# Техническая сетка на фоне.
for x in range(0, W, 40):
    draw.line((x, 0, x, H), fill="#101611", width=1)
for y in range(0, H, 40):
    draw.line((0, y, W, y), fill="#101611", width=1)

# Верхняя служебная строка.
draw.rectangle((72, 60, 82, 70), fill=LIME)
draw.text((96, 55), "COMPUTER USE  ×  ТЕРМИНАЛ", font=font(MONO, 18), fill=LIME)

# Заголовок.
headline_lines = [
    ("ТЕРМИНАЛ —", PAPER),
    ("НЕ ЧЁРНЫЙ ЯЩИК.", PAPER),
    ("ЭТО РАБОЧИЙ ПУЛЬТ.", LIME),
]
y = 148
for index, (line, color) in enumerate(headline_lines):
    current = fit_font(draw, line, BOLD, 58 if index < 2 else 56, 650)
    draw.text((72, y), line, font=current, fill=color)
    y += 70

# Подчёркивание акцентной строки.
draw.line((72, 362, 505, 362), fill=LIME, width=3)

# Подзаголовок.
draw.text(
    (72, 388),
    "Практические сценарии, безопасный запуск",
    font=font(REGULAR, 24),
    fill="#c9cec3",
)
draw.text(
    (72, 421),
    "и конструктор брифа для будущей задачи.",
    font=font(REGULAR, 24),
    fill="#c9cec3",
)

# Мини-плашки внизу.
chips = ["6 СЦЕНАРИЕВ", "READ-ONLY СТАРТ", "БЕЗ ЗАПУСКА"]
x = 72
for chip in chips:
    chip_font = font(MONO, 14)
    width = int(draw.textlength(chip, font=chip_font)) + 24
    draw.rectangle((x, 500, x + width, 532), outline="#3b493c", width=1)
    draw.text((x + 12, 507), chip, font=chip_font, fill=MUTED)
    x += width + 10

# Схематичное окно терминала.
terminal = Image.new("RGBA", (378, 376), (0, 0, 0, 0))
td = ImageDraw.Draw(terminal)
td.rectangle((0, 0, 377, 375), fill=INK_2, outline="#3b493c", width=2)
td.rectangle((0, 0, 377, 42), fill="#151d17")
td.line((0, 42, 377, 42), fill=LINE, width=1)
for dot_x, color in [(18, "#ff7355"), (32, PEACH), (46, LIME)]:
    td.ellipse((dot_x - 4, 17, dot_x + 4, 25), fill=color)
td.text((67, 14), "operator@x99e2680: ~/project", font=font(MONO, 12), fill=MUTED)
td.rectangle((283, 12, 362, 29), outline="#5d6d3f", width=1)
td.text((291, 15), "READ-ONLY", font=font(MONO, 10), fill=LIME)

code = [
    ("$", " pwd", MUTED),
    ("", "~/project", MUTED),
    ("$", " git status --short", MUTED),
    ("", "✓ состояние получено", LIME),
    ("$", " node --version", MUTED),
    ("", "версия определена", MUTED),
    ("$", " следующий шаг", MUTED),
    ("", "план → проверка → ваше «да»", LIME),
]
code_y = 75
for prompt, text, color in code:
    if prompt:
        td.text((25, code_y), prompt, font=font(MONO, 16), fill=LIME)
    td.text((43, code_y), text, font=font(REGULAR, 15), fill=color)
    code_y += 32

td.line((0, 340, 377, 340), fill=LINE, width=1)
td.text((25, 350), "0 КОМАНД ЗАПУЩЕНО", font=font(MONO, 11), fill=MUTED)
td.text((269, 350), "ТОЛЬКО ЧТЕНИЕ", font=font(MONO, 11), fill=MUTED)

# Лёгкая тень и наклон карточки.
shadow = Image.new("RGBA", (420, 420), (0, 0, 0, 0))
sd = ImageDraw.Draw(shadow)
sd.rounded_rectangle((18, 18, 408, 408), radius=8, fill=(0, 0, 0, 120))
shadow = shadow.rotate(-3, expand=True, resample=Image.Resampling.BICUBIC)
image.paste(shadow, (742, 98), shadow)

rotated = terminal.rotate(-3, expand=True, resample=Image.Resampling.BICUBIC)
image.paste(rotated, (735, 95), rotated)

# Подпись к схеме.
draw.text((790, 512), "СХЕМА ИНТЕРФЕЙСА · НЕ СКРИНШОТ", font=font(MONO, 11), fill=MUTED)

# Нижняя линия и подпись.
draw.line((72, 570, 1128, 570), fill="#2a352d", width=1)
draw.text((72, 590), "ПРИЛОЖЕНИЕ НЕ ОТКРЫВАЛОСЬ И НЕ ПРОВЕРЯЛОСЬ", font=font(MONO, 11), fill=MUTED)
draw.text((1000, 590), "CU / 01", font=font(MONO, 12), fill=LIME)

image.save(OUT, optimize=True)
print(f"Saved {OUT} ({OUT.stat().st_size} bytes)")
