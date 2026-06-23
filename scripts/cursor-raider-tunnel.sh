#!/usr/bin/env bash
# Expose Raider Ollama via Cloudflare quick tunnel so Cursor's cloud backend can reach it.
# Cursor blocks private IPs (10.x.x.x); this gives a temporary public HTTPS URL.
set -euo pipefail

OLLAMA_URL="${OLLAMA_URL:-http://10.0.22.110:31435}"
PID_FILE="${PID_FILE:-/tmp/cursor-raider-tunnel.pid}"
LOG_FILE="${LOG_FILE:-/tmp/cursor-raider-tunnel.log}"
URL_FILE="${URL_FILE:-/tmp/cursor-raider-tunnel.url}"

usage() {
  cat <<EOF
Usage: $(basename "$0") {up|down|status|url}

  up      Start Cloudflare tunnel to \$OLLAMA_URL (default: $OLLAMA_URL)
  down    Stop running tunnel
  status  Show tunnel PID and public URL
  url     Print public base URL for Cursor (/v1 appended in setup script)

Cursor Settings after 'up':
  Override OpenAI Base URL: <printed-url>/v1
  API Key: ollama
  Model: mistral:latest

Keep this terminal open (or run via 'task cursor-tunnel'). Tunnel URL changes each restart.
EOF
}

require_cloudflared() {
  if ! command -v cloudflared >/dev/null 2>&1; then
    echo "cloudflared not found. Install: brew install cloudflared" >&2
    exit 1
  fi
}

check_ollama() {
  if ! curl -sf --max-time 5 "${OLLAMA_URL}/" >/dev/null; then
    echo "Ollama not reachable at ${OLLAMA_URL}" >&2
    echo "Check VPN/network or set OLLAMA_URL (e.g. http://localhost:11435 via SSH tunnel)." >&2
    exit 1
  fi
}

tunnel_up() {
  require_cloudflared
  check_ollama

  if [[ -f "$PID_FILE" ]]; then
    local old_pid
    old_pid="$(cat "$PID_FILE")"
    if kill -0 "$old_pid" 2>/dev/null; then
      echo "Tunnel already running (PID $old_pid)."
      tunnel_status
      exit 0
    fi
    rm -f "$PID_FILE" "$URL_FILE"
  fi

  : >"$LOG_FILE"
  cloudflared tunnel --no-autoupdate --url "$OLLAMA_URL" >>"$LOG_FILE" 2>&1 &
  local pid=$!
  echo "$pid" >"$PID_FILE"

  echo "Starting Cloudflare tunnel to ${OLLAMA_URL} (PID $pid)..."
  local url=""
  for _ in $(seq 1 60); do
    if ! kill -0 "$pid" 2>/dev/null; then
      echo "cloudflared exited. Log:" >&2
      tail -20 "$LOG_FILE" >&2
      rm -f "$PID_FILE"
      exit 1
    fi
    url="$(grep -oE 'https://[a-z0-9-]+\.trycloudflare\.com' "$LOG_FILE" | head -1 || true)"
    if [[ -n "$url" ]]; then
      break
    fi
    sleep 1
  done

  if [[ -z "$url" ]]; then
    echo "Timeout waiting for tunnel URL. Log: $LOG_FILE" >&2
    kill "$pid" 2>/dev/null || true
    rm -f "$PID_FILE"
    exit 1
  fi

  echo "$url" >"$URL_FILE"
  echo ""
  echo "Tunnel ready:"
  echo "  Public URL : ${url}"
  echo "  Cursor URL : ${url}/v1"
  echo "  PID        : $pid"
  echo "  Log        : $LOG_FILE"
  echo ""
  echo "Next (Cursor quit with Cmd+Q first):"
  echo "  CURSOR_BASE_URL=${url}/v1 python3 scripts/cursor-raider-model-setup.py"
  echo ""
  echo "Stop tunnel: task cursor-tunnel-down"
}

tunnel_down() {
  if [[ ! -f "$PID_FILE" ]]; then
    echo "No tunnel PID file ($PID_FILE)."
    return 0
  fi
  local pid
  pid="$(cat "$PID_FILE")"
  if kill -0 "$pid" 2>/dev/null; then
    kill "$pid" 2>/dev/null || true
    echo "Stopped tunnel PID $pid"
  else
    echo "Tunnel PID $pid not running."
  fi
  rm -f "$PID_FILE" "$URL_FILE"
}

tunnel_status() {
  if [[ -f "$PID_FILE" ]]; then
    local pid
    pid="$(cat "$PID_FILE")"
    if kill -0 "$pid" 2>/dev/null; then
      echo "Running (PID $pid)"
    else
      echo "Stale PID file (process not running)."
    fi
  else
    echo "Not running."
  fi
  if [[ -f "$URL_FILE" ]]; then
    echo "Public URL: $(cat "$URL_FILE")"
    echo "Cursor URL: $(cat "$URL_FILE")/v1"
  fi
}

tunnel_url() {
  if [[ -f "$URL_FILE" ]]; then
    cat "$URL_FILE"
    exit 0
  fi
  echo "No tunnel URL. Run: task cursor-tunnel" >&2
  exit 1
}

case "${1:-up}" in
  up) tunnel_up ;;
  down) tunnel_down ;;
  status) tunnel_status ;;
  url) tunnel_url ;;
  -h|--help|help) usage ;;
  *) usage; exit 1 ;;
esac
