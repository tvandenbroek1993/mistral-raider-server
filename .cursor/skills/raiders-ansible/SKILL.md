---
name: raiders-ansible
description: >-
  Ansible for the raiders-server-admin repo: playbooks, inventory, ansible-galaxy collections, Task (go-task)
  shortcuts, repo-root + ansible.cfg. Use for ansible-playbook, ping, deploy, bootstrap playbook, become/sudo-rs
  on Ubuntu 25.10, UFW/node_exporter tasks, or inventory questions.
---

# Raiders server — Ansible (this repo)

## Layout

Run all Ansible commands from the **repository root** so [ansible.cfg](../../../ansible.cfg) loads [ansible/inventory.ini](../../../ansible/inventory.ini) (`ansible_user=ansible`).

## Dependencies

Install Ansible and collections (or use Task):

```bash
task setup   # ansible-galaxy: ansible.posix, community.general
```

## Task shortcuts

See [Taskfile.yml](../../../Taskfile.yml) and `task --list`:

| Task | Command |
|------|---------|
| `task ping` | `ansible all -m ping` |
| `task deploy` | `ansible-playbook ansible/playbook.yml` |
| `task deploy-v` | same with `-v` |
| `task key` | `ssh-add $SSH_KEY_PATH` (default `~/.ssh/id_ed25519`) |
| `task setup` | galaxy install collections |

## Playbooks

| File | Role |
|------|------|
| [ansible/playbook.yml](../../../ansible/playbook.yml) | Main server setup (apt, tools, node_exporter, UFW, optional GitHub `authorized_key`). |
| [ansible/bootstrap_ansible_user.yml](../../../ansible/bootstrap_ansible_user.yml) | One-time `ansible` user + key + sudoers; runs as `dataraider` with `become`. Often unreliable with **sudo-rs** / no TTY; prefer manual steps in [README.md](../../../README.md). |

Optional GitHub keys extra var: `-e raiders_github_user=<username>` (needs `ansible.posix`).

## SSH / users

Inventory SSH user is **`ansible`**. Bootstrap and interactive work may use **`dataraider`**. See skill `server-ssh` and [README.md](../../../README.md) Server bootstrap.

## Troubleshooting

- **Inventory parse errors**: cwd must be repo root, or use `-i ansible/inventory.ini`.
- **Permission denied (publickey)** for `ansible@...`: key not in `~ansible/.ssh/authorized_keys` or not in `ssh-agent`.
- **sudo-rs / privilege escalation**: `ansible` needs NOPASSWD sudo on the host — see README bootstrap.
