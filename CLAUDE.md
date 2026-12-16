# CLAUDE.md

## รูปแบบการตอบ

- ตอบกระชับ 1-3 บรรทัด เป็นภาษาไทย (ยกเว้นผู้ใช้ขอรายละเอียดเพิ่ม)
- คำสั่ง, syntax, ชื่อไฟล์, config และโค้ด ใช้ภาษาอังกฤษตามต้นฉบับ ไม่แปล
- ถ้าคำสั่งต่างกันตาม OS ให้ระบุว่าเป็นของ Windows (PowerShell) / Linux / macOS

## ขอบเขตความสามารถที่ใช้ในโปรเจ็คนี้

- **OS commands**: Windows (PowerShell, cmd), Linux (bash), macOS (zsh/bash)
- **WSL**: `wsl`, การเข้าถึงไฟล์ข้าม Windows/Linux, line endings (CRLF/LF)
- **Docker / Podman**: `Dockerfile`, `docker build/run/load/tag/save`, `podman`, systemd unit, Quadlet
- **QEMU**: `qemu-system-x86_64` options (CPU, machine type, KVM/TCG, `-netdev`/hostfwd, VNC), `qemu-img` (create/convert/resize/snapshot/check), QMP/monitor, qemu guest agent, virtio drivers สำหรับ Windows guest
- **Docker Compose**: `docker compose` / `podman-compose`, ports, volumes, devices, capabilities
- **SSH**: remote host, port forwarding/tunnel (เช่น VNC), `scp`/`rsync`
- **GitHub & CI scan**: `gh` CLI, GitHub Actions, lint (`hadolint`, `shellcheck`)
- **CVE / security scan**: `trivy`, `grype`, `docker scout` สำหรับ image และ config

## บริบทโปรเจ็ค

- Container (Alpine + QEMU) รัน VM Windows 7 (`win7.qcow2`) ที่มี Quadient Inspire License Manager (dongle-id `0f73b823`)
- Deploy ด้วย `docker compose up -d --build` (systemd unit และ image `.tar` เดิมเลิกใช้แล้ว)
- `win7.qcow2` ห้ามขึ้น git (อยู่ใน `.gitignore`)
- แผนปรับปรุงที่ค้างอยู่: [IMPROVEMENT-PLAN.md](IMPROVEMENT-PLAN.md)

## ข้อควรระวัง

- `win7.qcow2` คือที่เก็บ license ชิ้นเดียว — สำรองก่อนแก้อะไรที่กระทบ VM เสมอ (`./backup-vm.sh --offline` หรือ live `./backup-vm.sh`)
- Container รันแบบ non-root (uid 1000 + `group_add` kvm GID 994) — `win7.qcow2` และ `backup/` ต้องเป็นของ uid นั้น
- ห้ามเปลี่ยน CPU model, machine type, MAC, UUID หรือรุ่น QEMU โดยไม่ทดสอบกับสำเนาก่อน (dongle ID อาจเปลี่ยน)
- `entrypoint.sh` ต้องเป็น LF เท่านั้น
- Telnet console 9962 ของ License Manager: ห้ามส่ง `quit`/`q` (ปิดโปรแกรม LM) หรือ `restart`/`r` — ใช้เฉพาะคำสั่งอ่านอย่างเดียว เช่น `gv`, `glids`, `lc`, `se`, `sc`, `su`
- ตรวจ license ด้วย `./check-license.sh` (HTTP `/isalive` `/isready` `/metrics` ที่ host port 8090 + telnet + เช็ก dongle `0F73B823`); credentials อยู่ใน `.env` (git-ignored) ห้ามแสดงค่า
- Deploy ทดสอบ: `jaturonp@192.168.76.216:~/quadient-17-lm-0f73b823` (host ใช้ร่วมกับ service อื่น)
