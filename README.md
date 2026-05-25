# dmcache-linux

> Turn your slow mechanical HDD into an SSD-fast drive using Linux's built-in dm-cache.

Use spare SSD/NVMe space as a cache layer for your HDD. Games load faster, files open instantly, and your data stays safe.

## How It Works

```
+--------------------+    +---------------------+
|  Slow HDD (3.6TB)  |    |  Fast NVMe (64G)    |
|  TOSHIBA MQ04UBB   |<---+  as cache           |
|  92 IOPS (4K rand) |    |  214,000 IOPS        |
|  114 MB/s (seq)    |    |  1,900 MB/s          |
+----------+---------+    +---------------------+
           |
           v
  /dev/mapper/dmcache-xxxxx
           |
           v
  Mount point (e.g., /media/storage)
```

- **~2300x** 4K random read improvement on cache hit
- Uses Linux kernel's built-in `dm-cache` (device mapper)
- No formatting required -- works with existing NTFS/ext4 data

## Features

| Feature | Details |
|---------|---------|
| **Hot-plug** | udev auto-detects: plug in -> cache activates, unplug -> cleans up |
| **Boot auto-start** | systemd service sets up cache at boot |
| **Safe mode** | `writethrough` -- every write goes to both HDD + SSD, zero data risk |
| **Writeback mode** | Optional faster writes (use with backups) |
| **Persistent cache** | Cache survives reboots (stored on your SSD/NVMe filesystem) |
| **No data migration** | Original HDD partition is untouched -- remove cache anytime |

## Quick Start

```bash
git clone https://github.com/YOUR_USERNAME/dmcache-linux.git
cd dmcache-linux
sudo ./install.sh
```

The installer will:
1. Detect available HDDs and SSDs
2. Ask which HDD partition to accelerate
3. Configure cache size and mode
4. Install everything (udev rules, scripts, systemd service)
5. Activate the cache immediately

## Manual Configuration

### 1. Edit `/etc/dmcache.conf`

```ini
# Target HDD partition
TARGET_PARTUUID="c82e3841-6913-43c0-b57c-608e0e5a4cfd"

# Cache size
CACHE_SIZE_GB=64
CACHE_MODE="writethrough"  # or "writeback"

# Fast storage location
CACHE_DIR="/var/cache/dmcache"

# Mount point
MOUNT_POINT="/media/storage"
```

### 2. Find your HDD's PARTUUID

```bash
sudo blkid /dev/sda1
# Look for: PARTUUID="xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx"
```

### 3. Manual commands

```bash
# Attach cache
sudo dmcache-attach.sh /dev/sda1

# Detach cache (unmounts + cleans up)
sudo dmcache-detach.sh /dev/sda1

# Check status
lsblk | grep dmcache
```

## Benchmark

Tested on: TOSHIBA MQ04UBB400 (3.6TB USB 2.5" HDD) + HFM512GD3JX013N (NVMe SSD)

| Test | HDD (raw) | With dm-cache | Improvement |
|------|-----------|---------------|-------------|
| 4K Random Read | 92 IOPS | 214K IOPS | **~2300x** |
| Sequential Read | 114 MB/s | 837 MB/s | **~7x** |
| Average Latency | 670ms | <1ms | **~99.9%** |

Numbers above are for data already in cache (hot cache). Cold data reads at HDD speed.

## Safety

dm-cache with `writethrough` mode:
- Every write is confirmed only after it reaches BOTH the SSD cache AND the HDD
- If power fails, zero data loss -- all writes are safely on the HDD
- Remove cache anytime: `sudo dmcache-detach.sh`
- Original HDD partition is NEVER modified (no superblock, no formatting)

With `writeback` mode:
- Writes go to SSD first, flushed to HDD later
- Faster writes, but power loss before flush = lost data
- **Only use with UPS + backups**

## License

MIT

## Contributors

- **kanniganfan** -- idea, testing, hardware
- **Hermes Agent** ([NousResearch/hermes-agent](https://github.com/NousResearch/hermes-agent)) -- code, automation, documentation
