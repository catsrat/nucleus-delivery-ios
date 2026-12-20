"""A small stand-in for the Nucleus Delivery server, only for testing the iPhone apps: one restaurant, one driver, made-up people, nothing is stored.
python3 ios/stand-in/server.py 5130"""
import http.cookies, json, os, random, re, sys, threading, time, urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

WAY = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "way.json"), encoding="utf-8")); LOCK = threading.RLock(); REAL = "https://nucleus-delivery.fly.dev"; kept = {}; MAP = "--map" in sys.argv      # drawing the map stops the virtual phones at GitHub, Safari too (2026-12-20), so only on request. the map itself (public files and tiles) comes from the real server
PEOPLE = [{"id": 1, "name": "Nucleus Office", "role": "office", "shop": None}, {"id": 2, "name": "Kitchen", "role": "restaurant", "shop": "Saigon Bowl"}, {"id": 3, "name": "Lena Kraus", "role": "driver", "shop": None}]
HOME = {"office": "/office", "restaurant": "/restaurant", "driver": "/driver"}; lena = {"start": None, "lat": None, "lon": None, "at": None}; orders = []

PAGE = """<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>Stand-in</title>
<style>body{font:18px/26px system-ui;margin:16px}button{display:block;width:100%;min-height:52px;margin:8px 0;font:inherit}input{font:inherit;min-height:48px;width:100%}#map{position:relative;height:46vh;margin:0 -16px;display:none}#map.on{display:block}.pin{width:22px;height:22px;border-radius:50%;background:#1d4ed8;border:3px solid #fff}</style><link rel="stylesheet" href="/static/vendor/maplibre-gl.css"><body><div id="map"></div><main id="m"></main><script>const MAP=__MAP__;
const m=document.querySelector("#m"),$=(s)=>document.querySelector(s);let was="";
const api=async(u,b)=>{const r=await fetch(u,b?{method:"POST",headers:{"X-ND":"1","Content-Type":"application/json"},body:JSON.stringify(b)}:{});return{...(await r.json()),code:r.status}};
const show=(h,f)=>{if(h!==was){was=h;m.innerHTML=h;f&&f()}};const on=(s,f)=>{const e=$(s);if(e)e.onclick=f};
let city=null,here=null;window.ndGps=(x,a,o)=>{if(x==="ok"){here={lat:a,lon:o};if(city)city.pins([{id:"me",...here,html:""}])}};
const draw=async(t,st)=>{const go=MAP&&t&&t.way&&(st==="to_restaurant"||st==="to_guest");$("#map").classList.toggle("on",!!go);if(!go)return;if(!city){const{CityMap}=await import("/static/js/map.js");if(!city)city=new CityMap($("#map"))}city.way(t.way.path);city.fit(t.way.path,st);if(here)city.pins([{id:"me",...here,html:""}]);window.mapSeen=()=>city.map.queryRenderedFeatures({layers:["way"]}).length;if(city.map.getLayer("way")&&mapSeen()&&city.map.areTilesLoaded()&&!$("#drawn"))m.insertAdjacentHTML("beforeend",'<p id="drawn">Map drawn</p>')};
const p=location.pathname;
if(p==="/login"){api("/api/dev/people").then((j)=>show("<h1>Sign in</h1>"+j.people.map((x)=>`<button data-i="${x.id}">${x.shop||x.name}</button>`).join(""),()=>document.querySelectorAll("button").forEach((b)=>b.onclick=async()=>{const j=await api("/api/dev/enter",{id:+b.dataset.i});location.href=j.next})))}
else if(p==="/driver"){let on1=false;const go=async()=>{const s=await api("/api/d/state");if(s.code===401)return location.href="/login";if(!!s.shift!==on1){on1=!!s.shift;on1?NDApp.start():NDApp.stop()}const t=s.trip,st=t?t.trip:s.shift?"wait":"off",act=(a,b={})=>async()=>{await api("/api/d/"+a,b);go()};
 show({off:`<h1>Hello</h1><button id="a">Start shift</button>`,wait:`<h1>Waiting for a delivery</h1>`,offered:`<h1>New delivery</h1><button id="b">Take it</button>`,to_restaurant:`<h1>Ride to the restaurant</h1><button id="c">I have it, the bag is sealed</button>`,to_guest:`<h1>Ride to the guest</h1><button id="d">I am at the door</button>`,at_guest:`<h1>Ask for the code</h1><input id="code" inputmode="numeric" aria-label="Code of the guest"><button id="e">Delivered</button>`}[st],()=>{on("#a",act("start"));on("#b",act("accept"));on("#c",act("pickup"));on("#d",act("door"));on("#e",()=>act("deliver",{code:$("#code").value})())});draw(t,st)};go();setInterval(go,3000)}
else if(p==="/restaurant"){let began=false;window.ndRings=(x)=>{document.title=String(x)};const go=async()=>{const s=await api("/api/r/live");if(s.code===401)return location.href="/login";if(!began){began=true;NDKitchen.start()}const o=s.orders.find((x)=>x.status==="placed");show("<h1>Orders</h1>"+(o?`<p>${o.code}</p><button id="y">Accept</button>`:"<p>New orders ring here</p>"),()=>on("#y",async()=>{await api(`/api/r/orders/${o.id}/accept`,{minutes:10});NDKitchen.look();go()}))};go();setInterval(go,3000)}
else if(p.startsWith("/o/")){const t=p.split("/")[2];let f=false;const go=async()=>{const s=await api("/api/orders/"+t);if(!f&&s.status!=="delivered"){f=true;NDGuest.follow(t)}show("<h1>"+({placed:"Waiting for the restaurant",accepted:"Your food is being cooked",ready:"Your food is ready",picked:"On the way to you",delivered:"Enjoy your meal"}[s.status]||"Order cancelled")+"</h1>")};go();setInterval(go,2000)}
else{show("<h1>Frankfurt cooks. We ride.</h1>");      // the start page shows the map too: does this phone (and this app) draw it?
 if(MAP){$("#map").classList.add("on");const say=(t)=>m.insertAdjacentHTML("beforeend","<p>"+t+"</p>");const c=document.createElement("canvas").getContext("webgl2");say("WebGL "+(c?c.getParameter(c.RENDERER):"none"));addEventListener("error",(e)=>say("Error "+e.message));
 import("/static/js/map.js").then(({CityMap})=>{const w=[[8.681,50.1205],[8.6803,50.1212],[8.678,50.123]],x=new CityMap($("#map"));if(!x.map)return say("Map failed");x.map.on("error",(e)=>say("Error "+(e.error&&e.error.message)));x.way(w);x.fit(w,"a");let n=0;const t=setInterval(()=>{if(x.map.getLayer("way")&&x.map.queryRenderedFeatures({layers:["way"]}).length&&x.map.areTilesLoaded()){say("Map drawn");clearInterval(t)}else if(++n>80){say("Map failed");clearInterval(t)}},500)}).catch((e)=>say("Map failed "+e))}}
</script></body></html>"""


def trip():
    return next((o for o in orders if o["trip"] in ("offered", "to_restaurant", "to_guest", "at_guest")), None)


def offer():
    if lena["start"] and lena["lat"] and not trip():
        o = next((o for o in orders if o["status"] == "ready" and not o["pickup"] and o["trip"] is None), None)
        if o:
            o["trip"] = "offered"


class Stand(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *a): pass

    def out(self, code, j, cookie=None, kind="application/json"):
        raw = j.encode() if isinstance(j, str) else json.dumps(j).encode(); self.send_response(code); self.send_header("Content-Type", kind + "; charset=utf-8"); self.send_header("Content-Length", str(len(raw))); self.send_header("Cache-Control", "no-store")
        if cookie: self.send_header("Set-Cookie", f"nd_session={cookie}; Path=/; HttpOnly; SameSite=Lax; Max-Age=86400")
        self.end_headers(); self.wfile.write(raw)

    def who(self):
        c = http.cookies.SimpleCookie(self.headers.get("Cookie", "")); return next((p["role"] for p in PEOPLE if "nd_session" in c and str(p["id"]) == c["nd_session"].value), None)

    def do_GET(self):
        p, me = self.path.split("?")[0], self.who()
        if p.startswith(("/static/", "/tiles/")):
            if self.path not in kept:
                try:
                    with urllib.request.urlopen(urllib.request.Request(REAL + self.path, headers={"User-Agent": "stand-in"}), timeout=20) as r: kept[self.path] = r.headers.get("Content-Type", ""), r.headers.get("Content-Encoding"), r.read()
                except Exception: return self.out(404, {"error": "gone"})
            kind, how, raw = kept[self.path]; self.send_response(200); self.send_header("Content-Type", kind); self.send_header("Content-Length", str(len(raw)))
            if how: self.send_header("Content-Encoding", how)
            self.end_headers(); self.wfile.write(raw); return
        with LOCK:
            if p == "/health": return self.out(200, {"ok": True, "stand_in": True, "map": MAP})
            if not p.startswith(("/api/", "/static/", "/tiles/")): return self.out(200, PAGE.replace("__MAP__", "true" if MAP else "false"), kind="text/html")
            if p == "/api/config": return self.out(200, {"push": False})
            if p == "/api/dev/people": return self.out(200, {"people": PEOPLE})
            if p == "/api/shop/saigon-bowl": return self.out(200, {"dishes": [{"id": 1, "name": "Soup"}, {"id": 2, "name": "Noodles"}]})
            m = re.fullmatch(r"/api/orders/([a-zA-Z0-9_-]+)", p); o = m and next((o for o in orders if o["token"] == m[1]), None)
            if m: return self.out(200, {"status": o["status"], "trip": o["trip"], "handover": o["handover"] if o["trip"] in ("to_guest", "at_guest") else None}) if o else self.out(404, {"error": "gone"})
            if {"/api/r/": "restaurant", "/api/d/": "driver", "/api/o/": "office"}.get(p[:7]) != me: return self.out(401, {"error": "sign_in"})
            if p == "/api/r/live": return self.out(200, {"now": time.time(), "why": None, "orders": [{"id": o["id"], "code": o["code"], "status": o["status"], "again": 0, "accepted": o["accepted"]} for o in orders if o["status"] in ("placed", "accepted", "ready", "picked")]})
            offer(); o = trip()
            if p == "/api/o/track": return self.out(200, {"drivers": [{"id": 3, "name": "Lena Kraus", **lena, "trip": o and {"trip": o["trip"]}}]})
            if p == "/api/d/state":
                t = None
                if o:
                    t = {"id": o["id"], "trip": o["trip"], "status": o["status"], "shop": {"name": "Saigon Bowl"}, "street": "Eschersheimer Landstraße 60", "name": o["name"], "way": None}
                    if o["trip"] == "to_restaurant": t["way"] = {"path": [[lena["lon"], lena["lat"]], WAY["way"]["path"][0]], "m": 60, "s": 14, "steps": []}
                    if o["trip"] == "to_guest": t["way"] = WAY["way"]
                return self.out(200, {"now": time.time(), "shift": lena["start"], "trip": t})
            self.out(404, {"error": "gone"})

    def do_POST(self):
        b = json.loads(self.rfile.read(int(self.headers.get("Content-Length") or 0)) or b"{}"); p, me = self.path, self.who()
        if self.headers.get("X-ND") != "1": return self.out(403, {"error": "not_allowed"})
        with LOCK:
            if p == "/api/dev/enter":
                w = next(x for x in PEOPLE if x["id"] == b["id"]); return self.out(200, {"next": HOME[w["role"]]}, cookie=w["id"])
            if p == "/api/orders":
                o = {"id": len(orders) + 1, "token": "".join(random.choices("abcdefghjkmnpqrstuvwxyz23456789", k=32)), "code": random.choice("ABCDEF") + str(random.randint(200, 999)), "status": "unpaid", "trip": None, "name": b["name"], "pickup": bool(b.get("pickup")), "handover": str(random.randint(1000, 9999)), "accepted": None}; orders.append(o); return self.out(200, {"token": o["token"]})
            m = re.fullmatch(r"/api/orders/([a-z0-9]+)/test-payment", p)
            if m: next(o for o in orders if o["token"] == m[1])["status"] = "placed"; return self.out(200, {"ok": True})
            if {"/api/r/": "restaurant", "/api/d/": "driver", "/api/o/": "office"}.get(p[:7]) != me: return self.out(401, {"error": "sign_in"})
            m = re.fullmatch(r"/api/r/orders/(\d+)/(accept|ready|reject)", p)
            if m:
                o = next((o for o in orders if o["id"] == int(m[1])), None)
                if not o: return self.out(404, {"error": "gone"})
                o["status"] = {"accept": "accepted", "ready": "ready", "reject": "rejected"}[m[2]]; o["accepted"] = time.time(); return self.out(200, {"ok": True})
            if p.endswith("/stopshift") or p == "/api/d/stop": lena.update(start=None, lat=None, lon=None); return self.out(200, {"ok": True})
            if p == "/api/d/start": lena["start"] = time.time(); return self.out(200, {"ok": True})
            if p == "/api/d/here":
                if lena["start"]: lena.update(lat=b["lat"], lon=b["lon"], at=time.time())
                return self.out(200, {"ok": True})
            o = trip(); a = p.rsplit("/", 1)[1]
            if not o: return self.out(409, {"error": "moved_on"})
            if a == "deliver":
                if b.get("code") != o["handover"]: return self.out(400, {"error": "wrong_code"})
                o.update(trip="done", status="delivered")
            elif a in ("accept", "pickup", "door"): o.update(trip={"accept": "to_restaurant", "pickup": "to_guest", "door": "at_guest"}[a], status="picked" if a != "accept" else o["status"])
            else: return self.out(404, {"error": "gone"})
            self.out(200, {"ok": True})


if __name__ == "__main__":
    ThreadingHTTPServer(("127.0.0.1", int(sys.argv[1]) if len(sys.argv) > 1 else 5130), Stand).serve_forever()
