#!/usr/bin/env python3
"""Draw the article cover image: the 48 contiguous states plus WDC, the route found by the Go
solution (go-claude) drawn across them, and the Go search code faintly behind.

Writes cover_image.svg and cover_image.png (1920x1080) in the repository root.

Usage: python3 -I tools/make_cover.py [path/to/states-albers-10m.json]
The state outlines are the US Census cartographic boundaries as packaged by us-atlas (public
domain), already projected to Albers.  If no file is given the script downloads it to a cache
folder next to this script's temp area.  Needs google-chrome; the route is taken from
`go-claude/run.sh`, so Go must be on the path (eval "$(mise env -s bash)").
"""
import html, json, math, os, re, subprocess, sys, tempfile, urllib.request

repo = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ATLAS_URL = "https://cdn.jsdelivr.net/npm/us-atlas@3/states-albers-10m.json"
W, H = 1600, 900
BG, LAND, EDGE = "#0b1626", "#2a5688", "#86b4e6"
TEAL, GOLD, ORANGE = (0, 184, 148), (242, 193, 78), (244, 114, 48)

def load_atlas(path):
    if not path:
        path = os.path.join(tempfile.gettempdir(), "us-atlas-states-albers-10m.json")
        if not os.path.exists(path):
            urllib.request.urlretrieve(ATLAS_URL, path)
    return json.load(open(path))

def decode(topo):
    """Return {state name: [rings]} in the atlas's own (Albers) pixel space."""
    sx, sy = topo["transform"]["scale"]; tx, ty = topo["transform"]["translate"]
    arcs = []
    for arc in topo["arcs"]:
        x = y = 0; pts = []
        for dx, dy in arc:
            x += dx; y += dy; pts.append((x * sx + tx, y * sy + ty))
        arcs.append(pts)
    def ring(idx):
        pts = []
        for i in idx:
            a = arcs[i] if i >= 0 else arcs[~i][::-1]
            pts.extend(a if not pts else a[1:])
        return pts
    out = {}
    for g in topo["objects"]["states"]["geometries"]:
        polys = g["arcs"] if g["type"] == "MultiPolygon" else [g["arcs"]]
        out[g["properties"]["name"]] = [[ring(r) for r in poly] for poly in polys]
    return out

def area_centroid(r):
    a = cx = cy = 0.0
    for (x0, y0), (x1, y1) in zip(r, r[1:] + r[:1]):
        c = x0 * y1 - x1 * y0; a += c; cx += (x0 + x1) * c; cy += (y0 + y1) * c
    if a == 0:
        return 0.0, (sum(p[0] for p in r) / len(r), sum(p[1] for p in r) / len(r))
    return abs(a) / 2, (cx / (3 * a), cy / (3 * a))

def main():
    atlas = load_atlas(sys.argv[1] if len(sys.argv) > 1 else None)
    shapes = decode(atlas)
    states = json.load(open(os.path.join(repo, "problem", "states.json")))["states"]
    name_to_code = {v["name"]: k for k, v in states.items()}
    name_to_code.setdefault("District of Columbia", "wdc")
    missing = [n for n in name_to_code if n not in shapes]
    assert not missing, missing
    keep = {n: shapes[n] for n in name_to_code}

    route_out = subprocess.run(["sh", os.path.join(repo, "go-claude", "run.sh")], capture_output=True, text=True, check=True).stdout
    route = re.search(r"^\w+(->\w+)+$", route_out, re.M).group(0).split("->")
    assert len(route) == 49 and len(set(route)) == 49 and route[0] == "wdc", route
    for a, b in zip(route, route[1:]): assert b in states[a]["borders"], (a, b)

    # fit the contiguous states into the canvas, map on the right, leaving room for the title
    xs = [p[0] for polys in keep.values() for poly in polys for p in poly[0]]
    ys = [p[1] for polys in keep.values() for poly in polys for p in poly[0]]
    x0, x1, y0, y1 = min(xs), max(xs), min(ys), max(ys)
    scale = min((W - 90) / (x1 - x0), (H - 150) / (y1 - y0))
    ox = (W - (x1 - x0) * scale) / 2 + 20; oy = 52
    T = lambda p: (ox + (p[0] - x0) * scale, oy + (p[1] - y0) * scale)

    centre = {}
    for n, polys in keep.items():
        big = max((poly[0] for poly in polys), key=lambda r: area_centroid(r)[0])
        centre[name_to_code[n]] = T(area_centroid(big)[1])

    defs = ('<defs><linearGradient id="bg" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#27507f"/>'
            '<stop offset="1" stop-color="#112844"/></linearGradient>'
            '<filter id="glow" x="-10%" y="-10%" width="120%" height="120%"><feGaussianBlur stdDeviation="5"/></filter>'
            '<filter id="soft" x="-20%" y="-20%" width="140%" height="140%"><feGaussianBlur stdDeviation="9"/></filter></defs>')
    parts = ['<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 %d %d" width="%d" height="%d">' % (W, H, W, H), defs,
             '<rect width="%d" height="%d" fill="url(#bg)"/>' % (W, H)]

    # the real search code, faint, in two columns
    src = open(os.path.join(repo, "go-claude", "solver.go")).read().split("\n")[8:75]
    src = [l.replace("\t", "    ") for l in src]
    cols = [src[:34], src[34:]]
    parts.append('<g font-family="\'Liberation Mono\',\'DejaVu Sans Mono\',monospace" font-size="17" fill="#b4d4f5" opacity="0.5">')
    for ci, col in enumerate(cols):
        for li, line in enumerate(col):
            parts.append('<text x="%d" y="%d" xml:space="preserve">%s</text>' % (36 + ci * 780, 62 + li * 25, html.escape(line)))
    parts.append("</g>")

    # states
    parts.append('<g fill="%s" fill-opacity="0.8" stroke="%s" stroke-width="1.1" stroke-linejoin="round">' % (LAND, EDGE))
    for n, polys in keep.items():
        d = "".join("M" + "L".join("%.1f,%.1f" % T(p) for p in poly[0]) + "Z" for poly in polys)
        parts.append('<path d="%s"/>' % d)
    parts.append("</g>")

    # route: glow underneath, then gradient-coloured segments
    pts = [centre[c] for c in route]
    def colour(t):
        lo, hi, u = (TEAL, GOLD, t * 2) if t < 0.5 else (GOLD, ORANGE, t * 2 - 1)
        return "#%02x%02x%02x" % tuple(round(a + (b - a) * u) for a, b in zip(lo, hi))
    segs = len(pts) - 1
    parts.append('<g fill="none" stroke-linecap="round" stroke-linejoin="round" filter="url(#glow)" opacity="0.75">')
    for i in range(segs):
        parts.append('<line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke="%s" stroke-width="9"/>' % (*pts[i], *pts[i + 1], colour(i / (segs - 1))))
    parts.append("</g>")
    parts.append('<g fill="none" stroke-linecap="round">')
    for i in range(segs):
        parts.append('<line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke="%s" stroke-width="3.4"/>' % (*pts[i], *pts[i + 1], colour(i / (segs - 1))))
    parts.append("</g>")
    for i, p in enumerate(pts):
        t = i / (len(pts) - 1)
        r = 5.2 if 0 < i < len(pts) - 1 else 9
        parts.append('<circle cx="%.1f" cy="%.1f" r="%.1f" fill="%s" stroke="#0b1626" stroke-width="2"/>' % (*p, r, colour(t)))

    # start / end labels
    def label(p, text, dx, dy, anchor):
        parts.append('<text x="%.1f" y="%.1f" text-anchor="%s" font-family="\'Liberation Sans\',Arial,sans-serif" font-size="22" '
                     'font-weight="700" fill="#ffffff" stroke="#0b1626" stroke-width="5" paint-order="stroke">%s</text>' % (p[0] + dx, p[1] + dy, anchor, text))
    label(pts[0], "START: Washington, DC", 16, 36, "start")
    label(pts[-1], "END: Maine", -14, 30, "end")

    # title block, lower left over the empty Pacific/Mexico corner
    parts.append('<g font-family="\'Liberation Sans\',Arial,sans-serif">'
                 '<rect x="36" y="%d" width="560" height="204" rx="14" fill="#0f2542" fill-opacity="1" stroke="#5a8cc4"/>'
                 '<text x="64" y="%d" font-size="52" font-weight="700" fill="#ffffff">49 regions.</text>'
                 '<text x="64" y="%d" font-size="52" font-weight="700" fill="#f47230">One path.</text>'
                 '<text x="64" y="%d" font-size="22" fill="#b9cde6">Hamiltonian path search in 13 languages,</text>'
                 '<text x="64" y="%d" font-size="22" fill="#b9cde6">written by hand and by Claude</text></g>'
                 % (H - 232, H - 172, H - 116, H - 76, H - 48))
    parts.append("</svg>")
    svg = "\n".join(parts)
    svg_path = os.path.join(repo, "cover_image.svg"); png_path = os.path.join(repo, "cover_image.png")
    open(svg_path, "w").write(svg)
    subprocess.run(["google-chrome", "--headless", "--disable-gpu", "--no-sandbox", "--hide-scrollbars",
                    "--force-device-scale-factor=1.2", "--window-size=%d,%d" % (W, H), "--screenshot=" + png_path,
                    "file://" + svg_path], check=True, capture_output=True)
    print("route:", "->".join(route)); print("wrote", svg_path, png_path)

if __name__ == "__main__": main()
