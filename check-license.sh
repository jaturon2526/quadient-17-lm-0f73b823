#!/bin/bash
# Check that the Inspire License Manager inside the VM is really working.
#  1. HTTP: /isalive, /isready, /metrics  (undocumented for LM, but answered like ICM)
#  2. Telnet console (port 9962): log in with LM_TELNET_USER/PASS from .env, run read-only
#     LM_TELNET_CMDS (default: gv glids lc) and verify LM_EXPECTED_ID is in the license IDs
# Usage: ./check-license.sh [--http-only]
# Exit code: 0 = all checks passed, 1 = a check failed
set -uo pipefail

cd "$(dirname "$0")" || exit 1
# Load .env without executing it; variables already set in the environment win
# (e.g. LM_EXPECTED_ID=XXXX ./check-license.sh)
if [ -f .env ]; then
    while IFS= read -r line || [ -n "$line" ]; do
        line="${line%$'\r'}"
        [[ "$line" =~ ^([A-Za-z_][A-Za-z0-9_]*)=(.*)$ ]] || continue
        key="${BASH_REMATCH[1]}" val="${BASH_REMATCH[2]}"
        [ -n "${!key+x}" ] && continue
        if [[ "$val" =~ ^\"(.*)\"$ || "$val" =~ ^\'(.*)\'$ ]]; then val="${BASH_REMATCH[1]}"; fi
        export "$key=$val"
    done < .env
fi

LM_HOST="${LM_HOST:-127.0.0.1}"
LM_HTTP_PORT="${LM_HTTP_PORT:-8090}"
LM_TELNET_PORT="${LM_TELNET_PORT:-9962}"
LM_TELNET_USER="${LM_TELNET_USER:-}"
LM_TELNET_PASS="${LM_TELNET_PASS:-}"
LM_TELNET_CMDS="${LM_TELNET_CMDS:-gv glids lc}"
LM_EXPECTED_ID="${LM_EXPECTED_ID:-0F73B823}"
BASE="http://${LM_HOST}:${LM_HTTP_PORT}"
RC=0

echo "== HTTP ${BASE}"
for ep in /isalive /isready; do
    code=$(curl -s -m 10 -o /dev/null -w '%{http_code}' "${BASE}${ep}")
    if [ "$code" = "200" ]; then echo "  OK    ${ep} (200)"; else echo "  FAIL  ${ep} (${code})"; RC=1; fi
done
metrics=$(curl -s -m 10 "${BASE}/metrics")
if [ -n "$metrics" ]; then
    echo "  OK    /metrics"
    echo "$metrics" | grep -E '^icm_' | sed 's/^/        /'
else
    echo "  FAIL  /metrics (no data)"; RC=1
fi

[ "${1:-}" = "--http-only" ] && exit "$RC"

echo "== Telnet ${LM_HOST}:${LM_TELNET_PORT}"
if ! command -v python3 >/dev/null; then
    echo "  SKIP  python3 not found (needed for the telnet protocol)"; exit "$RC"
fi

# Python handles telnet option negotiation (the LM console waits for it; plain /dev/tcp hangs).
# Only read-only commands are sent. NEVER send "quit" (ends the License Manager app) or "restart".
LM_HOST="$LM_HOST" LM_TELNET_PORT="$LM_TELNET_PORT" LM_TELNET_USER="$LM_TELNET_USER" \
LM_TELNET_PASS="$LM_TELNET_PASS" LM_TELNET_CMDS="$LM_TELNET_CMDS" LM_EXPECTED_ID="$LM_EXPECTED_ID" \
python3 - <<'PY' || RC=1
import os, re, socket, sys, time

IAC, DONT, DO, WONT, WILL, SB, SE = 255, 254, 253, 252, 251, 250, 240
host, port = os.environ["LM_HOST"], int(os.environ["LM_TELNET_PORT"])
user, pw = os.environ["LM_TELNET_USER"], os.environ["LM_TELNET_PASS"]
cmds = os.environ["LM_TELNET_CMDS"].split()
expected = os.environ["LM_EXPECTED_ID"].strip().upper()
PROMPT = re.compile(r"@\S.*:>\s*$")  # e.g. "admin@host (ip):>" or "admin@ip:>"
FORBIDDEN = {"quit", "q", "restart", "r"}

try:
    s = socket.create_connection((host, port), timeout=10)
except OSError as e:
    print(f"  FAIL  cannot connect: {e}"); sys.exit(1)
buf = bytearray()

def recv_until(pattern, timeout=10):
    """Read, refusing all telnet options, until decoded text matches pattern."""
    global buf
    text, end = "", time.time() + timeout
    while time.time() < end:
        s.settimeout(max(0.1, end - time.time()))
        try:
            data = s.recv(4096)
        except socket.timeout:
            break
        if not data:
            break
        buf += data
        out, i = bytearray(), 0
        while i < len(buf):
            b = buf[i]
            if b != IAC:
                out.append(b); i += 1; continue
            if i + 1 >= len(buf): break
            cmd = buf[i + 1]
            if cmd in (DO, DONT, WILL, WONT):
                if i + 2 >= len(buf): break
                opt = buf[i + 2]
                if cmd == DO: s.sendall(bytes([IAC, WONT, opt]))
                elif cmd == WILL: s.sendall(bytes([IAC, DONT, opt]))
                i += 3
            elif cmd == SB:
                j = buf.find(bytes([IAC, SE]), i)
                if j < 0: break
                i = j + 2
            else:
                i += 2
        buf = buf[i:]
        text += out.replace(b"\x00", b"").decode("latin1")  # LM pads with NUL bytes
        if re.search(pattern, text, re.I | re.M):
            break
    return text.replace(pw, "***") if pw else text

def send(line):
    s.sendall(line.encode() + b"\r\n")

banner = recv_until(r"login:", 8)
if "License server connected" not in banner:
    print("  FAIL  unexpected banner:", banner.strip()); sys.exit(1)
print("  OK    banner: License server connected")
if not user or not pw:
    print("  SKIP  login: LM_TELNET_USER / LM_TELNET_PASS not set in .env"); s.close(); sys.exit(0)

send(user); recv_until(r"word:", 8)
send(pw)
after = recv_until(PROMPT.pattern + r"|login:|invalid|incorrect|denied", 10)
if "is logged in" not in after:
    print("  FAIL  login rejected:", after.strip().splitlines()[-1:] or after); s.close(); sys.exit(1)
print(f"  OK    logged in as {user}")

rc = 0
for c in cmds:
    if c.lower() in FORBIDDEN:
        print(f"  SKIP  '{c}' is not allowed here"); continue
    send(c)
    out = recv_until(PROMPT.pattern, 15)
    lines = [l for l in out.replace("\r", "").splitlines() if l.strip() and not PROMPT.search(l) and l.strip() != c]
    print(f"  --- {c}:")
    for l in lines:
        print("        " + l)
    if c.lower() in ("glids", "getlicenseids") and expected:
        ids = [l.strip().upper() for l in lines]
        if expected in ids:
            print(f"  OK    dongle/license ID {expected} present")
        else:
            print(f"  FAIL  expected ID {expected} not in license IDs"); rc = 1
s.close()  # just disconnect; do not send quit
sys.exit(rc)
PY
exit "$RC"
