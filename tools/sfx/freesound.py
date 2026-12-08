"""Freesound HTML helper for picking CC0 takes (search + sound page). Data only.

    python -I tools/sfx/freesound.py s "rifle shot" [pages] [sort] [licence] [extra filter]
    python -I tools/sfx/freesound.py i 427596:michorvath
Results are cached in tools/sfx/_src/ (gitignored); index.json feeds sfx_probe.py.
"""
import html, re, sys, urllib.parse, urllib.request, json, os, time

UA = {"User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) toybox-sfx-builder"}
CACHE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "_src", "html")
os.makedirs(CACHE, exist_ok=True)


def get(url):
    key = re.sub(r"[^A-Za-z0-9]+", "_", url)[-180:]
    p = os.path.join(CACHE, key + ".html")
    if os.path.exists(p):
        return open(p, encoding="utf-8").read()
    req = urllib.request.Request(url, headers=UA)
    for _ in range(3):
        try:
            t = urllib.request.urlopen(req, timeout=30).read().decode("utf-8", "replace")
            open(p, "w", encoding="utf-8").write(t)
            time.sleep(0.4)
            return t
        except Exception as e:
            err = e
            time.sleep(2)
    raise err


def search(q, page=1, lic="Creative Commons 0", sort="score", extra=""):
    f = 'license:"%s"' % lic if lic else ""
    if extra:
        f = (f + " " + extra).strip()
    url = "https://freesound.org/search/?" + urllib.parse.urlencode({"q": q, "f": f, "page": page, "s": sort})
    h = get(url)
    out = []
    for blk in h.split('class="bw-search__result"')[1:]:
        g = lambda k: (re.search(k + r'="([^"]*)"', blk) or [None, ""])[1]
        rating = re.search(r'aria-label="Average rating of ([0-9.]+)"', blk)
        desc = re.search(r'<p class="text-grey[^"]*">(.*?)</p>', blk, re.S)
        out.append({
            "id": int(g("data-sound-id") or 0), "user": g("data-username"), "uid": g("data-user-id"),
            "title": html.unescape(g("data-title")), "dur": float(g("data-duration") or 0),
            "sr": g("data-samplerate"), "dl": int(g("data-num-downloads") or 0),
            "rating": float(rating.group(1)) if rating else 0.0,
            "desc": re.sub(r"\s+", " ", html.unescape(re.sub("<[^>]+>", "", desc.group(1))))[:160] if desc else "",
        })
    idx = os.path.join(CACHE, "..", "index.json")
    db = json.load(open(idx)) if os.path.exists(idx) else {}
    for r in out:
        db[str(r["id"])] = r
    json.dump(db, open(idx, "w"))
    return out


def info(sid, user):
    h = get("https://freesound.org/people/%s/sounds/%d/" % (user, sid))
    lic = re.findall(r'href="(https?://creativecommons.org/[^"]+)"', h)
    desc = re.search(r'id="soundDescriptionSection"[^>]*>(.*?)</div>', h, re.S)
    tags = re.findall(r'href="/browse/tags/([^/"]+)/"', h)
    mp3 = re.search(r'(https://cdn.freesound.org/previews/[^"]*-hq\.mp3)', h)
    return {"license": lic[0] if lic else "?", "tags": tags[:20],
            "desc": re.sub(r"\s+", " ", html.unescape(re.sub("<[^>]+>", " ", desc.group(1)))).strip()[:600] if desc else "",
            "hq": mp3.group(1) if mp3 else ""}


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    cmd = sys.argv[1]
    if cmd == "s":
        q = sys.argv[2]
        pages = int(sys.argv[3]) if len(sys.argv) > 3 else 1
        sort = sys.argv[4] if len(sys.argv) > 4 else "Downloads (most first)"
        lic = sys.argv[5] if len(sys.argv) > 5 else "Creative Commons 0"
        extra = sys.argv[6] if len(sys.argv) > 6 else ""
        for p in range(1, pages + 1):
            for r in search(q, p, lic, sort, extra):
                print("%7d %-18s %5.2fs dl=%-6d r=%.1f sr=%s | %s | %s" % (r["id"], r["user"][:18], r["dur"], r["dl"], r["rating"], r["sr"][:5], r["title"][:60], r["desc"][:110]))
    elif cmd == "i":
        for a in sys.argv[2:]:
            sid, user = a.split(":")
            print(sid, user, json.dumps(info(int(sid), user), ensure_ascii=False))
