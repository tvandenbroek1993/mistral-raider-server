#!/usr/bin/env bash
# Mac-side Cloudflare quick tunnel for Cursor BYOK.
# Cursor routes via their cloud — only public HTTPS URLs work (not 10.x.x.x or localhost).
#
# Foreground: task cursor-tunnel  (Ctrl+C or task cursor-tunnel-down stops it)
set -euo pipefail

KUBE_CONTEXT="${KUBE_CONTEXT:-raider}"
KUBE_NS="${KUBE_NS:-ollama-mistral}"
KUBE_SVC="${KUBE_SVC:-mistral-ollama}"
KUBE_SVC_PORT="${KUBE_SVC_PORT:-11434}"
LOCAL_PORT="${LOCAL_PORT:-11435}"
OLLAMA_NODEPORT_URL="${OLLAMA_NODEPORT_URL:-http://10.0.22.110:31435}"
CF_LOG="${CF_LOG:-/tmp/cursor-raider-cf.log}"
URL_FILE="${URL_FILE:-/tmp/cursor-raider-tunnel.url}"
PF_PID_FILE="${PF_PID_FILE:-/tmp/cursor-raider-pf.pid}"
CF_PID_FILE="${CF_PID_FILE:-/tmp/cursor-raider-cf.pid}"

PF_PID=""
WATCHER_PID=""
UPSTREAM_URL=""
UPSTREAM_MODE=""

usage() {
  cat <<EOF
Usage: $(basename "$0") {up|down|status|url|cleanup}

  up      Start tunnel (foreground — keep terminal open, or Ctrl+C to stop)
  down    Stop port-forward + cloudflared started by this script
  status  Show tunnel state; warn if saved URL is stale
  url     Print public HTTPS URL (no /v1 suffix)
  cleanup Same as down + remove /tmp state files

Workflow:
  Terminal 1: task cursor-tunnel
  Terminal 2: task cursor-raider-setup   (Cursor quit with Cmd+Q first)

Teardown if it does not work:
  task cursor-tunnel-down    # or: bash scripts/cursor-raider-tunnel.sh cleanup
EOF
}

require_cloudflared() {
  command -v cloudflared >/dev/null 2>&1 || {
    echo "cloudflared not found. Install: brew install cloudflared" >&2
    exit 1
  }
}

require_kubectl() {
  command -v kubectl >/dev/null 2>&1
}

kube_reachable() {
  require_kubectl || return 1
  kubectl --context "$KUBE_CONTEXT" get "svc/${KUBE_SVC}" -n "$KUBE_NS" --request-timeout=8s >/dev/null 2>&1
}

wait_http() {
  local url=$1 seconds=${2:-20}
  for _ in $(seq 1 "$seconds"); do
    if curl -sf --max-time 1 "${url}/" >/dev/null 2>&1; then
      return 0
    fi
    sleep 1
  done
  return 1
}

kill_pid_file() {
  local file=$1 label=$2
  [[ -f "$file" ]] || return 0
  local pid
  pid="$(cat "$file" 2>/dev/null || true)"
  if [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null; then
    kill "$pid" 2>/dev/null || true
    echo "Stopped ${label} (PID ${pid})"
  fi
  rm -f "$file"
}

cleanup_processes() {
  kill_pid_file "$PF_PID_FILE" "port-forward"
  kill_pid_file "$CF_PID_FILE" "cloudflared"
  [[ -n "$WATCHER_PID" ]] && kill "$WATCHER_PID" 2>/dev/null || true
  [[ -n "$PF_PID" ]] && kill "$PF_PID" 2>/dev/null || true
}

remove_state_files() {
  rm -f "$URL_FILE" "$CF_LOG" /tmp/cursor-raider-pf.log
}

resolve_upstream() {
  if curl -sf --max-time 2 "http://localhost:${LOCAL_PORT}/" >/dev/null 2>&1; then
    UPSTREAM_URL="http://localhost:${LOCAL_PORT}"
    UPSTREAM_MODE="existing port-forward on :${LOCAL_PORT}"
    PF_PID="$(lsof -ti ":${LOCAL_PORT}" 2>/dev/null | head -1 || true)"
    [[ -n "$PF_PID" ]] && echo "$PF_PID" >"$PF_PID_FILE"
    return 0
  fi

  if kube_reachable; then
    echo "Starting kubectl port-forward → localhost:${LOCAL_PORT} ..."
    kubectl --context "$KUBE_CONTEXT" port-forward \
      "svc/${KUBE_SVC}" "${LOCAL_PORT}:${KUBE_SVC_PORT}" \
      -n "$KUBE_NS" >/tmp/cursor-raider-pf.log 2>&1 &
    PF_PID=$!
    echo "$PF_PID" >"$PF_PID_FILE"
    echo -n "Waiting for localhost:${LOCAL_PORT}..."
    if wait_http "http://localhost:${LOCAL_PORT}" 20; then
      echo " ready"
      UPSTREAM_URL="http://localhost:${LOCAL_PORT}"
      UPSTREAM_MODE="kubectl port-forward"
      return 0
    fi
    echo " failed" >&2
    cat /tmp/cursor-raider-pf.log >&2
    kill "$PF_PID" 2>/dev/null || true
    rm -f "$PF_PID_FILE"
    PF_PID=""
  fi

  echo "Port-forward unavailable — fallback to NodePort ${OLLAMA_NODEPORT_URL}"
  if wait_http "$OLLAMA_NODEPORT_URL" 10; then
    UPSTREAM_URL="$OLLAMA_NODEPORT_URL"
    UPSTREAM_MODE="direct NodePort (VPN/LAN)"
    return 0
  fi

  echo "Ollama not reachable. Connect VPN or check ${OLLAMA_NODEPORT_URL}" >&2
  return 1
}

watch_for_url() {
  rm -f "$URL_FILE"
  while [[ ! -f "$URL_FILE" ]]; do
    local url
    url="$(grep -oE 'https://[a-z0-9-]+\.trycloudflare\.com' "$CF_LOG" 2>/dev/null | head -1 || true)"
    if [[ -n "$url" ]]; then
      echo "$url" >"$URL_FILE"
      echo ""
      echo "Tunnel ready (${UPSTREAM_MODE}):"
      echo "  Public URL : ${url}/v1  (Cursor Settings → Models)"
      echo ""
      echo "Next (Cursor quit with Cmd+Q first):"
      echo "  task cursor-raider-setup"
      echo ""
      echo "Stop: Ctrl+C or task cursor-tunnel-down"
      break
    fi
    sleep 1
  done
}

url_is_live() {
  local url=$1
  curl -sf --max-time 8 "${url}/" >/dev/null 2>&1
}

tunnel_up() {
  require_cloudflared
  resolve_upstream
  trap 'cleanup_processes' EXIT INT TERM

  : >"$CF_LOG"
  watch_for_url &
  WATCHER_PID=$!

  echo "Starting Cloudflare tunnel → ${UPSTREAM_URL} (${UPSTREAM_MODE})"
  cloudflared tunnel --no-autoupdate --protocol http2 --url "$UPSTREAM_URL" 2>&1 | tee -a "$CF_LOG" &
  local cf_pid=$!
  echo "$cf_pid" >"$CF_PID_FILE"
  wait "$cf_pid"
}

tunnel_down() {
  cleanup_processes
  echo "Mac tunnel stopped."
}

tunnel_cleanup() {
  tunnel_down
  remove_state_files
  echo "Removed /tmp cursor-raider state."
}

tunnel_status() {
  local pf_state="not running" cf_state="not running" url_state="none"

  if [[ -f "$PF_PID_FILE" ]]; then
    local pf_pid
    pf_pid="$(cat "$PF_PID_FILE")"
    if kill -0 "$pf_pid" 2>/dev/null; then
      pf_state="running (PID ${pf_pid})"
    else
      pf_state="stale PID file"
    fi
  fi

  if [[ -f "$CF_PID_FILE" ]]; then
    local cf_pid
    cf_pid="$(cat "$CF_PID_FILE")"
    if kill -0 "$cf_pid" 2>/dev/null; then
      cf_state="running (PID ${cf_pid})"
    else
      cf_state="stale PID file"
    fi
  fi

  if [[ -f "$URL_FILE" ]]; then
    local url
    url="$(tr -d '[:space:]' <"$URL_FILE")"
    if url_is_live "$url"; then
      url_state="live: ${url}/v1"
    else
      url_state="STALE (tunnel dead?): ${url} — run task cursor-tunnel"
    fi
  fi

  echo "Port-forward : ${pf_state}"
  echo "Cloudflared  : ${cf_state}"
  echo "Public URL   : ${url_state}"
}

tunnel_url() {
  if [[ -f "$URL_FILE" ]]; then
    local url
    url="$(tr -d '[:space:]' <"$URL_FILE")"
    if url_is_live "$url"; then
      cat "$URL_FILE"
      exit 0
    fi
    echo "Saved URL is stale. Run: task cursor-tunnel" >&2
    exit 1
  fi
  echo "No tunnel URL yet. Run: task cursor-tunnel" >&2
  exit 1
}

case "${1:-up}" in
  up) tunnel_up ;;
  down) tunnel_down ;;
  cleanup) tunnel_cleanup ;;
  status) tunnel_status ;;
  url) tunnel_url ;;
  -h|--help|help) usage ;;
  *) usage; exit 1 ;;
esac
