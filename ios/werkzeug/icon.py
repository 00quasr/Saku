"""App-Icon (hell, dunkel, getönt) und Startbild: 咲 aus den Umrissen von Shippori Mincho, nach der Tinte mittig gesetzt.
Als ein Pfad gefüllt (SVG), damit überlappende Striche keine Säume zeigen. Aufruf im Wurzelordner: python icon.py"""
import json, pathlib
import pymupdf
from fontTools.ttLib import TTFont
from zeichen import SCHRIFT, pfad

ASSETS = pathlib.Path("ios/Saku/Assets.xcassets")


def svg(kante, geviert, farbe, grund=None):
    flaeche = f'<rect width="{kante}" height="{kante}" fill="{grund}"/>' if grund else ""
    umriss = pfad(TTFont(SCHRIFT), "咲", geviert, feld=kante)
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{kante}" height="{kante}" viewBox="0 0 {kante} {kante}">'
            f'{flaeche}<path d="{umriss}" fill="{farbe}"/></svg>\n')


def icon():
    ziel = ASSETS / "AppIcon.appiconset"
    for datei, farbe, grund in [("saku-1024.png", "#FBFAF7", "#B8422B"), ("saku-1024-dunkel.png", "#E06241", "#141412"),
                                ("saku-1024-getoent.png", "#FFFFFF", "#000000")]:
        seite = pymupdf.open(stream=svg(1024, 640, farbe, grund).encode(), filetype="svg")[0]
        seite.get_pixmap(colorspace=pymupdf.csGRAY if "getoent" in datei else pymupdf.csRGB, alpha=False).save(ziel / datei)
    eintrag = lambda datei, art=None: {"filename": datei, "idiom": "universal", "platform": "ios", "size": "1024x1024",
                                       **({"appearances": [{"appearance": "luminosity", "value": art}]} if art else {})}
    (ziel / "Contents.json").write_text(json.dumps({
        "images": [eintrag("saku-1024.png"), eintrag("saku-1024-dunkel.png", "dark"), eintrag("saku-1024-getoent.png", "tinted")],
        "info": {"author": "xcode", "version": 1}}, indent=2) + "\n")


def start(punkte=96):
    ziel = ASSETS / "Start.imageset"
    for alt in ziel.glob("*"):
        alt.unlink()
    ziel.mkdir(exist_ok=True)
    (ziel / "start.svg").write_text(svg(punkte, 96, "#B8422B"), encoding="utf-8")
    (ziel / "start-dunkel.svg").write_text(svg(punkte, 96, "#E06241"), encoding="utf-8")
    (ziel / "Contents.json").write_text(json.dumps({
        "images": [{"filename": "start.svg", "idiom": "universal"},
                   {"filename": "start-dunkel.svg", "idiom": "universal", "appearances": [{"appearance": "luminosity", "value": "dark"}]}],
        "info": {"author": "xcode", "version": 1}, "properties": {"preserves-vector-representation": True}}, indent=2) + "\n")


if __name__ == "__main__":
    icon()
    start()
