#!/usr/bin/env python3
"""Summarise balance playtest runs written by tests/balance_run.gd.

Usage:
    python3 balance_report.py RUNS.jsonl [RUNS.jsonl ...] [--by=style,hero,companion]

Prints three Markdown tables:
  1. Outcome per group: how many runs reach the ending, how many lose no fight,
     how many fights are lost, and how long the campaign takes.
  2. Losses per fight and hero: where players lose and why.
  3. First-attempt win rate per fight, which shows the unfair encounters.

A "defeat" is one lost battle. The game restores the checkpoint after a
defeat, so a run can still reach the ending. A run that "gives up" lost the
same fight max_attempts times in a row (8 by default) and counts as stuck.
"""
import json
import statistics
import sys
from collections import defaultdict

FIGHTS = ["glade_wisps", "sawmill_camp", "quarry_camp", "lantern_market", "bridge_sentries", "mill_drakes",
          "lantern_mill", "foundry_camp", "moth_guard", "harbour_storm", "lantern_breakwater"]


def load(paths):
    runs = []
    for p in paths:
        with open(p) as f:
            runs.extend(json.loads(line) for line in f if line.strip())
    return runs


def pct(n, d):
    return f"{100 * n / d:.0f}%" if d else "-"


def outcome_table(runs, keys):
    groups = defaultdict(list)
    for r in runs:
        groups[tuple(r[k] for k in keys)].append(r)
    head = keys + ["runs", "ending", "no defeat", "gave up", "defeats/run", "max defeats",
                   "days (median)", "battles", "steps", "troops called"]
    print("| " + " | ".join(head) + " |")
    print("|" + "---|" * len(head))
    for g in sorted(groups):
        rs = groups[g]
        n = len(rs)
        ending = sum(r["ending"] for r in rs)
        clean = sum(r["ending"] and r["defeats"] == 0 for r in rs)
        gave = sum(r["stuck"].startswith("gave up") for r in rs)
        d = [r["defeats"] for r in rs]
        days = [r["day"] for r in rs if r["ending"]]
        cells = list(g) + [n, pct(ending, n), pct(clean, n), pct(gave, n),
                           f"{statistics.mean(d):.2f}", max(d),
                           statistics.median(days) if days else "-",
                           f"{statistics.mean(len(r['battles']) for r in rs):.1f}",
                           f"{statistics.mean(r['steps'] for r in rs):.0f}",
                           f"{statistics.mean(r['troops_called'] for r in rs):.1f}"]
        print("| " + " | ".join(str(c) for c in cells) + " |")
    other = [r for r in runs if not r["ending"] and not r["stuck"].startswith("gave up")]
    if other:
        print("\nStuck for another reason:")
        for r in other:
            print(f"- {r['style']} {r['hero']}/{r['companion']} seed {r['seed']}: {r['stuck']}")


def fight_table(runs, keys):
    print("| " + " | ".join(keys) + " | fight | attempts | first-try wins | losses | moths fell | median army HP at first try | enemy HP |")
    print("|" + "---|" * (len(keys) + 7))
    groups = defaultdict(lambda: defaultdict(list))
    for r in runs:
        for b in r["battles"]:
            groups[tuple(r[k] for k in keys)][b["id"]].append(b)
    for g in sorted(groups):
        for fid in FIGHTS:
            bs = groups[g].get(fid, [])
            if not bs:
                continue
            first = [b for b in bs if b["attempt"] == 1]
            wins1 = sum(b["outcome"] == "win" for b in first)
            losses = [b for b in bs if b["outcome"] != "win"]
            moths = sum(b["cause"] == "moths_fell" for b in losses)
            hp = statistics.median(b["army_hp"] for b in first) if first else "-"
            print("| " + " | ".join(str(x) for x in g) +
                  f" | {fid} | {len(bs)} | {wins1}/{len(first)} ({pct(wins1, len(first))}) | {len(losses)} | {moths} | {hp} | {bs[0]['enemy_hp']} |")


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    keys = ["style", "hero", "companion"]
    for a in sys.argv[1:]:
        if a.startswith("--by="):
            keys = a[5:].split(",")
    runs = load(args)
    print(f"{len(runs)} runs\n")
    print("## Outcome\n")
    outcome_table(runs, keys)
    print("\n## Fights\n")
    fight_table(runs, keys)


if __name__ == "__main__":
    main()
