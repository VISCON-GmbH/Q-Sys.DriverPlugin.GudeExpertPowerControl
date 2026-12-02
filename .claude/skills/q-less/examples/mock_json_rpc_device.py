"""Minimal Barco Pulse JSON-RPC mock for testing the Q-SYS plugin. Listens on 127.0.0.1:9090."""
import json, socket, threading, time, random, sys

PORT = int(sys.argv[1]) if len(sys.argv) > 1 else 9090
lock = threading.Lock()

ALWAYS = {
    "system.state": "standby",
    "system.targetstate": "standby",
    "system.modelname": "UDM 4K30",
    "system.serialnumber": "3004123456",
    "system.firmwareversion": "1.12.3",
    "system.name": "Mock UDM",
    "environment.alarmstate": "Ok",
    "network.device.lan.hwaddress": "00:04:A5:12:34:56",
}
ACTIVE = {
    "illumination.state": "Off",
    "illumination.sources.laser.power": 80.0,
    "illumination.sources.laser.actualpower": 0.0,
    "illumination.sources.laser.minpower": 15.0,
    "illumination.sources.laser.maxpower": 100.0,
    "illumination.sources.laser.status": "Off",
    "illumination.clo.enable": False,
    "optics.shutter.position": "Open",
    "optics.shutter.target": "Open",
    "image.window.main.source": "L1 HDMI",
    "image.testpattern.selected": "internal-1",
    "image.testpattern.show": False,
    "image.brightness": 0.0,
    "image.contrast": 1.0,
    "image.saturation": 1.0,
    "image.gamma": 2.2,
    "image.sharpness": 2,
    "image.intensity": 1.0,
    "image.dynamiccontrast.level": "OFF",
    "image.gammatype": "Auto",
    "image.orientation": "DESKTOP_FRONT",
    "optics.zoom.position": 100,
    "optics.focus.position": 200,
    "optics.lensshift.horizontal.position": 0,
    "optics.lensshift.vertical.position": 0,
    "profile.profiles": ["Movie", "Presentation"],
    "profile.presetassignments": [{"key": 1, "value": "Movie"}, {"key": 3, "value": "Presentation"}],
    "image.connector.l1hdmi.detectedsignal": {"active": True, "name": "3840x2160 @ 60.00Hz"},
    "image.connector.l1displayport.detectedsignal": {"active": False, "name": ""},
    "image.connector.l1sdia.detectedsignal": {"active": True, "name": "1920x1080 @ 50Hz"},
    "image.connector.l1sdib.detectedsignal": {"active": True, "name": "1920x1080 @ 50Hz"},
    "image.connector.l1sdic.detectedsignal": {"active": False, "name": ""},
    "image.connector.l1sdid.detectedsignal": {"active": False, "name": ""},
}
W = "image.processing.warp."
ACTIVE.update({
    W + "enable": False, W + "warpstatus": "Inactive", W + "warpstatusdescription": "No warp active",
    W + "file.enable": False, W + "file.selected": "warp.xml",
    W + "position.enable": False, W + "position.horizontal": 0, W + "position.vertical": 0,
    W + "zoom.enable": False, W + "zoom.factor": 1.0, W + "zoom.size": {"x": 4096, "y": 2160},
    W + "fourcorners.enable": False, W + "fourcorners.screenwidth": 16.0, W + "fourcorners.screenheight": 9.0,
    W + "fourcorners.topleft": {"x": 0, "y": 0}, W + "fourcorners.topright": {"x": 4095, "y": 0},
    W + "fourcorners.bottomleft": {"x": 0, "y": 2159}, W + "fourcorners.bottomright": {"x": 4095, "y": 2159},
    W + "bow.enable": False, W + "bow.symmetric": True,
})
for c in ("topleft", "topright", "bottomleft", "bottomright"):
    for v in ("u", "v"):
        ACTIVE[W + "bow." + c + v] = {"angle": 0.0, "length": 0.25}
WARP_FILES = ["warp.xml", "dome.xml"]
SOURCES = {"L1 HDMI": ["L1 HDMI"], "L1 DisplayPort": ["L1 DisplayPort"], "L1 Quad SDI": ["L1 SDI A", "L1 SDI B", "L1 SDI C", "L1 SDI D"]}
props = dict(ALWAYS); props.update(ACTIVE)
active_states = {"ready", "conditioning", "on", "deconditioning"}
clients = []


def available(p):
    return p in ALWAYS or props["system.state"] in active_states


class Client:
    def __init__(self, conn):
        self.conn = conn
        self.subs = set()
        self.sigs = set()
        self.wlock = threading.Lock()

    def send(self, obj):
        data = json.dumps(obj).encode()
        # Split writes randomly to exercise the plugin's stream framing.
        try:
          with self.wlock:
            if random.random() < 0.3 and len(data) > 10:
                cut = random.randint(1, len(data) - 1)
                self.conn.sendall(data[:cut]); time.sleep(0.01); self.conn.sendall(data[cut:])
            else:
                self.conn.sendall(data)
        except OSError:
            pass


def notify(p, v):
    for c in list(clients):
        if p in c.subs:
            c.send({"jsonrpc": "2.0", "method": "property.changed", "params": {"property": [{p: v}]}})


def signal(name, args):
    for c in list(clients):
        if name in c.sigs:
            c.send({"jsonrpc": "2.0", "method": "signal.callback", "params": {"signal": [{name: args}]}})


def setp(p, v):
    with lock:
        changed = props.get(p) != v
        props[p] = v
    if changed:
        notify(p, v)


def transition(steps):
    def run():
        for state, delay in steps:
            setp("system.targetstate", steps[-1][0])
            setp("system.state", state)
            if state == "on":
                setp("illumination.state", "On"); setp("illumination.sources.laser.status", "On")
                setp("illumination.sources.laser.actualpower", props["illumination.sources.laser.power"])
            if state in ("deconditioning", "standby"):
                setp("illumination.state", "Off"); setp("illumination.sources.laser.status", "Off")
                setp("illumination.sources.laser.actualpower", 0.0)
            time.sleep(delay)
    threading.Thread(target=run, daemon=True).start()


def err(code, msg):
    return {"code": code, "message": msg}


def handle(c, req):
    m = req.get("method"); p = req.get("params") or {}; rid = req.get("id")
    result = None; error = None
    if m == "property.get":
        names = p["property"]
        if isinstance(names, list):
            result = {n: props[n] for n in names if n in props}
        elif names in props and available(names):
            result = props[names]
        else:
            error = err(-32000, "Property not available: " + str(names))
    elif m == "property.set":
        n = p["property"]
        if n == "optics.shutter.target" and available(n):
            setp(n, p["value"]); setp("optics.shutter.position", p["value"]); result = True
        elif n in props and available(n):
            setp(n, p["value"]); result = True
            if n == "illumination.sources.laser.power" and props["system.state"] == "on":
                setp("illumination.sources.laser.actualpower", p["value"])
        else:
            error = err(-32000, "Property not available: " + str(n))
    elif m == "property.subscribe":
        names = p["property"] if isinstance(p["property"], list) else [p["property"]]
        if all(n in props and available(n) for n in names):
            c.subs.update(names); result = True
        else:
            error = err(-32000, "Property not available")
    elif m == "property.unsubscribe":
        names = p["property"] if isinstance(p["property"], list) else [p["property"]]
        c.subs.difference_update(names); result = True
    elif m == "signal.subscribe":
        names = p["signal"] if isinstance(p["signal"], list) else [p["signal"]]
        c.sigs.update(names); result = True
    elif m == "authenticate":
        result = p.get("code") == 98765
    elif m == "system.poweron":
        if props["system.state"] in ("standby", "ready"):
            transition([("conditioning", 3), ("on", 0)])
    elif m == "system.poweroff":
        if props["system.state"] in ("on", "ready"):
            transition([("deconditioning", 3), ("standby", 0)])
    elif m == "system.gotoeco":
        pass
    elif m == "image.source.list" and available(m):
        result = list(SOURCES)
    elif m.startswith("image.source.") and m.endswith(".listconnectors"):
        obj = m.split(".")[2]
        for name, conns in SOURCES.items():
            if "".join(ch for ch in name if ch.isalnum()).lower() == obj:
                result = [{"name": cn, "gridposition": {"row": 0, "column": i, "plane": 0}} for i, cn in enumerate(conns)]
        if result is None:
            error = err(-32601, "Method not found")
    elif m == W + "file.list":
        result = list(WARP_FILES)
    elif m == W + "file.delete":
        if p.get("filename") in WARP_FILES:
            WARP_FILES.remove(p["filename"]); signal(W + "file.listchanged", {})
        else:
            error = err(-32000, "No such file")
    elif m == "image.processing.warpgrid.getgridsize":
        result = {"x": 3, "y": 2}
    elif m == "image.processing.warpgrid.getgrid":
        result = [{"x": i / 2.0, "y": j * 1.0} for j in range(2) for i in range(3)]
    elif m == "image.processing.warpgrid.getscaledgrid":
        r = p["resolution"]; result = [{"x": i / 2.0 * r["x"], "y": j * r["y"]} for j in range(2) for i in range(3)]
    elif m == W + "fourcorners.getscaledcorners":
        r = p["resolution"]; result = {"TopLeft": {"x": 0, "y": 0}, "TopRight": {"x": r["x"], "y": 0},
                                       "BottomLeft": {"x": 0, "y": r["y"]}, "BottomRight": {"x": r["x"], "y": r["y"]}}
    elif m == W + "warpscaledpoints":
        result = [{"X": pt["X"] + 1, "Y": pt["Y"] + 1} for pt in p["points"]]
    elif m == "image.testpattern.list":
        result = [{"name": "Crosshatch", "id": "internal-1", "internal": True}, {"name": "White", "id": "internal-2", "internal": True},
                  {"name": "Color Bars", "id": "internal-3", "internal": True}]
    elif m == "image.listgammatypes":
        result = ["Auto", "POWER", "PQ", "HLG"]
    elif m == "notification.list":
        result = [{"severity": "WARNING", "message": "Filter needs cleaning", "code": "W123"}]
    elif m in ("profile.activatepreset", "profile.activateprofile"):
        result = True; signal("profile.profileactivated", {"name": "x"})
    elif m.startswith("optics.") and available(m):
        parts = m.split(".")
        axis = ".".join(parts[:-1]); action = parts[-1]
        pos = axis + ".position"
        if action in ("stepforward", "stepreverse") and pos in props:
            setp(pos, props[pos] + (p.get("steps", 1) if action == "stepforward" else -p.get("steps", 1)))
        elif action in ("runforward", "runreverse") and pos in props:
            setp(pos, props[pos] + (50 if action == "runforward" else -50))
    else:
        error = err(-32601, "Method not found: " + str(m))
    if rid is not None:
        resp = {"jsonrpc": "2.0", "id": rid}
        if error: resp["error"] = error
        else: resp["result"] = result
        print("<-", json.dumps(req), "->", json.dumps(resp)[:160], flush=True)
        c.send(resp)


def serve(conn):
    c = Client(conn); clients.append(c)
    dec = json.JSONDecoder(); buf = ""
    try:
        while True:
            data = conn.recv(65536)
            if not data: break
            buf += data.decode()
            while True:
                buf = buf.lstrip()
                if not buf: break
                try:
                    obj, end = dec.raw_decode(buf)
                except ValueError:
                    break
                buf = buf[end:]
                handle(c, obj)
    finally:
        clients.remove(c); conn.close(); print("client closed", flush=True)


s = socket.socket(); s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
s.bind(("127.0.0.1", PORT)); s.listen(5)
print("mock pulse listening on", PORT, flush=True)
while True:
    conn, addr = s.accept(); print("client", addr, flush=True)
    threading.Thread(target=serve, args=(conn,), daemon=True).start()
