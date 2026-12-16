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

# Run QEMU as a non-root user (Phase 3). APP_UID/APP_GID should own win7.qcow2 on the host;
# /dev/kvm access comes from group_add (host kvm GID) in docker-compose.yaml
ARG APP_UID=1000
ARG APP_GID=1000
RUN mkdir -p ${WORK_DIR}/image ${WORK_DIR}/backup && chown -R ${APP_UID}:${APP_GID} ${WORK_DIR}

COPY entrypoint.sh .
# Strip CRLF in case the file was saved on Windows
RUN sed -i 's/\r$//' entrypoint.sh && chmod 755 entrypoint.sh

# 9961-9963: License Manager, 5901: VNC (display :1), 8080: web
EXPOSE 9961 9962 9963 5901 8080

# Real check: /isready is answered by License Manager inside the guest (QEMU hostfwd resets the
# connection when nothing listens in the VM). Busybox wget fails on non-2xx.
HEALTHCHECK --interval=60s --timeout=10s --start-period=300s --retries=3 \
    CMD wget -q -T 8 -O /dev/null http://127.0.0.1:8080/isready || exit 1

USER ${APP_UID}:${APP_GID}
STOPSIGNAL SIGTERM
ENTRYPOINT ["/sbin/tini", "--"]
CMD ["/opt/app/entrypoint.sh"]
