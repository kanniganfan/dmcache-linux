#!/bin/bash
# dmcache-detach.sh — Tear down dm-cache mapping safely
# Part of dmcache-linux project
# Usage: dmcache-detach.sh [device_path]

set -euo pipefail

CONFIG="/etc/dmcache.conf"
[ -f "$CONFIG" ] && source "$CONFIG"

TARGET_PARTUUID="${TARGET_PARTUUID:-}"
MOUNT_POINT="${MOUNT_POINT:-/media/storage}"

DEVICE="${1:-}"

# ----- Determine PARTUUID -----
if [ -n "$DEVICE" ] && [ -b "$DEVICE" ]; then
    PARTUUID=$(udevadm info --query=property --name="$DEVICE" 2>/dev/null \
        | grep '^ID_PART_ENTRY_UUID=' | cut -d= -f2 || echo "")
    if [ -n "$PARTUUID" ] && [ -n "$TARGET_PARTUUID" ] && [ "$PARTUUID" != "$TARGET_PARTUUID" ]; then
        exit 0
    fi
fi

MAPPER_SUFFIX=$(echo "${TARGET_PARTUUID:-${PARTUUID:-unknown}}" | cut -d- -f1)
MAPPER_NAME="dmcache-${MAPPER_SUFFIX}"

logger -t dmcache "Detaching cache ($MAPPER_NAME)..."

# ----- Unmount -----
if mountpoint -q "$MOUNT_POINT" 2>/dev/null; then
    logger -t dmcache "Unmounting $MOUNT_POINT..."
    umount "$MOUNT_POINT" 2>/dev/null || umount -l "$MOUNT_POINT" 2>/dev/null || true
fi

# ----- Remove dm-cache mapping -----
if dmsetup info "$MAPPER_NAME" &>/dev/null; then
    logger -t dmcache "Removing dm-cache mapping..."
    dmsetup remove --force "$MAPPER_NAME" 2>/dev/null || \
        dmsetup remove --deferred "$MAPPER_NAME" 2>/dev/null || true
fi

# ----- Detach loop devices -----
META_LOOP=$(cat "/var/run/dmcache-${MAPPER_SUFFIX}-meta-loop" 2>/dev/null || echo "")
CACHE_LOOP=$(cat "/var/run/dmcache-${MAPPER_SUFFIX}-cache-loop" 2>/dev/null || echo "")

if [ -n "$META_LOOP" ] && losetup "$META_LOOP" &>/dev/null; then
    losetup -d "$META_LOOP" 2>/dev/null || true
    rm -f "/var/run/dmcache-${MAPPER_SUFFIX}-meta-loop"
fi
if [ -n "$CACHE_LOOP" ] && losetup "$CACHE_LOOP" &>/dev/null; then
    losetup -d "$CACHE_LOOP" 2>/dev/null || true
    rm -f "/var/run/dmcache-${MAPPER_SUFFIX}-cache-loop"
fi

logger -t dmcache "Cache detached successfully"