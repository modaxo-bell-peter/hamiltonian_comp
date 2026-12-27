#!/usr/bin/env python3
"""Collect tokens, lines of code and run times for each <language>-claude directory.

Usage: python3 -I tools/collect.py [--time]      (--time also runs each ./run.sh)
Writes results/results.json and prints a markdown table.
"""
import json, os, re, statistics, subprocess, sys
repo = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
THREADS = (1, 8)
SKIP_DIRS = {".idea", "target", "node_modules", "_build", "deps", "bin", "obj", "dist",
             "build", ".build", ".gradle", ".dart_tool", "dist-newstyle", ".scala-build", ".bsp",
             "__pycache__", ".ghc", "untitled", "out", "zig-cache"}
BUILD_FILES = {"makefile", "cmakelists.txt", "pom.xml", "cargo.toml", "cargo.lock", "project.scala",
               "mix.exs", "pubspec.yaml", "pubspec.lock", "package.json", "package-lock.json",
               "tsconfig.json", "build.sbt", "go.mod", "go.sum", "shell.nix", "build.sh"}
BUILD_EXT = (".csproj", ".sln", ".cabal", ".gemspec", ".sh", ".toml", ".yaml", ".yml", ".lock", ".props")
def is_build(path):
    b = os.path.basename(path).lower()
    return b in BUILD_FILES or b.endswith(BUILD_EXT)
def is_test(path):
    p = path.lower(); b = os.path.basename(p)
    return bool(re.search(r"(^|/)(tests?|spec|specs|__tests__)(/|$)", p) or
                re.match(r"(test|spec)([_.]|$)", b) or re.search(r"[_.-]?(test|tests|spec)\.[^/]*$", b))
def is_loader(path):
    return os.path.basename(path).lower().startswith("loader")
def tokens(dirname):
    f = os.path.join(repo, "results", dirname + ".jsonl")
    if not os.path.exists(f): return None
    res, outside = None, []
    for line in open(f):
        try: m = json.loads(line)
        except ValueError: continue
        if m.get("type") == "result": res = m
        if m.get("type") == "assistant":
            for c in m["message"]["content"]:
                if c.get("type") == "tool_use":
                    txt = json.dumps(c["input"])
                    if re.search(r"\.\./(?!problem)|/home/peter-bell/hamiltonian_comp/(?!%s)" % re.escape(dirname), txt):
                        outside.append(txt[:160])
    if not res: return {"error": "no result message"}
    if res.get("is_error"): return {"error": res.get("result", "session failed")[:200]}
    u = res.get("usage", {})
    return {"input": u.get("input_tokens", 0), "output": u.get("output_tokens", 0),
            "cache_write": u.get("cache_creation_input_tokens", 0),
            "cache_read": u.get("cache_read_input_tokens", 0),
            "cost_usd": res.get("total_cost_usd"), "turns": res.get("num_turns"),
            "minutes": round(res.get("duration_ms", 0) / 60000, 1),
            "touched_other_dirs": outside}
def loc(dirname):
    d = os.path.join(repo, dirname)
    out = {"solution": 0, "loader": 0, "tests": 0, "files": []}
    r = subprocess.run(["tokei", "--output", "json", "--exclude", "*.json", "--exclude", "*.md", d],
                       capture_output=True, text=True)
    if r.returncode: return out
    for lang, v in json.loads(r.stdout).items():
        if lang == "Total": continue
        for rep in v.get("reports", []):
            rel = os.path.relpath(rep["name"], d)
            if any(part in SKIP_DIRS for part in rel.split(os.sep)) or lang in ("Shell", "Markdown", "Json"):
                continue
            if is_build(rel): continue
            n = rep["stats"]["code"]
            kind = "tests" if is_test(rel) else "loader" if is_loader(rel) else "solution"
            out[kind] += n; out["files"].append((rel, kind, n))
    return out
def timings(dirname):
    d = os.path.join(repo, dirname)
    if not os.access(os.path.join(d, "run.sh"), os.X_OK): return {"error": "no run.sh"}
    res = {}
    for t in THREADS:
        vals = []
        for _ in range(3):
            r = subprocess.run(["bash", "-c", 'eval "$(mise env -s bash)"; exec ./run.sh "$@"', "run", "--threads", str(t)], cwd=d, capture_output=True, text=True, timeout=1800)
            m = re.search(r"Median time:\s*([\d.]+)\s*ms", r.stdout)
            if m: vals.append(float(m[1]))
        res[str(t)] = round(statistics.median(vals), 2) if vals else None
    return res
if __name__ == "__main__":
    do_time = "--time" in sys.argv
    dirs = sorted(x for x in os.listdir(repo) if x.endswith("-claude") and os.path.isdir(os.path.join(repo, x)))
    results = {}
    for x in dirs:
        results[x] = {"tokens": tokens(x), "loc": loc(x)}
        if do_time: results[x]["ms"] = timings(x)
    json.dump(results, open(os.path.join(repo, "results", "results.json"), "w"), indent=2)
    print("| Language | Output tokens | All tokens | Cost ($) | Solution LOC | Loader LOC | Test LOC |" + (" 1 thread (ms) | %d threads (ms) |" % THREADS[1] if do_time else ""))
    for x, v in results.items():
        t = v["tokens"] or {}
        allt = sum(t.get(k, 0) for k in ("input", "output", "cache_write", "cache_read")) if t and "error" not in t else None
        row = [x[:-7], t.get("output"), allt, t.get("cost_usd"), v["loc"]["solution"], v["loc"]["loader"], v["loc"]["tests"]]
        if do_time: row += [v["ms"].get("1"), v["ms"].get(str(THREADS[1]))] if "error" not in v["ms"] else ["-", "-"]
        print("| " + " | ".join("" if c is None else str(c) for c in row) + " |")
        if t and t.get("touched_other_dirs"): print("  WARNING: %s touched other directories: %s" % (x, t["touched_other_dirs"][:3]))
