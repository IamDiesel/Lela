"""Universal WLAN Loader & Remote-Test CLI for Lola-Kart 3D (Tab5 :80, RG353V Android/Linux :8080)."""

import argparse
import http.client
import io
import json
import os
from pathlib import Path
import socket
import time
import urllib.parse
import uuid

REPO_ROOT = Path(__file__).resolve().parents[1]
DEFAULT_GAME_DIR = REPO_ROOT / "sd_games_examples" / "lola_kart"


def discover_hosts(timeout_s: float = 2.2) -> list[dict]:
    sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    sock.setsockopt(socket.SOL_SOCKET, socket.SO_BROADCAST, 1)
    sock.settimeout(0.25)
    try:
        sock.bind(("", 0))
        sock.sendto(b"LELA_DISCOVER", ("255.255.255.255", 42111))
    except OSError:
        pass
    found: dict[str, dict] = {}
    t_end = time.time() + timeout_s
    while time.time() < t_end:
        try:
            data, addr = sock.recvfrom(512)
        except socket.timeout:
            continue
        except OSError:
            break
        txt = data.decode("utf-8", errors="ignore").strip()
        parts = txt.split("|")
        if len(parts) >= 4 and parts[0] == "LELA_HOST":
            ip = parts[2] or addr[0]
            port = int(parts[3]) if parts[3].isdigit() else 8080
            found[f"{ip}:{port}"] = {
                "device": parts[1],
                "ip": ip,
                "port": port,
                "game": parts[4] if len(parts) > 4 else "lola_kart",
            }
    sock.close()
    return sorted(found.values(), key=lambda x: x["ip"])


def detect_port(ip: str, explicit_port: int | None) -> int:
    if explicit_port:
        return explicit_port
    for p in (8080, 80):
        try:
            with socket.create_connection((ip, p), timeout=1.2):
                return p
        except OSError:
            continue
    return 8080


def upload_file(ip: str, port: int, game_id: str, rel: str, payload: bytes):
    boundary = "----LelaLoader" + uuid.uuid4().hex
    ctype = "text/plain" if rel.endswith(".lua") else ("application/json" if rel.endswith(".json") else "application/octet-stream")
    head = (
        f"--{boundary}\r\n"
        f'Content-Disposition: form-data; name="file"; filename="{os.path.basename(rel)}"\r\n'
        f"Content-Type: {ctype}\r\n\r\n"
    ).encode("utf-8")
    tail = f"\r\n--{boundary}--\r\n".encode("utf-8")
    body = head + payload + tail

    q = urllib.parse.urlencode({"id": game_id, "path": rel})
    conn = http.client.HTTPConnection(ip, port, timeout=15)
    conn.request(
        "POST",
        f"/api/games/upload?{q}",
        body=body,
        headers={
            "Content-Type": f"multipart/form-data; boundary={boundary}",
            "Content-Length": str(len(body)),
        },
    )
    resp = conn.getresponse()
    txt = resp.read().decode("utf-8", errors="replace")
    conn.close()
    if resp.status != 200:
        raise RuntimeError(f"Upload failed for {rel}: HTTP {resp.status} {txt}")
    return txt


def get_status(ip: str, port: int):
    conn = http.client.HTTPConnection(ip, port, timeout=5)
    conn.request("GET", "/api/status")
    resp = conn.getresponse()
    txt = resp.read().decode("utf-8", errors="replace")
    conn.close()
    return resp.status, txt


def post_simple(ip: str, port: int, path: str):
    conn = http.client.HTTPConnection(ip, port, timeout=5)
    conn.request("POST", path, body=b"", headers={"Content-Length": "0"})
    resp = conn.getresponse()
    txt = resp.read().decode("utf-8", errors="replace")
    conn.close()
    return resp.status, txt


def fetch_shot(ip: str, port: int, out_path: Path):
    conn = http.client.HTTPConnection(ip, port, timeout=8)
    conn.request("GET", "/api/screenshot")
    resp = conn.getresponse()
    data = resp.read()
    conn.close()
    if resp.status != 200:
        raise RuntimeError(f"Screenshot failed: HTTP {resp.status}")
    out_path.parent.mkdir(parents=True, exist_ok=True)
    if out_path.suffix.lower() == ".png":
        from PIL import Image
        im = Image.open(io.BytesIO(data))
        im.save(out_path, "PNG")
    else:
        out_path.write_bytes(data)
    print(f"Saved screenshot to {out_path} ({len(data)} bytes raw)")


def main():
    ap = argparse.ArgumentParser(description="Lola-Kart 3D WLAN Loader & Remote-Test CLI")
    ap.add_argument("--discover", action="store_true", help="Discover RG353V/Linux hosts on LAN")
    ap.add_argument("--ip", help="Target IP address")
    ap.add_argument("--port", type=int, help="Target HTTP port (default auto: 8080 or 80)")
    ap.add_argument("--game", default="lola_kart", help="Game ID (default: lola_kart)")
    ap.add_argument("--upload-lua", action="store_true", help="Upload main.lua + game.json")
    ap.add_argument("--upload-all", action="store_true", help="Upload all files in sd_games_examples/<game>")
    ap.add_argument("--reload", action="store_true", help="Trigger hot-reload on target (:8080)")
    ap.add_argument("--status", action="store_true", help="Query /api/status")
    ap.add_argument("--shot", help="Save live screenshot to path (.png or .bmp)")
    ap.add_argument("--tap", nargs=2, type=int, metavar=("X", "Y"), help="Inject logical touch tap (640x332)")
    ap.add_argument("--btn", help="Inject button (left/right/up/down/jump/action/confirm/back)")
    ap.add_argument("--ms", type=int, default=160, help="Remote input duration ms")
    args = ap.parse_args()

    if args.discover:
        hosts = discover_hosts()
        print(json.dumps(hosts, indent=2))
        if not args.ip and not hosts:
            return
        if not args.ip and hosts:
            args.ip = hosts[0]["ip"]
            args.port = args.port or hosts[0]["port"]

    if not args.ip:
        ap.error("Specify --ip or --discover")

    port = detect_port(args.ip, args.port)
    gdir = REPO_ROOT / "sd_games_examples" / args.game

    if args.upload_lua or args.upload_all:
        if args.upload_all:
            files = [p for p in sorted(gdir.rglob("*")) if p.is_file()]
        else:
            files = [p for p in (gdir / "main.lua", gdir / "game.json") if p.is_file()]
        for i, fp in enumerate(files, 1):
            rel = fp.relative_to(gdir).as_posix()
            upload_file(args.ip, port, args.game, rel, fp.read_bytes())
            print(f"[{i}/{len(files)}] {rel} -> OK")

    if args.reload:
        st, txt = post_simple(args.ip, port, "/api/reload")
        print(f"reload -> HTTP {st} {txt}")

    if args.tap:
        q = urllib.parse.urlencode({"x": args.tap[0], "y": args.tap[1], "ms": args.ms})
        st, txt = post_simple(args.ip, port, f"/api/input?{q}")
        print(f"tap {args.tap} -> HTTP {st} {txt}")

    if args.btn:
        q = urllib.parse.urlencode({"btn": args.btn, "ms": args.ms})
        st, txt = post_simple(args.ip, port, f"/api/input?{q}")
        print(f"btn {args.btn} -> HTTP {st} {txt}")

    if args.status:
        st, txt = get_status(args.ip, port)
        print(f"status -> HTTP {st} {txt}")

    if args.shot:
        fetch_shot(args.ip, port, Path(args.shot))


if __name__ == "__main__":
    main()
