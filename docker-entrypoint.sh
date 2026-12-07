#!/usr/bin/env bash
# 启动 Xtigervnc + noVNC，然后执行传入的命令（默认 tail -f /dev/null）
set -e

DISPLAY_NUM="${DISPLAY:-:1}"
VNC_PORT="${VNC_PORT:-5900}"
NOVNC_PORT="${NOVNC_PORT:-6080}"
GEOMETRY="${VNC_GEOMETRY:-1440x900}"

mkdir -p /root/.vnc

# 密码：不设 VNC_PASSWORD 则关闭认证（仅适合本地）
if [ -n "${VNC_PASSWORD}" ]; then
    echo "${VNC_PASSWORD}" | vncpasswd -f > /root/.vnc/passwd
    chmod 600 /root/.vnc/passwd
    SECURITY="VncAuth"
else
    SECURITY="None"
fi

rm -f /tmp/.X${DISPLAY_NUM#:}-lock

Xtigervnc "${DISPLAY_NUM}" \
    -geometry "${GEOMETRY}" \
    -depth 24 \
    -rfbport "${VNC_PORT}" \
    -SecurityTypes "${SECURITY}" \
    -AlwaysShared \
    -localhost no \
    >/var/log/vnc.log 2>&1 &

for _ in $(seq 1 30); do
    if [ -e "/tmp/.X11-unix/X${DISPLAY_NUM#:}" ]; then break; fi
    sleep 0.3
done

websockify --web=/usr/share/novnc "${NOVNC_PORT}" "localhost:${VNC_PORT}" \
    >/var/log/novnc.log 2>&1 &

echo "[dev-mcp] VNC  :${VNC_PORT}  noVNC :${NOVNC_PORT}/vnc.html  geometry=${GEOMETRY}"

exec "$@"