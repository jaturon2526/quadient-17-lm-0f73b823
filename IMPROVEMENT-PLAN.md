# แผนปรับปรุง Docker setup — inspire-lm-0f73b823

สร้างจากการรีวิวเมื่อ 2026-11-24 · สถานะ: **Phase 1 + 2 เสร็จและ deploy บน host จริงแล้ว (KVM) 2026-12-16 — LM อัปเดตเป็น 17.0.709.2, Phase 3 เสร็จ (healthcheck, backup-vm.sh, non-root)**

Repo: https://github.com/jaturon2526/quadient-17-lm-0f73b823 (private; ไม่รวม `*.qcow2`, `*.iso`, `*.tar`)

ไฟล์ที่เกี่ยวข้อง: `Dockerfile`, `docker-compose.yaml`, `entrypoint.sh`, `container-inspire-lm-0f73b823.service`, `README.md`

> ⚠️ ก่อนเริ่มทุก phase: สำรอง `win7.qcow2` ก่อนเสมอ (เป็นที่เก็บ license ชิ้นเดียว)
> `cp win7.qcow2 win7.qcow2.bak` หรือ `qemu-img snapshot -c before-change win7.qcow2` (ตอน VM ปิดอยู่)

---

## ผลสแกน (2026-12-16)

- Image `dongle-id-0f73b823-cpu=qemu64.tar`: alpine 3.24.1, `qemu-system-x86_64 11.0.1-r0`
- `trivy image`: 43 CVE (CRITICAL 1: `brotli-libs`, HIGH 42: openssl, util-linux, busybox, musl, pcre2, xen-libs, zlib) — **มี fix ทั้งหมด**
  - แก้ได้โดย rebuild บน `alpine:3.24` (ยังได้ QEMU 11.0.x) + pin `-machine pc-i440fx-11.0` เพื่อไม่ให้ hardware ของ VM เปลี่ยน → ทดสอบตาม Phase 2
- `hadolint`: DL3007 (`alpine:latest`), DL3018 (ไม่ pin version ใน `apk add`)
- `shellcheck`: SC2086 ที่ `entrypoint.sh` บรรทัด 26-27 (ตัวแปรไม่ quote)
- `trivy config`: DS-0001 (tag latest), DS-0002 (root user), DS-0026 (ไม่มี HEALTHCHECK)
- `qemu-img check win7.qcow2`: ไม่มี error, virtual 50 GiB / ใช้จริง 1.22 GiB, **ไม่มี snapshot**
- เครื่อง dev (WSL Docker): พอร์ต `8090` ชนกับ container `itext-pdf2data` ถ้าจะรันทดสอบที่เครื่องนี้ต้องเปลี่ยนพอร์ต

ทำซ้ำได้จาก WSL:

```bash
docker run --rm -i hadolint/hadolint:v2.12.0 < Dockerfile
docker run --rm -v "$PWD:/mnt:ro" koalaman/shellcheck:v0.10.0 /mnt/entrypoint.sh
docker run --rm -v "$PWD:/src:ro" aquasec/trivy:0.77.0 config /src
docker run --rm -v "$PWD:/in:ro" -v trivy-cache:/root/.cache aquasec/trivy:0.77.0 image --input "/in/dongle-id-0f73b823-cpu=qemu64.tar" --severity HIGH,CRITICAL
```

---

## Phase 1 — ไม่กระทบ license ทำได้ทันที

### ความปลอดภัย
- [x] **VNC**: ผูกพอร์ตกับ localhost `"127.0.0.1:5901:5901"` (เข้าผ่าน SSH tunnel) + ตั้งรหัสผ่านได้ด้วย env `VNC_PASSWORD` (ตั้งผ่าน QMP, สูงสุด 8 ตัวอักษร)
- [x] ลบพอร์ต `5900` ที่ไม่ได้ใช้ ออกจาก `EXPOSE` และ compose
- [x] ลบ `cap_add: NET_ADMIN, SYS_ADMIN` และ device `/dev/net/tun` (ใช้ user-mode networking อยู่ ไม่จำเป็น) ทั้งใน compose และ systemd unit

### Graceful shutdown (กัน qcow2/NTFS เสีย)
- [x] `entrypoint.sh`: เพิ่ม `-qmp unix:/opt/app/qmp.sock,server=on,wait=off`
- [x] trap SIGTERM → ส่ง `system_powerdown` ผ่าน QMP แล้ว `wait` ให้ QEMU ปิดเอง (timeout `SHUTDOWN_TIMEOUT=90` แล้ว `quit`)
  - [x] ทดสอบแล้ว (WSL, TCG, Windows บูตเสร็จ): `docker stop` → ACPI power-down → `Guest shut down cleanly` ใน 9 วินาที
- [x] compose: เพิ่ม `stop_grace_period: 120s`
- [x] systemd: เพิ่มเวลา `podman stop -t` จาก 10 เป็น ~120 และ `TimeoutStopSec` ให้มากกว่านั้น

### Build
- [x] สร้าง `.dockerignore` (build context ตอนนี้ ~2 GB):
  ```
  *
  !entrypoint.sh
  ```
- [x] สร้าง `.gitattributes` กัน CRLF: `*.sh text eol=lf` (หรือเพิ่ม `sed -i 's/\r$//' entrypoint.sh` ใน Dockerfile)

### เวลา
- [~] เพิ่ม env `RTC_BASE` แล้ว แต่ค่าเริ่มต้นยังเป็น `utc` (เหมือนเดิม) — เปลี่ยนเป็น `localtime` หลังตรวจเวลาใน guest
  - ตรวจเวลาใน guest หลังเปลี่ยน — ถ้าก่อนหน้านี้ปรับเวลาชดเชยไว้ใน Windows อาจคลาด 7 ชม.

### เอกสาร
- [x] `README.md`: แก้ชื่อไฟล์ใน `docker load` ให้ตรง (`...-cpu=host.tar` / `...-cpu=qemu64.tar`) และระบุว่าใช้ไฟล์ไหนเมื่อไร
- [x] `README.md`: แก้ลำดับ argument → `docker tag {IMAGE_ID} localhost/jaturon2526/inspire-lm-amd64:dongle-id-0f73b823`
- [~] ชื่อ image compose (`docker.io/...`) vs systemd (`localhost/...`) — ยังไม่เปลี่ยน แต่บันทึกวิธี tag ทั้งสองชื่อไว้ใน ReadMe (แก้จริงตอนย้ายไป Quadlet ใน Phase 3)

### เก็บกวาด
- [x] `entrypoint.sh`: ใส่ `exec` หน้า qemu (ถ้าไม่ได้ทำแบบ trap/wait), `set -euo pipefail`, ใช้ bash array แทน `CDROM_ARG`, quote ตัวแปร
- [x] ย้ายค่า `-m 2G -smp 2` เป็น env var (`VM_RAM`, `VM_CPUS`)
- [x] ลบ `shm_size: 2gb` (QEMU ไม่ได้ใช้); ถ้าต้องการจำกัด RAM ให้เปิด `deploy.resources.limits.memory`
- [x] Dockerfile: ลบ `cp /usr/share/zoneinfo/...` (มี `tzdata` + `ENV TZ` แล้ว)
- [x] compose: ลบ `user: root` (เป็นค่าเริ่มต้น)
- [ ] ~~เปลี่ยน `-net` เป็น `-netdev`~~ → ย้ายไป Phase 2 (อาจทำให้ PCI slot ของ NIC เปลี่ยน)
- [x] เปลี่ยน LABEL เป็น `org.opencontainers.image.*`

---

## Phase 2 — อาจกระทบ License/dongle ID ต้องทดสอบกับ backup ก่อน

ขั้นตอนทดสอบ: ทำงานบนสำเนา qcow2 → boot → เช็ก dongle ID / สถานะ license ว่าเหมือนเดิม → ค่อยใช้กับตัวจริง

- [x] **Pin base image**: `FROM alpine:3.24` (ทำใน Phase 1 เพราะ `alpine:latest` = 3.25 แล้ว rebuild จะเปลี่ยน QEMU) → QEMU 11.0.5 + แก้ CVE จาก `apk upgrade`
  - บันทึกรุ่น QEMU ที่ใช้อยู่ตอนนี้ก่อน: `docker exec inspire-lm-0f73b823 qemu-system-x86_64 --version`
- [x] **Pin machine type**: `-machine pc-i440fx-11.0` (= alias `pc` ของ image เดิม)
  - ตรวจแล้ว 2026-12-16: `info pci`, `info qtree`, `info block`, `info chardev`, MAC ของ image เดิมกับใหม่ **เหมือนกันทุกบรรทัด**
  - [x] ยืนยันบน host จริงแล้วว่า dongle ID ไม่เปลี่ยน (`glids` มี `0F73B823`)
- [x] เปลี่ยน `-net` เป็น `-netdev` + `-device virtio-net-pci,mac=52:54:00:12:34:56,addr=0x3` และ pin `addr=` ของ balloon (0x4), serial (0x5), disk (0x6)
  - ถ้าไม่ pin, NIC ย้ายจาก slot 03 ไป 05 → Windows เห็นเป็นการ์ดใหม่
  - ตรวจแล้ว: `info pci` (รวม BAR) เหมือนเดิมทุกบรรทัด, บูต Windows ได้ปกติ
  - ดูค่าปัจจุบัน: `qemu-system-x86_64 -machine help | grep default`
- [x] **MAC/UUID**: env `VM_MAC` (default `52:54:00:12:34:56` = ค่าเดิม), `VM_UUID` (default ว่าง = ค่าเดิมของ QEMU ไม่ต้องใส่)
- [x] **ทดสอบ KVM แล้ว (2026-12-16, host 192.168.76.216, overlay ของ `win7.qcow2.orig`)**: `VM_ACCEL=kvm`
  - `query-kvm` → enabled; LM พร้อม (`/isready` 200) ใน **25 วินาที** (TCG ~3 นาที); CPU host ~20% (TCG ~33%)
  - `glids` ยังมี **`0F73B823`**, `lc` counter ใช้ได้, `gv` 17.0.646.2 → license ไม่เปลี่ยน
  - graceful stop ภายใต้ KVM: ปิดสะอาดใน 3 วินาที
  - [x] ตัว deploy จริงใช้ `VM_ACCEL=kvm` แล้ว (default ใน compose) — LM พร้อมใน 35 วินาที, CPU ~7%, dongle ไม่เปลี่ยน
  - ทดสอบบน host กับสำเนา qcow2: `VM_ACCEL=kvm` → เช็ก dongle ID ใน License Manager ว่าตรง `0f73b823`
  - ประสิทธิภาพดีขึ้นมาก (ตอนนี้รันแบบ TCG แม้ map `/dev/kvm` ไว้)
  - เสี่ยงที่ CPUID เปลี่ยน → dongle ID อาจเปลี่ยน — ทดสอบก่อนเท่านั้น
  - ถ้าไม่เปิด KVM: ลบ `/dev/kvm` ออกจาก compose และพิจารณาลบ flag `hv_*` ที่ไม่มีผลใน TCG

---

## Deploy ทดสอบ (2026-12-16)

- Host `192.168.76.216` (`k8s-silom`, user `jaturonp`), โฟลเดอร์ `~/quadient-17-lm-0f73b823`, สำรองดิสก์ไว้ที่ `win7.qcow2.orig`
- `docker compose up -d` → QEMU 11.0.5 (TCG), Windows ถึง desktop < 3 นาที, CPU host ~33%, RAM ~2.6 GiB
- พอร์ต 9961-9963 มี service ใน guest รับ connection, 8090 ตอบ HTTP 400 (มี web server ตอบ)
- qemu guest agent ใน Windows ไม่ตอบ (น่าจะไม่ได้ติดตั้ง)
- `check-license.sh` ผ่านทั้งหมด: `/isalive` 200, `/isready` 200, LM `17.0.646.2`, `glids` มี **`0F73B823`**, counter Annual License ใช้ได้
- ข้อสังเกต: `se` แสดง IP filter `0.0.0.0 - 255.255.255.255` (เปิดให้ทุก IP) และ telnet 9962 publish ที่ `0.0.0.0` → พิจารณาจำกัด IP filter หรือ bind 9962 ที่ 127.0.0.1 ถ้า client ไม่ต้องใช้

## อัปเดต License Manager (2026-12-16)

- `win7.qcow2.bak-20261216` (sha256 `9e287046…`, host + local) **เป็นสถานะหลังอัปเดตแล้ว** (บูตทดสอบได้ 17.0.709.2); ดิสก์ก่อนอัปเดต (17.0.646.2) คือ `win7.qcow2` ต้นฉบับในเครื่อง local (sha256 `49962f4b…`); ลบ `win7.qcow2.orig` บน host แล้ว
- อัปโหลด installer `InstallerPackage-InspireLicenseManager-17.0.709.0-SP8-Win64.zip` ผ่าน `upload-to-vm.sh` (CD D:) แล้วติดตั้งผ่าน VNC
- ผล: `gv` / `icm_app_info` = **17.0.709.2** (เดิม 17.0.646.2), `glids` ยังมี **`0F73B823`**, `check-license.sh` exit 0
- VNC: ตั้ง `VNC_PASSWORD` ใน `.env` แล้ว (ตั้งสดผ่าน QMP `change-vnc-password` ไม่ต้อง restart; auth = VNC, ใช้ 8 ตัวอักษรแรก)
- Image `docker.io/jaturon2526/inspire-lm-amd64:dongle-id-0f73b823` push ขึ้น Docker Hub (image ที่ deploy บน host)

## ข้อสังเกตจากการบูตทดสอบ

- `win7.qcow2` ชุดในโฟลเดอร์นี้: บูตแล้ว Windows แจ้ง "Device driver software installed / You must restart" ทุกครั้ง — **เป็นเหมือนกันทั้ง image เดิมและใหม่** (ไม่ได้เกิดจากการแก้) ควร restart VM หนึ่งครั้งบน host เพื่อให้ driver ติดตั้งค้างอยู่ในดิสก์
- นาฬิกาใน guest แสดงเวลา UTC (12:33 AM ขณะที่ไทยเป็น 07:33) → เกี่ยวกับข้อ `RTC_BASE` ใน Phase 1

---

## Phase 3 — ระยะยาว (เสร็จ 2026-12-16, deploy บน host จริงแล้ว)

- [x] ~~ย้าย systemd unit ไปเป็น Quadlet~~ → **ไม่ทำ**: เลิกใช้ podman/systemd แล้ว deploy ด้วย `docker compose` + `restart: always`
- [x] **Healthcheck จริง**: `HEALTHCHECK` ใน Dockerfile → `wget http://127.0.0.1:8080/isready` (busybox wget fail เมื่อไม่ใช่ 2xx)
  - เช็กผ่าน hostfwd ได้จริงเพราะถ้าใน guest ไม่มี LM ฟังอยู่ QEMU จะ reset connection; ทดสอบ negative แล้ว (`/isReady` 404 → rc=1)
  - `start-period=300s` เผื่อ TCG; ภายใต้ KVM ขึ้น healthy ใน ~20 วินาที
  - หมายเหตุ: `restart: always` ไม่ restart เมื่อ unhealthy — ใช้ดูสถานะ / monitor ภายนอก
- [x] **Backup**: `backup-vm.sh` — live ผ่าน QMP `drive-backup` (sync full, `auto-dismiss=false` เพื่อเช็ก error) หรือ `--offline` (stop/cp/start)
  - ตรวจ `qemu-img check` ก่อน rename จาก `.partial`, retention `BACKUP_KEEP` (default 7), mount `./backup:/opt/app/backup`
  - ทดสอบ: live backup 17 วินาที ได้ไฟล์ 1.2G (sparse), retention ลบชุดเก่าถูกต้อง, **บูตจาก backup แล้ว `glids` มี `0F73B823`**
  - cron ติดตั้งแล้วบน host (user jaturonp): `0 2 * * *` ทุกวัน 02:00, log ที่ `backup/backup.log`; ทดสอบใน env แบบ cron ผ่าน 2 รอบ (แก้ QMP reply หายระหว่าง backup: socat -t 10 + retry) — live backup เป็น crash-consistent (ไม่มี guest agent/VSS) ก่อนอัปเดตให้ใช้ `--offline`
- [x] **Non-root**: `USER ${APP_UID}:${APP_GID}` (build arg, default 1000) + `group_add: ${KVM_GID:-994}` สำหรับ `/dev/kvm`
  - `/opt/app` chown ให้ user นี้ (QMP socket, upload.iso); ไฟล์ backup เป็นของ uid 1000 บน host
  - Trivy config ไม่มี finding แล้ว → ลบ `.trivyignore` (DS-0002, DS-0026)
- Deploy จริง 2026-12-16: สำรอง `win7.qcow2.bak-pre-phase3` (offline) → `docker compose up -d --build` → healthy, qemu รันเป็น uid 1000, `check-license.sh` exit 0, VNC auth ยังเป็น `vnc`, `upload-to-vm.sh` ใช้ได้, live backup ใช้ได้ (downtime รวม build ~142 วินาที)

---

## หลัง Phase 3 — จำกัดการเข้าถึงพอร์ต (2026-12-16)

- พบว่า: LM `sif` = "No IP filter applied"; `se` ฟัง 0.0.0.0:9961/9963; เพราะ QEMU user-mode NAT ทุก client ภายนอกเข้ามาเป็น IP เดียวกันใน guest → IP filter ของ LM แยก client ไม่ได้
- host ใช้ `ufw` แต่ Docker publish ข้าม ufw; firewall backend ของ Docker = iptables
- [x] bind address ปรับได้ผ่าน `.env`: `LM_BIND`, `LM_CONSOLE_BIND`, `LM_HTTP_BIND`, `VNC_BIND` (default = ค่าเดิม, `.env.example` แนะนำ 9962 → 127.0.0.1)
- [x] `firewall-lm.sh` allowlist ใน `DOCKER-USER` (match `--ctorigdstport` = host port), `apply/remove/status/install/uninstall`
  - ทดสอบใน WSL ด้วย netns จำลอง client ภายนอก: ไม่อยู่ใน allowlist → reset, อยู่ใน allowlist → ผ่าน, จาก host เอง → ผ่าน, allowlist ว่าง → เปิดหมด
  - หมายเหตุ: container บน docker bridge เดียวกันที่ต่อผ่าน host IP ไปทาง docker-proxy จะไม่ถูกกรอง
- [x] host จริง: `LM_CONSOLE_BIND=127.0.0.1` ใช้แล้ว (2026-12-16, downtime ~136 วินาที) → 9962 ปิดจากภายนอก, 9961/9963/8090 เปิด, `check-license.sh` exit 0
- [ ] allowlist (`firewall-lm.sh install`) ยังไม่ใช้ — รอผู้ใช้กำหนด subnet ของเครื่องที่ใช้ LM
- systemd unit เดิม `container-inspire-lm-0f73b823.service` บน host: `failed` + `disabled` (ผู้ใช้หยุดแล้ว) ไม่มี podman container เหลือ → LM รันตัวเดียว; ผู้ใช้ลบ unit file แล้ว (ตรวจแล้วไม่มีใน systemd)

## นาฬิกา guest (2026-12-16)

- พบว่า: Windows time zone = **(UTC-08:00) Pacific** + `RTC_BASE=utc` → หน้าจอแสดงเวลา UTC และเวลา UTC ภายใน Windows เร็วกว่าจริง 8 ชม.
- ทดสอบกับสำเนาก่อน: บูตด้วย `RTC_BASE=<เวลาจริง-8 ชม.>` (เวลาภายในถอยหลัง 8 ชม.) → LM ปกติ (`glids` มี `0F73B823`, counter ปกติ)
- [x] แก้แล้ว: ผู้ใช้เปลี่ยน Windows time zone เป็น **(UTC+07:00) Bangkok** ผ่าน VNC → ตั้ง `RTC_BASE=localtime` ใน `.env` → `docker compose up -d` (downtime ~19 วินาที) → นาฬิกา VM = เวลาไทย, `check-license.sh` exit 0
- `RTC_BASE` ปรับได้ใน `.env` แล้ว (default `utc`); ถ้าย้าย host ต้องคง `RTC_BASE=localtime` + container `TZ=Asia/Bangkok`
