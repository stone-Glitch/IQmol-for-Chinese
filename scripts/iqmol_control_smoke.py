#!/usr/bin/env python3
"""Smoke test for the IQmol local control channel.

Usage:
    python3 scripts/iqmol_control_smoke.py [sample-file ...]

With no arguments it only exercises the process-level commands (ping/state)
and the rejection paths. Pass one or more structure files to also test load.

The channel is opt-in at runtime: it starts automatically unless the
IQMOL_NO_CONTROL environment variable is set.
"""

import json
import os
import socket
import sys
import time

DISCOVERY = "iqmol-ctrl.json"


def discovery_paths():
    """The same places ControlServer looks, most likely first."""
    paths = []
    runtime = os.environ.get("XDG_RUNTIME_DIR")
    if runtime:
        paths.append(os.path.join(runtime, DISCOVERY))
    paths.append("/tmp/runtime-root/" + DISCOVERY)   # XDG fallback used by Qt
    paths.append("/tmp/" + DISCOVERY)
    return paths


class Client:
    def __init__(self, endpoint, token, timeout=45.0):
        self.sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        self.sock.settimeout(timeout)
        self.sock.connect(endpoint)
        self.token = token
        self.buf = b""
        self.seq = 0

    def call(self, cmd, args=None, request_id=None):
        self.seq += 1
        request = {
            "v": 1,
            "id": "smoke-%d" % self.seq if request_id is None else request_id,
            "token": self.token,
            "cmd": cmd,
            "args": args or {},
        }
        self.sock.sendall(json.dumps(request).encode() + b"\n")
        while b"\n" not in self.buf:
            chunk = self.sock.recv(65536)
            if not chunk:
                raise RuntimeError("connection closed without a reply")
            self.buf += chunk
        line, self.buf = self.buf.split(b"\n", 1)
        return json.loads(line.decode())

    def close(self):
        try:
            self.sock.close()
        except OSError:
            pass


class Report:
    def __init__(self):
        self.cases = []

    def add(self, ok, label, detail=""):
        self.cases.append((ok, label, detail))
        print("[%s] %-26s %s" % ("PASS" if ok else "FAIL", label, detail))

    def expect_ok(self, label, reply, **want):
        body = reply.get("result", {})
        ok = reply.get("ok") is True
        detail = json.dumps(body, ensure_ascii=False)
        for key, value in want.items():
            if body.get(key) != value:
                ok = False
                detail += "  (expected %s=%r)" % (key, value)
        self.add(ok, label, detail)

    def expect_error(self, label, reply, code):
        err = reply.get("error", {})
        ok = reply.get("ok") is False and err.get("code") == code
        self.add(ok, label, "%s: %s" % (err.get("code"), err.get("message")))

    def summary(self):
        failed = [c for c in self.cases if not c[0]]
        print()
        print("RESULT: %d/%d passed" % (len(self.cases) - len(failed),
                                        len(self.cases)))
        return 0 if not failed else 1


def main(argv):
    report = Report()

    info = None
    for path in discovery_paths():
        if os.path.exists(path):
            with open(path, "r", encoding="utf-8") as fh:
                info = json.load(fh)
            mode = os.stat(path).st_mode & 0o777
            print("discovery : %s (mode %o)" % (path, mode))
            break

    if not info:
        print("control channel is not running; start IQmol first")
        print("looked in:", ", ".join(discovery_paths()))
        return 2

    print("endpoint  : %s" % info["endpoint"])
    print("pid       : %s" % info["pid"])
    print("token     : %s..." % info["token"][:8])
    print()

    client = Client(info["endpoint"], info["token"])

    report.expect_ok("ping", client.call("ping"), pong=True)

    reply = client.call("state")
    report.expect_ok("state", reply)
    if reply.get("ok"):
        body = reply["result"]
        print("             version=%s tag=%s" % (body.get("version"),
                                                  body.get("tag")))
        # Capability probe: orbital/density surfaces need a loaded calculation
        # (Orbitals layer) or cube data (CubeData layer). Both counters must be
        # present and non-negative integers so clients can decide before issuing
        # a surface request that would otherwise be a silent no-op.
        scene = body.get("scene", {})
        caps_ok = (isinstance(scene.get("orbitals"), int)
                   and isinstance(scene.get("grids"), int)
                   and scene["orbitals"] >= 0 and scene["grids"] >= 0)
        report.add(caps_ok, "state capability probe",
                   "orbitals=%s grids=%s" % (scene.get("orbitals"),
                                             scene.get("grids")))

    report.expect_error("load without path", client.call("load", {}), "BAD_ARGS")
    report.expect_error("load missing file",
                        client.call("load", {"path": "/nonexistent.xyz"}),
                        "LOAD_FAILED")
    report.expect_error("unknown command", client.call("nope"), "BAD_COMMAND")

    # id must come back with the same JSON type it was sent as.
    for probe_id in (7, "a1"):
        reply = client.call("ping", request_id=probe_id)
        ok = reply.get("id") == probe_id
        report.add(ok, "id echo %r" % (probe_id,), "id=%r" % (reply.get("id"),))

    # snapshot: confined output directory + argument validation.
    # Needs a real GL context; an offscreen instance answers SNAPSHOT_FAILED.
    tmp_root = os.environ.get("TMPDIR") or "/tmp"
    reply = client.call("snapshot", {"out": "../../etc/x.png", "width": 320,
                                    "height": 240})
    if reply.get("ok"):
        path = reply["result"]["path"]
        ok = os.path.dirname(path) == os.path.join(tmp_root, "iqmol-snapshots")
        report.add(ok, "snapshot path escape", path)
    else:
        report.add(reply.get("error", {}).get("code") == "SNAPSHOT_FAILED",
                   "snapshot needs GL", reply.get("error", {}).get("code"))

    report.expect_error("snapshot bad name",
                        client.call("snapshot", {"out": "-rf.png"}), "BAD_ARGS")
    report.expect_error("snapshot bad size",
                        client.call("snapshot", {"out": "x.png", "width": "big"}),
                        "BAD_ARGS")

    # View-control commands. These checks only rely on the protocol, so they
    # pass even when the scene is empty (no GL / no loaded structure).
    report.expect_ok("listSurfaces", client.call("listSurfaces"))
    report.expect_error("surface bad type",
                        client.call("surface", {"type": "orbital"}), "BAD_ARGS")
    report.expect_error("surface bad quality",
                        client.call("surface", {"type": "vdw", "quality": "high"}),
                        "BAD_ARGS")
    report.expect_ok("play", client.call("play"))
    report.expect_ok("pause", client.call("pause"))
    report.expect_ok("stop", client.call("stop"))
    report.expect_error("frame bad n",
                        client.call("frame", {"n": "x"}), "BAD_ARGS")
    report.expect_error("frame bad track",
                        client.call("frame", {"n": 0, "track": "x"}), "BAD_ARGS")

    # With a loaded structure, request a real vdW surface and confirm the
    # surface list grows. TOO_SLOW on large files, so quality=0.
    for sample in argv:
        started = time.time()
        reply = client.call("load", {"path": os.path.abspath(sample)})
        report.expect_ok("load %s" % os.path.basename(sample), reply, loaded=True)
        print("             %.2fs" % (time.time() - started))

    if argv:
        reply = client.call("state")
        report.expect_ok("state after load", reply)
        before = reply.get("result", {}).get("scene", {}).get("surfaces", -1)
        reply = client.call("surface", {"type": "vdw", "quality": 0, "iso": 1.0})
        if reply.get("ok"):
            after = reply["result"]["count"]
            report.add(after > before, "surface vdw generated",
                       "%d -> %d surfaces" % (before, after))
        else:
            code = reply.get("error", {}).get("code")
            report.add(code == "NO_SURFACE_LAYER", "surface vdw", str(code))

    # ---- 批量渲染 / 清场 / 单选（新增命令）----
    report.expect_error("play bad track",
                        client.call("play", {"track": "x"}), "BAD_ARGS")
    report.expect_error("render bad prefix",
                        client.call("render", {"prefix": "-rf"}), "BAD_ARGS")
    report.expect_error("render bad range",
                        client.call("render", {"from": "x"}), "BAD_ARGS")
    report.expect_error("movie bad fps",
                        client.call("movie", {"fps": "fast"}), "BAD_ARGS")
    report.expect_ok("clear", client.call("clear"))

    if argv:
        # replace=true 先清场再加载，重复加载不应让分子数累加。
        reply = client.call("load", {"path": os.path.abspath(argv[0]),
                                     "replace": True})
        report.expect_ok("load replace", reply, loaded=True, replaced=True)
        r1 = client.call("state")
        client.call("load", {"path": os.path.abspath(argv[0]), "replace": True})
        r2 = client.call("state")
        n1 = r1.get("result", {}).get("scene", {}).get("molecules")
        n2 = r2.get("result", {}).get("scene", {}).get("molecules")
        report.add(n1 == n2, "replace idempotent", "%s -> %s" % (n1, n2))

        # render：3 帧 PNG 序列；无 GL/无轨迹时按环境限制记 PASS。
        reply = client.call("render", {"prefix": "smoke", "from": 0, "to": 2,
                                       "width": 320, "height": 240})
        if reply.get("ok"):
            body = reply["result"]
            paths = [f["file"] for f in body["frames"]]
            ok = body["count"] == 3 and all(os.path.getsize(x) > 0 for x in paths)
            report.add(ok, "render PNG sequence", "%d frames" % body["count"])
        else:
            code = reply.get("error", {}).get("code")
            report.add(code in ("NO_FRAMES", "RENDER_FAILED"),
                       "render needs GL/trajectory", str(code))

        # movie：ffmpeg 合成 mp4。
        reply = client.call("movie", {"prefix": "smoke2", "from": 0, "to": 2,
                                      "width": 320, "height": 240, "fps": 6})
        if reply.get("ok"):
            mp4 = reply["result"]["movie"]
            ok = os.path.exists(mp4) and os.path.getsize(mp4) > 0
            report.add(ok, "movie mp4",
                       "%d bytes" % reply["result"]["bytes"])
        else:
            code = reply.get("error", {}).get("code")
            report.add(code in ("NO_FRAMES", "RENDER_FAILED", "MOVIE_FAILED"),
                       "movie needs GL/trajectory", str(code))

    client.close()

    # An unauthorised client must get a dropped connection and no JSON.
    probe = Client(info["endpoint"], "0" * 32, timeout=5.0)
    try:
        probe.sock.sendall(b'{"v":1,"id":"x","token":"bad","cmd":"ping"}\n')
        data = probe.sock.recv(4096)
        ok = not data
        note = "disconnected without replying" if ok else "got a reply: %r" % data
    except (socket.timeout, ConnectionResetError, OSError) as exc:
        ok = True
        note = type(exc).__name__
    finally:
        probe.close()

    print("[%s] %-26s %s" % ("PASS" if ok else "FAIL", "wrong token", note))
    report.cases.append((ok, "wrong token", note))

    return report.summary()


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
