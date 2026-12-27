#!/usr/bin/env python3
"""Draw speed_comparison.svg: for each language, the hand-written time and the Claude-written time
(log scale).  Usage: python3 -I tools/make_speed_chart.py out.svg
Figures are the hand-written "Speed (ms)" column of the first results table and the Median column of
the Claude table in the README."""
import math, sys
out = sys.argv[1]
# language: (hand-written ms, Claude ms); listed fastest hand-written first, as in the README
D = [("C++", 2.5, 0.04), ("Dart", 9.1, 0.06), ("C#", 12.6, 0.14), ("Crystal", 13.1, 0.02), ("Scala", 13.4, 0.69),
     ("Typescript", 13.6, 0.24), ("Java", 28, 0.09), ("Rust", 32.5, 0.02), ("Go", 32.6, 0.03), ("Elixir", 37.8, 0.62),
     ("Haskell", 38, 0.48), ("Ruby", 62.0, 0.11), ("Python", 74.9, 1.12)]
BLUE, ORANGE = "#1c68c8", "#f47230"
INK, INK2, GRID, AXIS = "#191919", "#666666", "#e6e6e6", "#b8b8b8"
W, L, R, T = 960, 120, 840, 118
RH, BH = 40, 12
XMIN, XMAX = 0.01, 100
H = T + RH * len(D) + 130
def X(v): return L + (math.log10(v) - math.log10(XMIN)) / (math.log10(XMAX) - math.log10(XMIN)) * (R - L)
def fmt(v, claude):
    if claude: return f"{v:.2f}"                               # Claude's times are printed to two decimals
    return f"{v:.1f}" if v != round(v) else f"{v:.0f}"
s = []; a = s.append
a(f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}" font-family="Liberation Sans, DejaVu Sans, Arial, sans-serif">')
a('<title>Execution time: hand-written against Claude-written solutions</title>')
lo = min(h / c for _, h, c in D); hi = max(h / c for _, h, c in D)
a(f'<desc>Horizontal grouped bars on a log scale, one pair per language: the time of the hand-written solution and of the solution Claude wrote. Claude\'s solution is faster in every language, by roughly {round(lo, -1):.0f} to {round(hi, -2):,.0f} times, though the two solve different problems.</desc>')
a(f'<rect width="{W}" height="{H}" fill="#ffffff"/>')
a(f'<text x="{L-36}" y="40" font-size="24" font-weight="700" fill="{INK}">Execution time: hand-written vs. Claude-written</text>')
a(f'<text x="{L-36}" y="64" font-size="14" fill="{INK2}">Time to find a route, on a log scale: shorter is faster. The two solve different problems (see the note below).</text>')
a(f'<rect x="{L-36}" y="82" width="14" height="14" rx="2" fill="{BLUE}"/><text x="{L-16}" y="94" font-size="14" fill="{INK}">Hand-written (32 eastern states)</text>')
a(f'<rect x="{L+250}" y="82" width="14" height="14" rx="2" fill="{ORANGE}"/><text x="{L+270}" y="94" font-size="14" fill="{INK}">Claude-written (all 49 regions)</text>')
bottom = T + RH * len(D)
for e in range(-2, 3):                                            # decades, labelled
    for m in ((1,) if e == 2 else (1, 2, 5)):
        v = m * 10 ** e
        if v > XMAX: continue
        x = X(v)
        a(f'<line x1="{x:.1f}" y1="{T-4}" x2="{x:.1f}" y2="{bottom}" stroke="{GRID if m == 1 else "#f1f1f1"}" stroke-width="1"/>')
        if m == 1:
            lab = ("%g" % v)
            a(f'<text x="{x:.1f}" y="{bottom+20}" font-size="13" text-anchor="middle" fill="{INK2}">{lab}</text>')
a(f'<line x1="{L}" y1="{T-4}" x2="{L}" y2="{bottom}" stroke="{AXIS}" stroke-width="1"/>')
a(f'<text x="{(L+R)/2:.0f}" y="{bottom+44}" font-size="14" text-anchor="middle" fill="{INK}">Time to find the route (milliseconds, log scale)</text>')
for i, (name, hand, claude) in enumerate(D):
    y = T + i * RH + (RH - (2 * BH + 2)) / 2; cy = T + i * RH + RH / 2
    a(f'<text x="{L-12}" y="{cy+5:.1f}" font-size="14" text-anchor="end" fill="{INK}">{name}</text>')
    for k, (v, col, who) in enumerate(((hand, BLUE, "hand-written"), (claude, ORANGE, "Claude"))):
        yy = y + k * (BH + 2); x1 = X(v)
        a(f'<rect x="{L+1}" y="{yy:.1f}" width="{x1-L-1:.1f}" height="{BH}" rx="2" fill="{col}"><title>{name}, {who}: {v} ms</title></rect>')
        a(f'<text x="{x1+6:.1f}" y="{yy+BH-1.5:.1f}" font-size="12" fill="{INK}">{fmt(v, k == 1)}</text>')
fn = ["Hand-written: the 32 eastern states with the map in the code, a simple depth-first search, timed as described in the Execution section.",
      "Claude: all 49 regions read from a file, a guided search; each program's own median of 10 runs, printed to two decimals, so the smallest times are approximate.",
      "Java is the pure Java version. Intel Core Ultra 7 256V, December 2026. The gap mixes the effect of the algorithm with the different problem size."]
for k, t in enumerate(fn):
    a(f'<text x="{L-36}" y="{bottom+72+k*18}" font-size="12" fill="{INK2}">{t}</text>')
a('</svg>')
open(out, "w").write("\n".join(s))
