#!/usr/bin/env bash
# Deploy Cloud Run proxy (sandbox-tomvdb-458407). Upstream must be public HTTPS (CF tunnel).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
PROJECT="${GCP_PROJECT:-sandbox-tomvdb-458407}"
REGION="${GCP_REGION:-europe-west1}"
SERVICE="${GCP_SERVICE:-cursor-ollama-proxy}"
UPSTREAM="${OLLAMA_UPSTREAM:-}"
API_KEY="${PROXY_API_KEY:-}"

usage() {
  cat <<EOF
Usage: $(basename "$0") {up|down|status}

  up      Build + deploy Cloud Run proxy
  down    Delete Cloud Run service (full teardown)
  status  Show service URL if deployed

Required for up:
  OLLAMA_UPSTREAM  Public HTTPS base (no /v1), e.g. https://mistral.example.com
  PROXY_API_KEY    Optional Bearer token Cursor sends as API key

Example:
  OLLAMA_UPSTREAM=https://your-cf-hostname PROXY_API_KEY=\$(openssl rand -hex 16) \\
    bash gcp/ollama-proxy/deploy.sh up
EOF
}

require_gcloud() {
  command -v gcloud >/dev/null 2>&1 || {
    echo "gcloud not found." >&2
    exit 1
  }
}

cmd_up() {
  require_gcloud
  [[ -n "$UPSTREAM" ]] || {
    echo "Set OLLAMA_UPSTREAM (public HTTPS URL of Ollama tunnel)" >&2
    exit 1
  }

  gcloud config set project "$PROJECT" >/dev/null
  gcloud run deploy "$SERVICE" \
    --source "${ROOT}/gcp/ollama-proxy" \
    --region "$REGION" \
    --platform managed \
    --allow-unauthenticated \
    --set-env-vars "OLLAMA_UPSTREAM=${UPSTREAM},PROXY_API_KEY=${API_KEY}" \
    --memory 256Mi \
    --cpu 1 \
    --timeout 600 \
    --quiet

  local url
  url="$(gcloud run services describe "$SERVICE" --region "$REGION" --format='value(status.url)')"
  echo ""
  echo "Cloud Run proxy: ${url}/v1"
  echo "Cursor API key: ${API_KEY:-ollama}"
  echo "${url}" >"${ROOT}/.cursor-raider-proxy-url"
  echo "Saved to .cursor-raider-proxy-url"
}

cmd_down() {
  require_gcloud
  gcloud config set project "$PROJECT" >/dev/null
  gcloud run services delete "$SERVICE" --region "$REGION" --quiet 2>/dev/null || true
  rm -f "${ROOT}/.cursor-raider-proxy-url"
  echo "Removed Cloud Run service ${SERVICE} in ${PROJECT}."
}

cmd_status() {
  require_gcloud
  gcloud config set project "$PROJECT" >/dev/null
  gcloud run services describe "$SERVICE" --region "$REGION" \
    --format='table(status.url,status.conditions[0].status)' 2>/dev/null || echo "Not deployed"
}

case "${1:-}" in
  up) cmd_up ;;
  down) cmd_down ;;
  status) cmd_status ;;
  -h|--help|help) usage ;;
  *) usage; exit 1 ;;
esac
