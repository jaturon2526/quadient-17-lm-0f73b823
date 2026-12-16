# Inspire License Manager — dongle-id 0f73b823

[![CI](https://github.com/jaturon2526/quadient-17-lm-0f73b823/actions/workflows/ci.yml/badge.svg)](https://github.com/jaturon2526/quadient-17-lm-0f73b823/actions/workflows/ci.yml)

Container (Alpine 3.24 + QEMU 11.0, KVM, non-root uid 1000) ที่รัน Windows 7 VM (`win7.qcow2`) ซึ่งมี Quadient Inspire License Manager อยู่ภายใน
CI ตรวจ `hadolint`, `shellcheck`, `docker compose config`, `trivy` (config + CVE ของ image) ทุก push และทุกสัปดาห์

## ⚠️ ข้อควรระวัง

- **`win7.qcow2` คือที่เก็บ license ชิ้นเดียว** สำรองไว้ก่อนแก้อะไรที่กระทบ VM เสมอ (`./backup-vm.sh` หรือ `./backup-vm.sh --offline`) และห้ามนำไฟล์นี้ขึ้น git
- **ห้ามเปลี่ยน CPU model, machine type (`pc-i440fx-11.0`), MAC, UUID, PCI `addr=` หรือรุ่น QEMU** โดยไม่ทดสอบกับสำเนาก่อน เพราะ dongle ID อาจเปลี่ยน
- **นาฬิกา:** Windows ตั้ง timezone เป็น (UTC+07:00) Bangkok ซึ่งต้องใช้คู่กับ `RTC_BASE=localtime` ใน `.env` เสมอ ถ้าสร้าง `.env` ใหม่หรือย้าย host แล้วลืมค่านี้ (ค่า default คือ `utc`) เวลาใน VM จะคลาดไป 7 ชั่วโมง ถ้าจะเปลี่ยน TZ ใน Windows ให้เปลี่ยนก่อน แล้วค่อยแก้ `RTC_BASE` และ restart
- **Telnet console 9962:** ห้ามส่ง `quit`/`q` เพราะจะปิด LM และห้ามส่ง `restart`/`r` รวมถึงคำสั่งที่เปลี่ยนสถานะ เช่น `tib`, `cu`, `cp`, `lp` ให้ใช้เฉพาะคำสั่งอ่านอย่างเดียว ได้แก่ `gv`, `glids`, `lc`, `se`, `sc`, `su`, `sif`, `help`
- **`.env`** เก็บรหัส telnet และ VNC ห้ามขึ้น git และควรตั้ง `chmod 600` บน host
- **Container รันแบบ non-root (uid 1000 และ kvm GID 994)** ดังนั้น `win7.qcow2` และ `backup/` ต้องเป็นของ uid นี้ ถ้า GID ของ kvm บน host ไม่ใช่ 994 ให้แก้ `KVM_GID` ใน `.env`
- **`entrypoint.sh` ต้องเป็น LF เท่านั้น**
- **พอร์ตที่ Docker publish จะข้าม `ufw`** ถ้าต้องจำกัดการเข้าถึง ให้ใช้ตัวแปร `*_BIND` หรือ `firewall-lm.sh` (ดูหัวข้อด้านล่าง)

## Build และรัน

ต้องมี `win7.qcow2` ในโฟลเดอร์นี้ (ไฟล์นี้ไม่อยู่ใน git)

```bash
cp .env.example .env      # แล้วใส่ค่าใน .env (ไฟล์นี้ไม่อยู่ใน git)
mkdir -p backup           # ต้องสร้างก่อน ไม่งั้น docker สร้างเป็น root แล้ว container เขียนไม่ได้
docker compose up -d --build
docker compose ps         # STATUS (healthy) = License Manager ใน VM ตอบ /isready แล้ว
docker compose logs -f
```

QEMU รันเป็น user ที่ไม่ใช่ root (`APP_UID`/`APP_GID` ใน `.env` ค่าเริ่มต้น 1000) ต้องเป็นเจ้าของ `win7.qcow2` และ `backup/`
และต้องใส่ `KVM_GID` ให้ตรงกับ host (`getent group kvm`, host 192.168.76.216 = 994)

Image บน Docker Hub (ไม่มีดิสก์ VM/license อยู่ข้างใน ต้อง mount `win7.qcow2` เอง):

```bash
docker pull docker.io/jaturon2526/inspire-lm-amd64:dongle-id-0f73b823
```

| Host port | ใช้ทำอะไร |
|---|---|
| 9961, 9963 | License Manager (client) |
| 9962 | License Manager telnet console |
| 8090 | HTTP `/isalive` `/isready` `/metrics` (VM port 8080) |
| 127.0.0.1:5901 | VNC |

## จำกัดการเข้าถึงพอร์ต (ปรับได้ใน `.env`)

ใน VM ใช้ QEMU user-mode NAT ทำให้ License Manager เห็น client ทุกเครื่องเป็น IP เดียวกัน **IP filter ใน LM จึงแยก client ไม่ได้** ต้องจำกัดที่ host
และ `ufw` ไม่มีผลกับพอร์ตที่ Docker publish

**1. Bind address** (`docker compose up -d` เพื่อให้มีผล, VM restart ~1 นาที):

| ตัวแปร | พอร์ต | แนะนำ |
|---|---|---|
| `LM_BIND` | 9961, 9963 (client) | `0.0.0.0` |
| `LM_CONSOLE_BIND` | 9962 (telnet admin) | `127.0.0.1` (`check-license.sh` ยังใช้ได้) |
| `LM_HTTP_BIND` | 8090 (monitoring) | `0.0.0.0` ถ้ามีระบบ monitor ภายนอก |
| `VNC_BIND` | 5901 | `127.0.0.1` + SSH tunnel |

ถ้าไม่ใส่ใน `.env` จะใช้ค่าเดิม (`0.0.0.0` ยกเว้น VNC)

**2. Allowlist ราย IP/subnet** (`firewall-lm.sh` ใช้ chain `DOCKER-USER`, ต้อง sudo, มีผลทันทีไม่ต้อง restart VM):

```bash
# .env:  LM_ALLOW_CIDRS="192.168.76.0/24 10.89.0.0/16"   LM_FILTER_PORTS="9961 9962 9963 8090"
sudo ./firewall-lm.sh apply      # ใช้ค่าใหม่ทันที (แก้ .env แล้วรันซ้ำได้)
sudo ./firewall-lm.sh status     # ดู rule + จำนวน packet
sudo ./firewall-lm.sh remove     # เปิดทั้งหมดเหมือนเดิม
sudo ./firewall-lm.sh install    # ให้ apply อัตโนมัติหลัง reboot/restart docker (systemd)
```

- `LM_ALLOW_CIDRS` ว่าง = ไม่กรอง; การเชื่อมต่อจาก host เอง (127.0.0.1) ไม่ถูกกรอง
- container ของ podman บน host เดียวกัน (เช่น ICM, subnet `10.89.x.x`) ผ่าน rule นี้ด้วย ถ้าใช้ LM ต้องใส่ subnet ไว้ใน allowlist

## เข้า VNC (พอร์ตเปิดเฉพาะ localhost)

```bash
ssh -L 5901:127.0.0.1:5901 <user>@<host>   # แล้วเปิด VNC viewer ไปที่ 127.0.0.1:5901
```

รหัสผ่าน VNC = `VNC_PASSWORD` ใน `.env` (VNC ใช้แค่ 8 ตัวอักษรแรก; มีผลหลัง `docker compose up -d`)

## เช็กว่า License Manager ทำงานจริง (รันบน docker host)

ใส่ `LM_TELNET_USER` / `LM_TELNET_PASS` ใน `.env` แล้ว:

```bash
./check-license.sh              # HTTP /isalive /isready /metrics + telnet 9962 (gv, glids, lc) + เช็ก dongle 0F73B823
./check-license.sh --http-only  # เฉพาะ HTTP
```

> **ห้ามพิมพ์ `quit`/`q` หรือ `restart`/`r` ใน telnet console** (`quit` = ปิดโปรแกรม License Manager)

## อัปโหลดไฟล์เข้า Windows VM (ไม่ต้อง restart) — รันบน docker host

```bash
scp <ไฟล์> <user>@<host>:/tmp/
python3 -m zipfile -e /tmp/<ไฟล์>.zip /tmp/<โฟลเดอร์>   # ถ้าเป็น zip แตกบน host ก่อนได้
./upload-to-vm.sh /tmp/<ไฟล์หรือโฟลเดอร์> [...]          # แพ็กเป็น ISO แล้วใส่ไดรฟ์ CD (D:) ของ VM
./upload-to-vm.sh --eject                                # ถอด CD เมื่อใช้เสร็จ
```

ไฟล์บน CD อ่านได้อย่างเดียว ให้ copy ลง C: ก่อนใช้

## สำรองดิสก์ VM (`backup-vm.sh`)

```bash
./backup-vm.sh             # live ผ่าน QMP drive-backup: ไม่ต้องหยุด VM (~20 วินาที), crash-consistent
./backup-vm.sh --offline   # หยุด VM -> copy -> start: consistent 100% (LM หยุด ~1 นาที) ใช้ก่อนอัปเดต
```

ไฟล์อยู่ที่ `backup/win7-YYYYMMDD-HHMMSS.qcow2` ตรวจด้วย `qemu-img check` ก่อนนับเป็น backup และเก็บไว้ `BACKUP_KEEP` ชุด (ค่าเริ่มต้น 7)
ตั้งเวลาอัตโนมัติแล้วบน host 192.168.76.216 (`crontab -l` ของ jaturonp) ทุกวัน 02:00:

```cron
0 2 * * * cd ~/quadient-17-lm-0f73b823 && ./backup-vm.sh >> backup/backup.log 2>&1
```

กู้คืน: `docker compose stop && cp backup/<ไฟล์>.qcow2 win7.qcow2 && docker compose start`

## อัปเดต License Manager

1. สำรองดิสก์: `./backup-vm.sh --offline`
2. อัปโหลด installer ด้วย `upload-to-vm.sh` แล้วติดตั้งผ่าน VNC
3. `./upload-to-vm.sh --eject && ./check-license.sh` (ดู version ที่บรรทัด `gv` / `icm_app_info`)

## ประวัติเวอร์ชัน License Manager

| วันที่ | เวอร์ชัน | หมายเหตุ |
|---|---|---|
| 2026-12-16 | 17.0.646.2 → **17.0.709.2** | InstallerPackage 17.0.709.0 SP8, dongle `0F73B823` ไม่เปลี่ยน. ดิสก์ก่อนอัปเดต (17.0.646.2) = `win7.qcow2` ต้นฉบับในเครื่อง local (sha256 `49962f4b…`); `win7.qcow2.bak-20261216` เป็นหลังอัปเดต |

แผนปรับปรุงที่ค้างอยู่: [IMPROVEMENT-PLAN.md](IMPROVEMENT-PLAN.md)
