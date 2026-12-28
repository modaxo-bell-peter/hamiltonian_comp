#!/usr/bin/env python3
"""Draw scatter_plot_claude.svg: median run time (log scale) against lines of code for the
Claude-written solutions.  Usage: python3 -I tools/make_scatter_claude.py out.svg
Figures are the Median and Claude's-solution-lines columns of the README table."""
import math, sys
out = sys.argv[1]
W, H = 960, 660
L, R, T, B = 84, 930, 112, 500
XMIN, XMAX = 0.01, 2                       # ms, log
YMIN, YMAX = 100, 350                      # lines of code
def X(v): return L + (math.log10(v) - math.log10(XMIN)) / (math.log10(XMAX) - math.log10(XMIN)) * (R - L)
def Y(v): return B - (v - YMIN) / (YMAX - YMIN) * (B - T)
BLUE, ORANGE, AQUA = "#257de0", "#f47230", "#00b894"
INK, INK2, GRID, AXIS = "#191919", "#666666", "#e6e6e6", "#b8b8b8"
groups = {"native": ("Compiled to native code", BLUE, "circle"),
          "vm": ("VM or JIT runtime", ORANGE, "square"),
          "interp": ("Interpreter", AQUA, "triangle")}
# name, ms, lines, group, label dx, dy, anchor
pts = [
 ("Crystal",   0.0144, 197, "native",   0,  24, "middle"),
 ("Rust",      0.0173, 320, "native",  14,   5, "start"),
 ("Go",        0.0148, 204, "native",   0, -16, "middle"),
 ("C++",       0.0194, 187, "native",  14,   5, "start"),
 ("Dart",      0.0230, 206, "native",  14,   5, "start"),
 ("Java",      0.0461, 339, "vm",      14,   5, "start"),
 ("Ruby",      0.1005, 131, "vm",      14,   5, "start"),
 ("C#",        0.0751, 200, "vm",      14,   5, "start"),
 ("TypeScript",0.0580, 172, "vm",      14,   5, "start"),
 ("Haskell",   0.2264, 173, "native",   0, -16, "middle"),
 ("Elixir",    0.5240, 174, "vm",       0,  24, "middle"),
 ("Scala",     0.0802, 138, "vm",     -14,   5, "end"),
 ("Python",    1.2262, 173, "interp",   0, -16, "middle"),
]
s = []; a = s.append
a(f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}" font-family="Liberation Sans, DejaVu Sans, Arial, sans-serif">')
a('<title>Execution time against lines of code for the solutions Claude wrote</title>')
a('<desc>Scatter plot. X axis: median time to find a route through all 49 regions in milliseconds, log scale. Y axis: lines of code of the route-finding code, counted by tokei. Crystal, Rust, Go, C++ and Dart are fastest, Rust and Java are longest, and Python is slowest.</desc>')
a(f'<rect width="{W}" height="{H}" fill="#ffffff"/>')
a(f'<text x="{L}" y="40" font-size="24" font-weight="700" fill="{INK}">Claude\'s solutions: execution time vs. code size</text>')
a(f'<text x="{L}" y="64" font-size="14" fill="{INK2}">Median time to find a route through all 49 regions, against lines of code. Lower left is faster and shorter.</text>')
lx = L; ly = 92
def marker(shape, col, cx, cy, r=6):
    if shape == "circle": return f'<circle cx="{cx}" cy="{cy}" r="{r}" fill="{col}"/>'
    if shape == "square": return f'<rect x="{cx-r+0.5}" y="{cy-r+0.5}" width="{2*r-1}" height="{2*r-1}" rx="1.5" fill="{col}"/>'
    return f'<path d="M{cx} {cy-r-1} L{cx+r+1} {cy+r-1} L{cx-r-1} {cy+r-1} Z" fill="{col}" stroke="{col}" stroke-linejoin="round" stroke-width="1"/>'
for key in ("native", "vm", "interp"):
    name, col, shape = groups[key]
    a(marker(shape, col, lx + 6, ly))
    a(f'<text x="{lx+18}" y="{ly+5}" font-size="14" fill="{INK}">{name}</text>')
    lx += 18 + len(name) * 7.4 + 30
for v in (100, 150, 200, 250, 300, 350):
    y = Y(v)
    a(f'<line x1="{L}" y1="{y:.1f}" x2="{R}" y2="{y:.1f}" stroke="{GRID}" stroke-width="1"/>')
    a(f'<text x="{L-10}" y="{y+4:.1f}" font-size="13" text-anchor="end" fill="{INK2}">{v}</text>')
for v, lab in ((0.01, "0.01"), (0.02, "0.02"), (0.05, "0.05"), (0.1, "0.1"), (0.2, "0.2"), (0.5, "0.5"), (1, "1"), (2, "2")):
    x = X(v)
    a(f'<line x1="{x:.1f}" y1="{T}" x2="{x:.1f}" y2="{B}" stroke="{GRID}" stroke-width="1"/>')
    a(f'<text x="{x:.1f}" y="{B+20}" font-size="13" text-anchor="middle" fill="{INK2}">{lab}</text>')
a(f'<line x1="{L}" y1="{B}" x2="{R}" y2="{B}" stroke="{AXIS}" stroke-width="1.5"/>')
a(f'<line x1="{L}" y1="{T}" x2="{L}" y2="{B}" stroke="{AXIS}" stroke-width="1"/>')
a(f'<text x="{(L+R)/2:.0f}" y="{B+46}" font-size="14" text-anchor="middle" fill="{INK}">Median time to find the route (milliseconds, log scale)</text>')
a(f'<text transform="translate(26 {(T+B)/2:.0f}) rotate(-90)" font-size="14" text-anchor="middle" fill="{INK}">Lines of code (excluding comments and blanks)</text>')
for name, ms, loc, g, dx, dy, anc in pts:
    _, col, shape = groups[g]; cx, cy = X(ms), Y(loc)
    a(f'<g><title>{name}: {ms} ms, {loc} lines</title>{marker(shape, col, round(cx,1), round(cy,1))}</g>')
    a(f'<text x="{cx+dx:.1f}" y="{cy+dy:.1f}" font-size="14" text-anchor="{anc}" fill="{INK}">{name}</text>')
fn = ["Intel Core Ultra 7 256V, Ubuntu 26.04, December 2026. Lines of code are counted with tokei (code lines only); the JSON loader, tests and build files are excluded.",
      "Times are the median of three invocations, each its own median of 1000 runs; differences of a few thousandths of a millisecond are not meaningful.",
      "Dart was compiled ahead of time and Ruby ran with YJIT. Elixir races 8 search tasks on all cores by default; no other program added concurrency."]
for k, t in enumerate(fn):
    a(f'<text x="{L}" y="{B+84+k*18}" font-size="12" fill="{INK2}">{t}</text>')
a('</svg>')
open(out, "w").write("\n".join(s))
