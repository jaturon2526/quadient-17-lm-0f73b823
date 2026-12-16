โหลด Docker Image (เลือกไฟล์ให้ตรงกับ CPU model ที่ license ผูกไว้ - entrypoint ปัจจุบันใช้ qemu64)
docker load -i dongle-id-0f73b823-cpu=qemu64.tar
docker load -i dongle-id-0f73b823-cpu=host.tar

ไฟล์ tar ไม่มี tag ติดมา ให้ tag เอง (SOURCE ก่อน TARGET)
docker tag {IMAGE_ID} localhost/jaturon2526/inspire-lm-amd64:dongle-id-0f73b823

หมายเหตุ: docker-compose.yaml ใช้ชื่อ docker.io/jaturon2526/inspire-lm-amd64:dongle-id-0f73b823
ส่วน systemd unit ใช้ localhost/... ถ้าใช้ทั้งสองแบบให้ tag ทั้งสองชื่อ

เข้า VNC (พอร์ตเปิดเฉพาะ localhost)
ssh -L 5901:127.0.0.1:5901 <user>@<host>   แล้วเปิด VNC viewer ไปที่ 127.0.0.1:5901

เช็กว่า License Manager ทำงานจริง (รันบน docker host)
cp .env.example .env   แล้วใส่ LM_TELNET_USER / LM_TELNET_PASS
./check-license.sh              # HTTP /isalive /isready /metrics + telnet 9962 (gv, glids, lc) + เช็ก dongle 0F73B823
./check-license.sh --http-only  # เฉพาะ HTTP
ห้ามพิมพ์ quit/q หรือ restart/r ใน telnet console (quit = ปิดโปรแกรม License Manager)
