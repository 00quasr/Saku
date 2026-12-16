"""Einstellungen aus .env und feste Pfade."""

import os
from pathlib import Path

from dotenv import load_dotenv

WURZEL = Path(__file__).resolve().parent.parent
load_dotenv(WURZEL / ".env")

DATEN = (WURZEL / os.getenv("SAKU_DATENORDNER", "data")).resolve()
SCHEMA = WURZEL / "db" / "schema.sql"
PORT = int(os.getenv("SAKU_PORT", "5050"))

# Nur für den Betrieb im Netz (python -m saku server, docs/DEPLOY.md); lokal bleiben sie leer
PASSWORT = os.getenv("SAKU_PASSWORT", "")  # gesetzt: jede Seite verlangt die Anmeldung
GEHEIM = os.getenv("SAKU_GEHEIM", "")  # signiert das Sitzungs-Cookie; leer: zufällig, nach jedem Neustart neu anmelden


def domains() -> list[str]:
    """Host-Namen außer localhost: eigene (SAKU_DOMAINS, durch Komma getrennt) und die öffentliche Domain von Railway."""
    namen = os.getenv("SAKU_DOMAINS", "").split(",") + [os.getenv("RAILWAY_PUBLIC_DOMAIN", "")]
    return [n.strip().lower() for n in namen if n.strip()]


API_KEY = os.getenv("ANTHROPIC_API_KEY", "")
GROQ_API_KEY = os.getenv("GROQ_API_KEY", "")
# Reihenfolge bei Limit (429): das nächste Modell übernimmt
GROQ_MODELLE = [m.strip() for m in os.getenv(
    "SAKU_GROQ_MODELLE", "openai/gpt-oss-120b,qwen/qwen3.8-27b,openai/gpt-oss-20b").split(",") if m.strip()]
# claude oder groq; leer: Claude, wenn ein Anthropic-Schlüssel da ist, sonst Groq, wenn ein Groq-Schlüssel da ist
KI_ANBIETER = os.getenv("SAKU_KI_ANBIETER", "") or ("groq" if GROQ_API_KEY and not API_KEY else "claude")
MODELLE = {
    "schnell": os.getenv("SAKU_MODELL_SCHNELL", "claude-haiku-5-5"),
    "stark": os.getenv("SAKU_MODELL_STARK", "claude-sonnet-5-5"),
}


def db_pfad(daten: Path | None = None) -> Path:
    return (daten or DATEN) / "saku.db"
