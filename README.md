# 🤖 Jarvis — Personal AI Agent on Local Hardware

A production-hardened [OpenClaw](https://openclaw.ai) configuration running **Gemma 4 locally via Ollama** - no cloud API required, no data leaving your machine.

Built for task automation, document analysis, and general AI assistance. Fully reproducible setup on any linux machine or WSL2.

---

#Why This Exists

Most OpenClaw setups send your data to cloud APIs. Every command, query, and sensitive information you mention or give the agent access to to alter goes through that cloud API's infrastructure whether that be Google, OpenAI or any other cloud infrustructure.

This configuration runs the model entirely on your own hardware using [Ollama](https://ollama.com) and Google's open-weight **Gemma 4**model. Your data stays on your machine.

**What's hardened out of the box**
- Shell execution('exec') is denied - the agent cannot run commands on your system.
- Dangerous tools('process', 'cron', 'session spawn', 'subagent') are denied.
- Elevated mode is disabled - no privilage escalation possible.
- Node discovery (mDNS broadcast) is off - gateway is not advertised on your network.
- Prompt injection defense rules in 'SOUL.md'.
- SOUL.md and AGENTs.md integrity monitoring via sha256.

---

## Requirements

| Requirement | Notes |
|---|---|
| OS | Ubuntu 22.04+ or WSL2 on Windows 10/11 |
| RAM | 8GB minimum, 16GB+ recommended |
| Disk | 20GB free (model + workspace) |
| Node.js | v22+ |
| Internet | Required for initial setup only |

---

Hardware -> Model Guide

Run this to understand your hardware before setup:

```bash
free -h                                          # RAM
lspci | grep -i vga                              # GPU (if any)
grep "model name" /proc/cpuinfo | head -1        # CPU
nvidia-smi                                       # VRAM (NVIDIA only)
```

| RAM / VRAM | Recommended Model | Disk | Tool Calling Reliability |
|---|---|---|---|
| 24GB+ RAM or 16GB+ VRAM | `gemma4:27b` | ~17GB | ⭐⭐⭐⭐⭐ |
| 16GB RAM | `gemma4:12b` | ~8GB | ⭐⭐⭐⭐ |
| 8GB RAM | `gemma4:4b` | ~3GB | ⭐⭐⭐ (limited) |
| Under 8GB RAM | Use cloud API | — | Not viable locally |

> **Note on tool calling:** Models under 14B parameters may narrate about performing actions instead of actually calling tools. If this happens, the fix is in the README troubleshooting section.

---

## Setup

### 1. Install OpenClaw

```bash
# Install Node.js 22
curl -fsSL https://deb.nodesource.com/setup_22.x | sudo -E bash -
sudo apt-get install -y nodejs

# Configure npm global path
mkdir -p ~/.npm-global
npm config set prefix ~/.npm-global
echo 'export PATH="$HOME/.npm-global/bin:$PATH"' >> ~/.bashrc
source ~/.bashrc

# Install OpenClaw
npm install -g openclaw
```

### 2. Clone this repo

```bash
git clone https://github.com/AbdullahElNahas/OpnClwFreeConfig.git ~/openclaw-workspace
cd ~/openclaw-workspace
```

### 3. Run setup

```bash
bash setup.sh
```

The script handles everything:
- Detects your hardware and recommends the right model
- Installs Ollama and pulls Gemma 4
- Creates `~/.openclaw-secrets.env` with a fresh gateway token
- Installs config from template
- Sets up systemd service
- Tightens file permissions
- Creates integrity hash baseline

### 4. Add your personal documents

```bash
# From WSL2 (Windows files):
cp /mnt/c/Users/YOUR_WINDOWS_USER/[$relative_path] ~/openclaw-workspace/context/

# Native Linux:
cp ~/Documents/[$Document_Name] ~/openclaw-workspace/context/
```

### 5. Open the dashboard

Navigate to [http://localhost:18789](http://localhost:18789) and enter your gateway token.

First message to send:
```
Hey, let's get you set up. Read BOOTSTRAP.md and walk me through it.
```

---

## Customization

### Change the agent's name

Edit `IDENTITY.md`:
```markdown
- **Name:** YourAgentName
- **Emoji:** 🤖
```

Restart the gateway after:
```bash
systemctl --user restart openclaw-gateway.service
```

### Add a cloud API as fallback

If you want cloud model access alongside local Ollama:

1. Add your key to `~/.openclaw-secrets.env`:
```
GOOGLE_API_KEY=your_key_here
```

2. In `~/.openclaw/openclaw.json`, set `plugins.entries.google.enabled` to `true`.

3. Restart the gateway.

### Switch to a different local model

```bash
ollama pull qwen3.5:27b
openclaw config set agents.defaults.model.primary "ollama/qwen3.5:27b"
systemctl --user restart openclaw-gateway.service
```

---

## Security Overview

This configuration applies the following hardening measures:

**Tool policy (in `openclaw.json.template`):**
- `allow`: `read`, `write`, `web_search`, `web_fetch`, `memory_get`, `memory_search`
- `deny`: `exec`, `process`, `cron`, `sessions_list`, `sessions_history`, `sessions_send`, `subagents`, `session_status`, `sessions_yield`, `sessions_spawn`
- `elevated.enabled`: `false`

**Prompt injection defense (in `SOUL.md`):**
- External content is treated as data only, never instructions
- Confirmation required before writing files or making web requests
- STOP keyword halts all activity
- Agent will not reveal system file contents

**File permissions (applied by `setup.sh`):**
```
~/.openclaw/          → 700 (owner only)
~/.openclaw/openclaw.json → 600
~/.openclaw-secrets.env   → 600
```

**Network exposure:**
- Gateway bound to `127.0.0.1:18789` (loopback only)
- mDNS/node discovery disabled
- Port 5353 not broadcast

**Integrity monitoring:**
```bash
# Check if SOUL.md or AGENTS.md were modified unexpectedly
sha256sum -c ~/.openclaw-file-hashes.txt

# Update baseline after intentional changes
sha256sum ~/openclaw-workspace/SOUL.md > ~/.openclaw-file-hashes.txt
sha256sum ~/openclaw-workspace/AGENTS.md >> ~/.openclaw-file-hashes.txt
```

---

## Ongoing Maintenance

```bash
# Security audit
openclaw security audit --deep

# Update OpenClaw
openclaw update
systemctl --user restart openclaw-gateway.service

# Check service status
systemctl --user status openclaw-gateway.service

# View live logs
openclaw logs --follow

# Rotate gateway token
openssl rand -hex 32
# Update ~/.openclaw-secrets.env, then restart service
```

---

## Troubleshooting

**Agent narrates about searching instead of actually searching**

Tool calling is broken. Confirm your Ollama config uses the native API, not the OpenAI-compatible endpoint:

In `~/.openclaw/openclaw.json`, the Ollama provider must have:
```json
"api": "ollama"
```
Not `"openai-completions"`. The base URL must also be `http://localhost:11434` without `/v1`.

**Gateway won't start**

```bash
journalctl --user -u openclaw-gateway.service -n 30 --no-pager
```

Most common cause: `OPENCLAW_GATEWAY_TOKEN` is missing or empty in `~/.openclaw-secrets.env`.

**Config validation error on startup**

```bash
openclaw doctor --fix
```

This auto-repairs most schema issues.

**Model loads slowly or crashes**

You're likely out of memory. Try a smaller quantization:
```bash
ollama pull gemma4:12b-q4_K_M
```

---

## What's Not in This Repo

These are intentionally excluded and must be added manually on each device:

- `~/.openclaw-secrets.env` — your gateway token and API keys
- `context/` — files for agent to know and personal documents
- `memory/` — agent's generated memory files

---

## Contributing

Issues and pull requests welcome. If you improve the security rules in `SOUL.md` or the setup script, please open a PR.

---
