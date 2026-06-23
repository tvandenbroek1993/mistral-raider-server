# AGENTS.md — ansible/

Ansible-specifieke context voor deze map.

## Doel

Alle Ansible-playbooks voor de Proxmox-host (`10.0.17.69`). Beheer van gebruikers, VM-templates, VMs, en firewall-lagen.

## Belangrijk: altijd vanuit repo-root draaien

`ansible.cfg` staat in de repository-root en wijst de inventory aan. Draai alle commando's vanuit de root:

```bash
# Goed
ansible all -m ping

# Fout (inventory wordt niet gevonden)
cd ansible && ansible all -m ping
```

## Playbooks

| Bestand | Wat doet het | Vault nodig |
|---|---|---|
| `proxmox_setup.yml` | Groepen, gebruikers, ACLs, datacenter/node firewall via Proxmox API | Ja |
| `proxmox_vm.yml` | Ubuntu cloud-init template bouwen + VMs clonen | Ja |
| `proxmox_host_firewall.yml` | Host-level nftables firewall deployen op de Proxmox-server | Nee |
| `bootstrap_ansible_user.yml` | Eenmalige bootstrap: `ansible`-user aanmaken met SSH-key en sudoers | Nee |

## Vault-gebruik

Secrets zitten in `../vault.yml` (één niveau omhoog, repo-root). Iedere playbook die `vars_files: ../vault.yml` bevat heeft `--ask-vault-pass` nodig.

```bash
ansible-vault edit ../vault.yml   # of: task edit-vault
```

Voeg een nieuw geheim toe als `vault_<naam>_password: "..."` en verwijs er in de playbook naar als `{{ vault_<naam>_password }}`.

## Nieuwe Proxmox-user toevoegen

1. `task edit-vault` → voeg `vault_<naam>_password` toe.
2. Voeg entry toe aan de `loop` in `proxmox_setup.yml` onder *Create team user accounts*.
3. `task proxmox` uitvoeren.

## Nieuwe VM toevoegen

Voeg een item toe aan de `vms`-lijst in `proxmox_vm.yml`:

```yaml
- name: "k8s-02"
  vmid: 111
  cores: 4
  memory: 8192
  disk: "50G"
  ip: "10.0.22.111/21"
  gw: "10.0.16.1"
```

Draai daarna `task vm -- --tags vms` (template hoeft niet opnieuw).

## Inventory

`inventory.ini` bevat alleen de Proxmox-host. VMs beheer je via de Kubernetes-context `raider`, niet via Ansible.

## Collections

`requirements.yml` specificeert `community.proxmox`. Installeer met:

```bash
task setup
```

Gebruik altijd `community.proxmox.*` modules voor Proxmox API-aanroepen. Val alleen terug op de `uri`-module als een specifieke API-operatie geen module heeft (zie de firewall-enable taken in `proxmox_setup.yml`).
