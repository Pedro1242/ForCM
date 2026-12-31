import base64
import json
import os
import socket
import ssl
import struct


def ws_send_text(sock, text):
    payload = text.encode("utf-8")
    mask_key = os.urandom(4)
    header = bytearray([0x81])
    length = len(payload)
    if length < 126:
        header.append(0x80 | length)
    elif length < 65536:
        header.append(0x80 | 126)
        header.extend(struct.pack("!H", length))
    else:
        header.append(0x80 | 127)
        header.extend(struct.pack("!Q", length))
    header.extend(mask_key)
    masked = bytes(b ^ mask_key[i % 4] for i, b in enumerate(payload))
    sock.sendall(bytes(header) + masked)


def ws_recv_text(sock):
    b1, b2 = sock.recv(2)
    length = b2 & 0x7F
    if length == 126:
        length = struct.unpack("!H", sock.recv(2))[0]
    elif length == 127:
        length = struct.unpack("!Q", sock.recv(8))[0]
    data = b""
    while len(data) < length:
        chunk = sock.recv(length - len(data))
        if not chunk:
            break
        data += chunk
    return data.decode("utf-8", errors="replace")


def test_key(label, api_key):
    host = "qfkdzsqyvucmnbslsthe.supabase.co"
    path = f"/realtime/v1/websocket?apikey={api_key}&vsn=1.0.0"
    ws_key = base64.b64encode(os.urandom(16)).decode("ascii")
    req = (
        f"GET {path} HTTP/1.1\r\n"
        f"Host: {host}\r\n"
        f"Upgrade: websocket\r\n"
        f"Connection: Upgrade\r\n"
        f"Sec-WebSocket-Key: {ws_key}\r\n"
        f"Sec-WebSocket-Version: 13\r\n"
        f"\r\n"
    )
    ctx = ssl.create_default_context()
    with socket.create_connection((host, 443), timeout=8) as raw:
        with ctx.wrap_socket(raw, server_hostname=host) as s:
            s.sendall(req.encode("utf-8"))
            resp = b""
            while b"\r\n\r\n" not in resp:
                resp += s.recv(1024)
            status_line = resp.split(b"\r\n", 1)[0].decode("utf-8", errors="replace")
            info = [f"[{label}] HTTP={status_line}"]
            if "101" not in status_line:
                return False, " | ".join(info)
            join_msg = json.dumps({
                "topic": "realtime:pvzp_room_VG-TEST",
                "event": "phx_join",
                "payload": {"config": {"broadcast": {"self": False, "ack": False}}},
                "ref": "1",
            })
            ws_send_text(s, join_msg)
            reply = ws_recv_text(s)
            info.append(f"PHX_REPLY={reply[:260]}")
            return ('"status":"ok"' in reply), " | ".join(info)


if __name__ == "__main__" or True:
    cfg_path = r"c:\ForCM\config\supabase_config.cfg"
    pub = ""
    with open(cfg_path, "r", encoding="utf-8") as f:
        for line in f:
            if line.strip().startswith("publishable_key="):
                pub = line.split("=", 1)[1].strip().strip('"')
    out_lines = []
    try:
        ok_pub, detail = test_key("PUBLISHABLE", pub)
        out_lines.append(f"RESULT_PUBLISHABLE={ok_pub} :: {detail}")
    except Exception as e:
        out_lines.append(f"ERR_PUBLISHABLE={e}")
    res = "\n".join(out_lines)
    if "set_result" in globals():
        set_result(res)
    else:
        print(res)
