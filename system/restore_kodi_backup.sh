#!/usr/bin/env bash
# ============================================================================
# Safe restore script for Kodi userdata and skin shortcut snapshots
# ============================================================================

set -euo pipefail

DEFAULT_FLATPAK_DIR="$HOME/.var/app/tv.kodi.Kodi/data/userdata"
DEFAULT_NATIVE_DIR="$HOME/.kodi/userdata"
SAFE_BACKUP_DIR="$HOME/KODI_SKINSHORTCUTS_BACKUPS"

DEFAULT_BACKUP_DIR="$HOME/Documents/userdata"
DEFAULT_BACKUP_ZIP="$HOME/Documents/userdata/.zip"

TARGET_FLAVOUR="${KODI_FLAVOUR:-flatpak}"
if [ "$TARGET_FLAVOUR" = "native" ]; then
    TARGET_DIR="$DEFAULT_NATIVE_DIR"
else
    TARGET_DIR="$DEFAULT_FLATPAK_DIR"
fi

BACKUP_SOURCE=""
if [ $# -ge 1 ]; then
    BACKUP_SOURCE="$1"
else
    if [ -d "$DEFAULT_BACKUP_DIR" ]; then
        BACKUP_SOURCE="$DEFAULT_BACKUP_DIR"
    elif [ -f "$DEFAULT_BACKUP_ZIP" ]; then
        BACKUP_SOURCE="$DEFAULT_BACKUP_ZIP"
    fi
fi

if [ -z "$BACKUP_SOURCE" ] || [ ! -e "$BACKUP_SOURCE" ]; then
    echo "Error: No backup source found at $DEFAULT_BACKUP_DIR or provided as argument." >&2
    exit 1
fi

echo "=========================================="
echo "      KODI SAFE RESTORE TOOL"
echo "=========================================="
echo "Target Userdata Dir : $TARGET_DIR ($TARGET_FLAVOUR)"
echo "Source Backup       : $BACKUP_SOURCE"
echo "------------------------------------------"

# 1. Stop Kodi if running
if pgrep -i kodi >/dev/null 2>&1; then
    echo "Stopping Kodi..."
    flatpak kill tv.kodi.Kodi 2>/dev/null || true
    pkill -f kodi 2>/dev/null || true
    pkill -9 -f kodi.bin 2>/dev/null || true
    sleep 1
    echo "Kodi process stopped."
fi

mkdir -p "$TARGET_DIR"

# 2. Restore userdata files
if [ -d "$BACKUP_SOURCE" ]; then
    echo "Syncing backup folder to $TARGET_DIR..."
    rsync -av "$BACKUP_SOURCE/" "$TARGET_DIR/"
elif [[ "$BACKUP_SOURCE" == *.zip ]]; then
    echo "Extracting zip archive..."
    PARENT_DIR="$(dirname "$TARGET_DIR")"
    if command -v unzip >/dev/null 2>&1; then
        unzip -o "$BACKUP_SOURCE" -d "$PARENT_DIR/"
    elif command -v python3 >/dev/null 2>&1; then
        python3 -m zipfile -e "$BACKUP_SOURCE" "$PARENT_DIR/"
    fi
elif [[ "$BACKUP_SOURCE" == *.tar.gz ]]; then
    echo "Extracting tar.gz archive..."
    tar -xzf "$BACKUP_SOURCE" -C "$HOME"
fi

# 3. Always preserve & sync safe backup snapshots into skinshortcuts
if [ -d "$SAFE_BACKUP_DIR" ]; then
    echo "Preserving skin shortcuts snapshots..."
    mkdir -p "$TARGET_DIR/addon_data/script.skinshortcuts"
    cp -rf "$SAFE_BACKUP_DIR"/* "$TARGET_DIR/addon_data/script.skinshortcuts/" 2>/dev/null || true
fi

# 4. Patch any old username paths to current username
echo "Sanitizing paths for current user..."
find "$TARGET_DIR" -type f \( -name "*.xml" -o -name "*.properties" -o -name "*.json" \) -exec sed -i "s/camelandpigeonkino/$USER/g" {} + 2>/dev/null || true

# 5. Clear compiled skinshortcuts hash files to force fresh rebuild
echo "Clearing skin shortcut hash caches..."
rm -f "$TARGET_DIR"/addon_data/script.skinshortcuts/*.hash

echo "------------------------------------------"
echo "✅ Restoration complete! Skin cache cleared."
echo "=========================================="
