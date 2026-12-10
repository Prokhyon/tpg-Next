"""Style des montages App Store de tpg Next (style C : fond orange, cadre argent, Avenir Next).

Partagé par les montages iPhone, iPad et iPhone Duo.
"""
from PIL import Image, ImageDraw, ImageFont, ImageFilter

FONT = "/System/Library/Fonts/Avenir Next.ttc"
BOLD, MEDIUM = 0, 5
INK, SUB = (255, 255, 255), (255, 236, 214)
FRAME = ((244, 244, 246), (196, 198, 204))   # argent, du haut à gauche au bas à droite
BEZEL = (10, 10, 12)

TEXTS = {
    "home": {
        "fr": ("Facilitez votre quotidien avec tpg Next", "Vos départs, favoris et prochain trajet d'un coup d'œil"),
        "en": ("Make your day flow better with tpg Next", "Your departures, favorites and next trip at a glance"),
        "de": ("Ihr Alltag wird einfacher mit tpg Next", "Abfahrten, Favoriten und die nächste Fahrt auf einen Blick"),
    },
    "stop": {
        "fr": ("Accédez simplement aux départs et aux arrêts", "Retards, quais et perturbations en temps réel"),
        "en": ("Easy access to your stops and departures", "Delays, platforms and disruptions in real time"),
        "de": ("Haltestellen und Abfahrten im Handumdrehen", "Verspätungen, Kanten und Störungen in Echtzeit"),
    },
    "line": {
        "fr": ("La ligne et son véhicule sur la carte", "Position estimée, accessibilité et prochains arrêts"),
        "en": ("The line and its vehicle on the map", "Estimated position, accessibility and next stops"),
        "de": ("Die Linie und ihr Fahrzeug auf der Karte", "Geschätzte Position, Barrierefreiheit und nächste Haltestellen"),
    },
    "trips": {
        "fr": ("Vos trajets réguliers, vérifiés chaque jour", "Rappels et alertes dès que quelque chose change"),
        "en": ("Your regular trips, checked every day", "Reminders and alerts as soon as something changes"),
        "de": ("Ihre regelmässigen Fahrten, täglich geprüft", "Erinnerungen und Hinweise, sobald sich etwas ändert"),
    },
    "live": {
        "fr": ("Suivez votre trajet en direct", "Quand descendre et correspondances vérifiées, jusque sur l'écran verrouillé"),
        "en": ("Follow your trip live", "When to get off and checked connections, right on your Lock Screen"),
        "de": ("Verfolgen Sie Ihre Fahrt live", "Wann aussteigen und geprüfte Anschlüsse, direkt auf dem Sperrbildschirm"),
    },
    "route": {
        "fr": ("Une recherche d'itinéraire rapide, efficace et intuitive", ""),
        "en": ("A quick, efficient and intuitive route planner", ""),
        "de": ("Schnelle, effiziente und intuitive Verbindungssuche", ""),
    },
    "map": {
        "fr": ("Orientez-vous facilement et trouvez le bon quai", "Accédez aux départs et lancez un itinéraire depuis la carte"),
        "en": ("Find your way and the right platform", "See departures and start a route right from the map"),
        "de": ("Orientieren Sie sich und finden Sie die richtige Kante", "Abfahrten sehen und direkt von der Karte eine Verbindung starten"),
    },
    "filter": {
        "fr": ("Triez et filtrez les départs", "Groupez par ligne et gardez seulement les directions qui vous intéressent"),
        "en": ("Sort and filter departures", "Group by line and keep only the directions you need"),
        "de": ("Abfahrten sortieren und filtern", "Nach Linie gruppieren und nur die gewünschten Richtungen behalten"),
    },
}


def font(index, size):
    return ImageFont.truetype(FONT, size, index=index)


def background(w, h):
    """L'orange de l'app, plus clair en haut, avec un halo pêche en haut à gauche."""
    top, bottom = (247, 154, 60), (230, 108, 22)
    bg = Image.new("RGB", (w, h))
    d = ImageDraw.Draw(bg)
    for y in range(h):
        t = y / (h - 1)
        d.line([(0, y), (w, y)], fill=tuple(round(a + (b - a) * t) for a, b in zip(top, bottom)))
    m = Image.new("L", (w, h), 0)
    ImageDraw.Draw(m).ellipse([-0.30 * w, -0.10 * h, 0.60 * w, 0.30 * h], fill=120)
    m = m.filter(ImageFilter.GaussianBlur(max(w, h) * 0.09))
    return Image.composite(Image.new("RGB", (w, h), (255, 205, 140)), bg, m)


def wrap(draw, text, fnt, width):
    lines, line = [], ""
    for word in text.split():
        trial = (line + " " + word).strip()
        if draw.textlength(trial, font=fnt) <= width or not line:
            line = trial
        else:
            lines.append(line)
            line = word
    if line:
        lines.append(line)
    return lines


def text_block(canvas, title, subtitle, y, scale, width, x=None, align="center"):
    """Titre puis sous-titre ; `x` est le centre (align center) ou le bord gauche (align left). Rend le bas."""
    d = ImageDraw.Draw(canvas)
    if x is None:
        x = canvas.width / 2
    anchor = "ma" if align == "center" else "la"
    ft = font(BOLD, int(92 * scale))
    for line in wrap(d, title, ft, width):
        d.text((x, y), line, font=ft, fill=INK, anchor=anchor)
        y += int(108 * scale)
    if subtitle:
        y += int(22 * scale)
        fs = font(MEDIUM, int(56 * scale))
        for line in wrap(d, subtitle, fs, width):
            d.text((x, y), line, font=fs, fill=SUB, anchor=anchor)
            y += int(72 * scale)
    return y


def text_height(title, subtitle, scale, width):
    scratch = Image.new("RGB", (int(width / 0.8), 4000))
    return text_block(scratch, title, subtitle, 0, scale, width)


def rounded_mask(size, radius):
    m = Image.new("L", size, 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, size[0] - 1, size[1] - 1], radius=radius, fill=255)
    return m


def metal(size):
    W, H = size
    g = Image.new("RGB", (W, H))
    d = ImageDraw.Draw(g)
    for i in range(W + H):
        t = i / (W + H)
        d.line([(i, 0), (0, i)], fill=tuple(round(a + (b - a) * t) for a, b in zip(*FRAME)))
    return g


def device(shot, width, corner=0.11, bezel=0.028, frame=0.010):
    """Un écran dans un cadre argent : `corner`, `bezel` et `frame` en fraction du petit côté."""
    sw = width
    sh = round(shot.height * sw / shot.width)
    small = min(sw, sh)
    screen = shot.convert("RGB").resize((sw, sh), Image.LANCZOS)
    r, b, f = round(small * corner), round(small * bezel), round(small * frame)
    W, H = sw + 2 * (b + f), sh + 2 * (b + f)
    dev = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    dev.paste(metal((W, H)), (0, 0), rounded_mask((W, H), r + b + f))
    inner = Image.new("RGB", (W - 2 * f, H - 2 * f), BEZEL)
    dev.paste(inner, (f, f), rounded_mask(inner.size, r + b))
    dev.paste(screen, (f + b, f + b), rounded_mask((sw, sh), r))
    return dev


def place(canvas, dev, x, y):
    """Pose l'appareil avec une ombre douce."""
    a = dev.split()[3].point(lambda v: v * 0.45)
    shadow = Image.new("RGBA", dev.size, (0, 0, 0, 0))
    shadow.putalpha(a)
    pad = 140
    big = Image.new("RGBA", (dev.width + 2 * pad, dev.height + 2 * pad), (0, 0, 0, 0))
    big.paste(shadow, (pad, pad))
    big = big.filter(ImageFilter.GaussianBlur(50))
    canvas.alpha_composite(big, (int(x - pad), int(y - pad + 40)))
    canvas.alpha_composite(dev, (int(x), int(y)))
