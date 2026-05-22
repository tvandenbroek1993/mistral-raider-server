---
name: raiders-ansible
description: >-
  Ansible for the raiders-server-admin repo: Proxmox playbooks, inventory, ansible-galaxy collections,
  Task (go-task) shortcuts, repo-root + ansible.cfg. Use for ansible-playbook, ping, Proxmox setup, VM
  deployment, host firewall, or inventory questions.
---

# Raiders server — Ansible (this repo)

## Layout

Run all Ansible commands from the **repository root** so [ansible.cfg](../../../ansible.cfg) loads [ansible/inventory.ini](../../../ansible/inventory.ini).

## Dependencies

Install Python deps and Ansible collections (or use Task):

```bash
task setup   # pip install -r requirements.txt + ansible-galaxy: community.proxmox
```

## Task shortcuts

See [Taskfile.yml](../../../Taskfile.yml) and `task --list`:

| Task | Command |
|------|---------|
| `task ping` | `ansible all -m ping` |
| `task setup` | install pinned Python deps + galaxy collections |
| `task proxmox` | `ansible-playbook ansible/proxmox_setup.yml --ask-vault-pass` |
| `task vm` | `ansible-playbook ansible/proxmox_vm.yml --ask-vault-pass` (use `-- --tags template` or `-- --tags vms`) |
| `task host-firewall` | `ansible-playbook ansible/proxmox_host_firewall.yml` |
| `task proxmox-ui` | SSH tunnel to Proxmox web UI at https://localhost:8006 |
| `task k8s-setup` | merge `k8s/kubeconfig.yml` into `~/.kube/config` |
| `task edit-vault` | `ansible-vault edit vault.yml` |
| `task ssh-copy-key` | `ssh-copy-id -f -i $SSH_KEY_PATH $HOST` (HOST defaults to `root@10.0.17.69`) |

## Playbooks

| File | Role |
|------|------|
| [ansible/proxmox_setup.yml](../../../ansible/proxmox_setup.yml) | Proxmox base config: groups, users, ACLs via `community.proxmox` API. Requires `vault.yml`. |
| [ansible/proxmox_vm.yml](../../../ansible/proxmox_vm.yml) | Build Ubuntu cloud-init template and clone VMs. Tags: `template`, `vms`. |
| [ansible/proxmox_host_firewall.yml](../../../ansible/proxmox_host_firewall.yml) | Deploy host-level nftables firewall to the Proxmox server. |
| [ansible/bootstrap_ansible_user.yml](../../../ansible/bootstrap_ansible_user.yml) | One-time `ansible` user + key + sudoers bootstrap. |

## SSH / users

Inventory SSH user is **`root`** (`ansible_user=root` in [ansible/inventory.ini](../../../ansible/inventory.ini)) against the Proxmox host `10.0.17.69`. See [README.md](../../../README.md) for adding users to Proxmox.

## Troubleshooting

- **Inventory parse errors**: cwd must be repo root, or use `-i ansible/inventory.ini`.
- **Permission denied (publickey)**: your public key isn't in `root@10.0.17.69:~/.ssh/authorized_keys`. Use `task ssh-copy-key SSH_KEY_PATH=~/.ssh/id_ed25519.pub`.
- **Vault prompts**: most Proxmox playbooks read `vault.yml`; unlock with `--ask-vault-pass` (already included in Task shortcuts) or `task edit-vault` to view/edit.
- **`community.proxmox` not found**: run `task setup` to install the pinned collection.
