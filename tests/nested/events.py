#!/usr/bin/env python3
"""events of the test compositor with timestamps: tests/nested/run.sh sh python3 events.py SECONDS [prefix]"""
import os, socket, sys, time
s = socket.socket(socket.AF_UNIX); r = os.environ
s.connect(f"{r['XDG_RUNTIME_DIR']}/hypr/{r['HYPRLAND_INSTANCE_SIGNATURE']}/.socket2.sock")
end = time.time() + float(sys.argv[1]); pre = sys.argv[2] if len(sys.argv) > 2 else ""; t0 = time.time(); buf = b""
while (left := end - time.time()) > 0:
    s.settimeout(left)
    try: buf += s.recv(65536)
    except TimeoutError: break
    *lines, buf = buf.split(b"\n")
    for l in lines:
        l = l.decode()
        if l.startswith(pre): print(f"{time.time()-t0:7.3f} {l}", flush=True)
