#!/usr/bin/env python3
"""Analyse des traces de BotTrace (--bot-trace) : repère les allers-retours des bots.

Usage : tools/bot_trace_analyze.py trace.csv [trace2.csv ...] [--episodes=N] [--why=farm]

Un « demi-tour » : le héros marche dans une direction puis repart dans le sens opposé
(angle > 120°) en moins de WINDOW secondes. Un « épisode » : au moins MIN_FLIPS demi-tours
en EPISODE_SPAN secondes sans s'éloigner de plus de EPISODE_RADIUS mètres (il piétine).
On compte les demi-tours par transition de décision (why avant -> why après) pour désigner
la branche de l'IA en cause.
"""
import csv
import math
import sys
from collections import Counter, defaultdict

CHUNK = 0.3  # s : durée d'un pas de mesure de la direction
MIN_STEP = 0.25  # m parcourus sur un pas pour qu'il compte comme un déplacement
FLIP_DOT = -0.5  # cos(120°)
EPISODE_SPAN = 6.0
EPISODE_RADIUS = 6.0
MIN_FLIPS = 3


def load(path):
    by_hero = defaultdict(list)
    with open(path) as f:
        for r in csv.DictReader(f):
            for k in ("t", "x", "z", "gx", "gz", "tx", "tz", "hp"):
                r[k] = float(r[k])
            for k in ("moving", "busy", "dead", "recall", "retreat"):
                r[k] = int(r[k])
            by_hero[r["hero"]].append(r)
    return by_hero


def flips_of(rows):
    """Liste des demi-tours : (t, ligne avant, ligne après, x, z)."""
    out = []
    step = max(1, round(CHUNK / 0.1))
    prev_dir = None
    prev_row = None
    for i in range(step, len(rows), step):
        a, b = rows[i - step], rows[i]
        if a["dead"] or b["dead"] or b["t"] - a["t"] > CHUNK * 2:
            prev_dir = None
            continue
        dx, dz = b["x"] - a["x"], b["z"] - a["z"]
        d = math.hypot(dx, dz)
        if d < MIN_STEP:
            continue  # immobile (attaque, sort) : la direction précédente reste la référence
        cur = (dx / d, dz / d)
        if prev_dir is not None and cur[0] * prev_dir[0] + cur[1] * prev_dir[1] < FLIP_DOT and b["t"] - prev_row["t"] < 2.0:
            out.append((b["t"], prev_row, b, b["x"], b["z"]))
        prev_dir = cur
        prev_row = b
    return out


def episodes_of(hero, rows, flips):
    eps = []
    i = 0
    while i < len(flips):
        j = i
        while j + 1 < len(flips) and flips[j + 1][0] - flips[i][0] <= EPISODE_SPAN:
            j += 1
        group = flips[i:j + 1]
        if len(group) >= MIN_FLIPS:
            cx = sum(f[3] for f in group) / len(group)
            cz = sum(f[4] for f in group) / len(group)
            if max(math.hypot(f[3] - cx, f[4] - cz) for f in group) <= EPISODE_RADIUS:
                t0, t1 = group[0][0] - 1.0, group[-1][0] + 0.5
                span = [r for r in rows if t0 <= r["t"] <= t1]
                eps.append({"hero": hero, "t0": t0, "t1": t1, "n": len(group), "x": cx, "z": cz, "rows": span})
                i = j + 1
                continue
        i += 1
    return eps


def describe(ep):
    seq = []
    for r in ep["rows"]:
        tag = "%s/%s%s" % (r["why"] or "-", r["target"] or "-", "/R" if r["retreat"] else "")
        if not seq or seq[-1][0] != tag:
            seq.append([tag, r["t"]])
    lines = ["%s  t=%.1f-%.1f  %d demi-tours autour de (%.0f, %.0f)  voie %s" % (
        ep["hero"], ep["t0"], ep["t1"], ep["n"], ep["x"], ep["z"], ep["rows"][0]["lane"])]
    lines.append("    décisions : " + "  ".join("%.1f:%s" % (t, tag) for tag, t in seq[:24]))
    goals = []
    for r in ep["rows"]:
        g = (round(r["gx"]), round(r["gz"]))
        if r["moving"] and (not goals or goals[-1][1] != g):
            goals.append((r["t"], g))
    lines.append("    destinations : " + "  ".join("%.1f:(%d,%d)" % (t, g[0], g[1]) for t, g in goals[:16]))
    return "\n".join(lines)


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    show = 12
    only = ""
    for a in sys.argv[1:]:
        if a.startswith("--episodes="):
            show = int(a.split("=")[1])
        elif a.startswith("--why="):
            only = a.split("=")[1]
    trans = Counter()
    per_why = Counter()
    moving_time = Counter()
    all_eps = []
    total_flips = 0
    total_minutes = 0.0
    for path in args:
        heroes = load(path)
        for hero, rows in heroes.items():
            if rows:
                total_minutes += (rows[-1]["t"] - rows[0]["t"]) / 60.0
            for r in rows:
                if r["moving"] and not r["dead"]:
                    moving_time[r["why"] or "-"] += 0.1
            fl = flips_of(rows)
            total_flips += len(fl)
            for _, a, b, _, _ in fl:
                trans["%s -> %s" % (a["why"] or "-", b["why"] or "-")] += 1
                per_why[b["why"] or "-"] += 1
            all_eps += episodes_of(hero, rows, fl)
    print("== %d demi-tours sur %.0f minutes-héros (%.1f par minute)" % (total_flips, total_minutes, total_flips / max(total_minutes, 0.01)))
    print("\n== Demi-tours par transition de décision (avant -> après)")
    for k, n in trans.most_common(20):
        print("  %5d  %s" % (n, k))
    print("\n== Demi-tours par minute de marche, selon la décision en cours")
    for k, n in per_why.most_common():
        print("  %-10s %5d demi-tours / %6.1f min de marche = %5.1f /min" % (k, n, moving_time[k] / 60, n / max(moving_time[k] / 60, 0.01)))
    all_eps.sort(key=lambda e: -e["n"])
    print("\n== %d épisodes de piétinement (>= %d demi-tours en %.0f s, rayon %.0f m)" % (len(all_eps), MIN_FLIPS, EPISODE_SPAN, EPISODE_RADIUS))
    cause = Counter()
    for ep in all_eps:
        cause[Counter(r["why"] or "-" for r in ep["rows"]).most_common(1)[0][0]] += 1
    print("   décision dominante : " + ", ".join("%s %d" % kv for kv in cause.most_common()))
    if only:
        all_eps = [e for e in all_eps if Counter(r["why"] or "-" for r in e["rows"]).most_common(1)[0][0] == only]
    for ep in all_eps[:show]:
        print(describe(ep))


if __name__ == "__main__":
    main()
