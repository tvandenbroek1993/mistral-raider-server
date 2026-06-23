# Mistral op raider (Nemo 12B + Small 24B)

Twee aparte Ollama-releases in namespace `ollama-mistral`. Gemma (`gemma4:e4b`) blijft ongemoeid in namespace `ollama` op NodePort `31434`.

| Release | Model | API NodePort | RAM (limit) |
|---------|-------|--------------|-------------|
| `mistral` | `mistral-nemo` (12B, ~8 GB) | 31435 | 16 Gi |
| `mistral-small` | `mistral-small` (24B, ~14 GB) | 31437 | 28 Gi |
| UI (`mistral-ui`) | model switcher | 31436 | — |

De chat-UI heeft een dropdown om tussen beide modellen te wisselen. Bij wisselen wordt het gesprek gewist.

**CPU-realiteit:** server heeft geen GPU. Small 24B draait wel, maar traag (~1-4 tokens/sec). Het grote model heeft `OLLAMA_KEEP_ALIVE: 10m` zodat RAM vrijkomt als het idle is.

## Lokaal testen (Nemo, mirrors raider-deploy)

```bash
task nemo-local-up      # kind + Nemo 12B (~8 GB download, eerste keer 10–20 min)
task nemo-local-smoke   # snelle rooktest
task nemo-local-down    # cluster opruimen
```

API bereikbaar op `http://localhost:11435`.

Chat UI lokaal: open `k8s/ollama/chat.html?url=http://localhost:11435` in de browser.

## Deploy op raider

```bash
task k8s-setup
kubectl config use-context raider

# Nemo 12B (als die nog niet draait)
task mistral-raider-up

# Small 24B (aparte release)
task mistral-small-raider-up

# UI met model switcher
task mistral-ui-up
```

Open in browser: `http://<node-ip>:31436` (node-IP: `kubectl get nodes -o wide` → verwacht `10.0.22.110`)

nginx proxy't `/nemo/` en `/small/` naar de juiste Ollama-service — geen CORS, geen hardcoded IP.

## Test API

```bash
task mistral-raider-smoke NODE_IP=<k8s-node-ip>        # Nemo 12B (31435)
task mistral-small-raider-smoke NODE_IP=<k8s-node-ip>  # Small 24B (31437)
```

## Rollback

```bash
task mistral-ui-down
helm uninstall mistral-small -n ollama-mistral --kube-context raider --kubeconfig k8s/kubeconfig.yml
helm uninstall mistral -n ollama-mistral --kube-context raider --kubeconfig k8s/kubeconfig.yml
kubectl delete ns ollama-mistral --context raider
```

## Bestanden

| Bestand | Doel |
|---------|------|
| `values.yaml` | Gedeelde Helm-basis (image, probes, service-type) |
| `values-nemo.yaml` | Nemo 12B (release `mistral`, NodePort 31435) |
| `values-small.yaml` | Small 24B (release `mistral-small`, NodePort 31437) |
| `values.local.yaml` | Lokale kind-overrides (minder CPU/geheugen) |
| `kind-cluster.yaml` | Kind-cluster met port 11435 voor lokale tests |
| `ui/` | nginx-deployment + model-switcher chat-UI |
