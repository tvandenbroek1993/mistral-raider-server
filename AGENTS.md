# AGENTS.md — raiders-server-admin

Context voor AI-agents die in deze repo werken.

## Wat doet deze repo

Infra-as-code voor de Raiders-server bij Springbok Agency. De stack van onder naar boven:

```
Proxmox host (10.0.17.69)
  └── VM: k8s-01 (10.0.22.110)  — Ubuntu 24.04, 12 CPU, 64 GB RAM
        └── Kubernetes cluster (context: raider)
              ├── Ollama gemma (namespace: ollama, NodePort 31434) — gemma4:e4b
              └── Ollama mistral (namespace: ollama-mistral)
                    ├── mistral-nemo 12B (NodePort 31435)
                    ├── mistral-small 24B (NodePort 31437)
                    └── chat-UI met model switcher (NodePort 31436)
```

Lokale ontwikkeling:
- `tinyllama` via `ollama-local-up` (snelle deploy-validatie, kind-cluster `mistral`)
- `mistral-nemo` via `nemo-local-up` (echte model-test, kind-cluster `nemo`, poort 11435)

## Architectuurprincipes

- **KISS** — simpel houden. Geen abstractielagen tenzij noodzakelijk.
- **Idempotent** — elke playbook/task moet veilig meerdere keren uitvoerbaar zijn zonder bijeffecten.
- **Secrets in vault** — wachtwoorden en gevoelige waarden horen in `vault.yml` (Ansible Vault). Nooit hardcoderen in playbooks of commando's.
- **Task shortcuts** — gebruik `task <naam>` i.p.v. lange commando's. Zie `Taskfile.yml` of `task --list`.
- **Repo-root als werkmap** — Ansible leest `ansible.cfg` in de root; draai alle `ansible` en `task` commando's vanuit de repository-root.

## Codeprincipes

- Gebruik `community.proxmox` modules voor Proxmox API-calls (niet de `uri`-module tenzij de module ontbreekt).
- Variabelen gaan bovenaan een playbook in `vars:` of `vars_files:`, niet inline in tasks.
- Tags (`template`, `vms`) opdelen van grote playbooks zodat je deelstappen kunt uitvoeren.
- Helm values opsplitsen per omgeving: `values.yaml` (gedeeld) + `values.<env>.yaml` (override).
- Voeg nieuwe VMs toe aan de `vms`-lijst in `ansible/proxmox_vm.yml`, niet als losse playbooks.

## Directory-overzicht

| Map/bestand | Inhoud |
|---|---|
| `ansible/` | Ansible playbooks, inventory en cloud-init snippets |
| `k8s/` | Kubernetes kubeconfig en Helm-based deployments |
| `k8s/ollama/` | Ollama lokale kind-cluster setup + gemma op raider |
| `k8s/mistral/` | Aparte mistral-release op raider (Helm values) |
| `Taskfile.yml` | go-task shortcuts voor alle dagelijkse commando's |
| `vault.yml` | Ansible Vault met secrets (nooit plaintext committen) |
| `vault.yml.example` | Lege template om te zien welke vault-variabelen bestaan |
| `requirements.txt` | Gepinde Python-packages (proxmoxer, ansible-core, …) |
| `ansible/requirements.yml` | Ansible Galaxy collections (`community.proxmox`) |
| `ansible.cfg` | Wijst inventory naar `ansible/inventory.ini` |

## Infrastructuur

| Host | IP | Rol |
|---|---|---|
| Proxmox | `10.0.17.69` | Hypervisor, beheerd via Ansible |
| k8s-01 | `10.0.22.110` | Kubernetes node (raider context) |

Netwerk: alles binnen LAN `10.0.16.0/21`. Geen publieke toegang.

## Veelgebruikte tasks

```bash
task setup            # pip + ansible-galaxy installeren
task ping             # Ansible connectivity test
task proxmox          # Proxmox users/groepen/firewall toepassen
task vm               # Ubuntu VM bouwen en clonen
task host-firewall    # nftables firewall deployen
task edit-vault       # vault.yml bekijken/aanpassen
task k8s-setup        # kubeconfig mergen in ~/.kube/config
task ollama-local-up  # lokale kind cluster + tinyllama (deploy-validatie)
task ollama-local-down # kind cluster opruimen
task nemo-local-up    # lokale kind cluster + Nemo 12B (model-test, poort 11435)
task nemo-local-smoke # smoke test Nemo lokaal
task nemo-local-down  # Nemo kind cluster opruimen
task mistral-raider-up # Nemo 12B deploy op raider (ns ollama-mistral, NodePort 31435)
task mistral-small-raider-up # Small 24B deploy op raider (NodePort 31437, CPU-only: traag)
task mistral-ui-up     # chat-UI met model switcher op raider (NodePort 31436)
task mistral-raider-smoke NODE_IP=<ip> # smoke test Nemo API op raider
task mistral-small-raider-smoke NODE_IP=<ip> # smoke test Small 24B API op raider
task cursor-tunnel / cursor-raider-setup  # Mac quick tunnel (Ask mode)
task cursor-raider-tunnel-up              # stabiele CF tunnel op Raider
task cursor-cleanup                       # alles opruimen (Ollama blijft)
```

## Cursor + Raider (Ask mode)

BYOK gaat via Cursor-cloud → alleen publieke HTTPS (niet 10.x). Composer 2.5 werkt niet met BYOK (Cmd+Shift+0 om uit te zetten).

Mac: `cursor-tunnel` → `cursor-raider-setup` (Cursor quit). Server: `CF_TUNNEL_TOKEN=… cursor-raider-tunnel-up`. GCP optioneel: `cursor-raider-proxy-up`.

Werkt niet? `task cursor-cleanup` (+ `RESET_CURSOR=1` voor Cursor DB reset).

## Veiligheidsregels voor agents

- **Lees `vault.yml` nooit uit** en schrijf er nooit plaintext in.
- Voer geen `ansible-playbook` uit zonder `--ask-vault-pass` waar de playbook `vars_files: ../vault.yml` bevat.
- Verwijder geen bestaande firewall-regels zonder te bevestigen dat de service bereikbaar blijft.
- Nemo 12B deploy via `task mistral-raider-up`, Small 24B via `task mistral-small-raider-up` — raakt gemma-release (ns `ollama`) niet aan.
- UI met model switcher: `task mistral-ui-up`. Dropdown wisselt tussen `/nemo`, `/small` en `/gemma` backends.
- Lokale Nemo-test: `task nemo-local-up` (kind-cluster `nemo`, poort 11435). Chat UI: `k8s/ollama/chat.html?url=http://localhost:11435`.
