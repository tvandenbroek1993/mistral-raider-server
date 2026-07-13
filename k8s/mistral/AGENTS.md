# AGENTS.md — k8s/mistral/

Twee aparte Ollama-releases + chat-UI met model switcher in ns `ollama-mistral`. Gemma blijft in ns `ollama` (31434).

| Release | Service | Model | NodePort |
|---------|---------|-------|----------|
| `mistral` | `mistral-ollama` | mistral-nemo (12B) | 31435 |
| `mistral-small` | `mistral-small-ollama` | mistral-small (24B) | 31437 |
| `mistral-ui` | `mistral-ui` | model switcher | 31436 |

## Lokaal testen

```bash
task nemo-local-up          # kind-cluster nemo, poort 11435
task nemo-local-smoke       # smoke test
task nemo-local-down        # opruimen
```

Chat UI lokaal: open `k8s/ollama/chat.html?url=http://localhost:11435` in browser.

## Deploy op raider

```bash
task mistral-raider-up              # Nemo 12B, NodePort 31435
task mistral-small-raider-up        # Small 24B, NodePort 31437 (CPU-only: traag)
task mistral-ui-up                  # nginx UI met model switcher, NodePort 31436
task mistral-raider-smoke NODE_IP=<ip>
task mistral-small-raider-smoke NODE_IP=<ip>
```

UI op raider: `http://<node-ip>:31436`. Dropdown wisselt tussen `/nemo`, `/small` en `/gemma` backends.

## Bestanden

| Bestand | Doel |
|---------|------|
| `values.yaml` | Gedeelde basis |
| `values-nemo.yaml` | Nemo 12B overrides |
| `values-small.yaml` | Small 24B overrides |
| `values.local.yaml` | Lokale kind-overrides |
| `kind-cluster.yaml` | kind-cluster `nemo` met port 11435 |
| `ui/nginx.conf` | `/nemo/`, `/small/` en `/gemma/` upstream routes |
| `cloudflared/` | Named CF tunnel voor Cursor BYOK (optioneel) |

Cursor tunnel deploy: `task cursor-raider-tunnel-up` (CF_TUNNEL_TOKEN). Down: `task cursor-raider-tunnel-down`.

## Veiligheid

- Raakt gemma/andere apps niet aan (eigen ns `ollama-mistral`).
- UI nginx proxy't `/nemo/` → `mistral-ollama:11434`, `/small/` → `mistral-small-ollama:11434`, `/gemma/` → `ollama.ollama:11434`.
