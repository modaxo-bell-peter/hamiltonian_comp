#!/usr/bin/env python3
"""Pretty-print a claude stream-json transcript from stdin, one line per message or command.
Used by run_session.sh when VERBOSE=1, or on its own:  tail -f results/x.jsonl | python3 -I tools/watch.py
"""
import sys, json, time
t0 = time.time()
def stamp(): return "[%5.0fs]" % (time.time() - t0)
for line in sys.stdin:
    try: m = json.loads(line)
    except ValueError: continue
    t = m.get("type")
    if t == "assistant":
        for b in m["message"]["content"]:
            if b.get("type") == "text":
                print(f"{stamp()} CLAUDE: {b['text'].strip()}", flush=True)
            elif b.get("type") == "tool_use":
                inp = b["input"]
                body = inp.get("command") or inp.get("file_path") or json.dumps(inp)
                body = body if len(body) < 600 else body[:600] + " ..."
                print(f"{stamp()} {b['name'].upper()}: " + body.replace("\n", "\n          "), flush=True)
    elif t == "user":
        c = m["message"]["content"]
        for b in (c if isinstance(c, list) else []):
            if b.get("type") == "tool_result":
                out = b.get("content")
                if isinstance(out, list): out = " ".join(x.get("text", "") for x in out)
                out = (out or "").strip()
                out = out if len(out) < 400 else out[:400] + " ..."
                print(f"{stamp()}   -> " + out.replace("\n", "\n          "), flush=True)
    elif t == "result":
        u = m.get("usage", {})
        print(f"{stamp()} DONE  error={m.get('is_error')}  output_tokens={u.get('output_tokens')}  cost=${m.get('total_cost_usd')}", flush=True)
