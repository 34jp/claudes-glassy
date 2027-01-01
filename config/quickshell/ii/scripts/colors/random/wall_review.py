#!/usr/bin/env python3
"""claudes-glassy: kleine lokale Seite zum Aussuchen der Theme-Wallpaper.

Start: glassy --theme-wall --review [lilith|femme|mita]
Laeuft nur auf 127.0.0.1. Angenommene Bilder landen in
<Bilder>/Wallpapers/<theme>/ok/, abgelehnte merkt sich eine Liste.
"""
import concurrent.futures, fcntl, http.server, json, os, secrets, shutil, subprocess, sys, threading, time
import urllib.parse, urllib.request

THEMES = {
    "lilith": {"label": "Lilith", "tag": "lilith_(the_noexistencen_of_you_and_me)", "wallhaven": None},
    "femme": {"label": "Femme Soule", "tag": "femme_soule", "wallhaven": "drunken goddess"},
    "mita": {"label": "Mita", "tag": "mita_(miside)", "wallhaven": "miside"},
}
MEME_TAGS = {"comic", "4koma", "2koma", "1koma", "meme", "parody", "speech_bubble", "sketch", "text_focus",
             "english_text", "reference_sheet", "emoji", "sticker"}
SCRIPTS = os.path.dirname(os.path.abspath(__file__))
HOME = os.path.expanduser("~")
STATE = os.path.join(os.environ.get("XDG_STATE_HOME") or HOME + "/.local/state", "claudes-glassy")
TOKEN = secrets.token_urlsafe(16)
UA = {"User-Agent": "claudes-glassy/1.0 (wallpaper review)"}
CACHE, LOCK = {}, threading.Lock()
PAUSE = 1.5   # Sekunden zwischen zwei Downloads beim Abgleich


def pictures():
    try:
        out = subprocess.run(["xdg-user-dir", "PICTURES"], capture_output=True, text=True).stdout.strip()
    except OSError:
        out = ""
    return out if out and out != HOME else HOME + "/Pictures"


def ok_dir(theme):
    return os.path.join(pictures(), "Wallpapers", theme, "ok")


def get(url, timeout=30):
    with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=timeout) as r:
        return r.read()


def api(base, **params):
    body = get(base + "?" + urllib.parse.urlencode(params))
    return json.loads(body) if body.strip() else []


def item(source, ident, thumb, full, page, w, h, tags="", md5=""):
    return {"id": f"{source}-{ident}", "source": source, "thumb": thumb, "full": full, "page": page,
            "w": int(w or 0), "h": int(h or 0), "md5": md5,
            "meme": bool(MEME_TAGS & set((tags or "").split()))}


def safebooru(cfg):
    for pid in range(20):
        posts = api("https://safebooru.org/index.php", page="dapi", s="post", q="index", json=1,
                    limit=100, pid=pid, tags=cfg["tag"])
        for p in posts:
            if p.get("rating") in ("general", "safe") and p.get("file_url"):
                yield item("safebooru", p["id"], p.get("preview_url") or p["file_url"], p["file_url"],
                           f"https://safebooru.org/index.php?page=post&s=view&id={p['id']}",
                           p.get("width"), p.get("height"), p.get("tags"), p.get("hash") or p.get("md5") or "")
        if len(posts) < 100:
            return


def konachan(cfg):
    for page in range(1, 6):
        posts = api("https://konachan.net/post.json", tags=cfg["tag"], limit=100, page=page)
        for p in posts:
            if p.get("rating") == "s":
                yield item("konachan", p["id"], p["preview_url"], p["file_url"],
                           f"https://konachan.net/post/show/{p['id']}", p.get("width"), p.get("height"),
                           p.get("tags"), p.get("md5", ""))
        if len(posts) < 100:
            return


def wallhaven(cfg):
    if not cfg["wallhaven"]:
        return
    for page in range(1, 11):
        data = api("https://wallhaven.cc/api/v1/search", q=cfg["wallhaven"], categories="111",
                   purity="100", page=page)
        for p in data.get("data", []):
            yield item("wallhaven", p["id"], p["thumbs"]["large"], p["path"], p["url"],
                       p["dimension_x"], p["dimension_y"])
        if page >= data.get("meta", {}).get("last_page", 1):
            return


SOURCES = (wallhaven, konachan, safebooru)


def collect(theme):
    def run(src):
        got = []
        try:
            for it in src(THEMES[theme]):
                got.append(it)
            return got, None
        except Exception as e:          # eine kaputte Quelle soll die anderen nicht stoppen
            return got, f"{src.__name__}: {e}"

    items, errors, seen = [], [], set()
    with concurrent.futures.ThreadPoolExecutor() as pool:
        for got, err in pool.map(run, SOURCES):
            if err:
                errors.append(err)
            for it in got:
                if it["id"] in seen or (it["md5"] and it["md5"] in seen):
                    continue
                seen.update({it["id"], it["md5"]})
                items.append(it)
    items.sort(key=lambda i: (i["w"] <= i["h"], -i["w"] * i["h"]))   # Querformat und gross zuerst
    return {"items": items, "errors": errors}


def names(theme, ident):
    """Dateinamen-Stamm; alte wallhaven-Bilder hiessen <theme>-<id>."""
    stems = [f"{theme}-{ident}"]
    if ident.startswith("wallhaven-"):
        stems.append(f"{theme}-{ident.split('-', 1)[1]}")
    return stems


def accepted_file(theme, ident):
    d = ok_dir(theme)
    for f in os.listdir(d) if os.path.isdir(d) else []:
        if os.path.splitext(f)[0] in names(theme, ident):
            return os.path.join(d, f)


def rejected(theme):
    try:
        with open(f"{STATE}/wall-rejected-{theme}") as f:
            return {l.strip() for l in f if l.strip()}
    except OSError:
        return set()


def save_rejected(theme, ids):
    os.makedirs(STATE, exist_ok=True)
    with open(f"{STATE}/wall-rejected-{theme}", "w") as f:
        f.write("".join(i + "\n" for i in sorted(ids)))


def screen_size():
    try:
        m = json.loads(subprocess.run(["hyprctl", "-j", "monitors"], capture_output=True, text=True).stdout)
        w, h = max(((x["height"], x["width"]) if x.get("transform", 0) % 2 else (x["width"], x["height"])
                    for x in m), key=lambda s: s[0] * s[1])
        return w, h
    except Exception:
        return 1920, 1080


def save(theme, it):
    data = get(it["full"], 120)
    kind = {b"\xff\xd8\xff": "jpg", b"\x89PNG": "png", b"RIFF": "webp"}
    ext = next((e for magic, e in kind.items() if data.startswith(magic)), None)
    if not ext:
        raise ValueError("Quelle hat kein Bild geliefert")
    os.makedirs(ok_dir(theme), exist_ok=True)
    path = os.path.join(ok_dir(theme), f"{theme}-{it['id']}.{ext}")
    with open(path + ".part", "wb") as f:
        f.write(data)
    os.replace(path + ".part", path)
    magick = shutil.which("magick") or shutil.which("convert")
    if magick and it["h"] >= it["w"] > 0:
        # Hochformat: ganzes Bild in die Mitte, dahinter dasselbe Bild unscharf
        w, h = screen_size()
        out = os.path.splitext(path)[0] + ".jpg"
        tmp = out + ".tmp.jpg"
        r = subprocess.run([magick, path, "(", "-clone", "0", "-resize", f"{w}x{h}^", "-gravity", "center",
                            "-extent", f"{w}x{h}", "-blur", "0x24", "-modulate", "70", ")",
                            "(", "-clone", "0", "-resize", f"{w}x{h}", ")", "-delete", "0",
                            "-gravity", "center", "-composite", "-quality", "94", tmp])
        if r.returncode == 0:
            if out != path:
                os.remove(path)
            os.replace(tmp, out)


def act(theme, action, ident):
    it = next(i for i in CACHE[theme]["items"] if i["id"] == ident)   # nur bekannte Bilder
    with LOCK:
        rej = rejected(theme) - {ident, ident.split("-", 1)[1]}
        old = accepted_file(theme, ident)
        if action == "ok":
            if not old:
                save(theme, it)
        elif action in ("no", "undo"):
            if old:
                os.remove(old)
            if action == "no":
                rej.add(ident)
        elif action == "try":
            if not old:
                raise ValueError("erst annehmen, dann testen")
            subprocess.run(["bash", os.path.join(SCRIPTS, "..", "switchwall.sh"), "--image", old],
                           capture_output=True)
            return
        else:
            raise ValueError("unbekannt")
        save_rejected(theme, rej)


def listing(theme, reload):
    if reload or theme not in CACHE:
        CACHE[theme] = collect(theme)
    rej, d = rejected(theme), ok_dir(theme)
    stems = {os.path.splitext(f)[0] for f in os.listdir(d)} if os.path.isdir(d) else set()
    out = []
    for i in CACHE[theme]["items"]:
        state = ("ok" if stems & set(names(theme, i["id"])) else
                 "no" if {i["id"], i["id"].split("-", 1)[1]} & rej else "")
        out.append(dict(i, state=state))
    return {"items": out, "errors": CACHE[theme]["errors"], "folder": d,
            "total_ok": sum(f.lower().endswith((".jpg", ".jpeg", ".png", ".webp")) for f in
                            (os.listdir(d) if os.path.isdir(d) else []))}


def listed(theme):
    """Die gemeinsame Liste aus dem Repo: eine Zeile pro Bild, quelle-id."""
    try:
        with open(os.path.join(SCRIPTS, "wall_lists", theme + ".txt")) as f:
            return [l.strip() for l in f if l.strip() and not l.startswith("#")]
    except OSError:
        return []


def resolve(ident):
    source, num = ident.split("-", 1)
    if not num.isalnum():
        raise ValueError("ungueltige ID")
    if source == "safebooru":
        p = api("https://safebooru.org/index.php", page="dapi", s="post", q="index", json=1, id=num)[0]
        return item(source, num, "", p["file_url"], "", p.get("width"), p.get("height"))
    if source == "konachan":
        p = api("https://konachan.net/post.json", tags="id:" + num)[0]
        return item(source, num, "", p["file_url"], "", p.get("width"), p.get("height"))
    if source == "wallhaven":
        p = api("https://wallhaven.cc/api/v1/w/" + num)["data"]
        return item(source, num, "", p["path"], "", p["dimension_x"], p["dimension_y"])
    raise ValueError("unbekannte Quelle")


def sync(theme, limit=0):
    """Laedt fehlende Bilder der gemeinsamen Liste. Abgelehnte bleiben weg."""
    os.makedirs(STATE, exist_ok=True)
    lock = open(f"{STATE}/wall-sync-{theme}.lock", "w")
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        return 0
    done = failed = 0
    for ident in listed(theme):
        if accepted_file(theme, ident) or {ident, ident.split("-", 1)[-1]} & rejected(theme):
            continue
        for attempt in range(3):   # safebooru antwortet bei zu vielen Anfragen mit 404
            time.sleep(PAUSE * (1 + 3 * attempt))
            try:
                save(theme, resolve(ident))
                done, failed = done + 1, 0
                break
            except Exception as e:
                if attempt == 2:
                    failed += 1
                    print(f"{ident}: {e}", file=sys.stderr)
        if failed >= 3 or (limit and done >= limit):   # offline: nicht ewig warten
            break
    return done


def export():
    """Eigene angenommene Bilder, die noch nicht in der gemeinsamen Liste stehen."""
    for theme in THEMES:
        d, have = ok_dir(theme), set(listed(theme))
        for f in sorted(os.listdir(d)) if os.path.isdir(d) else []:
            ident = os.path.splitext(f)[0].removeprefix(theme + "-")
            if ident.split("-")[0] in ("safebooru", "konachan", "wallhaven") and ident not in have:
                print(theme, ident)


PAGE = """<!doctype html><html lang=de><meta charset=utf-8><title>glassy Wallpaper</title>
<style>
body{margin:0;background:#111;color:#ddd;font:14px monospace}
header{position:sticky;top:0;background:#1b1b1b;padding:8px;border-bottom:1px solid #444;z-index:1}
button,label{font:inherit;margin-right:6px}button{background:#222;color:#ddd;border:1px solid #666;padding:4px 10px;cursor:pointer}
button.on{background:#ddd;color:#111}
#grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(240px,1fr));gap:8px;padding:8px}
.c{border:3px solid #333;background:#000}.c.ok{border-color:#4c4}.c.no{border-color:#a33;opacity:.4}
.c img{width:100%;height:150px;object-fit:contain;cursor:zoom-in;display:block}
.c div{padding:4px}
#view{display:none;position:fixed;inset:0;background:#000;z-index:2;flex-direction:column}
#stage{flex:1;position:relative;overflow:hidden}
#stage img{position:absolute;inset:0;width:100%;height:100%;object-fit:contain}
#stage img.bg{object-fit:cover;filter:blur(24px) brightness(.7)}
#bar{padding:8px}a{color:#9cf}
</style>
<header><span id=tabs></span>
<label><input type=checkbox id=open checked>nur offene</label>
<label><input type=checkbox id=wide>nur Querformat</label>
<label><input type=checkbox id=meme checked>Memes/Comics ausblenden</label>
<label><input type=checkbox id=big checked>nur ab 1280 px</label>
<button id=reload>neu laden</button><div id=info></div></header>
<div id=grid></div>
<div id=view><div id=stage><img class=bg id=bg referrerpolicy=no-referrer><img id=full referrerpolicy=no-referrer></div>
<div id=bar><button id=vok>[j] annehmen</button><button id=vno>[n] ablehnen</button><button id=vskip>[s] weiter</button>
<button id=vtry>[t] als Wallpaper testen</button><button id=vclose>[Esc] zurueck</button> <span id=vinfo></span></div></div>
<script>
const T=__TOKEN__, THEMES=__THEMES__;let theme=__START__, data={items:[]}, shown=[], cur=null;
const $=id=>document.getElementById(id);
for(const [k,v] of Object.entries(THEMES)){const b=document.createElement('button');b.textContent=v;b.id='t-'+k;b.onclick=()=>{theme=k;load()};$('tabs').append(b)}
async function call(path,body){const r=await fetch(path,{method:'POST',headers:{'X-Token':T},body:JSON.stringify(body)});const j=await r.json();if(!r.ok)throw Error(j.error);return j}
async function load(reload){for(const k in THEMES)$('t-'+k).className=k==theme?'on':'';$('grid').textContent='Lade Quellen, das dauert beim ersten Mal...';
 const want=theme;const d=await call('/list',{theme,reload:!!reload});if(want!=theme)return;data=d;draw()}
function counts(){const ok=data.total_ok;$('info').textContent=`angenommen: ${ok} von 100 | Kandidaten: ${data.items.length} | gezeigt: ${shown.length} | Ordner: ${data.folder}`+(data.errors.length?' | FEHLER: '+data.errors.join('; '):'')}
function draw(){shown=data.items.filter(i=>(!$('open').checked||!i.state)&&(!$('wide').checked||i.w>i.h)&&(!$('meme').checked||!i.meme)&&(!$('big').checked||Math.max(i.w,i.h)>=1280));
 $('grid').replaceChildren(...shown.map(card));if(!shown.length)$('grid').textContent='Nichts mehr offen mit diesen Filtern.';counts()}
function card(i){const c=document.createElement('div');c.className='c '+i.state;c.id=i.id;
 const im=new Image();im.referrerPolicy='no-referrer';im.loading='lazy';im.src=i.thumb;im.onclick=()=>open_(i);
 const d=document.createElement('div');d.append(`${i.w}x${i.h} ${i.source} `);
 for(const [t,a] of [['ja','ok'],['nein','no'],['zurueck','undo']]){const b=document.createElement('button');b.textContent=t;b.onclick=()=>decide(i,a);d.append(b)}
 c.append(im,d);return c}
async function decide(i,action){try{await call('/act',{theme,action,id:i.id})}catch(e){alert(e.message);return false}
 if(action!='try'){data.total_ok+=(action=='ok'&&i.state!='ok')-(action!='ok'&&i.state=='ok');i.state=action=='undo'?'':action;const c=$(i.id);if(c)c.className='c '+i.state;counts()}return true}
function open_(i){cur=i;$('view').style.display='flex';$('full').src=i.full;$('bg').src=i.full;$('bg').style.display=i.h>=i.w?'':'none';
 $('vinfo').replaceChildren(`${i.w}x${i.h} `);const a=document.createElement('a');a.href=i.page;a.textContent=i.page;a.target='_blank';a.rel='noreferrer';$('vinfo').append(a)}
function next(){const n=shown[shown.indexOf(cur)+1];n?open_(n):close_()}
function close_(){$('view').style.display='none';cur=null;draw()}
$('vok').onclick=async()=>{const i=cur;$('vinfo').textContent='lade...';if(await decide(i,'ok')&&cur==i)next()};
$('vno').onclick=async()=>{const i=cur;if(await decide(i,'no')&&cur==i)next()};
$('vskip').onclick=next;$('vclose').onclick=close_;
$('vtry').onclick=async()=>{const i=cur;if(i.state=='ok'||await decide(i,'ok'))decide(i,'try')};
addEventListener('keydown',e=>{if(!cur||e.repeat||e.ctrlKey||e.metaKey)return;const m={j:'vok',n:'vno',s:'vskip',t:'vtry',Escape:'vclose'}[e.key];if(m)$(m).click()});
for(const id of ['open','wide','meme','big'])$(id).onchange=draw;$('reload').onclick=()=>load(true);load();
</script>"""


class Handler(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def reply(self, code, body, kind="application/json"):
        body = body.encode()
        self.send_response(code)
        self.send_header("Content-Type", kind + "; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def local(self):   # fremde Webseiten duerfen den Server nicht benutzen
        return self.headers.get("Host") == f"127.0.0.1:{self.server.server_port}"

    def do_GET(self):
        u = urllib.parse.urlparse(self.path)
        if not self.local() or urllib.parse.parse_qs(u.query).get("t") != [TOKEN]:
            return self.reply(403, "nein", "text/plain")
        page = (PAGE.replace("__TOKEN__", json.dumps(TOKEN))
                .replace("__THEMES__", json.dumps({k: v["label"] for k, v in THEMES.items()}))
                .replace("__START__", json.dumps(self.server.start_theme)))
        self.reply(200, page, "text/html")

    def do_POST(self):
        if not self.local() or self.headers.get("X-Token") != TOKEN:
            return self.reply(403, '{"error":"nein"}')
        try:
            req = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
            theme = req["theme"]
            if theme not in THEMES:
                raise ValueError("unbekanntes Theme")
            if self.path == "/list":
                out = listing(theme, req.get("reload"))
            else:
                act(theme, req["action"], req["id"])
                out = {}
            self.reply(200, json.dumps(out))
        except Exception as e:
            self.reply(500, json.dumps({"error": str(e) or type(e).__name__}))


def main():
    if sys.argv[1:2] == ["--sync"] and sys.argv[2:] and sys.argv[2] in THEMES:
        sync(sys.argv[2], int(sys.argv[3]) if sys.argv[3:] else 0)
        return
    if sys.argv[1:2] == ["--export"]:
        return export()
    server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Handler)
    server.start_theme = sys.argv[1] if len(sys.argv) > 1 and sys.argv[1] in THEMES else "mita"
    url = f"http://127.0.0.1:{server.server_port}/?t={TOKEN}"
    print("Seite laeuft:", url)
    print("Beenden mit Strg+C", flush=True)
    if not os.environ.get("GLASSY_NO_OPEN") and shutil.which("xdg-open"):
        subprocess.Popen(["xdg-open", url], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
