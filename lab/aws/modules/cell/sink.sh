#!/bin/bash
# The sink: "the internet" for this cell (blueprint §4.1, L-6). Accepts TCP on the
# ports below, records source, port, and the first bytes of every connection, and
# answers nothing useful. Standard library only, because cell hosts have no
# package repository. Logs to /var/log/tml-sink.jsonl.
cat >/usr/local/sbin/tml-sink.py <<'PY'
import json, socket, threading, time

PORTS = [21, 25, 53, 80, 443, 445, 587, 993, 1080, 3128, 4444, 8000, 8080, 8443]
LOG = "/var/log/tml-sink.jsonl"
lock = threading.Lock()

def record(**kw):
    kw["ts"] = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())
    with lock, open(LOG, "a") as f:
        f.write(json.dumps(kw) + "\n")

def serve_tcp(port):
    s = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    try:
        s.bind(("0.0.0.0", port))
    except OSError as e:
        record(event="bind-failed", proto="tcp", port=port, error=str(e))
        return
    s.listen(64)
    while True:
        conn, addr = s.accept()
        conn.settimeout(3)
        try:
            data = conn.recv(512)
        except Exception:
            data = b""
        record(proto="tcp", port=port, src=addr[0], first_bytes=data[:512].decode("latin-1"))
        try:
            if port in (80, 8000, 8080):
                conn.sendall(b"HTTP/1.1 204 No Content\r\nConnection: close\r\n\r\n")
        finally:
            conn.close()

def serve_udp(port):
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    try:
        s.bind(("0.0.0.0", port))
    except OSError as e:
        record(event="bind-failed", proto="udp", port=port, error=str(e))
        return
    while True:
        data, addr = s.recvfrom(2048)
        record(proto="udp", port=port, src=addr[0], first_bytes=data[:512].decode("latin-1"))

for p in PORTS:
    threading.Thread(target=serve_tcp, args=(p,), daemon=True).start()
threading.Thread(target=serve_udp, args=(53,), daemon=True).start()
record(event="sink-started", ports=PORTS)
while True:
    time.sleep(3600)
PY
cat >/etc/systemd/system/tml-sink.service <<'UNIT'
[Unit]
Description=TML sink
After=network-online.target
[Service]
ExecStart=/usr/bin/python3 /usr/local/sbin/tml-sink.py
Restart=always
[Install]
WantedBy=multi-user.target
UNIT
systemctl daemon-reload
systemctl enable --now tml-sink.service
