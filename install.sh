#!/usr/bin/env bash
# Portable installer for Signal Monograph v2 on any Linux/Ubuntu machine or Antigravity account.
# Usage: bash install.sh
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET_HOME="${HOME:?HOME must be set}"

echo "==> Installing Signal Monograph v2 into $TARGET_HOME"
bash "$SCRIPT_DIR/env-setup.sh"

# Copy sample demo render & poster if missing
mkdir -p "$TARGET_HOME/lemo-my-styles/signal-monograph"
for asset in test.jpg test.mp4; do
  if [[ -f "$SCRIPT_DIR/lemo-my-styles/signal-monograph/$asset" && ! -f "$TARGET_HOME/lemo-my-styles/signal-monograph/$asset" ]]; then
    cp -a "$SCRIPT_DIR/lemo-my-styles/signal-monograph/$asset" "$TARGET_HOME/lemo-my-styles/signal-monograph/$asset"
  fi
done

# Adapt hardcoded /home/antigravity paths inside installed text files when running under another user/account
if [[ "$TARGET_HOME" != "/home/antigravity" ]]; then
  echo "==> Adapting /home/antigravity paths to $TARGET_HOME"
  TARGET_FILES=(
    "$TARGET_HOME/AGENTS.md"
    "$TARGET_HOME/.agents/skills/signal-monograph/SKILL.md"
  )
  while IFS= read -r -d '' f; do
    TARGET_FILES+=("$f")
  done < <(find "$TARGET_HOME/.agents/skills/signal-monograph/references" \
                "$TARGET_HOME/.agents/skills/signal-monograph/scripts" \
                "$TARGET_HOME/lemo-my-styles/signal-monograph" \
                -type f \( -name "*.md" -o -name "*.py" -o -name "*.json" -o -name "*.sh" -o -name "*.mjs" -o -name "*.html" \) -print0)
  for f in "${TARGET_FILES[@]}"; do
    [[ -f "$f" ]] && sed -i "s|/home/antigravity|$TARGET_HOME|g" "$f"
  done
  chmod +x "$TARGET_HOME/.agents/skills/signal-monograph/scripts/"*.py
fi

echo ""
echo "✓ Signal Monograph v2 installed successfully for $TARGET_HOME"
echo "  - Skill:     $TARGET_HOME/.agents/skills/signal-monograph/"
echo "  - Rule:      $TARGET_HOME/AGENTS.md"
echo "  - Style:     $TARGET_HOME/lemo-my-styles/signal-monograph/"
echo "  - Audio:     $TARGET_HOME/.local/share/signal-monograph/audio/ (23 assets)"
echo "  - Media:     $TARGET_HOME/.local/share/signal-monograph/media/"
echo "  - Optional:  cp .env.example .env and add PIXABAY_API_KEY / PEXELS_API_KEY / UNSPLASH_ACCESS_KEY"
