#!/usr/bin/env python3
"""Reads playtesters' play data (Settings > "Copy play data", one pasted JSON per file) and suggests
the numbers that are still guesses: the Voyage pars, the speed medal factors, each sector's points
medals, the Drift lap par (Sim.LAP_PAR) and the Drift points medals (Medals.DRIFT_POINTS). It also
says how often each tester came back, for the "do 5 playtesters replay unprompted" check.

    python3 tools/playtest_report.py data/*.json > report.md
    python3 tools/playtest_report.py --selftest

Each suggestion is a percentile of real runs (the TARGETS below), so it reads as "about this share
of clears beats par". Change a target and rerun rather than hand-editing a number. The play area
size (sim.W x sim.H) changes the game, so runs are grouped by it and a mix is flagged.
Only standard library; reads the current marks from scripts/*.gd to compare.
"""
import json
import math
import os
import random
import re
import sys
from collections import defaultdict
from datetime import datetime, timezone

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)

# Share of runs that should beat each mark.
TARGETS = {
    "par": 0.60,  # Voyage par star: 60% of clears beat par
    "speed_silver": 0.30,  # speed medals: share of clears under each mark
    "speed_gold": 0.10,
    "points": (0.50, 0.20, 0.05),  # sector points medals (bronze, silver, gold): share of clears at or over
    "lap_par": 0.30,  # Drift speed star: 30% of laps
    "drift": (0.50, 0.15, 0.03),  # Drift points medals: share of Drift runs at or over
}
MIN_SAMPLES = 8  # fewer runs than this: shown, but marked too few to trust


def pct(values, q):
    """The q-quantile (0..1) of values, linear between points."""
    v = sorted(values)
    if not v:
        return None
    i = q * (len(v) - 1)
    lo, hi = math.floor(i), math.ceil(i)
    return v[lo] + (v[hi] - v[lo]) * (i - lo)


def share(values, test):
    return sum(1 for x in values if test(x)) / len(values) if values else 0.0


def round5(x):
    return int(round(x / 5.0)) * 5


def current_marks():
    """Today's numbers from the game's source, to compare against."""
    out = {"pars": {}, "points": {}, "lap_par": None, "drift": None, "speed_factors": None}
    voyage = open(os.path.join(ROOT, "scripts", "voyage.gd")).read()
    for m in re.finditer(r'"id": "(\d-\d)".*?"par": ([\d.]+), "points": \[([\d, ]+)\]', voyage, re.S):
        out["pars"][m.group(1)] = float(m.group(2))
        out["points"][m.group(1)] = [int(x) for x in m.group(3).split(",")]
    sim = open(os.path.join(ROOT, "scripts", "sim.gd")).read()
    m = re.search(r"const LAP_PAR := ([\d.]+)", sim)
    out["lap_par"] = float(m.group(1)) if m else None
    medals = open(os.path.join(ROOT, "scripts", "medals.gd")).read()
    m = re.search(r"DRIFT_POINTS: Array\[int\] = \[([\d, ]+)\]", medals)
    out["drift"] = [int(x) for x in m.group(1).split(",")] if m else None
    m = re.search(r"SPEED_FACTORS: Array\[float\] = \[([\d., ]+)\]", medals)
    out["speed_factors"] = [float(x) for x in m.group(1).split(",")] if m else None
    return out


def load(paths):
    """Every tester's export; a file may hold several pasted exports, one per line."""
    players = {}
    for p in paths:
        text = open(p, encoding="utf-8").read().strip()
        chunks = [text] if text.startswith("{") and text.count('"player"') <= 1 else \
            [ln for ln in text.splitlines() if ln.strip().startswith("{")]
        for c in chunks:
            d = json.loads(c)
            pid = d.get("player", os.path.basename(p))
            old = players.get(pid)
            # a later export of the same phone holds everything the earlier one did
            if old is None or len(d.get("runs", [])) >= len(old.get("runs", [])):
                players[pid] = d
    return players


def day(t):
    return datetime.fromtimestamp(int(t), timezone.utc).strftime("%Y-%m-%d")


def report(players, cur):
    L = []
    w = L.append
    runs = [dict(r, player=pid) for pid, d in players.items() for r in d.get("runs", [])]
    w("# Perigee playtest report\n")
    w(f"{len(players)} testers, {len(runs)} runs.\n")

    # --- coming back ---
    w("## Do testers come back?\n")
    w("| Tester | Sessions | Days played | First day | Last day | Runs | Came back on another day |")
    w("|---|---|---|---|---|---|---|")
    back = 0
    for pid, d in players.items():
        ses = d.get("sessions", [])
        days = sorted({day(s["t"]) for s in ses} | {day(r["t"]) for r in d.get("runs", [])})
        came = len(days) >= 2
        back += came
        w(f"| {pid} | {len(ses)} | {len(days)} | {days[0] if days else '-'} | {days[-1] if days else '-'} "
          f"| {len(d.get('runs', []))} | {'yes' if came else 'no'} |")
    w(f"\n{back} of {len(players)} played on more than one day. The data can't tell a nudge from a "
      "free return: ask testers whether anyone reminded them.\n")

    sizes = defaultdict(int)
    for r in runs:
        sizes[(r.get("w"), r.get("h"))] += 1
    w("## Play area sizes\n")
    w(", ".join(f"{a}x{b}: {n} runs" for (a, b), n in sorted(sizes.items(), key=lambda x: -x[1])) + "\n")
    if len(sizes) > 1:
        w("More than one size: a taller play area is easier, so if the fixed play area has shipped, "
          "use only runs from builds that have it.\n")

    def few(n):
        return " (too few to trust)" if n < MIN_SAMPLES else ""

    # --- Voyage ---
    w("## Voyage\n")
    w(f"Par = time {int(TARGETS['par'] * 100)}% of clears beat. Points medals = score that "
      f"{', '.join(str(int(x * 100)) + '%' for x in TARGETS['points'])} of clears reach.\n")
    w("| Level | Tries | Clears | Clear rate | Median clear | Par now | Beat par now | Suggested par "
      "| Points now | Suggested points |")
    w("|---|---|---|---|---|---|---|---|---|---|")
    by_sec = defaultdict(list)
    for r in runs:
        if r.get("mode") == "voyage" and r.get("sector"):
            by_sec[r["sector"]].append(r)
    speed_ratios = []
    for sec in sorted(by_sec, key=lambda s: [int(x) for x in s.split("-")]):
        rs = by_sec[sec]
        clears = [r for r in rs if r["out"] == "clear"]
        times = [float(r["time"]) for r in clears]
        scores = [int(r["score"]) for r in clears]
        par = cur["pars"].get(sec)
        sug_par = math.ceil(pct(times, TARGETS["par"])) if times else None
        if sug_par:
            speed_ratios += [t / sug_par for t in times]
        sug_pts = [round5(pct(scores, 1 - q)) for q in TARGETS["points"]] if scores else None
        w(f"| {sec} | {len(rs)} | {len(clears)} | {share(rs, lambda r: r['out'] == 'clear'):.0%} "
          f"| {pct(times, 0.5) or 0:.1f} s | {par:.0f} s | {share(times, lambda t: t <= par):.0%} "
          f"| {sug_par or '-'} s{few(len(clears))} | {cur['points'].get(sec)} | {sug_pts or '-'} |")
    if speed_ratios:
        s = pct(speed_ratios, TARGETS["speed_silver"])
        g = pct(speed_ratios, TARGETS["speed_gold"])
        w(f"\nSpeed medal factors (Medals.SPEED_FACTORS, fraction of par), pooled over all levels: "
          f"now {cur['speed_factors']}, suggested [1.0, {math.floor(s * 100) / 100}, {math.floor(g * 100) / 100}]"
          f"{few(len(speed_ratios))}.\n")
    quits = share([r for r in runs if r.get("mode") == "voyage"], lambda r: r["out"] == "quit")
    w(f"Voyage runs left from pause: {quits:.0%}.\n")

    # --- Drift ---
    drift = [r for r in runs if r.get("mode") == "endless"]
    w("## Drift\n")
    laps = [float(t) for r in drift for t in r.get("laps", [])]
    lp = cur["lap_par"]
    if laps:
        sug = math.ceil(pct(laps, TARGETS["lap_par"]))
        w(f"{len(laps)} laps of 10 moons. Median {pct(laps, 0.5):.1f} s, fastest {min(laps):.1f} s. "
          f"Lap par now {lp:.0f} s, beaten by {share(laps, lambda t: t <= lp):.0%} of laps. "
          f"Suggested Sim.LAP_PAR: {sug} s ({int(TARGETS['lap_par'] * 100)}% of laps){few(len(laps))}.\n")
    else:
        w("No finished laps yet.\n")
    scores = [int(r["score"]) for r in drift]
    if scores:
        sug = [round5(pct(scores, 1 - q)) for q in TARGETS["drift"]]
        now = cur["drift"]
        w(f"{len(drift)} Drift runs. Median score {pct(scores, 0.5):.0f}, best {max(scores)}. "
          f"Medals now {now}, reached by "
          f"{', '.join(f'{share(scores, lambda x, m=m: x >= m):.0%}' for m in now)} of runs. "
          f"Suggested Medals.DRIFT_POINTS: {sug}{few(len(drift))}.\n")
        moons = [int(r["moons"]) for r in drift]
        w(f"Moons reached: median {pct(moons, 0.5):.0f}, best {max(moons)}. "
          f"Deaths: {', '.join(f'{k} {v}' for k, v in sorted(_count(r['why'] for r in drift if r['out'] == 'over').items()))}.\n")
        aim = share(drift, lambda r: r.get("aim"))
        w(f"Aim guide on in {aim:.0%} of Drift runs.\n")
    else:
        w("No Drift runs yet.\n")
    return "\n".join(L)


def _count(xs):
    c = defaultdict(int)
    for x in xs:
        c[x or "?"] += 1
    return c


def fake_players(n=5, seed=1):
    """Made-up testers, only for --selftest."""
    rnd = random.Random(seed)
    cur = current_marks()
    out = []
    t0 = 1796000000
    for p in range(n):
        d = {"v": 1, "player": f"{p:08x}", "sessions": [], "runs": []}
        skill = rnd.uniform(0.8, 1.3)
        for dd in range(rnd.randint(1, 4)):
            t = t0 + dd * 86400 + p * 600
            d["sessions"].append({"t": t, "build": 1100})
            for i in range(rnd.randint(4, 12)):
                t += 40
                if rnd.random() < 0.5:
                    laps = [rnd.gauss(17.5, 2.5) * skill for _ in range(rnd.randint(0, 4))]
                    d["runs"].append({"t": t, "mode": "endless", "sector": "", "out": "over",
                                      "why": rnd.choice(["Ran out of fuel", "Drifted off into the dark"]),
                                      "time": sum(laps) + 5, "score": int(rnd.expovariate(1 / 250) / skill),
                                      "moons": len(laps) * 10 + 4, "perigees": 3, "leaps": 1, "combo": 6,
                                      "sparks": 2, "laps": laps, "aim": rnd.random() < 0.2, "w": 400, "h": 700, "seed": i})
                else:
                    sec = rnd.choice(sorted(cur["pars"]))
                    ok = rnd.random() < 0.6
                    d["runs"].append({"t": t, "mode": "voyage", "sector": sec, "out": "clear" if ok else "over",
                                      "why": "" if ok else "Ran out of fuel",
                                      "time": cur["pars"][sec] * rnd.uniform(0.75, 1.3) * skill,
                                      "score": int(rnd.uniform(30, 160) / skill), "moons": 12, "perigees": 3,
                                      "leaps": 0, "combo": 4, "sparks": 3, "laps": [], "aim": False,
                                      "w": 400, "h": 700, "seed": 1})
        out.append(d)
    return out


def main(argv):
    if argv[1:] == ["--selftest"]:
        players = {d["player"]: d for d in fake_players()}
        text = report(players, current_marks())
        assert "Suggested Sim.LAP_PAR" in text and "Suggested par" in text and "Came back" in text, text
        print(text)
        print("PLAYTEST REPORT DONE")
        return 0
    if len(argv) < 2:
        print(__doc__)
        return 2
    print(report(load(argv[1:]), current_marks()))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
