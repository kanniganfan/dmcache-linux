#!/bin/bash
# dmcache-attach.sh — Create dm-cache mapping for a slow HDD using fast SSD/NVMe
# Part of dmcache-linux project
# Usage: dmcache-attach.sh [device_path]

set -euo pipefail

CONFIG="/etc/dmcache.conf"
[ -f "$CONFIG" ] && source "$CONFIG"

# Defaults
TARGET_PARTUUID="${TARGET_PARTUUID:-}"
CACHE_SIZE_GB="${CACHE_SIZE_GB:-64}"
META_SIZE_MB="${META_SIZE_MB:-256}"
CACHE_MODE="${CACHE_MODE:-writethrough}"
CACHE_DIR="${CACHE_DIR:-/var/cache/dmcache}"
MOUNT_OPTS="${MOUNT_OPTS:-uid=1000,gid=1000,umask=000,noatime}"
FS_TYPE="${FS_TYPE:-ntfs-3g}"
MOUNT_POINT="${MOUNT_POINT:-/media/storage}"

DEVICE="${1:-}"

# ----- Auto-detect device if not specified -----
if [ -z "$DEVICE" ] && [ -n "$TARGET_PARTUUID" ]; then
    DEVICE=$(readlink -f "/dev/disk/by-partuuid/$TARGET_PARTUUID" 2>/dev/null || echo "")
fi

if [ -z "$DEVICE" ]; then
    logger -t dmcache "ERROR: No device specified and TARGET_PARTUUID not set"
    exit 1
fi

# ----- Verify it's the right device (if PARTUUID set) -----
if [ -n "$TARGET_PARTUUID" ]; then
    PARTUUID=$(udevadm info --query=property --name="$DEVICE" 2>/dev/null \
        | grep '^ID_PART_ENTRY_UUID=' | cut -d= -f2 || echo "")
    if [ "$PARTUUID" != "$TARGET_PARTUUID" ]; then
        exit 0  # Not our target, silently exit
    fi
fi

logger -t dmcache "Attaching cache for $DEVICE (target: $TARGET_PARTUUID)"

# ----- Wait for device -----
for i in $(seq 1 10); do
    if [ -b "$DEVICE" ]; then break; fi
    sleep 0.5
done
if [ ! -b "$DEVICE" ]; then
    logger -t dmcache "ERROR: Device $DEVICE not ready"
    exit 1
fi

# Get a unique mapper name from PARTUUID
MAPPER_SUFFIX=$(echo "$TARGET_PARTUUID" | cut -d- -f1)
MAPPER_NAME="dmcache-${MAPPER_SUFFIX}"

# ----- Idempotency check -----
if dmsetup info "$MAPPER_NAME" &>/dev/null; then
    logger -t dmcache "Cache already active ($MAPPER_NAME)"
    exit 0
fi

# ----- Unmount if already mounted directly -----
if mount | grep -q "$DEVICE "; then
    logger -t dmcache "Unmounting $DEVICE..."
    umount "$DEVICE" || { logger -t dmcache "ERROR: Failed to unmount"; exit 1; }
fi

# ----- Create cache files -----
mkdir -p "$CACHE_DIR"

CACHE_FILE="$CACHE_DIR/cache-${MAPPER_SUFFIX}.bin"
META_FILE="$CACHE_DIR/meta-${MAPPER_SUFFIX}.bin"

if [ ! -f "$CACHE_FILE" ]; then
    logger -t dmcache "Creating cache file (${CACHE_SIZE_GB}G)..."
    dd if=/dev/zero of="$CACHE_FILE" bs=1M count=$((CACHE_SIZE_GB * 1024)) status=none
fi
if [ ! -f "$META_FILE" ]; then
    logger -t dmcache "Creating metadata file (${META_SIZE_MB}M)..."
    dd if=/dev/zero of="$META_FILE" bs=1M count="$META_SIZE_MB" status=none
fi

# ----- Attach loop devices -----
META_LOOP=$(losetup -f)
losetup "$META_LOOP" "$META_FILE"
CACHE_LOOP=$(losetup -f)
losetup "$CACHE_LOOP" "$CACHE_FILE"

# Save loop devices for detach
echo "$META_LOOP" > "/var/run/dmcache-${MAPPER_SUFFIX}-meta-loop"
echo "$CACHE_LOOP" > "/var/run/dmcache-${MAPPER_SUFFIX}-cache-loop"

# ----- Create dm-cache mapping -----
ORIGIN_SIZE=$(blockdev --getsz "$DEVICE")
BLOCK_SIZE=512  # 256KB block

dmsetup create "$MAPPER_NAME" --table \
    "0 $ORIGIN_SIZE cache $META_LOOP $CACHE_LOOP $DEVICE $BLOCK_SIZE 1 $CACHE_MODE default 0"

logger -t dmcache "dm-cache mapping created: $MAPPER_NAME"

sleep 1

# ----- Mount -----
mkdir -p "$MOUNT_POINT"
mount "/dev/mapper/$MAPPER_NAME" "$MOUNT_POINT" -t "$FS_TYPE" -o "$MOUNT_OPTS"

logger -t dmcache "Mounted /dev/mapper/$MAPPER_NAME at $MOUNT_POINT"

if mountpoint -q "$MOUNT_POINT"; then
    logger -t dmcache "SUCCESS: Cache active at $MOUNT_POINT"
fi