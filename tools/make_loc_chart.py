#!/usr/bin/env python3
"""Draw loc_comparison.svg: for each language, a bar from 0 to the hand-written line count,
continued to Claude's line count.  Usage: python3 -I tools/make_loc_chart.py out.svg
Figures are the two "lines of code" columns in the README (tokei, code lines only)."""
import sys
out = sys.argv[1]
# language: (hand-written lines, Claude's solution lines)
D = {"C++": (217, 187), "C#": (130, 200), "Crystal": (101, 197), "Dart": (114, 206), "Elixir": (96, 174),
     "Go": (113, 204), "Haskell": (96, 173), "Java": (123, 339), "Python": (84, 173), "Ruby": (95, 131),
     "Rust": (122, 320), "Scala": (90, 138), "Typescript": (115, 172)}
rows = sorted(D.items(), key=lambda kv: -kv[1][1])          # longest Claude solution at the top
BLUE, ORANGE, TEAL = "#1c68c8", "#f47230", "#00b894"      # blue darkened from the scatter chart's #257de0 so white labels reach 5.4:1
INK, INK2, GRID, AXIS = "#191919", "#666666", "#e6e6e6", "#b8b8b8"
W, L, R, T = 960, 120, 860, 118
RH, BH = 34, 22
XMAX = 350
H = T + RH * len(rows) + 126
def X(v): return L + v / XMAX * (R - L)
s = []; a = s.append
a(f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}" font-family="Liberation Sans, DejaVu Sans, Arial, sans-serif">')
a('<title>Lines of code: hand-written against Claude-written solutions</title>')
longer = [c - h for h, c in D.values() if c >= h]; shorter = [h - c for h, c in D.values() if c < h]
a(f'<desc>Horizontal bars, one per language. Each bar runs from zero to the length of the hand-written solution; where the solution Claude wrote is longer it continues to Claude\'s length. Claude\'s solution is longer in {len(longer)} languages, by between {min(longer)} and {max(longer)} lines, and shorter in {len(shorter)}, by {", ".join(str(x) for x in shorter)} lines.</desc>')
a(f'<rect width="{W}" height="{H}" fill="#ffffff"/>')
a(f'<text x="{L-36}" y="40" font-size="24" font-weight="700" fill="{INK}">Lines of code: hand-written vs. Claude-written</text>')
a(f'<text x="{L-36}" y="64" font-size="14" fill="{INK2}">The blue part is the length of the hand-written solution; the orange part is how much longer Claude\'s solution is.</text>')
# legend
a(f'<rect x="{L-36}" y="82" width="14" height="14" rx="2" fill="{BLUE}"/><text x="{L-16}" y="94" font-size="14" fill="{INK}">Hand-written solution</text>')
a(f'<rect x="{L+170}" y="82" width="14" height="14" rx="2" fill="{ORANGE}"/><text x="{L+190}" y="94" font-size="14" fill="{INK}">Extra lines in Claude\'s solution</text>')
if shorter:
    a(f'<rect x="{L+420}" y="82" width="14" height="14" rx="2" fill="{TEAL}"/><text x="{L+440}" y="94" font-size="14" fill="{INK}">Hand-written lines Claude\'s solution did without</text>')
bottom = T + RH * len(rows)
for v in range(0, XMAX + 1, 50):
    x = X(v)
    a(f'<line x1="{x:.1f}" y1="{T-4}" x2="{x:.1f}" y2="{bottom}" stroke="{GRID if v else AXIS}" stroke-width="1"/>')
    a(f'<text x="{x:.1f}" y="{bottom+20}" font-size="13" text-anchor="middle" fill="{INK2}">{v}</text>')
a(f'<text x="{(L+R)/2:.0f}" y="{bottom+44}" font-size="14" text-anchor="middle" fill="{INK}">Lines of code (tokei, code lines only)</text>')
for i, (name, (hand, claude)) in enumerate(rows):
    y = T + i * RH + (RH - BH) / 2; cy = y + BH / 2
    a(f'<text x="{L-12}" y="{cy+5:.1f}" font-size="14" text-anchor="end" fill="{INK}">{name}</text>')
    x0, x1, x2 = X(0), X(hand), X(claude)
    if claude >= hand:
        a(f'<rect x="{x0:.1f}" y="{y:.1f}" width="{x1-x0-1:.1f}" height="{BH}" fill="{BLUE}"><title>{name}: hand-written {hand} lines</title></rect>')
        r = 4                                                 # rounded data end on the right only
        a(f'<path d="M{x1+1:.1f} {y:.1f} H{x2-r:.1f} Q{x2:.1f} {y:.1f} {x2:.1f} {y+r:.1f} V{y+BH-r:.1f} Q{x2:.1f} {y+BH:.1f} {x2-r:.1f} {y+BH:.1f} H{x1+1:.1f} Z" fill="{ORANGE}"><title>{name}: Claude {claude} lines (+{claude-hand})</title></path>')
        a(f'<text x="{x1-8:.1f}" y="{cy+5:.1f}" font-size="13" font-weight="700" text-anchor="end" fill="#ffffff">{hand}</text>')
        a(f'<text x="{x2+8:.1f}" y="{cy+5:.1f}" font-size="13" fill="{INK}"><tspan font-weight="700">{claude}</tspan><tspan fill="{INK2}">  (+{claude-hand})</tspan></text>')
    else:                                                     # Claude's is shorter: blue to Claude's length, teal on to the hand-written length
        a(f'<rect x="{x0:.1f}" y="{y:.1f}" width="{x2-x0-1:.1f}" height="{BH}" fill="{BLUE}"><title>{name}: Claude {claude} lines</title></rect>')
        r = 4
        a(f'<path d="M{x2+1:.1f} {y:.1f} H{x1-r:.1f} Q{x1:.1f} {y:.1f} {x1:.1f} {y+r:.1f} V{y+BH-r:.1f} Q{x1:.1f} {y+BH:.1f} {x1-r:.1f} {y+BH:.1f} H{x2+1:.1f} Z" fill="{TEAL}"><title>{name}: hand-written {hand} lines ({hand-claude} more than Claude)</title></path>')
        a(f'<text x="{x1-8:.1f}" y="{cy+5:.1f}" font-size="13" font-weight="700" text-anchor="end" fill="{INK}">{hand}</text>')
        a(f'<text x="{x1+8:.1f}" y="{cy+5:.1f}" font-size="13" fill="{INK}"><tspan font-weight="700">{claude}</tspan><tspan fill="{INK2}">  (\u2212{hand-claude})</tspan></text>')
fn = ["Hand-written: the 32-state problem with the map in the code, and no file loading, tests or threading.",
      "Claude: all 49 regions, reading the map from a file, with a command line. Its counts leave out the JSON loader, tests and build files.",
      "Java is the pure Java version. In the C++ row, the number in the teal part is the hand-written length. December 2026."]
for k, t in enumerate(fn):
    a(f'<text x="{L-36}" y="{bottom+72+k*18}" font-size="12" fill="{INK2}">{t}</text>')
a('</svg>')
open(out, "w").write("\n".join(s))
