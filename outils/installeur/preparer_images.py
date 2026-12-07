"""Prépare, à partir du logo et de l'icône (assets/logo/*.png, faits dans
Blender), toutes les images dont le jeu a besoin :
  - assets/interface/logo.png, icone.png, icone_avant.png (menu, fenêtre,
    icônes de l'APK) ;
  - assets/logo/installeur/ : cote.bmp (164x314), entete.bmp (150x57) et
    icone.ico pour l'installeur Windows ;
  - docs/logo.png et docs/icone.png pour la page du jeu.
À relancer après chaque nouveau logo :  python3 outils/installeur/preparer_images.py
"""
from pathlib import Path
from PIL import Image, ImageDraw

RACINE = Path(__file__).resolve().parents[2]
SRC = RACINE / "assets" / "logo"
UI = RACINE / "assets" / "interface"
INST = SRC / "installeur"
DOCS = RACINE / "docs"


def ajuste(img, w, h):
    """Réduit l'image pour qu'elle tienne dans w x h (proportions gardées)."""
    img = img.copy()
    img.thumbnail((w, h), Image.LANCZOS)
    return img


def fond(w, h):
    """Fond noir avec une lueur rouge sombre au milieu."""
    bg = Image.new("RGB", (w, h), (0, 0, 0))
    lueur = Image.new("L", (w, h), 0)
    d = ImageDraw.Draw(lueur)
    for k in range(40, 0, -1):
        r = int(max(w, h) * k / 40 * 0.8)
        d.ellipse((w // 2 - r, h // 2 - r, w // 2 + r, h // 2 + r), fill=int(70 * (1 - k / 40)))
    rouge = Image.new("RGB", (w, h), (120, 0, 0))
    return Image.composite(rouge, bg, lueur)


def main():
    logo = Image.open(SRC / "logo.png").convert("RGBA")
    icone = Image.open(SRC / "icone_1024.png").convert("RGBA")
    avant = Image.open(SRC / "icone_avant.png").convert("RGBA")
    bbox = logo.getbbox()
    if bbox:
        logo = logo.crop(bbox)
    UI.mkdir(parents=True, exist_ok=True)
    INST.mkdir(parents=True, exist_ok=True)

    ajuste(logo, 1024, 512).save(UI / "logo.png")
    icone.resize((512, 512), Image.LANCZOS).save(UI / "icone.png")
    avant.resize((432, 432), Image.LANCZOS).save(UI / "icone_avant.png")
    Image.new("RGBA", (432, 432), (8, 0, 0, 255)).save(UI / "icone_fond.png")

    # Installeur : image de côté (accueil et fin) et bandeau du haut.
    cote = fond(164, 314)
    ic = icone.resize((150, 150), Image.LANCZOS)
    cote.paste(ic, (7, 30), ic)
    lg = ajuste(logo, 156, 80)
    cote.paste(lg, ((164 - lg.width) // 2, 200), lg)
    cote.save(INST / "cote.bmp")
    entete = Image.new("RGB", (150, 57), (0, 0, 0))
    lg = ajuste(logo, 146, 53)
    entete.paste(lg, ((150 - lg.width) // 2, (57 - lg.height) // 2), lg)
    entete.save(INST / "entete.bmp")
    icone.save(INST / "icone.ico", sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)])
    icone.resize((256, 256), Image.LANCZOS).save(UI / "icone.ico", sizes=[(16, 16), (32, 32), (48, 48), (256, 256)])

    if DOCS.exists():
        ajuste(logo, 1400, 600).save(DOCS / "logo.png")
        icone.resize((256, 256), Image.LANCZOS).save(DOCS / "icone.png")
    print("Images prêtes.")


if __name__ == "__main__":
    main()
