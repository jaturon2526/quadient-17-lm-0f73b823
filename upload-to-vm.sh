#!/bin/bash
# Put files into the running Windows VM as a CD (drive D:) - no VM restart needed.
#   ./upload-to-vm.sh <file-or-dir> [...]   build an ISO from the files and insert it
#   ./upload-to-vm.sh --eject               eject the CD and delete the ISO
# Run on the docker host. The ISO is built in a throwaway alpine container (xorriso),
# copied into the VM container and hot-inserted into the empty IDE CD-ROM via QMP.
set -euo pipefail

CONTAINER="${CONTAINER:-inspire-lm-0f73b823}"
ISO_IN_CONTAINER=/opt/app/upload.iso
CD_DEVICE=ide1-cd0

qmp() {
    docker exec "$CONTAINER" sh -c "printf '%s\n%s\n' '{\"execute\":\"qmp_capabilities\"}' '$1' \
        | socat -t 3 - UNIX-CONNECT:/opt/app/qmp.sock" | tail -1
}

cd_status() {
    qmp '{"execute":"human-monitor-command","arguments":{"command-line":"info block '"$CD_DEVICE"'"}}' \
        | sed -e 's/\\r\\n/\n/g' -e 's/^{"return": "//' | grep -m1 -v '^$'
}

if [ "${1:-}" = "--eject" ]; then
    qmp '{"execute":"eject","arguments":{"device":"'"$CD_DEVICE"'","force":true}}' >/dev/null
    docker exec "$CONTAINER" rm -f "$ISO_IN_CONTAINER"
    echo "Ejected. $(cd_status)"
    exit 0
fi

if [ $# -eq 0 ]; then
    sed -n '2,6p' "$0" | sed 's/^# \{0,1\}//'
    exit 1
fi

STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
mkdir -p "$STAGE/files"
for f in "$@"; do
    [ -e "$f" ] || { echo "Not found: $f" >&2; exit 1; }
    cp -r -- "$f" "$STAGE/files/"
done

LABEL="UPLOAD_$(date +%m%d_%H%M)"
echo "Building ISO ($LABEL) from: $*"
docker run --rm -v "$STAGE:/w" alpine:3.24 sh -c \
    "apk add -q --no-cache xorriso >/dev/null && xorriso -as mkisofs -quiet -J -joliet-long -R -V '$LABEL' -o /w/upload.iso /w/files 2>&1 | grep -v -e '^xorriso ' -e '^\$' || true"

docker cp "$STAGE/upload.iso" "$CONTAINER:$ISO_IN_CONTAINER" >/dev/null
qmp '{"execute":"eject","arguments":{"device":"'"$CD_DEVICE"'","force":true}}' >/dev/null || true
result=$(qmp '{"execute":"blockdev-change-medium","arguments":{"device":"'"$CD_DEVICE"'","filename":"'"$ISO_IN_CONTAINER"'","format":"raw","read-only-mode":"read-only"}}')
if ! grep -q '"return"' <<<"$result"; then
    echo "Insert failed: $result" >&2
    exit 1
fi
echo "Inserted. $(cd_status)"
echo "In Windows (VNC) open Computer -> CD Drive ($LABEL). Run '$0 --eject' when done."
