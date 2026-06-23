#!/usr/bin/env python3
"""Configure Cursor to use Raiders Ollama (OpenAI-compatible) endpoint.

Prefer manual setup in Cursor Settings while the app is open — see print_manual_steps().
DB patching only works when Cursor is fully quit (Cmd+Q), otherwise changes are lost.
"""

from __future__ import annotations

import argparse
import json
import os
import shutil
import sqlite3
import subprocess
import sys
from datetime import datetime
from pathlib import Path

STATE_KEY = (
    "src.vs.platform.reactivestorage.browser.reactiveStorageServiceImpl"
    ".persistentStorage.applicationUser"
)
OPENAI_KEY = "cursorAuth/openAIKey"
DEFAULT_BASE_URL = "http://10.0.22.110:31435/v1"
TUNNEL_URL_FILE = Path("/tmp/cursor-raider-tunnel.url")
BASE_URL = DEFAULT_BASE_URL
MODEL = "mistral:latest"
VERIFY_MODEL = "gpt-4o-mini"
API_KEY = "ollama"
# Provider labels (e.g. "Raider server") are not valid Ollama model IDs and break Verify.
INVALID_MODEL_NAMES = frozenset({"Raider server", "please-enable-some-models"})


def default_state_db() -> Path:
    return Path.home() / "Library/Application Support/Cursor/User/globalStorage/state.vscdb"


def cursor_is_running() -> bool:
    try:
        out = subprocess.run(
            ["pgrep", "-f", "/Applications/Cursor.app/Contents/MacOS/Cursor"],
            capture_output=True,
            text=True,
            check=False,
        )
        return out.returncode == 0
    except OSError:
        return False


def resolve_base_url(explicit: str | None = None) -> str:
    if explicit:
        url = explicit.rstrip("/")
        return url if url.endswith("/v1") else f"{url}/v1"

    env_url = os.environ.get("CURSOR_BASE_URL", "").strip()
    if env_url:
        url = env_url.rstrip("/")
        return url if url.endswith("/v1") else f"{url}/v1"

    if TUNNEL_URL_FILE.exists():
        url = TUNNEL_URL_FILE.read_text(encoding="utf-8").strip().rstrip("/")
        if url:
            return f"{url}/v1"

    return DEFAULT_BASE_URL


def print_manual_steps(base_url: str) -> None:
    print(
        f"""
Handmatig instellen in Cursor (betrouwbaarste methode):
  1. Cursor Settings openen (Cmd+Shift+J of tandwiel → Cursor Settings)
  2. Tab "Models"
  3. Zet "Override OpenAI Base URL" aan:
       {base_url}
  4. Verwijder eventueel "Raider server" uit de modellenlijst (geen geldige modelnaam)
  5. Klik "Add model" en typ exact: mistral:latest
  6. Vink mistral:latest AAN in de modellenlijst (vóór verificatie!)
  7. API Key: ollama → klik Verify
  8. Start een nieuwe chat in Ask mode en kies mistral:latest bovenaan

Cursor stuurt BYOK-verzoeken via hun cloud — private IP (10.x.x.x) werkt niet.
Gebruik eerst: task cursor-tunnel  (publieke HTTPS-URL via Cloudflare).
"""
    )


def clean_model_names(names: list[str] | None) -> list[str]:
    kept: list[str] = []
    for name in names or []:
        if name in INVALID_MODEL_NAMES or name in kept:
            continue
        kept.append(name)
    return kept


def patch_user(data: dict) -> dict:
    data["openAIBaseUrl"] = BASE_URL
    data["useOpenAIKey"] = True

    ai = data.setdefault("aiSettings", {})
    user_models = clean_model_names(ai.get("userAddedModels"))
    for name in (MODEL, VERIFY_MODEL):
        if name not in user_models:
            user_models.append(name)
    ai["userAddedModels"] = user_models

    enabled = set(clean_model_names(ai.get("modelOverrideEnabled")))
    enabled.update({MODEL, VERIFY_MODEL})
    ai["modelOverrideEnabled"] = sorted(enabled)

    model_config = ai.setdefault("modelConfig", {})
    composer = model_config.setdefault("composer", {})
    composer["modelName"] = MODEL
    composer["maxMode"] = False
    composer["selectedModels"] = [{"modelId": MODEL, "parameters": []}]

    return data


def checkpoint_wal(db_path: Path) -> None:
    conn = sqlite3.connect(db_path)
    try:
        conn.execute("PRAGMA wal_checkpoint(TRUNCATE)")
        conn.commit()
    finally:
        conn.close()


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--base-url",
        help="OpenAI-compatible base URL (default: CURSOR_BASE_URL, tunnel file, or LAN IP)",
    )
    return parser.parse_args()


def main() -> int:
    global BASE_URL
    args = parse_args()
    BASE_URL = resolve_base_url(args.base_url)

    if BASE_URL.startswith("http://10.") or BASE_URL.startswith("http://192.168."):
        print(
            "Waarschuwing: private IP in Base URL — Cursor Agent/Chat faalt vaak met "
            "'Access to private networks is forbidden'. Gebruik: task cursor-tunnel",
            file=sys.stderr,
        )

    if cursor_is_running():
        print("Cursor draait nog. Sluit Cursor volledig af met Cmd+Q.", file=sys.stderr)
        print_manual_steps(BASE_URL)
        return 2

    db_path = default_state_db()
    if not db_path.exists():
        print(f"Cursor state database not found: {db_path}", file=sys.stderr)
        return 1

    backup = db_path.with_name(
        f"state.vscdb.bak-raider-{datetime.now().strftime('%Y%m%d-%H%M%S')}"
    )
    shutil.copy2(db_path, backup)
    print(f"Backup: {backup}")

    checkpoint_wal(db_path)

    conn = sqlite3.connect(db_path)
    try:
        row = conn.execute(
            "SELECT value FROM ItemTable WHERE key = ?", (STATE_KEY,)
        ).fetchone()
        if not row:
            print(f"Key not found in Cursor DB: {STATE_KEY}", file=sys.stderr)
            return 1

        data = json.loads(row[0])
        patched = patch_user(data)
        conn.execute(
            "UPDATE ItemTable SET value = ? WHERE key = ?",
            (json.dumps(patched, separators=(",", ":")), STATE_KEY),
        )

        existing_key = conn.execute(
            "SELECT value FROM ItemTable WHERE key = ?", (OPENAI_KEY,)
        ).fetchone()
        if existing_key:
            conn.execute(
                "UPDATE ItemTable SET value = ? WHERE key = ?",
                (API_KEY, OPENAI_KEY),
            )
        else:
            conn.execute(
                "INSERT INTO ItemTable (key, value) VALUES (?, ?)",
                (OPENAI_KEY, API_KEY),
            )

        conn.commit()
        conn.execute("PRAGMA wal_checkpoint(TRUNCATE)")
    finally:
        conn.close()

    print("Cursor configured:")
    print(f"  Base URL : {BASE_URL}")
    print(f"  Model    : {MODEL}")
    print()
    print("Start Cursor opnieuw en kies mistral:latest in een nieuwe chat (Ask mode).")
    print_manual_steps(BASE_URL)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
