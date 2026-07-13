#!/usr/bin/env bash
# Deploy or remove Cloudflare named tunnel on Raider (ns ollama-mistral).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
KUBE_CONTEXT="${KUBE_CONTEXT:-raider}"
KUBECONFIG="${KUBECONFIG:-${ROOT}/k8s/kubeconfig.yml}"
NS="ollama-mistral"
DEPLOY="${ROOT}/k8s/mistral/cloudflared/deployment.yaml"
SECRET_EXAMPLE="${ROOT}/k8s/mistral/cloudflared/secret.yaml.example"
SECRET_LOCAL="${ROOT}/k8s/mistral/cloudflared/secret.yaml"
STABLE_URL_FILE="${ROOT}/.cursor-raider-base-url"

usage() {
  cat <<EOF
Usage: $(basename "$0") {up|down|status}

  up      Create secret (from CF_TUNNEL_TOKEN or secret.yaml) + deploy cloudflared
  down    Remove tunnel deployment + secret (Ollama untouched)
  status  Show deployment + optional stable URL file

Setup (once):
  1. Cloudflare Zero Trust → Networks → Tunnels → Create tunnel
  2. Public hostname → Service: http://mistral-ollama.ollama-mistral.svc.cluster.local:11434
  3. Copy install token → export CF_TUNNEL_TOKEN='...'
  4. bash scripts/cursor-raider-tunnel-k8s.sh up
  5. Save public hostname: echo 'https://your-hostname' > .cursor-raider-base-url

Teardown: bash scripts/cursor-raider-tunnel-k8s.sh down
EOF
}

k() {
  kubectl --context "$KUBE_CONTEXT" --kubeconfig "$KUBECONFIG" -n "$NS" "$@"
}

cmd_up() {
  if ! k get svc mistral-ollama --request-timeout=10s >/dev/null 2>&1; then
    echo "mistral-ollama not found. Run: task mistral-raider-up" >&2
    exit 1
  fi

  if [[ -n "${CF_TUNNEL_TOKEN:-}" ]]; then
    k create secret generic cursor-ollama-tunnel-token \
      --from-literal=token="$CF_TUNNEL_TOKEN" \
      --dry-run=client -o yaml | k apply -f -
  elif [[ -f "$SECRET_LOCAL" ]]; then
    k apply -f "$SECRET_LOCAL"
  else
    echo "Set CF_TUNNEL_TOKEN or create ${SECRET_LOCAL} from secret.yaml.example" >&2
    exit 1
  fi

  k apply -f "$DEPLOY"
  k rollout status deployment/cursor-ollama-tunnel --timeout=120s
  echo ""
  echo "Tunnel pod running. Set stable URL in .cursor-raider-base-url (from Cloudflare dashboard)."
  echo "Then: task cursor-raider-setup  (or CURSOR_BASE_URL=https://host/v1 python3 scripts/cursor-raider-model-setup.py)"
}

cmd_down() {
  k delete deployment cursor-ollama-tunnel --ignore-not-found
  k delete secret cursor-ollama-tunnel-token --ignore-not-found
  rm -f "$STABLE_URL_FILE"
  echo "Removed cursor-ollama-tunnel from ${NS}. Ollama API unchanged."
  echo "Also delete the tunnel in Cloudflare dashboard if no longer needed."
}

cmd_status() {
  k get deployment cursor-ollama-tunnel 2>/dev/null || echo "Deployment: not installed"
  k get pods -l app=cursor-ollama-tunnel 2>/dev/null || true
  if [[ -f "$STABLE_URL_FILE" ]]; then
    echo "Stable URL file: $(cat "$STABLE_URL_FILE")"
  else
    echo "Stable URL file: not set (.cursor-raider-base-url)"
  fi
}

case "${1:-}" in
  up) cmd_up ;;
  down) cmd_down ;;
  status) cmd_status ;;
  -h|--help|help) usage ;;
  *) usage; exit 1 ;;
esac
