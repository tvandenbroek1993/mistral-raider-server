---
name: server-ssh
description: >-
  SSH to the Raiders server (10.0.22.158): users ansible vs dataraider, keys, ssh-agent, optional ssh_config.
  Use for remote shell access, connectivity, and SSH troubleshooting. This repo also uses Ansible from
  repo root; see Taskfile and README for task ping/deploy.
---

# Raiders server — SSH

## Host

| Setting | Value |
|---------|-------|
| Host | `10.0.22.158` |
| Port | `22` |

## Users

| Account | Typical use |
|---------|-------------|
| `ansible` | Deploy / Ansible default user ([inventory](../../../ansible/inventory.ini)). Public key in `/home/ansible/.ssh/authorized_keys` after [README bootstrap](../../../README.md). |
| `dataraider` | Interactive login, debugging, one-time server bootstrap (often where README steps start). |

Ansible connects as `ansible` unless you override the play (e.g. bootstrap playbook).

## Prerequisites

1. **Private key** — each admin uses their own key (e.g. `~/.ssh/id_ed25519` or any custom name). The **public** key must be in `authorized_keys` on the server for the account you use (`ansible` and/or `dataraider`).

2. **Passphrase** — if the key has a passphrase, load it before Ansible/non-interactive SSH:

   ```bash
   ssh-add ~/.ssh/<your-key>
   ```

   Or run `task key` (uses `$SSH_KEY_PATH`, defaults to `~/.ssh/id_ed25519`; see [Taskfile.yml](../../../Taskfile.yml)).

3. **Host key** — first connect may prompt to accept. After reinstall:

   ```bash
   ssh-keygen -R 10.0.22.158
   ```

## Connect

After `ssh-add` (if needed):

```bash
ssh ansible@10.0.22.158
ssh dataraider@10.0.22.158
```

Explicit private key (no agent / no Host block):

```bash
ssh -i ~/.ssh/<your-key> ansible@10.0.22.158
```

Do not pass `.pub` to `-i`; `-i` is the **private** key. Username must match a real account (`dataraider`, not `dataraiders`, unless that user exists).

## Ansible in this repo (short)

- Run commands from **repository root** so [ansible.cfg](../../../ansible.cfg) picks up [ansible/inventory.ini](../../../ansible/inventory.ini).
- Typical flow: `brew install ansible go-task`, `task setup`, `task key`, `task ping`, `task deploy` (or `task deploy-v`). See `task --list`.
- Optional automation for creating the `ansible` user: [ansible/bootstrap_ansible_user.yml](../../../ansible/bootstrap_ansible_user.yml) (connects as `dataraider`, `become: true`) — on Ubuntu 25.10, `sudo-rs` often breaks password/TTL become from Ansible; prefer manual bootstrap in [README.md](../../../README.md).

## Optional: `~/.ssh/config`

Copy or `Include` [ansible/ssh_config.snippet](../../../ansible/ssh_config.snippet). Set `IdentityFile` to **your** private key. Add a second `Host` block with `User dataraider` if you need both. `IdentitiesOnly yes` helps with "too many authentication failures".

## Troubleshooting

| Symptom | What it usually means |
|---------|------------------------|
| `Host key verification failed` | Connect once with `ssh` and accept, or `ssh-keygen -R 10.0.22.158` after reinstall. |
| `Permission denied (publickey,password)` | No matching public key in `authorized_keys` for that user, or key not in agent (`ssh-add -l`). Server password prompt is for the **remote** account, not your Mac password or key passphrase. |
| `Connection refused` on port 22 | sshd down, firewall, wrong network/VPN, wrong IP/port. |
| `Unable to parse .../inventory.ini` (Ansible) | Wrong working directory; run from repo root, or pass `-i ansible/inventory.ini`. |
| `sudo-rs: ...` / `Timeout waiting for privilege escalation` | Deploy user needs passwordless sudo for Ansible; configure `/etc/sudoers.d/ansible` per [README.md](../../../README.md) (NOPASSWD for `ansible`). |

## Additional resources

- [README.md](../../../README.md) — full bootstrap, playbook summary, troubleshooting.
- [Taskfile.yml](../../../Taskfile.yml) — `task` shortcuts.
