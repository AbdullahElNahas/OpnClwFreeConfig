#!/bin/bash
set -e

echo "=== OpenClaw Setup Script ==="
echo ""

# ── 1. Detect username ──────────────────────────────────────────────────────
CURRENT_USER=$(whoami)
HOME_DIR="/home/$CURRENT_USER"
echo "Setting up for user: $CURRENT_USER"
echo ""

# ── 2. Check hardware for model selection ───────────────────────────────────
echo "=== Hardware Check ==="
echo "RAM:"
free -h | grep Mem

echo ""
echo "GPU (if any):"
lspci 2>/dev/null | grep -i vga || echo "No dedicated GPU found (CPU inference only)"

echo ""
echo "CPU:"
grep "model name" /proc/cpuinfo | head -1

echo ""
echo "Based on your hardware:"
RAM_GB=$(free -g | awk '/Mem:/ {print $2}')
if [ "$RAM_GB" -ge 24 ]; then
  RECOMMENDED_MODEL="gemma4:27b"
  echo "  → 24GB+ RAM detected. Recommended: gemma4:27b (~17GB on disk)"
elif [ "$RAM_GB" -ge 16 ]; then
  RECOMMENDED_MODEL="gemma4:12b"
  echo "  → 16GB RAM detected. Recommended: gemma4:12b (~8GB on disk)"
else
  RECOMMENDED_MODEL="gemma4:4b"
  echo "  → Under 16GB RAM. Recommended: gemma4:4b (~3GB on disk, limited capability)"
  echo "  WARNING: Tool calling reliability is lower on 4B models."
  echo "  Consider using a cloud API (Google AI Studio free tier) instead."
fi

echo ""
read -p "Use recommended model '$RECOMMENDED_MODEL'? (y/n): " USE_RECOMMENDED
if [ "$USE_RECOMMENDED" != "y" ]; then
  echo "Available Gemma 4 options:"
  echo "  gemma4:27b  — Best quality, needs 20GB+ RAM"
  echo "  gemma4:12b  — Good balance, needs 14GB RAM"
  echo "  gemma4:4b   — Lightweight, needs 6GB RAM (limited tool calling)"
  read -p "Enter model tag: " RECOMMENDED_MODEL
fi

# ── 3. Install Ollama ────────────────────────────────────────────────────────
echo ""
echo "=== Installing Ollama ==="
if command -v ollama &> /dev/null; then
  echo "Ollama already installed: $(ollama --version)"
else
  curl -fsSL https://ollama.com/install.sh | sh
  echo "Ollama installed."
fi

# ── 4. Pull the model ────────────────────────────────────────────────────────
echo ""
echo "=== Pulling model: $RECOMMENDED_MODEL ==="
echo "This may take several minutes depending on your connection..."
ollama pull "$RECOMMENDED_MODEL"

# ── 5. Create secrets file ───────────────────────────────────────────────────
echo ""
echo "=== Secrets Setup ==="
SECRETS_FILE="$HOME_DIR/.openclaw-secrets.env"

if [ -f "$SECRETS_FILE" ]; then
  echo "Secrets file already exists at $SECRETS_FILE"
  read -p "Overwrite it? (y/n): " OVERWRITE
  if [ "$OVERWRITE" != "y" ]; then
    echo "Skipping secrets setup."
  fi
fi

if [ ! -f "$SECRETS_FILE" ] || [ "$OVERWRITE" = "y" ]; then
  echo ""
  echo "Generate a new gateway token? (Recommended — generates a secure random token)"
  read -p "(y/n): " GEN_TOKEN
  if [ "$GEN_TOKEN" = "y" ]; then
    GATEWAY_TOKEN=$(openssl rand -hex 32)
    echo "Generated token: $GATEWAY_TOKEN"
    echo "SAVE THIS — you'll need it to log into the dashboard."
  else
    read -p "Enter your OPENCLAW_GATEWAY_TOKEN: " GATEWAY_TOKEN
  fi

  echo ""
  echo "If you have a cloud API key as fallback (Google/OpenAI), enter it."
  echo "Leave blank to use Ollama-only (fully local, no cloud)."
  read -p "GOOGLE_API_KEY (or press Enter to skip): " GOOGLE_KEY

  cat > "$SECRETS_FILE" << EOF
OPENCLAW_GATEWAY_TOKEN=$GATEWAY_TOKEN
EOF

  if [ -n "$GOOGLE_KEY" ]; then
    echo "GOOGLE_API_KEY=$GOOGLE_KEY" >> "$SECRETS_FILE"
  fi

  chmod 600 "$SECRETS_FILE"
  echo "Secrets written to $SECRETS_FILE (permissions: 600)"
fi

# ── 6. Install the config from template ──────────────────────────────────────
echo ""
echo "=== Installing OpenClaw Config ==="
OPENCLAW_DIR="$HOME_DIR/.openclaw"
mkdir -p "$OPENCLAW_DIR"

# Replace model placeholder with actual selected model in template
sed "s/gemma4:27b/$RECOMMENDED_MODEL/g" openclaw.json.template > "$OPENCLAW_DIR/openclaw.json"
chmod 600 "$OPENCLAW_DIR/openclaw.json"
echo "Config written to $OPENCLAW_DIR/openclaw.json"

# ── 7. Set up systemd service ─────────────────────────────────────────────────
echo ""
echo "=== Setting Up Systemd Service ==="
SERVICE_DIR="$HOME_DIR/.config/systemd/user"
mkdir -p "$SERVICE_DIR"

sed "s/%i/$CURRENT_USER/g" openclaw-gateway.service.template > \
  "$SERVICE_DIR/openclaw-gateway.service"

systemctl --user daemon-reload
systemctl --user enable openclaw-gateway.service
systemctl --user start openclaw-gateway.service
echo "Service installed and started."

# ── 8. Set permissions ────────────────────────────────────────────────────────
echo ""
echo "=== Tightening Permissions ==="
chmod 700 "$OPENCLAW_DIR"
chmod 600 "$OPENCLAW_DIR/openclaw.json"
chmod 600 "$SECRETS_FILE"
echo "Permissions set."

# ── 9. Personalize SOUL.md ────────────────────────────────────────────────────
echo ""
echo "=== Personalize SOUL.md ==="
echo "The SOUL.md file contains [YOUR_NAME] as a placeholder."
read -p "Enter your name to replace it: " USER_NAME
if [ -n "$USER_NAME" ]; then
  sed -i "s/\[YOUR_NAME\]/$USER_NAME/g" SOUL.md
  echo "SOUL.md updated."
fi

# ── 10. Personalize USER.md ───────────────────────────────────────────────────
echo ""
echo "USER.md contains placeholders for your profile."
echo "Open it in nano to fill in your details:"
read -p "Open USER.md now? (y/n): " OPEN_USER
if [ "$OPEN_USER" = "y" ]; then
  nano USER.md
fi

# ── 11. Create hash baseline ─────────────────────────────────────────────────
echo ""
echo "=== Creating Integrity Hash Baseline ==="
sha256sum SOUL.md > "$HOME_DIR/.openclaw-file-hashes.txt"
sha256sum AGENTS.md >> "$HOME_DIR/.openclaw-file-hashes.txt"
echo "Hash baseline saved to ~/.openclaw-file-hashes.txt"
echo "Run 'sha256sum -c ~/.openclaw-file-hashes.txt' anytime to verify."

# ── 12. Disable mDNS broadcast ───────────────────────────────────────────────
echo ""
echo "=== Disabling mDNS Broadcast ==="
openclaw config set gateway.nodes.enabled false 2>/dev/null || \
  echo "Note: Could not disable mDNS via CLI — check manually with: ss -tulpn | grep 5353"

# ── 13. Verify ────────────────────────────────────────────────────────────────
echo ""
echo "=== Verification ==="
sleep 3
openclaw status

echo ""
echo "=== Setup Complete ==="
echo ""
echo "Next steps:"
echo "  1. Open http://localhost:18789 in your browser"
echo "  2. Enter your gateway token to log in"
echo "  3. Send: 'Hey, let's get you set up. Read BOOTSTRAP.md and walk me through it.'"
echo "  4. Verify tool calling: ask the agent to search the web for something"
echo ""
echo "To verify workspace integrity anytime:"
echo "  sha256sum -c ~/.openclaw-file-hashes.txt"
echo ""
echo "To check security:"
echo "  openclaw security audit --deep"
