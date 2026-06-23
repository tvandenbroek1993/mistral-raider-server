#!/usr/bin/env bash
# Test Ollama API endpoints. Use SMOKE=1 for quick health check only.
set -euo pipefail

OLLAMA_URL="${OLLAMA_URL:-http://localhost:11434}"
MODEL="${MODEL:-tinyllama}"
CURL_TIMEOUT="${CURL_TIMEOUT:-600}"
NUM_PREDICT="${NUM_PREDICT:-32}"

echo "=== Ollama test script ==="
echo "URL: $OLLAMA_URL  Model: $MODEL"
echo ""

echo "1. Health check"
curl -sf --max-time 10 "$OLLAMA_URL/" >/dev/null && echo "   OK: Ollama is running"

echo ""
echo "2. Native API /api/generate"
RESP=$(curl -sf --max-time "$CURL_TIMEOUT" "$OLLAMA_URL/api/generate" \
  -d "{\"model\":\"$MODEL\",\"prompt\":\"Zeg hallo in het Nederlands.\",\"stream\":false,\"options\":{\"num_predict\":$NUM_PREDICT}}")
echo "$RESP" | python3 -c "import sys,json; d=json.load(sys.stdin); print('   Response:', d.get('response','')[:120].strip())"

echo ""
echo "3. OpenAI-compatible /v1/chat/completions"
RESP=$(curl -sf --max-time "$CURL_TIMEOUT" "$OLLAMA_URL/v1/chat/completions" \
  -H "Content-Type: application/json" \
  -d "{\"model\":\"$MODEL\",\"messages\":[{\"role\":\"user\",\"content\":\"Wat is data soevereiniteit? 1 zin.\"}],\"max_tokens\":$NUM_PREDICT}")
echo "$RESP" | python3 -c "import sys,json; d=json.load(sys.stdin); print('   Response:', d['choices'][0]['message']['content'][:120].strip())"

echo ""
echo "4. Models list"
curl -sf --max-time 10 "$OLLAMA_URL/api/tags" | python3 -c "
import sys,json
models = json.load(sys.stdin).get('models',[])
for m in models:
    print(f\"   - {m['name']} ({m.get('details',{}).get('parameter_size','?')})\")
"

if [[ "${SMOKE:-0}" == "1" ]]; then
  echo ""
  echo "=== Smoke test passed ==="
  exit 0
fi

echo ""
echo "5. Concurrency (3 parallel requests, num_predict=$NUM_PREDICT)"
START=$(date +%s)
for i in 1 2 3; do
  (
    T0=$(python3 -c 'import time; print(time.time())')
    R=$(curl -sf --max-time "$CURL_TIMEOUT" "$OLLAMA_URL/api/generate" \
      -d "{\"model\":\"$MODEL\",\"prompt\":\"Noem 1 land ($i).\",\"stream\":false,\"options\":{\"num_predict\":$NUM_PREDICT}}")
    T1=$(python3 -c 'import time; print(time.time())')
    ELAPSED=$(python3 -c "print(round($T1-$T0,1))")
    TOKENS=$(echo "$R" | python3 -c "import sys,json; print(json.load(sys.stdin).get('eval_count',0))")
    TPS=$(python3 -c "print(round($TOKENS/$ELAPSED,2) if $ELAPSED > 0 and $TOKENS > 0 else 0)")
    echo "   Request $i: ${ELAPSED}s, ${TOKENS} tokens, ~${TPS} tok/s"
  ) &
done
wait
END=$(date +%s)
echo "   Total: $((END-START))s"

echo ""
echo "=== All tests passed ==="
