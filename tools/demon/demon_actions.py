"""Poses clés des animations du Démon de feu (30 images par seconde).

Conventions : voir tools/golem/golem_actions.py (x gauche, y arrière, z haut ; pour un bras baissé,
rx < 0 le balance vers l'avant ; les valeurs d'un côté droit se donnent comme pour le gauche).
L'épée prolonge le poing droit vers l'avant ; plier le coude (« la » rz < 0) en relève la pointe.
"""

import math

from golem_actions import P, _run

B = "BEZIER"
HIT = "QUAD:EASE_IN"

# Posture de garde : jambes écartées, buste en avant, épée basse.
N = {
    "hips": ((4, 0, -6), (0, 0.04, -0.13)), "spine": (8, 0, 2), "chest": (8, 0, 4), "head": (-16, 0, 0),
    "uaL": (0, 50, -14), "uaR": (0, 54, -14), "laL": (0, 0, -52), "laR": (0, 0, -30),
    "wr": (0, 0, 0), "hdL": (0, 0, -8), "hdR": (0, 0, 0),
    "ik": ((0, 0, 14), (0.14, 0, 0)), "pole": ((0, 0, 0), (0.25, 0, 0)), "to": (0, 0, 0),
    "root": ((0, 0, 0), (0, 0, 0)),
}

ACTIONS = {}

ACTIONS["Idle"] = {"loop": True, "keys": [
    (0, N, B),
    (24, {"head": (-15, 0, 7)}, B),
    (36, {"hips": ((5, 0, -6), (0, 0.04, -0.18)), "chest": (11, 0, 4), "uaL": (0, 54, -14), "uaR": (0, 58, -14),
          "laR": (0, 0, -36)}, B),
    (54, {"head": (-15, 0, -6)}, B),
    (72, N, B),
]}

# Course : foulée du Golem, le bras de l'épée garde la lame devant lui.
ACTIONS["Run"] = _run()
for _f, _pose, _e in ACTIONS["Run"]["keys"]:
    _c = _pose["uaL"][0] / 32.0
    _pose["uaR"] = (-14 * _c, 52, -14)
    _pose["laR"] = (0, 0, -50 - 6 * _c)
    _pose["hdR"] = (0, 0, 0)
    _pose["hdL"] = _pose.pop("hd")

# Attaque : l'épée s'abat de haut en bas (impact à l'image 11).
_UP = {"hips": ((-2, 0, -10), (0, 0.10, -0.06)), "spine": (-4, 0, -8), "chest": (-6, 0, -18), "head": (-12, 0, 22),
       "uaR": (-128, 0, -84), "laR": (0, 0, -60), "uaL": (-10, 38, -40), "laL": (0, 0, -62)}
_DOWN = {"hips": ((8, 0, 10), (0, -0.20, -0.24)), "spine": (14, 0, 8), "chest": (12, 0, 20), "head": (-28, 0, -20),
         "uaR": (-14, 8, -84), "laR": (0, 0, -8), "hdR": (0, 0, 48), "uaL": (30, 54, -8), "laL": (0, 0, -42)}
ACTIONS["Attack"] = {"keys": [
    (0, N, B), (7, _UP, HIT), (11, _DOWN, B), (15, {"uaR": (-10, 8, -86), "hdR": (0, 0, 52)}, B), (27, N, B),
]}

# Boule de feu : même geste, plus sec ; la boule quitte la lame à l'image 8 (0,27 s).
ACTIONS["Spell_Fireball"] = {"keys": [
    (0, N, B), (5, _UP, HIT), (8, P(_DOWN, hdR=(0, 0, 14)), B), (11, {"hdR": (0, 0, 10)}, B), (20, N, B),
]}

# Embrasement : le poing gauche jaillit vers la cible, l'épée levée (image 10 : 0,33 s).
ACTIONS["Spell_Ignite"] = {"keys": [
    (0, N, B),
    (6, {"hips": ((0, 0, 12), (0, 0.10, -0.12)), "spine": (0, 0, 8), "chest": (-4, 0, 20), "head": (-10, 0, -24),
         "uaL": (0, 26, 20), "laL": (0, 0, -120), "uaR": (-20, 50, -20), "laR": (0, 0, -60)}, HIT),
    (10, {"hips": ((6, 0, -12), (0, -0.14, -0.20)), "spine": (10, 0, -8), "chest": (6, 0, -20), "head": (-20, 0, 20),
          "uaL": (-6, 4, -72), "laL": (0, 0, -6), "uaR": (20, 40, 8), "laR": (0, 0, -78)}, B),
    (15, {"uaL": (-14, 0, -74), "chest": (3, 0, -18)}, B),
    (24, N, B),
]}

# Souffle infernal : il s'arc-boute, puis crache de l'image 11 (0,38 s) à l'image 47 (1,58 s).
_BLOW = {"hips": ((12, 0, 0), (0, -0.10, -0.34)), "spine": (16, 0, 0), "chest": (10, 0, 0), "head": (-30, 0, 0),
         "uaL": (34, 40, 4), "uaR": (16, 34, 4), "laL": (0, 0, -52), "laR": (0, 0, -74)}
ACTIONS["Spell_Breath"] = {"keys": [
    (0, N, B),
    (8, {"hips": ((-6, 0, 0), (0, 0.14, -0.06)), "spine": (-10, 0, 0), "chest": (-14, 0, 0), "head": (-8, 0, 0),
         "uaL": (10, 26, 16), "uaR": (10, 26, 16), "laL": (0, 0, -80), "laR": (0, 0, -60)}, HIT),
    (12, _BLOW, B), (20, {"head": (-30, 0, 9)}, B), (30, {"head": (-30, 0, -9), "chest": (12, 0, 0)}, B),
    (40, {"head": (-30, 0, 5), "chest": (10, 0, 0)}, B), (46, _BLOW, B), (51, N, B),
]}

# Éruption : l'épée brandie à deux bras, puis abattue sur le sol à l'image 16 (0,55 s).
ACTIONS["Spell_Eruption"] = {"keys": [
    (0, N, B),
    (9, {"hips": ((-6, 0, 0), (0, 0.10, 0.02)), "spine": (-10, 0, 0), "chest": (-12, 0, 0), "head": (-30, 0, 0),
         "ua": (-116, 0, -76), "la": (0, 0, -30), "hdR": (0, 0, 0)}, B),
    (12, {"ua": (-122, 0, -76)}, HIT),
    (16, {"hips": ((14, 0, 0), (0, -0.16, -0.46)), "spine": (28, 0, 0), "chest": (20, 0, 0), "head": (-46, 0, 0),
          "ua": (0, 8, -78), "la": (0, 0, -6), "hdR": (0, 0, 22)}, B),
    (28, {"hips": ((13, 0, 0), (0, -0.16, -0.43)), "ua": (0, 8, -78), "la": (0, 0, -6), "hdR": (0, 0, 22)}, B),
    (45, N, B),
]}

# Canalisation (rappel) : bras écartés, tête levée, la crinière gronde.
_CH = P(N, hips=((-2, 0, 0), (0, 0.05, -0.12)), spine=(-4, 0, 0), chest=(-8, 0, 0), head=(-22, 0, 0),
        uaL=(0, 10, -8), uaR=(0, 10, -8), laL=(0, -60, -50), laR=(0, -60, -50))
ACTIONS["Channel"] = {"loop": True, "keys": [
    (0, _CH, B), (30, {"hips": ((-3, 0, 0), (0, 0.05, -0.06)), "chest": (-11, 0, 0), "uaL": (0, 4, -8), "uaR": (0, 4, -8)}, B),
    (60, _CH, B),
]}

# Mort : il tombe à genoux, puis s'effondre face contre terre ; ses flammes s'éteignent.
ACTIONS["Death"] = {"ik": [(0, 1.0), (9, 1.0), (15, 0.0)], "keys": [
    (0, P(N, ul=(0, 0, 0), ll=(0, 0, 0), ft=(0, 0, 0)), B),
    (6, {"hips": ((-8, 0, 0), (0, 0.16, -0.06)), "spine": (-8, 0, 0), "chest": (-12, 0, 6), "head": (-34, 0, -10),
         "ua": (0, 20, 14), "la": (0, 0, -24), "ul": (0, 0, 0), "ll": (0, 0, 0)}, B),
    (17, {"hips": ((6, 0, 0), (0, 0.0, -0.66)), "spine": (14, 0, 0), "chest": (12, 0, 0), "head": (10, 0, 0),
          "uaL": (10, 62, -6), "uaR": (0, 44, -10), "laL": (0, 0, -20), "laR": (0, 0, -60), "ul": (-6, -8, 0), "ll": (88, 0, 0), "ft": (40, 0, 0)}, HIT),
    (27, {"hips": ((80, 0, 4), (0, -0.55, -0.30)), "spine": (4, 0, 0), "chest": (2, 0, 0), "head": (-14, 0, 24),
          "uaL": (-40, 14, -30), "uaR": (-20, -4, -30), "laL": (0, 0, -20), "laR": (0, 0, -40), "ul": (4, -8, 0), "ll": (8, 0, 0), "ft": (50, 0, 0)}, B),
    (30, {"hips": ((78, 0, 4), (0, -0.55, -0.25))}, B),
    (34, {"hips": ((80, 0, 4), (0, -0.55, -0.30))}, B),
    (48, {"head": (-14, 0, 24)}, B),
]}

# --- Os propres au démon -------------------------------------------------------------------------
# Flammes plus fortes pendant un sort : (début, plein, fin du plein, fin) en images, puis gain.
SURGE = {"Spell_Fireball": (0, 5, 9, 18, 0.35), "Spell_Ignite": (0, 8, 14, 24, 0.40), "Spell_Breath": (0, 10, 44, 51, 0.30),
         "Spell_Eruption": (0, 9, 20, 40, 0.55), "Attack": (0, 7, 12, 24, 0.18)}
JAW = {"Spell_Breath": (6, 11, 46, 50, 30.0), "Spell_Eruption": (8, 14, 24, 36, 24.0), "Spell_Ignite": (5, 10, 14, 22, 18.0),
       "Attack": (4, 9, 14, 22, 16.0), "Spell_Fireball": (2, 7, 11, 18, 16.0), "Death": (2, 8, 14, 24, 22.0)}
WING_FLAP = {"Spell_Breath": 34.0, "Spell_Eruption": 40.0, "Spell_Ignite": 22.0, "Attack": 16.0, "Spell_Fireball": 18.0}


def _smooth(x):
    x = min(max(x, 0.0), 1.0)
    return x * x * (3 - 2 * x)


def _env(f, e):
    return e[4] * _smooth((f - e[0]) / (e[1] - e[0])) * (1 - _smooth((f - e[2]) / (e[3] - e[2]))) if e else 0.0


def secondary(name, f, n, spec):
    """Rotation (degrés, axes du squelette au repos) et échelle des os propres au démon à l'image f."""
    import build_demon as D
    w = 2 * math.pi * f / n
    run, death = name == "Run", name == "Death"
    fast = max(round(n / 11), 1)   # battements de flammes par animation : entiers, la boucle se referme
    slow = 2 if run else max(round(n / 45), 1)
    out = {}
    dying = _smooth((f - 8) / 26) if death else 0.0
    for k, b in enumerate(D.FLAMES):
        ph = k * 2.4
        s = 1.0 + 0.10 * math.sin(fast * w + ph) + 0.05 * math.sin((fast * 2) * w + ph * 1.7)
        s *= 1.0 + _env(f, SURGE.get(name)) + (0.25 if name == "Channel" else 0.0)
        lean = 22.0 if run and "hoof" not in b and "sword" not in b else 0.0
        out[b] = ((-lean + 7 * math.sin(fast * w + ph + 1.0), 6 * math.sin(fast * w + ph), 0), max(s * (1 - 0.92 * dying), 0.05))
    flap = _env(f, SURGE.get(name)) / SURGE[name][4] * WING_FLAP[name] if name in SURGE else 0.0
    fold = 22.0 * dying
    beat = (9 if run else 5) * math.sin(slow * w)
    for s, m in (("l", 1), ("r", -1)):
        out[f"wing.{s}"] = ((0, (-beat - flap * 0.5 + fold) * m, (flap * 0.3 - fold) * m), 1.0)
        out[f"wingtip.{s}"] = ((0, (-8 * math.sin(slow * w - 0.9) - flap * 0.4 + fold) * m, 0), 1.0)
    for k in range(3):
        a = slow * w - 0.8 * k
        out[f"tail.{k + 1}"] = (((10 if run else 0) * (1 if k == 0 else 0.3) + 3 * math.sin(a), 0, 9 * math.sin(a) * (1 - dying)), 1.0)
    out["jaw"] = ((_env(f, JAW.get(name)) + 1.5 + 1.5 * math.sin(slow * w), 0, 0), 1.0)
    # Pagne : soulevé par les cuisses en course.
    swing = 16 * abs(math.cos(w)) if run else 2 * math.sin(slow * w)
    out["cloth.f"] = ((-swing - (6 if run else 0), 0, 0), 1.0)
    out["cloth.b"] = ((swing + (10 if run else 0), 0, 0), 1.0)
    return out
