#!/usr/bin/env bash
# Stop all Cursor↔Raider integrations (Mac tunnel, k8s tunnel, GCP proxy, tmp files).
# Does NOT remove Ollama/mistral workloads — only the Cursor bridge layers.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
RESET_CURSOR="${RESET_CURSOR:-0}"

echo "=== Cursor Raider cleanup ==="

bash "${ROOT}/scripts/cursor-raider-tunnel.sh" cleanup 2>/dev/null || true

if command -v kubectl >/dev/null 2>&1; then
  bash "${ROOT}/scripts/cursor-raider-tunnel-k8s.sh" down 2>/dev/null || true
fi

if command -v gcloud >/dev/null 2>&1 && [[ -f "${ROOT}/gcp/ollama-proxy/deploy.sh" ]]; then
  bash "${ROOT}/gcp/ollama-proxy/deploy.sh" down 2>/dev/null || true
fi

rm -f "${ROOT}/.cursor-raider-base-url" "${ROOT}/.cursor-raider-proxy-url"

if [[ "$RESET_CURSOR" == "1" ]]; then
  echo "Resetting Cursor BYOK settings (Cursor must be quit)..."
  python3 "${ROOT}/scripts/cursor-raider-model-setup.py" --reset || true
fi

echo ""
echo "Done. Ollama on Raider (mistral-raider-up) is unchanged."
echo "Optional: delete Cloudflare tunnel in Zero Trust dashboard."
echo "Optional Cursor DB reset: RESET_CURSOR=1 task cursor-cleanup"
