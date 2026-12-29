#!/usr/bin/env python3
"""Build publish/article.html and publish/images/*.png from README.md, for pasting into a LinkedIn
(or Medium) article editor, which understands rendered rich text but not Markdown.

 - headings, paragraphs, bullet lists, bold, inline code and links become plain HTML;
 - every Markdown table becomes a PNG (LinkedIn has no tables) and is shown in place;
 - every chart image is copied into publish/images/ with a numbered name, in reading order;
 - a relative link to a file in the repository becomes a full GitHub URL.

Usage: python3 -I tools/make_article.py       (needs google-chrome and Pillow)
Open publish/article.html in a browser, select all, copy, and paste into the article editor, then
upload each image from publish/images/ where the page shows its file name.
"""
import html, os, re, shutil, subprocess, sys, tempfile
from PIL import Image, ImageChops

repo = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
out = os.path.join(repo, "publish"); img_dir = os.path.join(out, "images")
GITHUB = "https://github.com/modaxo-bell-peter/hamiltonian_comp/blob/master/"
TABLE_ALT = ["Table: the language and tool versions used",
             "Table: execution time and lines of code for the hand-written solutions",
             "Table: tokens, cost, lines of code and run time for the Claude-written solutions"]
TABLE_NAME = ["versions_table", "hand_written_results_table", "claude_results_table"]

def inline(text):
    codes = []
    def keep(m): codes.append(m.group(1)); return "\0%d\0" % (len(codes) - 1)
    text = re.sub(r"`([^`]+)`", keep, text)
    text = html.escape(text, quote=False)
    text = re.sub(r"\*\*(.+?)\*\*", r"<strong>\1</strong>", text)
    def link(m):
        url = m.group(2)
        if not re.match(r"[a-z]+://", url): url = GITHUB + url
        return '<a href="%s">%s</a>' % (html.escape(url, quote=True), m.group(1))
    text = re.sub(r"\[([^\]]+)\]\(([^)]+)\)", link, text)
    return re.sub(r"\0(\d+)\0", lambda m: "<code>%s</code>" % html.escape(codes[int(m.group(1))], quote=False), text)

def parse_table(lines):
    rows = [[c.strip() for c in l.strip().strip("|").split("|")] for l in lines]
    align = ["right" if c.endswith(":") and not c.startswith(":") else "left" for c in rows[1]]
    return rows[0], rows[2:], align

def table_html(header, body, align):
    th = "".join('<th style="text-align:%s">%s</th>' % (a, inline(c)) for c, a in zip(header, align))
    trs = "".join("<tr>%s</tr>" % "".join('<td style="text-align:%s">%s</td>' % (a, inline(c))
                  for c, a in zip(r, align)) for r in body)
    return "<table><thead><tr>%s</tr></thead><tbody>%s</tbody></table>" % (th, trs)

TABLE_CSS = """body{margin:0;padding:24px;background:#fff;font-family:'Liberation Sans','DejaVu Sans',Arial,sans-serif;color:#191919}
table{border-collapse:collapse;font-size:16px}
th,td{padding:9px 16px;border-bottom:1px solid #e0e0e0}
th{border-bottom:2px solid #b8b8b8;font-weight:700;white-space:nowrap}
td{vertical-align:top} td:first-child{white-space:nowrap} code{font-family:'Liberation Mono','DejaVu Sans Mono',monospace;font-size:14px}
tr:last-child td{border-bottom:2px solid #b8b8b8}"""

def render_table_png(header, body, align, path):
    page = "<!DOCTYPE html><meta charset=utf-8><style>%s</style>%s" % (TABLE_CSS, table_html(header, body, align))
    with tempfile.TemporaryDirectory() as d:
        src = os.path.join(d, "t.html"); png = os.path.join(d, "t.png")
        open(src, "w").write(page)
        subprocess.run(["google-chrome", "--headless", "--disable-gpu", "--no-sandbox", "--hide-scrollbars",
                        "--force-device-scale-factor=2", "--window-size=1100,1400", "--screenshot=" + png,
                        "file://" + src], check=True, capture_output=True)
        im = Image.open(png).convert("RGB")
        box = ImageChops.difference(im, Image.new("RGB", im.size, "white")).getbbox()
        pad = 24
        im.crop((max(box[0] - pad, 0), max(box[1] - pad, 0), min(box[2] + pad, im.width), min(box[3] + pad, im.height))).save(path)

def build():
    shutil.rmtree(out, ignore_errors=True); os.makedirs(img_dir)
    lines = open(os.path.join(repo, "README.md")).read().split("\n")
    body, n_img, n_tab, i = [], 0, 0, 0
    def figure(src, alt, kind):
        nonlocal n_img
        n_img += 1
        name = "%02d_%s.png" % (n_img, kind)
        return '<figure data-file="images/%s"><img src="images/%s" alt="%s"></figure>' % (name, name, html.escape(alt, quote=True)), name
    para = []
    def flush():
        if para: body.append("<p>%s</p>" % inline(" ".join(s.strip() for s in para))); para.clear()
    while i < len(lines):
        l = lines[i]
        if not l.strip(): flush(); i += 1; continue
        m = re.match(r"(#{1,3}) (.*)", l)
        if m:
            flush(); level = len(m.group(1)) + 1
            body.append("<h%d>%s</h%d>" % (level, inline(m.group(2).strip()), level)); i += 1; continue
        if l.startswith("|"):
            flush(); j = i
            while j < len(lines) and lines[j].startswith("|"): j += 1
            header, rows, align = parse_table(lines[i:j])
            fig, name = figure(None, TABLE_ALT[n_tab], TABLE_NAME[n_tab])
            render_table_png(header, rows, align, os.path.join(img_dir, name)); body.append(fig); n_tab += 1; i = j; continue
        m = re.match(r"!\[([^\]]*)\]\(([^)]+)\)\s*$", l)
        if m:
            flush(); src = os.path.join(repo, m.group(2))
            fig, name = figure(src, m.group(1), os.path.splitext(os.path.basename(m.group(2)))[0])
            shutil.copy(src, os.path.join(img_dir, name)); body.append(fig); i += 1; continue
        if l.startswith("- "):
            flush(); items = []
            while i < len(lines) and (lines[i].startswith("- ") or (lines[i].startswith("  ") and items)):
                if lines[i].startswith("- "): items.append([lines[i][2:].strip()])
                else: items[-1].append(lines[i].strip())
                i += 1
            body.append("<ul>%s</ul>" % "".join("<li>%s</li>" % inline(" ".join(it)) for it in items)); continue
        para.append(l); i += 1
    flush()
    css = """body{max-width:720px;margin:48px auto;padding:0 20px;font:18px/1.6 Georgia,'Liberation Serif',serif;color:#191919}
body::before{content:"To publish: select all (Ctrl+A), copy, and paste into the article editor. Then upload each image from the images folder where its file name is shown. This banner is not copied.";display:block;background:#fff4d6;border:1px solid #e6c36a;padding:10px 14px;margin-bottom:32px;font:14px/1.4 sans-serif}
h2{font-size:28px;margin:40px 0 12px} h3{font-size:22px;margin:32px 0 8px}
code{font-family:'Liberation Mono',monospace;font-size:.9em;background:#f3f3f3;padding:1px 4px;border-radius:3px}
figure{margin:24px 0;text-align:center} figure img{max-width:100%;height:auto;border:1px solid #eee}
figure::after{content:"upload: " attr(data-file);display:block;font:12px sans-serif;color:#8a6d00;margin-top:4px}"""
    open(os.path.join(out, "article.html"), "w").write(
        "<!DOCTYPE html>\n<html lang=en><head><meta charset=utf-8><title>Performance versus Clarity</title>\n<style>%s</style></head>\n<body>\n%s\n</body></html>\n" % (css, "\n".join(body)))
    print("wrote", out, "-", n_img, "images,", sum(1 for b in body if b.startswith("<h")), "headings")

if __name__ == "__main__": build()
