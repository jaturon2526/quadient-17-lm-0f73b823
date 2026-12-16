# แผนปรับปรุง Docker setup — inspire-lm-0f73b823

สร้างจากการรีวิวเมื่อ 2026-11-24 · สถานะ: **Phase 1 แก้ไฟล์เสร็จ 2026-12-16 — รอ deploy/ทดสอบบน host จริง**

ไฟล์ที่เกี่ยวข้อง: `Dockerfile`, `docker-compose.yaml`, `entrypoint.sh`, `container-inspire-lm-0f73b823.service`, `ReadMe.txt`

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
  - [ ] **ยังต้องทดสอบบน host**: Windows ที่บูตเสร็จต้องปิดเองภายใน 90 วินาทีหลัง `docker stop` (ทดสอบใน WSL ได้แค่กลไก เพราะ TCG บูตไม่ทัน)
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
- [x] `ReadMe.txt`: แก้ชื่อไฟล์ใน `docker load` ให้ตรง (`...-cpu=host.tar` / `...-cpu=qemu64.tar`) และระบุว่าใช้ไฟล์ไหนเมื่อไร
- [x] `ReadMe.txt`: แก้ลำดับ argument → `docker tag {IMAGE_ID} localhost/jaturon2526/inspire-lm-amd64:dongle-id-0f73b823`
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
  - [ ] ยังต้องยืนยันบน host จริงว่า dongle ID ไม่เปลี่ยน
- [ ] เปลี่ยน `-net nic/-net user` เป็น `-netdev ... -device virtio-net-pci,netdev=n0,mac=52:54:00:12:34:56` — ต้องเทียบ `info pci` ว่า slot เดิม
  - ดูค่าปัจจุบัน: `qemu-system-x86_64 -machine help | grep default`
- [ ] **กำหนด MAC และ `-uuid` ให้ชัดเจน** (ใช้ค่าเดียวกับที่ VM เห็นตอนนี้ — เช็กใน Windows ด้วย `ipconfig /all` และ `wmic csproduct get uuid`)
- [ ] **เปิด KVM**: เพิ่ม `-accel kvm` โดยคง `-cpu qemu64,...` ไว้
  - ประสิทธิภาพดีขึ้นมาก (ตอนนี้รันแบบ TCG แม้ map `/dev/kvm` ไว้)
  - เสี่ยงที่ CPUID เปลี่ยน → dongle ID อาจเปลี่ยน — ทดสอบก่อนเท่านั้น
  - ถ้าไม่เปิด KVM: ลบ `/dev/kvm` ออกจาก compose และพิจารณาลบ flag `hv_*` ที่ไม่มีผลใน TCG

---

## Phase 3 — ระยะยาว

- [ ] ย้าย systemd unit จาก `podman generate systemd` (deprecated และไม่ตรงกับ compose ปัจจุบัน) ไปเป็น **Quadlet** (`.container`)
- [ ] Healthcheck ที่เช็กได้จริง — `nc -z` ไปที่พอร์ต hostfwd จะผ่านเสมอเพราะ QEMU เป็นตัวรับ connection; ต้องเช็กผ่าน protocol ของ License Manager หรือ qemu guest agent
- [ ] แผน backup `win7.qcow2` ที่ทำเป็นประจำ (ตอน VM ปิด หรือผ่าน QMP `drive-backup`)
- [ ] พิจารณารันแบบ non-root (ใช้กลุ่ม `kvm`)
