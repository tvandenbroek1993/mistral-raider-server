# Ollama lokaal via kind + Helm

Lokale test-setup die aansluit op de **raider**-server (CPU-only, probe-tuning). Raider-deploy voor mistral staat in [`../mistral/`](../mistral/).

## Snel starten

```bash
task ollama-local-up      # kind + Ollama + tinyllama (~3-5 min eerste keer)
task ollama-local-smoke   # snelle test
task ollama-local-down    # cluster opruimen
```

Geen port-forward nodig: Ollama is bereikbaar op `http://localhost:11434`.

## Vraag stellen

### Chat UI (browser)

Open [`chat.html`](chat.html) lokaal (`?url=http://localhost:11435`), of gebruik de server-UI op `http://<node-ip>:31436` (`task mistral-ui-up`) met model switcher.

Bij een CORS-fout: zet `OLLAMA_ORIGINS=*` op de Ollama-pod en herstart.

### curl

```bash
curl http://localhost:11434/api/generate \
  -d '{"model":"tinyllama","prompt":"Wat is data soevereiniteit?","stream":false}'
```

OpenAI-compatibel:

```bash
curl http://localhost:11434/v1/chat/completions \
  -H "Content-Type: application/json" \
  -d '{"model":"tinyllama","messages":[{"role":"user","content":"Hallo"}]}'
```

## Modellen per omgeving

| Omgeving | Model | Doel |
|----------|-------|------|
| Lokaal (kind `mistral`) | `tinyllama` | Snelle deploy-validatie |
| Lokaal (kind `nemo`) | `mistral-nemo` | Echte model-test — `task nemo-local-up` |
| Raider (server) | `mistral-nemo` + `mistral-small` | Productie-inference — zie [`k8s/mistral/`](../mistral/) |

## Server-realiteit (raider)

- **Geen GPU** — 12 CPU, ~64 GB RAM, k8s v1.32
- Gemma draait in namespace `ollama` (NodePort `31434`)
- Mistral: aparte release in `ollama-mistral` (NodePort `31435`) — `task mistral-raider-up`
- Default StorageClass: `local-path`

## Troubleshooting

| Probleem | Oplossing |
|----------|-----------|
| `kind load docker-image` faalt | Normaal op Mac — task gaat door; cluster pulled image zelf |
| Pod niet Ready | Model download duurt 1-5 min; check logs: `kubectl -n ollama logs -l app.kubernetes.io/name=ollama` |
| `localhost:11434` unreachable | Check pod: `kubectl -n ollama get pods` |

## Bestanden

| Bestand | Doel |
|---------|------|
| `values.yaml` | Gedeeld (probes, NodePort, image-tag, concurrency) |
| `values.local.yaml` | tinyllama voor kind |
| `kind-cluster.yaml` | kind cluster + port mapping 31434→11434 |
| `chat.html` | Chat-UI voor mistral op raider (NodePort 31435) |
| `scripts/test-ollama.sh` | Smoke test / benchmark (hergebruikt door `mistral-raider-smoke`) |
