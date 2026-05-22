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

> PRO TIP: installeer `k9s` voor een easy-to-use overzicht van je k8s resources

> PRO TIP: voeg `k` als alias toe aan je `.zshrc` om `kubectl` commandos te kunnen typen met `k`; bijv. `k get pods`: `echo 'alias k=kubectl' >> ~/.zshrc && source ~/.zshrc`. Waarom? Is sneller :)

## VS Code / Cursor

Deze repo bevat [`.vscode/extensions.json`](.vscode/extensions.json) met aanbeveling **Red Hat Ansible** (`redhat.ansible`). Open de map als workspace; bij de melding *Install Recommended Extensions* kun je die installeren.

Extensies worden per gebruiker geïnstalleerd, niet letterlijk “alleen op schijf in deze map”. Wil je de Ansible-extensie **alleen in dit project** actief hebben: installeer hem, zet hem daarna **globaal uit** (Extensions-paneel → … → Disable), open deze repo opnieuw en kies **Enable (Workspace)** voor `redhat.ansible`. In andere mappen blijft hij dan uit.

## Proxmox users toevoegen (Voor VM management, software laag bovenop OS)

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

## SSH access geven naar de VM (diepste laag, CLI toegang tot OS)
1. SSH public key vragen aan user
2. SSH public key opslaan als bestand (bijv. in ~/Downloads/newkey.pub)
3. `task ssh-copy-key SSH_KEY_PATH="~/Downloads/newkey.pub" HOST=root@10.0.17.69`
4. Login met: `ssh -i ~/.ssh/id_ed25519 'root@10.0.17.69'` en het default wachtwoord.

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

## Troubleshooting

| Symptoom | Oplossing |
|----------|-----------|
| `Unable to parse inventory.ini` | Draai Ansible vanuit de **repo-root**. |
| `Permission denied (publickey)` | Key niet in agent? `ssh-add ~/.ssh/<your-key>` |
| `Connection refused` | VPN aan? Juiste netwerk? Check ansible connectivity met `task ping` |
