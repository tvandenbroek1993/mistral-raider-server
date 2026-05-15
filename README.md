# raiders-server-admin

Ansible config voor de Raiders-server (`10.0.17.69`, Ubuntu 25.10).

## Quickest way to use the server: Kubernetes

Verbinding maken met het raider-cluster (`10.0.22.110`):

```bash
brew install kubectl helm                  # eenmalig (helm nodig voor Ollama)
task k8s-setup                             # kubeconfig mergen in ~/.kube/config
kubectl config use-context raider          # context activeren
kubectl get nodes                          # verbinding testen
```

> Op WSL2/Linux zonder brew: `sudo apt install kubectl` en helm via
> `curl -fsSL https://raw.githubusercontent.com/helm/get-helm-3 | bash`.

> De kubeconfig staat in [`k8s/kubeconfig.yml`](k8s/kubeconfig.yml). `task k8s-setup` merged deze met je bestaande `~/.kube/config` zonder andere clusters te overschrijven.

## Quick start for using proxmox (one layer deeper than kubernetes, only use this if you need to create a new VM yourself)

```bash
brew install ansible go-task                          # eenmalig
task setup                                            # ansible collections installeren
ssh-keygen -t ed25519 -C "raiders-server-admin" \
  -f ~/.ssh/<your-key>                                # eenmalig: key aanmaken
ssh-add ~/.ssh/<your-key>                             # key in agent laden
task ping                                             # verbinding testen
task deploy                                           # playbook draaien (deploy-v voor verbose)
```

> `task key` gebruikt `$SSH_KEY_PATH` (default `~/.ssh/id_ed25519`). Override: `SSH_KEY_PATH=~/.ssh/mijn_key task key`.  
> Public key nog niet op de server? Zie **Server bootstrap**.  
> Alle taken: `task --list` — definities in [Taskfile.yml](Taskfile.yml).

### Storage

Het cluster heeft standaard geen StorageClass. Voor PVCs (Ollama, etc.) gebruiken
we [Rancher local-path-provisioner](k8s/storage/), gevendord onder
[`k8s/storage/`](k8s/storage/):

```bash
task k8s-storage          # eenmalig: provisioner installeren als default SC
```

### Ollama

[Ollama](k8s/ollama/) draait via de [otwld Helm chart](https://github.com/otwld/ollama-helm)
op het cluster, default met `gemma4:e4b`. Values staan in [`k8s/ollama/values.yaml`](k8s/ollama/values.yaml).

```bash
task ollama-deploy        # helm install/upgrade
task ollama-status        # pods/svc/pvc
task ollama-logs          # tail logs
```

API bereikbaar op `http://10.0.22.110:31434` (NodePort) zodra de pod `Ready` is.

## VS Code / Cursor

Deze repo bevat [`.vscode/extensions.json`](.vscode/extensions.json) met aanbeveling **Red Hat Ansible** (`redhat.ansible`). Open de map als workspace; bij de melding *Install Recommended Extensions* kun je die installeren.

Extensies worden per gebruiker geïnstalleerd, niet letterlijk “alleen op schijf in deze map”. Wil je de Ansible-extensie **alleen in dit project** actief hebben: installeer hem, zet hem daarna **globaal uit** (Extensions-paneel → … → Disable), open deze repo opnieuw en kies **Enable (Workspace)** voor `redhat.ansible`. In andere mappen blijft hij dan uit.

## Firewall (layered)

De Proxmox-host heeft twee firewall-lagen:

| Laag | Wat | Beheerd door |
|------|-----|--------------|
| **pve-firewall** | Proxmox datacenter/node firewall (API-driven) | `task proxmox` ([proxmox_setup.yml](ansible/proxmox_setup.yml)) |
| **nftables** | Host-level kernel firewall (defense-in-depth) | `task host-firewall` ([proxmox_host_firewall.yml](ansible/proxmox_host_firewall.yml)) |

Beide lagen staan alleen verkeer toe vanuit het LAN (`10.0.16.0/21`). De nftables-laag beschermt ook de management-interface (poort 8006) die pve-firewall niet altijd filtert.

Toegestane poorten (LAN only): **22** (SSH), **8006** (web UI), **3128** (SPICE), **5900-5999** (VNC console).

```bash
task proxmox         # pve-firewall rules toepassen
task host-firewall   # nftables rules deployen
```

## Proxmox users

Team-accounts in Proxmox (realm `pve`, groep `admins`) worden beheerd in [`ansible/proxmox_setup.yml`](ansible/proxmox_setup.yml). Wachtwoorden staan in de versleutelde [`vault.yml`](vault.yml) — openen met `task edit-vault`.

Een nieuwe user toevoegen:

1. **Wachtwoord in de vault zetten.** Open de vault en voeg een variabele `vault_<naam>_password` toe:
   ```bash
   task edit-vault
   ```
   ```yaml
   vault_<naam>_password: "<std-server-wachtwoord-uit-lastpass>"
   ```
2. **User aan de playbook toevoegen.** Voeg in [`ansible/proxmox_setup.yml`](ansible/proxmox_setup.yml) onder *Create team user accounts* een entry toe in de `loop`:
   ```yaml
   - userid: "<naam>@pve"
     comment: "<Volledige Naam>"
     email: "<naam>@springbokagency.com"
     password: "{{ vault_<naam>_password }}"
     groups: ["admins"]
   ```
3. **Toepassen** op de Proxmox-host:
   ```bash
   task proxmox
   ```

De user kan daarna inloggen op de web UI (`https://10.0.17.69:8006`) met realm **Proxmox VE authentication server** (`pve`). De `admins`-groep heeft de `Administrator`-role op `/`.

## Playbook

| Onderdeel | Wat het doet |
|-----------|--------------|
| APT | Cache vernieuwen + upgrade |
| Tools | `curl`, `wget`, `git`, `btop` |
| node_exporter | Prometheus metrics op poort 9100 (systemd) |
| UFW | SSH + poort 9100 (`192.168.1.0/24`) open, rest dicht |
| GitHub keys | Optioneel: `-e raiders_github_user=<username>` |

## Server bootstrap (eenmalig)

SSH als `dataraider`, dan:

```bash
sudo useradd -m -s /bin/bash ansible
sudo mkdir -p /home/ansible/.ssh && sudo chmod 700 /home/ansible/.ssh
sudo nano /home/ansible/.ssh/authorized_keys   # plak je .pub-key
sudo chown -R ansible:ansible /home/ansible/.ssh && sudo chmod 600 /home/ansible/.ssh/authorized_keys
sudo tee /etc/sudoers.d/ansible <<< 'ansible ALL=(ALL) NOPASSWD: ALL'
sudo chmod 0440 /etc/sudoers.d/ansible
```

> `NOPASSWD: ALL` is nodig omdat `sudo-rs` op Ubuntu 25.10 een TTY eist voor wachtwoorden — Ansible opent die niet. Beveiliging zit in de SSH-key (geen password-login voor `ansible`).

## Troubleshooting

| Symptoom | Oplossing |
|----------|-----------|
| `Unable to parse inventory.ini` | Draai Ansible vanuit de **repo-root**. |
| `Permission denied (publickey)` | Key niet in agent? `ssh-add ~/.ssh/<your-key>` |
| `Connection refused` | VPN aan? Juiste netwerk? |
| `sudo-rs: can't do that` | Sudoers incompleet — zie bootstrap stap. |
| `Timeout waiting for privilege escalation` | Zelfde; `sudo-rs` blokkeert zonder TTY. |
