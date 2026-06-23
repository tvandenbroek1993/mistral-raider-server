# AGENTS.md — k8s/

Kubeconfig en Helm-deployments voor raider (`k8s-01`, `10.0.22.110`, geen GPU).

## Contexts

```bash
task k8s-setup
kubectl config use-context raider      # productie
kubectl config use-context kind-mistral # lokaal (tinyllama)
kubectl config use-context kind-nemo    # lokaal (Nemo 12B)
```

## Mapstructuur

| Map | Inhoud |
|---|---|
| `kubeconfig.yml` | Raider kubeconfig |
| `ollama/` | Lokaal kind (tinyllama) + gemma op raider (ns `ollama`, 31434) |
| `mistral/` | Nemo 12B + Small 24B op raider + lokale kind-setup (ns `ollama-mistral`) |

## Deployments op raider

| Namespace | NodePort | Model / functie |
|---|---|---|
| `ollama` | 31434 | gemma4:e4b |
| `ollama-mistral` | 31435 | mistral-nemo (API) |
| `ollama-mistral` | 31437 | mistral-small (API) |
| `ollama-mistral` | 31436 | chat-UI (Nemo, Small, Gemma) |

Deploy: `task mistral-raider-up` / `task mistral-small-raider-up` / `task mistral-ui-up`.

Lokaal testen: `task nemo-local-up` → API op `http://localhost:11435`, chat UI via `chat.html?url=http://localhost:11435`.

StorageClass: `local-path`. Helm altijd idempotent via `upgrade --install`.
