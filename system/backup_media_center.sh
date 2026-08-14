#!/usr/bin/env bash
# ============================================================================
# Backup tool for Kodi Media Center, Skin Shortcuts, and NUC TV Shell configs
# ============================================================================

set -euo pipefail

TIMESTAMP=$(date +"%Y%m%d_%H%M%S")
BACKUP_DIR="$HOME/Documents/media_center_backups"
FLATPAK_USERDATA="$HOME/.var/app/tv.kodi.Kodi/data/userdata"
NATIVE_USERDATA="$HOME/.kodi/userdata"
DOCS_USERDATA="$HOME/Documents/userdata"
SKIN_BACKUP_DIR="$HOME/KODI_SKINSHORTCUTS_BACKUPS"

echo "=========================================="
echo "      MEDIA CENTER BACKUP TOOL"
echo "=========================================="
echo "Timestamp         : $TIMESTAMP"
echo "Backup Destination: $BACKUP_DIR"
echo "------------------------------------------"

mkdir -p "$BACKUP_DIR"
mkdir -p "$SKIN_BACKUP_DIR"
mkdir -p "$DOCS_USERDATA"

# 1. Stop Kodi if running to ensure a clean database/xml state
if pgrep -i kodi >/dev/null 2>&1; then
    echo "Stopping Kodi..."
    flatpak kill tv.kodi.Kodi 2>/dev/null || true
    pkill -f kodi 2>/dev/null || true
    pkill -9 -f kodi.bin 2>/dev/null || true
    sleep 1
    echo "Kodi process stopped."
fi

# 2. Determine primary userdata (prefer Flatpak if active, fallback to Native)
SOURCE_USERDATA=""
if [ -d "$FLATPAK_USERDATA" ]; then
    SOURCE_USERDATA="$FLATPAK_USERDATA"
    echo "Active userdata: Flatpak ($FLATPAK_USERDATA)"
elif [ -d "$NATIVE_USERDATA" ]; then
    SOURCE_USERDATA="$NATIVE_USERDATA"
    echo "Active userdata: Native ($NATIVE_USERDATA)"
fi

if [ -n "$SOURCE_USERDATA" ]; then
    # Sync live userdata to ~/Documents/userdata
    echo "Syncing active userdata to $DOCS_USERDATA..."
    rsync -av --delete "$SOURCE_USERDATA/" "$DOCS_USERDATA/"

    # Preserve Skin Shortcuts snapshots to ~/KODI_SKINSHORTCUTS_BACKUPS
    if [ -d "$SOURCE_USERDATA/addon_data/script.skinshortcuts" ]; then
        echo "Preserving skin shortcuts snapshots to $SKIN_BACKUP_DIR..."
        rsync -av "$SOURCE_USERDATA/addon_data/script.skinshortcuts/" "$SKIN_BACKUP_DIR/"
    fi
fi

# 3. Create compressed timestamped archive
ARCHIVE_NAME="media_center_backup_${TIMESTAMP}.tar.gz"
ARCHIVE_PATH="${BACKUP_DIR}/${ARCHIVE_NAME}"

echo "Creating compressed backup archive: ${ARCHIVE_PATH}..."
tar -czf "$ARCHIVE_PATH" \
    -C "$HOME" \
    --exclude="*/Thumbnails/*" \
    --exclude="*/temp/*" \
    --exclude="*.log" \
    --exclude="*.sock" \
    "Documents/userdata" \
    "KODI_SKINSHORTCUTS_BACKUPS" \
    "nuc-tv-shell" 2>/dev/null || true

# Maintain ~/Documents/userdata/.zip for quick restores
if command -v zip >/dev/null 2>&1; then
    (cd "$HOME/Documents" && zip -rq "$DOCS_USERDATA/.zip" userdata) || true
elif command -v python3 >/dev/null 2>&1; then
    (cd "$HOME/Documents" && python3 -m zipfile -c "$DOCS_USERDATA/.zip" userdata) || true
fi

echo "------------------------------------------"
echo "✅ Backup successfully created!"
echo "Archive saved to: $ARCHIVE_PATH"
echo "=========================================="
