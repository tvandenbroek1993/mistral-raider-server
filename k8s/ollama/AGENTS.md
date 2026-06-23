# AGENTS.md — k8s/ollama/

Lokale Ollama via kind + Helm (`otwld/ollama`). Raider mistral: zie `k8s/mistral/`.

## Lokaal

| Context | Model | Poort |
|---|---|---|
| `kind-mistral` | `tinyllama` | localhost:11434 |

```bash
task ollama-local-up
task ollama-local-smoke
task ollama-local-down
```

Values: `values.yaml` + `values.local.yaml`. Testscript: `scripts/test-ollama.sh`.

## Raider (gemma)

Gemma draait in ns `ollama`, NodePort 31434 — niet via deze map deployen.

## Troubleshooting

Pod niet Ready → model downloadt nog. Logs: `kubectl -n ollama logs -l app.kubernetes.io/name=ollama`.
