# Pin to the Alpine branch the current image was built on (3.24 -> QEMU 11.0.x,
# machine type pc-i440fx-11.0). Changing the branch changes the VM hardware and
# may change the License Manager dongle ID. See IMPROVEMENT-PLAN.md Phase 2.
FROM alpine:3.24

LABEL org.opencontainers.image.title="inspire-lm-0f73b823" \
      org.opencontainers.image.description="Windows 7 VM (QEMU) hosting Quadient Inspire License Manager" \
      org.opencontainers.image.authors="jaturon.pantasuma@gmail.com"

# tini: PID 1 / signal forwarding, socat: QMP client for graceful shutdown & VNC password
# hadolint ignore=DL3018
RUN apk upgrade --no-cache && \
    apk add --no-cache \
      qemu-system-x86_64 \
      qemu-img \
      tini \
      tzdata \
      socat \
      bash

ENV TZ=Asia/Bangkok \
    WORK_DIR=/opt/app
WORKDIR ${WORK_DIR}

RUN mkdir -p ${WORK_DIR}/image

COPY entrypoint.sh .
# Strip CRLF in case the file was saved on Windows
RUN sed -i 's/\r$//' entrypoint.sh && chmod +x entrypoint.sh

# 9961-9963: License Manager, 5901: VNC (display :1), 8080: web
EXPOSE 9961 9962 9963 5901 8080

STOPSIGNAL SIGTERM
ENTRYPOINT ["/sbin/tini", "--"]
CMD ["/opt/app/entrypoint.sh"]
