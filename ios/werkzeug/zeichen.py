"""Kanji der Bereiche als SVG aus den Umrissen von Shippori Mincho (für Assets.xcassets/Zeichen).
Aufruf im Wurzelordner: python zeichen.py <ziel-ordner>"""
import json, sys, pathlib
from fontTools.ttLib import TTFont
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen
from fontTools.pens.boundsPen import BoundsPen

SCHRIFT = "ios/Saku/Schriften/ShipporiMincho-SemiBold.ttf"
BEREICHE = {"heute": "今", "ueben": "稽", "rechnen": "算", "pruefung": "試", "lernpfad": "道", "themen": "庭", "sensei": "先"}
FELD = 28  # Punkte


def pfad(schrift, zeichen, groesse, feld=FELD):
    """Umriss des Zeichens, nach seiner Tinte in der Mitte des Feldes; groesse ist das Geviert."""
    glyphen = schrift.getGlyphSet()
    glyphe = glyphen[schrift.getBestCmap()[ord(zeichen)]]
    grenzen = BoundsPen(glyphen)
    glyphe.draw(grenzen)
    x0, y0, x1, y1 = grenzen.bounds
    s = groesse / 1000
    stift = SVGPathPen(glyphen, ntos=lambda z: f"{z:.2f}".rstrip("0").rstrip("."))
    glyphe.draw(TransformPen(stift, (s, 0, 0, -s, feld / 2 - s * (x0 + x1) / 2, feld / 2 + s * (y0 + y1) / 2)))
    return stift.getCommands()


def svg(inhalt):
    return f'<svg xmlns="http://www.w3.org/2000/svg" width="{FELD}" height="{FELD}" viewBox="0 0 {FELD} {FELD}">{inhalt}</svg>\n'


def satz(ordner, name, dateien, vorlage):
    ziel = ordner / f"{name}.imageset"
    ziel.mkdir(parents=True, exist_ok=True)
    bilder = []
    for datei, inhalt, dunkel in dateien:
        (ziel / datei).write_text(inhalt, encoding="utf-8")
        bild = {"filename": datei, "idiom": "universal"}
        if dunkel:
            bild["appearances"] = [{"appearance": "luminosity", "value": "dark"}]
        bilder.append(bild)
    (ziel / "Contents.json").write_text(json.dumps({
        "images": bilder, "info": {"author": "xcode", "version": 1},
        "properties": {"preserves-vector-representation": True, "template-rendering-intent": "template" if vorlage else "original"},
    }, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


def main(ordner):
    schrift = TTFont(SCHRIFT)
    ordner.mkdir(parents=True, exist_ok=True)
    (ordner / "Contents.json").write_text('{\n  "info" : { "author" : "xcode", "version" : 1 }\n}\n')
    for name, zeichen in BEREICHE.items():
        # Vorlage: das Zeichen allein, die Farbe gibt die Leiste
        satz(ordner, f"zeichen-{name}", [(f"{name}.svg", svg(f'<path d="{pfad(schrift, zeichen, 23)}"/>'), False)], vorlage=True)
        # gewählt: Stempel in Zinnoberrot mit dem Zeichen in Papier, hell und dunkel
        klein = pfad(schrift, zeichen, 19)
        stempel = lambda shu: svg(f'<rect width="28" height="28" rx="6.5" fill="{shu}"/><path d="{klein}" fill="#FBFAF7"/>')
        satz(ordner, f"zeichen-{name}-aktiv", [(f"{name}-aktiv.svg", stempel("#B8422B"), False),
                                                (f"{name}-aktiv-dunkel.svg", stempel("#E06241"), True)], vorlage=False)


if __name__ == "__main__":
    main(pathlib.Path(sys.argv[1]))
