#!/bin/bash
# Back up the VM disk (win7.qcow2 holds the license) into ./backup
#   ./backup-vm.sh            live backup via QMP drive-backup: no downtime, crash-consistent
#   ./backup-vm.sh --offline  stop the VM, copy, start again: fully consistent, ~1 min downtime
# Keeps the newest BACKUP_KEEP backups (default 7, can be set in .env). Run on the docker host.
set -euo pipefail
cd "$(dirname "$0")"

CONTAINER="${CONTAINER:-inspire-lm-0f73b823}"
BACKUP_DIR="${BACKUP_DIR:-./backup}"          # host dir mounted at /opt/app/backup
if [ -z "${BACKUP_KEEP:-}" ] && [ -f .env ]; then
    BACKUP_KEEP=$(sed -n 's/^BACKUP_KEEP=["'\'']\{0,1\}\([0-9]*\).*/\1/p' .env | tail -1)
fi
KEEP="${BACKUP_KEEP:-7}"
NAME="win7-$(date +%Y%m%d-%H%M%S).qcow2"

qmp() {
    docker exec "$CONTAINER" sh -c "printf '%s\n%s\n' '{\"execute\":\"qmp_capabilities\"}' '$1' \
        | socat -t 10 - UNIX-CONNECT:/opt/app/qmp.sock" | tail -1
}

mkdir -p "$BACKUP_DIR"
# Never leave a half-written backup behind (after success it has already been renamed)
trap 'rm -f "$BACKUP_DIR/$NAME.partial"' EXIT

if [ "${1:-}" = "--offline" ]; then
    echo "Offline backup -> $BACKUP_DIR/$NAME (VM will be stopped)"
    docker compose stop
    cp --sparse=always win7.qcow2 "$BACKUP_DIR/$NAME.partial"
    docker compose start
elif [ $# -gt 0 ]; then
    sed -n '2,5p' "$0" | sed 's/^# \{0,1\}//'
    exit 1
else
    echo "Live backup -> $BACKUP_DIR/$NAME"
    target="/opt/app/backup/$NAME.partial"
    # Clear a finished job left over from an interrupted run (fails harmlessly if none)
    qmp '{"execute":"job-dismiss","arguments":{"id":"vmbackup"}}' >/dev/null || true
    r=$(qmp '{"execute":"drive-backup","arguments":{"job-id":"vmbackup","device":"disk0","target":"'"$target"'","format":"qcow2","sync":"full","auto-dismiss":false}}')
    grep -q '"return"' <<<"$r" || { echo "drive-backup failed: $r" >&2; exit 1; }
    misses=0
    while :; do
        sleep 5
        r=$(qmp '{"execute":"query-jobs"}' || true)
        # Heavy backup I/O can delay the QMP reply: retry instead of failing
        if ! grep -q '"return"' <<<"$r"; then
            misses=$((misses + 1))
            [ "$misses" -lt 12 ] && continue
            echo "no QMP reply from query-jobs: $r" >&2; exit 1
        fi
        misses=0
        grep -q '"status": "concluded"' <<<"$r" && break
        grep -q '"id": "vmbackup"' <<<"$r" || { echo "backup job disappeared: $r" >&2; exit 1; }
    done
    qmp '{"execute":"job-dismiss","arguments":{"id":"vmbackup"}}' >/dev/null
    if grep -q '"error"' <<<"$r"; then
        rm -f "$BACKUP_DIR/$NAME.partial"
        echo "backup job failed: $r" >&2
        exit 1
    fi
fi

# Verify the image before it counts as a backup
docker exec "$CONTAINER" qemu-img check -q "/opt/app/backup/$NAME.partial" \
    || { echo "qemu-img check failed: $BACKUP_DIR/$NAME.partial" >&2; exit 1; }
mv "$BACKUP_DIR/$NAME.partial" "$BACKUP_DIR/$NAME"
echo "OK $(du -h "$BACKUP_DIR/$NAME" | cut -f1) $BACKUP_DIR/$NAME"

# Retention
# shellcheck disable=SC2012
ls -1t "$BACKUP_DIR"/win7-*.qcow2 | tail -n +"$((KEEP + 1))" | while read -r old; do
    rm -f -- "$old" && echo "Removed old backup: $old"
done
