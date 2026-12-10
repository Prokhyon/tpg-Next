"""Montages App Store de l'iPhone Duo, 2853 × 2007 px (taille de l'écran intérieur, paysage),
avec les cadres officiels d'Apple (Apple Design Resources, « iPhone Duo - Night Sky »).

python3 Scripts/capture/montage_duo.py <dossier des captures> <dossier des cadres> <dossier de sortie> <fr|en|de>

Les captures sont nommées par écran (accueil, arrêt, ligne, trajet(s), suivi, itinéraire, carte,
filtre), avec ou sans la pose : elle se déduit de la taille de l'image.
- fermé (1398 × 2034) : l'écran extérieur dans « Outer Closed Portrait », le texte à gauche ;
- ouvert (2853 × 2007) : l'écran intérieur dans « Inner Open Landscape », sous le texte.
L'écran de chaque cadre fait exactement la taille de la capture : elle y est posée sans être
redimensionnée, puis l'ensemble est réduit pour tenir dans le montage.
N'écrase jamais un montage existant.
"""
import os, sys, unicodedata
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from PIL import Image, ImageDraw
from montage_style import TEXTS, background, text_block, text_height, place

SRC, BEZELS, DST, LANG = sys.argv[1:5]
W, H = 2853, 2007

# L'ordre et les textes des montages iPad.
SLIDES = [
    ("1-accueil", "home", "accueil"),
    ("2-arret", "stop", "arrêt"),
    ("3-ligne", "line", "ligne"),
    ("4-trajets", "trips", "trajet"),
    ("5-suivi", "live", "suivi"),
    ("6-itineraire", "route", "recherche-itinéraire"),
    ("7-carte", "map", "carte"),
    ("8-filtre", "filter", "filtre"),
]

# Cadre, et coin haut gauche de son écran (mesuré : la zone transparente au centre).
FRAMES = {
    "ouvert": ("iPhone Duo - Night Sky - Inner Open Landscape.png", (120, 120)),
    "ferme": ("iPhone Duo - Night Sky - Outer Closed Portrait.png", (88, 80)),
}


def norm(text):
    """Sans accents ni majuscules : « Arret », « arrêt » et « ARRÊT » se valent."""
    text = unicodedata.normalize("NFD", text).lower()
    return "".join(ch for ch in text if not unicodedata.combining(ch))


def find(prefix):
    """La capture de l'écran `prefix` et sa pose (« ouvert » ou « ferme »).

    Les noms peuvent porter la pose (« arrêt-ouvert.png ») ou non (« Arret.png ») : la pose se
    déduit alors de la taille de l'image. « trajet » trouve aussi « Trajets », et
    « recherche-itinéraire » aussi « Itinéraire ».
    """
    stems = [norm(prefix), norm(prefix.split("-")[-1])]
    for name in sorted(os.listdir(SRC)):
        n = norm(name)
        if not n.endswith(".png"):
            continue
        base = n[:-4]
        if not any(base == stem or base.startswith(stem + "-") or base.startswith(stem + "s") for stem in stems):
            continue
        path = os.path.join(SRC, name)
        size = Image.open(path).size
        pose = "ouvert" if size == (2853, 2007) else "ferme" if size == (1398, 2034) else None
        return path, pose
    return None, None


def framed(shot, pose):
    """La capture dans le cadre officiel, à sa taille d'origine."""
    file, (x, y) = FRAMES[pose]
    bezel = Image.open(os.path.join(BEZELS, file)).convert("RGBA")
    # L'écran : la zone transparente qui contient le centre du cadre, coins arrondis compris.
    alpha = bezel.split()[3].point(lambda v: 255 if v < 128 else 0)
    ImageDraw.floodfill(alpha, (bezel.width // 2, bezel.height // 2), 128)
    screen = alpha.point(lambda v: 255 if v == 128 else 0)
    out = Image.new("RGBA", bezel.size, (0, 0, 0, 0))
    layer = Image.new("RGBA", bezel.size, (0, 0, 0, 0))
    layer.paste(shot.convert("RGBA"), (x, y))
    out.paste(layer, (0, 0), screen)
    out.alpha_composite(bezel)
    return out


def fit(dev, max_w, max_h):
    scale = min(max_w / dev.width, max_h / dev.height)
    return dev.resize((round(dev.width * scale), round(dev.height * scale)), Image.LANCZOS)


os.makedirs(DST, exist_ok=True)
for name, key, prefix in SLIDES:
    target = os.path.join(DST, name + ".png")
    if os.path.exists(target):
        print("existe déjà, gardé :", target)
        continue
    path, pose = find(prefix)
    if not path or pose not in FRAMES:
        print("manque ou pose inconnue :", prefix, pose)
        continue
    title, subtitle = TEXTS[key][LANG]
    dev = framed(Image.open(path), pose)
    c = background(W, H).convert("RGBA")
    if pose == "ferme":
        dev = fit(dev, W, 1760)
        x_dev = W - dev.width - 330
        text_w = x_dev - 260 - 160
        th = text_height(title, subtitle, 1.15, text_w)
        text_block(c, title, subtitle, (H - th) / 2, 1.15, text_w, x=260, align="left")
        place(c, dev, x_dev, (H - dev.height) / 2)
    else:
        bottom = text_block(c, title, subtitle, 150, 1.15, 2300)
        dev = fit(dev, 2500, H - bottom - 100 - 110)
        place(c, dev, (W - dev.width) / 2, bottom + 100)
    c.convert("RGB").save(target)
    print("ok", name, pose)
