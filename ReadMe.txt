Build และรัน (ต้องมี win7.qcow2 ในโฟลเดอร์นี้ - ไฟล์นี้ไม่อยู่ใน git)
docker compose up -d --build
docker compose logs -f

เข้า VNC (พอร์ตเปิดเฉพาะ localhost)
ssh -L 5901:127.0.0.1:5901 <user>@<host>   แล้วเปิด VNC viewer ไปที่ 127.0.0.1:5901

เช็กว่า License Manager ทำงานจริง (รันบน docker host)
cp .env.example .env   แล้วใส่ LM_TELNET_USER / LM_TELNET_PASS
./check-license.sh              # HTTP /isalive /isready /metrics + telnet 9962 (gv, glids, lc) + เช็ก dongle 0F73B823
./check-license.sh --http-only  # เฉพาะ HTTP
ห้ามพิมพ์ quit/q หรือ restart/r ใน telnet console (quit = ปิดโปรแกรม License Manager)

อัปโหลดไฟล์เข้า Windows VM (ไม่ต้อง restart) - รันบน docker host
scp <ไฟล์> jaturonp@192.168.76.216:/tmp/
./upload-to-vm.sh /tmp/<ไฟล์> [...]   # แพ็กเป็น ISO แล้วใส่ไดรฟ์ CD (D:) ของ VM
./upload-to-vm.sh --eject             # ถอด CD เมื่อใช้เสร็จ (ไฟล์บน CD อ่านอย่างเดียว ให้ copy ลง C: ก่อนใช้)

ก่อนอัปเดต License Manager: สำรองดิสก์ก่อน
docker compose stop && cp win7.qcow2 win7.qcow2.bak-$(date +%Y%m%d) && docker compose start
หลังอัปเดต: ./check-license.sh
