#!/bin/bash
# Baquara Daily Disk Cleaner
# Executes daily at 04:00 AM via cron to maintain filesystem hygiene.

set -o pipefail

# Ensure cargo and standard tools are available in PATH even under cron
export PATH="/home/lumen/.cargo/bin:/usr/local/bin:/usr/bin:/bin:$PATH"

# 1. System packages & logs
apt-get clean 2>/dev/null || sudo apt-get clean 2>/dev/null || true
journalctl --vacuum-time=14d 2>/dev/null || sudo journalctl --vacuum-time=14d 2>/dev/null || true

# 2. Docker: containers, images, build cache
if command -v docker &>/dev/null; then
    docker container prune -f 2>/dev/null || sudo docker container prune -f 2>/dev/null || true
    docker image prune -a -f 2>/dev/null || sudo docker image prune -a -f 2>/dev/null || true
    docker builder prune -a -f 2>/dev/null || sudo docker builder prune -a -f 2>/dev/null || true

    # 3. Docker: Unused (dangling) volumes older than 15 days (360 hours)
    CUTOFF=$(date -d "15 days ago" +%s 2>/dev/null || echo 0)
    if [ "$CUTOFF" -gt 0 ]; then
        DANGLING_VOLS=$(docker volume ls -q -f dangling=true 2>/dev/null || sudo docker volume ls -q -f dangling=true 2>/dev/null || true)
        for vol in $DANGLING_VOLS; do
            created=$(docker volume inspect --format '{{.CreatedAt}}' "$vol" 2>/dev/null || sudo docker volume inspect --format '{{.CreatedAt}}' "$vol" 2>/dev/null || true)
            if [ -n "$created" ]; then
                vol_ts=$(date -d "$created" +%s 2>/dev/null || echo 0)
                if [ "$vol_ts" -gt 0 ] && [ "$vol_ts" -lt "$CUTOFF" ]; then
                    docker volume rm "$vol" 2>/dev/null || sudo docker volume rm "$vol" 2>/dev/null || true
                fi
            fi
        done
    fi
fi

# 4. Cargo / Rust build targets: clean target/ exceeding 3 GB
# Scans up to 4 levels deep to handle nested crates and workspaces
if command -v cargo &>/dev/null; then
    while IFS= read -r -d '' target_dir; do
        if [ -d "$target_dir" ]; then
            size_kb=$(du -s "$target_dir" 2>/dev/null | cut -f1)
            # 3 GB = 3145728 KB
            if [ -n "$size_kb" ] && [ "$size_kb" -gt 3145728 ]; then
                repo_root=$(dirname "$target_dir")
                if [ -f "$repo_root/Cargo.toml" ]; then
                    su - lumen -c "cd '$repo_root' && cargo clean" 2>/dev/null || rm -rf "$target_dir" 2>/dev/null || true
                else
                    rm -rf "$target_dir" 2>/dev/null || true
                fi
            fi
        fi
    done < <(find /home/lumen/src -maxdepth 4 -type d -name target -print0 2>/dev/null)
fi

# 5. Timestamp execution
date +%s | sudo tee /var/log/baquara_last_cleanup >/dev/null 2>&1 || date +%s > /tmp/baquara_last_cleanup 2>/dev/null || true

# 6. Forgejo resilient snapshot backup to internal SSD
if [ -x /home/lumen/src/tulipa-infra/scripts/backup_forgejo.sh ]; then
    /home/lumen/src/tulipa-infra/scripts/backup_forgejo.sh >/dev/null 2>&1 || true
elif [ -x /home/lumen/src/baquara-infra/scripts/backup_forgejo.sh ]; then
    /home/lumen/src/baquara-infra/scripts/backup_forgejo.sh >/dev/null 2>&1 || true
fi
