"""Download CC0 PBR textures from Poly Haven into assets/textures/<name>/.

Usage: python tools/fetch_textures.py            (fetches the list below)
       python tools/fetch_textures.py name:res   (fetch one, e.g. laminate_floor_02:2k)
       python tools/fetch_textures.py name:res:folder  (into another folder, e.g. laminate_floor_02:1k:laminate_floor_02_1k)
All Poly Haven assets are CC0 (https://polyhaven.com/license).
"""
import json
import os
import sys
import urllib.request

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "textures")
UA = {"User-Agent": "toy-game-dev/1.0"}

# name -> resolution
TEXTURES = {
    "laminate_floor_02": "2k",   # room floor
    "knitted_fleece": "1k",      # rug
    "fabric_pattern_05": "1k",   # bed blanket
    "oak_veneer_01": "1k",       # furniture wood
    "painted_plaster_wall": "1k",  # wall base (normal/rough under wallpaper)
    "denim_fabric": "1k",        # pillow / bean bag
    # material library (Mats.SURFACES, docs/ART.md) for the other rooms of the house
    "brick_4": "1k",             # "brick": fireplace, garden wall
    "herringbone_parquet": "2k", # "parquet": living-room floor (seen at toy level: 2K, 1K copy on Low)
    "leather_white": "1k",       # "leather": sofa / armchair (normal + roughness, tinted)
    "velour_velvet": "1k",       # "velvet": sofa fabric (normal + roughness, tinted)
    "fabric_pattern_07": "1k",   # "gingham": kitchen tablecloth, curtains
}
# smaller copies for the Low profile (Mats.surface_material picks "<folder>_1k" on quality 0)
LOW_COPIES = {"laminate_floor_02": "1k", "herringbone_parquet": "1k"}

MAPS = {  # poly haven map name -> our file name
    "Diffuse": "albedo",
    "nor_gl": "normal",
    "Rough": "rough",
}


def get_json(url):
    with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=60) as r:
        return json.loads(r.read().decode("utf-8"))


def fetch(name, res, folder=None):
    files = get_json(f"https://api.polyhaven.com/files/{name}")
    out_dir = os.path.join(ROOT, folder or name)
    os.makedirs(out_dir, exist_ok=True)
    for src, dst in MAPS.items():
        if src not in files and src == "Diffuse":
            src = next((k for k in ("col_01", "col_1", "diff") if k in files), src)
        if src not in files:
            print(f"  {name}: no {src}")
            continue
        entry = files[src].get(res) or files[src].get("1k")
        fmt = entry.get("jpg") or entry.get("png")
        url = fmt["url"]
        ext = os.path.splitext(url)[1]
        path = os.path.join(out_dir, dst + ext)
        if os.path.exists(path):
            continue
        with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=120) as r:
            data = r.read()
        with open(path, "wb") as f:
            f.write(data)
        print(f"  {folder or name}/{dst}{ext}  {len(data)//1024} KB")


if __name__ == "__main__":
    if len(sys.argv) > 1:
        for a in sys.argv[1:]:
            parts = a.split(":")
            print(parts[0])
            fetch(parts[0], parts[1] if len(parts) > 1 else "1k", parts[2] if len(parts) > 2 else None)
    else:
        for n, r in TEXTURES.items():
            print(n)
            fetch(n, r)
        for n, r in LOW_COPIES.items():
            print(n, "(low copy)")
            fetch(n, r, "%s_%s" % (n, r))
