"""Prüfserver für den Simulator: die drei Wege des Schiffshandys mit erfundenen Daten, dazu /steuer?netz=an|aus und /steuer?geloest=ja|nein.
   python3 pruefserver.py [Simulator-UDID]   → http://localhost:8765 · Code ABCD-2345"""
import json, subprocess, sys, threading, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

UDID = sys.argv[1] if len(sys.argv) > 1 else None
SCHIFF = {"id": 1, "name": "MS-BEISPIEL", "reg": "KN 0000"}
KORB = {"name": "M. Muster", "grund": "zur Aufnahmezeit laut Schiffstatus an Bord angemeldet"}
lage = {"netz": True, "geloest": False, "refs": {}}

schloss = threading.Lock()

def leiste():
    """Statuszeile des Simulators passend zur Lage, Uhr in 24 Stunden."""
    if not UDID: return
    with schloss: leiste_setzen()

def leiste_setzen():
    netz = ["--dataNetwork", "wifi", "--wifiMode", "active", "--wifiBars", "3", "--cellularMode", "active", "--cellularBars", "4"] if lage["netz"] \
        else ["--dataNetwork", "hide", "--wifiMode", "failed", "--wifiBars", "0", "--cellularMode", "failed", "--cellularBars", "0"]
    subprocess.run(["xcrun", "simctl", "status_bar", UDID, "override", "--time", time.strftime("%H:%M"), "--batteryState", "charged", "--batteryLevel", "100", *netz])

class H(BaseHTTPRequestHandler):
    def log_message(self, f, *a): print("prüfserver", self.command, self.path, f % a, flush=True)
    def antwort(self, status, d):
        b = json.dumps(d).encode()
        self.send_response(status); self.send_header("Content-Type", "application/json"); self.send_header("Content-Length", str(len(b)))
        self.end_headers(); self.wfile.write(b)
    def do_GET(self):
        u = urlparse(self.path); q = parse_qs(u.query)
        if u.path == "/steuer":
            if "netz" in q: lage["netz"] = q["netz"][0] == "an"; threading.Thread(target=leiste).start()
            if "geloest" in q: lage["geloest"] = q["geloest"][0] == "ja"
            return self.antwort(200, {"ok": True, "fotos": len(lage["refs"])})
        self.weg(u.path, None)
    def do_POST(self):
        self.weg(urlparse(self.path).path, self.rfile.read(int(self.headers.get("Content-Length", 0))))
    def weg(self, pfad, koerper):
        if not lage["netz"]:                       # wie ohne Netz: Verbindung bricht ohne Antwort ab
            self.close_connection = True; return
        d = json.loads(koerper) if koerper else {}
        if pfad.endswith("/koppeln"):
            if d.get("code") != "ABCD-2345": return self.antwort(403, {"error": "Code ungültig oder abgelaufen"})
            lage["geloest"] = False
            return self.antwort(200, {"token": "pruef", "schiff": SCHIFF})
        if lage["geloest"] or self.headers.get("X-Bordhandy") != "pruef": return self.antwort(401, {"error": "Nicht gekoppelt"})
        if pfad.endswith("/stand"): return self.antwort(200, {"schiff": SCHIFF, "korb": KORB})
        if pfad.endswith("/foto"):
            if d["ref"] in lage["refs"]: return self.antwort(200, {"id": lage["refs"][d["ref"]], "korb": KORB["name"], "schon_da": True})
            lage["refs"][d["ref"]] = len(lage["refs"]) + 1
            return self.antwort(201, {"id": len(lage["refs"]), "korb": KORB["name"], "grund": KORB["grund"]})
        self.antwort(404, {"error": "unbekannt"})

def uhr():
    while UDID: leiste(); time.sleep(10)

threading.Thread(target=uhr, daemon=True).start()
ThreadingHTTPServer(("127.0.0.1", 8765), H).serve_forever()
