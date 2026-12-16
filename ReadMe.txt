โหลด Docker Image (เลือกไฟล์ให้ตรงกับ CPU model ที่ license ผูกไว้ - entrypoint ปัจจุบันใช้ qemu64)
docker load -i dongle-id-0f73b823-cpu=qemu64.tar
docker load -i dongle-id-0f73b823-cpu=host.tar

ไฟล์ tar ไม่มี tag ติดมา ให้ tag เอง (SOURCE ก่อน TARGET)
docker tag {IMAGE_ID} localhost/jaturon2526/inspire-lm-amd64:dongle-id-0f73b823

หมายเหตุ: docker-compose.yaml ใช้ชื่อ docker.io/jaturon2526/inspire-lm-amd64:dongle-id-0f73b823
ส่วน systemd unit ใช้ localhost/... ถ้าใช้ทั้งสองแบบให้ tag ทั้งสองชื่อ

เข้า VNC (พอร์ตเปิดเฉพาะ localhost)
ssh -L 5901:127.0.0.1:5901 <user>@<host>   แล้วเปิด VNC viewer ไปที่ 127.0.0.1:5901
