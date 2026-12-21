#!/usr/bin/env python3
"""Compare rule variants on the same seeds. One row per variant, style and hero.

Usage: balance_compare.py OUT_DIR VARIANT [VARIANT ...] --styles=a,b
Each VARIANT is a folder under OUT_DIR holding <style>.jsonl files.
"""
import json, statistics, sys, os
out = sys.argv[1]
variants = [a for a in sys.argv[2:] if not a.startswith("--")]
styles = ["beginner", "beginner_hint", "bot", "careful", "beginner_manual"]
for a in sys.argv[2:]:
    if a.startswith("--styles="):
        styles = a[9:].split(",")
print("| style | hero | variant | ending | no defeat | gave up | defeats/run | mill 1st-try | breakwater 1st-try | median days |")
print("|---|---|---|---|---|---|---|---|---|---|")
for st in styles:
    for hero in ["guardian", "spellcaster"]:
        for v in variants:
            p = os.path.join(out, v, st + ".jsonl")
            if not os.path.exists(p):
                continue
            rs = [json.loads(l) for l in open(p)]
            rs = [r for r in rs if r["hero"] == hero]
            n = len(rs)
            def first(fid):
                f = [b for r in rs for b in r["battles"] if b["id"] == fid and b["attempt"] == 1]
                w = sum(b["outcome"] == "win" for b in f)
                return f"{100*w/len(f):.0f}% of {len(f)}" if f else "-"
            days = [r["day"] for r in rs if r["ending"]]
            print(f"| {st} | {hero} | {v} | {100*sum(r['ending'] for r in rs)/n:.0f}% | "
                  f"{100*sum(r['ending'] and r['defeats']==0 for r in rs)/n:.0f}% | "
                  f"{100*sum(r['stuck'].startswith('gave up') for r in rs)/n:.0f}% | "
                  f"{statistics.mean(r['defeats'] for r in rs):.2f} | {first('lantern_mill')} | {first('lantern_breakwater')} | "
                  f"{statistics.median(days) if days else '-'} |")
