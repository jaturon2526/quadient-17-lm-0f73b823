# Inspire License Manager — dongle-id 0f73b823

[![CI](https://github.com/jaturon2526/quadient-17-lm-0f73b823/actions/workflows/ci.yml/badge.svg)](https://github.com/jaturon2526/quadient-17-lm-0f73b823/actions/workflows/ci.yml)

Container (Alpine 3.24 + QEMU 11.0, KVM) ที่รัน Windows 7 VM (`win7.qcow2`) ซึ่งมี Quadient Inspire License Manager อยู่ภายใน
CI ตรวจ `hadolint`, `shellcheck`, `docker compose config`, `trivy` (config + CVE ของ image) ทุก push และทุกสัปดาห์

## Build และรัน

ต้องมี `win7.qcow2` ในโฟลเดอร์นี้ (ไฟล์นี้ไม่อยู่ใน git)

```bash
cp .env.example .env      # แล้วใส่ค่าใน .env (ไฟล์นี้ไม่อยู่ใน git)
docker compose up -d --build
docker compose logs -f
```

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

## อัปเดต License Manager

1. สำรองดิสก์:
   ```bash
   docker compose stop && cp win7.qcow2 win7.qcow2.bak-$(date +%Y%m%d) && docker compose start
   ```
2. อัปโหลด installer ด้วย `upload-to-vm.sh` แล้วติดตั้งผ่าน VNC
3. `./upload-to-vm.sh --eject && ./check-license.sh` (ดู version ที่บรรทัด `gv` / `icm_app_info`)

## ประวัติเวอร์ชัน License Manager

| วันที่ | เวอร์ชัน | หมายเหตุ |
|---|---|---|
| 2026-12-16 | 17.0.646.2 → **17.0.709.2** | InstallerPackage 17.0.709.0 SP8, dongle `0F73B823` ไม่เปลี่ยน, backup `win7.qcow2.bak-20261216` |

แผนปรับปรุงที่ค้างอยู่: [IMPROVEMENT-PLAN.md](IMPROVEMENT-PLAN.md)
