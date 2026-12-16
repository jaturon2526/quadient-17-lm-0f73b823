#!/bin/bash
# QEMU options use commas inside single arguments, not as array separators
# shellcheck disable=SC2054
set -uo pipefail

WORK_DIR="${WORK_DIR:-/opt/app}"
DISK_PATH="${WORK_DIR}/image/win7.qcow2"
ISO_PATH="${WORK_DIR}/image/installer.iso"
QMP_SOCK="${WORK_DIR}/qmp.sock"
QGA_SOCK="${WORK_DIR}/qemu-ga.sock"

VM_RAM="${VM_RAM:-2G}"
VM_CPUS="${VM_CPUS:-2}"
# Keep in sync with the QEMU version in the image (alias "pc" in QEMU 11.0)
VM_MACHINE="${VM_MACHINE:-pc-i440fx-11.0}"
# utc = current behaviour; set to "localtime" after verifying the guest clock (see IMPROVEMENT-PLAN.md)
RTC_BASE="${RTC_BASE:-utc}"
VNC_PASSWORD="${VNC_PASSWORD:-}"
SHUTDOWN_TIMEOUT="${SHUTDOWN_TIMEOUT:-90}"
# tcg = current behaviour (software emulation). kvm is much faster but may change
# what the guest sees (CPUID / Hyper-V leaves) -> test the dongle ID on a copy first.
VM_ACCEL="${VM_ACCEL:-tcg}"
# Default MAC QEMU has always assigned to this VM's first NIC
VM_MAC="${VM_MAC:-52:54:00:12:34:56}"
# Empty = QEMU default (SMBIOS UUID all zeros), which is what the VM has always had
VM_UUID="${VM_UUID:-}"

qmp() {
    printf '{"execute":"qmp_capabilities"}\n%s\n' "$1" \
        | socat -t 2 - "UNIX-CONNECT:${QMP_SOCK}" >/dev/null 2>&1
}

shutdown_vm() {
    echo "Stop signal received, sending ACPI power-down to guest..."
    qmp '{"execute":"system_powerdown"}' || true
    for ((i = 0; i < SHUTDOWN_TIMEOUT; i++)); do
        kill -0 "$QEMU_PID" 2>/dev/null || { echo "Guest shut down cleanly."; exit 0; }
        sleep 1
    done
    echo "Guest did not shut down within ${SHUTDOWN_TIMEOUT}s, forcing quit."
    qmp '{"execute":"quit"}' || kill "$QEMU_PID" 2>/dev/null
    wait "$QEMU_PID"
    exit 1
}

# PCI slots are pinned with addr= to match the layout the VM was installed with
# (legacy "-net nic" put the NIC at 03, then balloon 04, serial 05, disk 06).
# Do not reorder or remove addr= without comparing "info pci" (IMPROVEMENT-PLAN.md).
QEMU_ARGS=(
    -name 'Windows 7'
    -machine "$VM_MACHINE"
    -accel "$VM_ACCEL"
    -cpu qemu64,hv_relaxed,hv_spinlocks=0x1fff,hv_vapic,hv_time
    -m "$VM_RAM"
    -smp "$VM_CPUS"
    -rtc "base=${RTC_BASE}"
    -vga std
    -netdev "user,id=net0,hostfwd=tcp::9961-:9961,hostfwd=tcp::9962-:9962,hostfwd=tcp::9963-:9963,hostfwd=tcp::8080-:8080"
    -device "virtio-net-pci,netdev=net0,mac=${VM_MAC},addr=0x3"
    -device virtio-balloon-pci,id=balloon0,addr=0x4
    -device virtio-serial-pci,addr=0x5
    -device virtserialport,chardev=ch0,name=org.qemu.guest_agent.0
    -chardev "socket,id=ch0,path=${QGA_SOCK},server=on,wait=off"
    -drive "file=${DISK_PATH},format=qcow2,if=none,id=disk0,cache=none,aio=native"
    -device virtio-blk-pci,drive=disk0,addr=0x6
    -qmp "unix:${QMP_SOCK},server=on,wait=off"
)

if [ -n "$VM_UUID" ]; then
    QEMU_ARGS+=(-uuid "$VM_UUID")
fi

if [ -n "$VNC_PASSWORD" ]; then
    QEMU_ARGS+=(-vnc :1,password=on)
else
    echo "WARNING: VNC_PASSWORD not set, VNC has no password. Bind port 5901 to 127.0.0.1 only."
    QEMU_ARGS+=(-vnc :1)
fi

if [ -f "$ISO_PATH" ]; then
    echo "Found ISO: $ISO_PATH, attaching to CD-ROM..."
    QEMU_ARGS+=(-cdrom "$ISO_PATH")
else
    echo "ISO not found, skipping CD-ROM attachment."
fi

QEMU_ARGS+=(-usb -device usb-tablet)

trap shutdown_vm TERM INT

qemu-system-x86_64 "${QEMU_ARGS[@]}" &
QEMU_PID=$!

if [ -n "$VNC_PASSWORD" ]; then
    for _ in $(seq 1 30); do [ -S "$QMP_SOCK" ] && break; sleep 1; done
    if qmp "{\"execute\":\"change-vnc-password\",\"arguments\":{\"password\":\"${VNC_PASSWORD}\"}}"; then
        echo "VNC password set (VNC uses only the first 8 characters)."
    else
        echo "WARNING: failed to set VNC password via QMP."
    fi
fi

wait "$QEMU_PID"
