#!/bin/bash
# dmcache-boot.sh — Boot-time auto-detection and cache setup
# Part of dmcache-linux project
# Called by systemd service, no arguments needed

set -euo pipefail

CONFIG="/etc/dmcache.conf"
[ -f "$CONFIG" ] && source "$CONFIG"

TARGET_PARTUUID="${TARGET_PARTUUID:-}"

if [ -z "$TARGET_PARTUUID" ]; then
    logger -t dmcache-boot "TARGET_PARTUUID not set in /etc/dmcache.conf"
    exit 1
fi

# Find device by PARTUUID
DEVICE=$(readlink -f "/dev/disk/by-partuuid/$TARGET_PARTUUID" 2>/dev/null || echo "")

if [ -z "$DEVICE" ] || [ ! -b "$DEVICE" ]; then
    logger -t dmcache-boot "Target HDD not found (PARTUUID=$TARGET_PARTUUID)"
    exit 0
fi

logger -t dmcache-boot "Found HDD at $DEVICE, attaching cache..."
exec /usr/local/sbin/dmcache-attach.sh "$DEVICE"