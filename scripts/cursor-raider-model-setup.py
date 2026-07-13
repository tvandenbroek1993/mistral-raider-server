#!/usr/bin/env python3
"""Configure Cursor to use Raiders Ollama (OpenAI-compatible) endpoint.

Ask mode only — Composer 2.5 cannot use BYOK. Prefer manual setup while Cursor
is open (print_manual_steps). DB patching requires Cursor fully quit (Cmd+Q).

Reset: python3 scripts/cursor-raider-model-setup.py --reset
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
STABLE_URL_FILE = Path(__file__).resolve().parent.parent / ".cursor-raider-base-url"
BASE_URL = DEFAULT_BASE_URL
MODEL = "mistral-nemo:latest"
VERIFY_MODEL = "gpt-4o-mini"
API_KEY = "ollama"
INVALID_MODEL_NAMES = frozenset({"Raider server", "please-enable-some-models", "mistral:latest", "mistral"})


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

    if STABLE_URL_FILE.exists():
        url = STABLE_URL_FILE.read_text(encoding="utf-8").strip().rstrip("/")
        if url:
            return f"{url}/v1"

    return DEFAULT_BASE_URL


def print_manual_steps(base_url: str) -> None:
    print(
        f"""
Handmatig instellen in Cursor (betrouwbaarste methode):
  1. Cursor Settings (Cmd+Shift+J) → tab Models
  2. Override OpenAI Base URL: {base_url}
  3. Verwijder "Raider server" uit modellenlijst (ongeldige naam)
  4. Add model → exact: mistral → vink AAN vóór Verify
  5. API Key: ollama → Verify
  6. Nieuwe chat → Ask mode → kies mistral (niet Composer 2.5)

Ask mode only: Composer 2.5 is Cursor-eigen en werkt niet met BYOK.
  BYOK uit voor Composer: Cmd+Shift+0

Mac tunnel:  task cursor-tunnel  →  task cursor-raider-setup
Server tunnel: task cursor-raider-tunnel-up  (stabiele URL, geen Mac nodig)

Opruimen als het niet werkt:
  task cursor-cleanup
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

    return data


def reset_user(data: dict) -> dict:
    data.pop("openAIBaseUrl", None)
    data["useOpenAIKey"] = False

    ai = data.setdefault("aiSettings", {})
    ai["userAddedModels"] = [
        n for n in clean_model_names(ai.get("userAddedModels")) if n not in {MODEL, VERIFY_MODEL}
    ]
    ai["modelOverrideEnabled"] = [
        n
        for n in clean_model_names(ai.get("modelOverrideEnabled"))
        if n not in {MODEL, VERIFY_MODEL}
    ]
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
        help="OpenAI-compatible base URL (default: env, tunnel file, stable file, or LAN IP)",
    )
    parser.add_argument(
        "--reset",
        action="store_true",
        help="Remove Raider BYOK settings from Cursor DB (Cursor must be quit)",
    )
    return parser.parse_args()


def apply_patch(db_path: Path, transform) -> int:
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
        patched = transform(data)
        conn.execute(
            "UPDATE ItemTable SET value = ? WHERE key = ?",
            (json.dumps(patched, separators=(",", ":")), STATE_KEY),
        )
        conn.commit()
        conn.execute("PRAGMA wal_checkpoint(TRUNCATE)")
    finally:
        conn.close()
    return 0


def main() -> int:
    global BASE_URL
    args = parse_args()
    BASE_URL = resolve_base_url(args.base_url)

    if not args.reset and (
        BASE_URL.startswith("http://10.") or BASE_URL.startswith("http://192.168.")
    ):
        print(
            "Waarschuwing: private IP in Base URL — Cursor blokkeert dit.\n"
            "Gebruik: task cursor-tunnel  of  task cursor-raider-tunnel-up",
            file=sys.stderr,
        )

    if cursor_is_running():
        print("Cursor draait nog. Sluit Cursor volledig af met Cmd+Q.", file=sys.stderr)
        if not args.reset:
            print_manual_steps(BASE_URL)
        return 2

    db_path = default_state_db()
    if not db_path.exists():
        print(f"Cursor state database not found: {db_path}", file=sys.stderr)
        return 1

    if args.reset:
        rc = apply_patch(db_path, reset_user)
        if rc == 0:
            print("Cursor BYOK reset. Start Cursor opnieuw; zet Override URL uit in Settings.")
        return rc

    rc = apply_patch(db_path, patch_user)
    if rc != 0:
        return rc

    conn = sqlite3.connect(db_path)
    try:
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

    print("Cursor configured (Ask mode):")
    print(f"  Base URL : {BASE_URL}")
    print(f"  Model    : {MODEL}")
    print()
    print_manual_steps(BASE_URL)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
