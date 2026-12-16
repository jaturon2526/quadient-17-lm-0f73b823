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
