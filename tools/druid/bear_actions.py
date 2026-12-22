"""Animations de l'Ours (30 images par seconde), décrites par des fonctions du temps.

Mêmes conventions que `tools/dragon/dragon_actions.py` : pose(t), t de 0 à 1, donne pour chaque os une
rotation en degrés autour des axes du modèle (x gauche, -y devant, z haut), suivie au besoin d'un
déplacement. rx > 0 baisse la tête, et envoie une patte vers l'arrière. Les pattes arrière dépendent de
la racine : l'ours se dresse en tournant autour de ses hanches, pattes arrière plantées.
"""

import math

TAU = 2 * math.pi
SIDES = (("l", 1.0), ("r", -1.0))


def keyed(keys, t):
    """Valeur interpolée en douceur dans [(t, nombre)...]."""
    if t <= keys[0][0]:
        return keys[0][1]
    for (ta, va), (tb, vb) in zip(keys, keys[1:]):
        if t <= tb:
            k = (t - ta) / (tb - ta)
            k = k * k * (3 - 2 * k)
            return va + (vb - va) * k
    return keys[-1][1]


def rear(p, a, dangle=1.0):
    """Se dresse de `a` degrés : l'avant se lève, la tête reste droite, les pattes avant pendent."""
    p["hips"] = (-a * 0.72, 0, 0)
    p["chest"] = (-a * 0.28, 0, 0)
    p["head"] = (a * 0.80, 0, 0)
    for s, m in SIDES:
        p[f"fleg.{s}"] = (a * 0.55 * dangle, 0, 0)
        p[f"ffoot.{s}"] = (-a * 0.30 * dangle, 0, 0)
    return p


def idle(t):
    w = math.sin(TAU * t)
    p = {"chest": (1.2 * w, 0, 0), "head": (3 * math.sin(TAU * t - 0.8), 0, 5 * math.sin(TAU * t + 0.6)),
         "hips": (-0.8 * w, 0, 0), "jaw": (3 + 3 * w, 0, 0)}
    for s, m in SIDES:
        p[f"fleg.{s}"] = (-0.4 * w, 0, 0)
        p[f"ear.{s}"] = (0, 6 * m * max(0.0, math.sin(TAU * (2 * t + (0.0 if m > 0 else 0.4)))) ** 4, 0)
    return p


def run(t):
    """Galop pesant : pattes avant puis arrière, le dos se cambre et s'arrondit."""
    w = TAU * t
    p = {"root": (5 * math.sin(w), 0, 0, 0, 0, 0.10 * (0.5 - 0.5 * math.cos(w)) * 2 - 0.02),
         "hips": (6 * math.sin(w + 0.5), 0, 0), "chest": (-7 * math.sin(w + 0.3), 0, 0),
         "head": (-4 * math.sin(w - 0.4), 0, 0), "jaw": (10, 0, 0), "tail": (14 * math.sin(w), 0, 0)}
    for s, m in SIDES:
        f = w + (0.0 if m > 0 else 0.7)
        b = w + math.pi * 0.95 + (0.0 if m > 0 else 0.6)
        p[f"fleg.{s}"] = (40 * math.sin(f), 0, 0)
        p[f"ffoot.{s}"] = (34 * max(0.0, math.cos(f + math.pi)), 0, 0)
        p[f"hleg.{s}"] = (38 * math.sin(b), 0, 0)
        p[f"hfoot.{s}"] = (30 * max(0.0, math.cos(b + math.pi)), 0, 0)
        p[f"ear.{s}"] = (-14, 0, 0)
    return p


def swipe(t):
    """Attaque : se soulève à demi et gifle de la patte droite (coup porté à 42 %)."""
    p = rear({}, keyed([(0, 0), (0.26, 24), (0.45, 6), (1, 0)], t), 0.4)
    k = keyed([(0, 0), (0.26, -1), (0.44, 1), (0.62, 0.8), (1, 0)], t)
    p["fleg.r"] = (-56 * abs(k), 0, 34 * k)
    p["ffoot.r"] = (-20 * abs(k), 0, 20 * k)
    p["chest"] = (p["chest"][0], 0, 15 * k)
    p["head"] = (p["head"][0], 0, -8 * k)
    p["jaw"] = (keyed([(0, 0), (0.3, 18), (0.6, 14), (1, 0)], t), 0, 0)
    p["root"] = (0, 0, 0, 0, -0.16 * max(k, 0), 0)
    return p


def claws(t):
    """Coup de griffes : se dresse, puis abat les deux pattes en croix (à 40 %)."""
    p = rear({}, keyed([(0, 0), (0.24, 46), (0.40, -4), (0.60, -2), (1, 0)], t), 0.3)
    k = keyed([(0, 0), (0.24, -1), (0.40, 1), (0.60, 0.7), (1, 0)], t)
    for s, m in SIDES:
        p[f"fleg.{s}"] = (-70 * abs(k), 0, -30 * m * k)
        p[f"ffoot.{s}"] = (-24 * max(-k, 0) + 10 * max(k, 0), 0, 0)
    p["jaw"] = (keyed([(0, 0), (0.25, 30), (0.55, 22), (1, 0)], t), 0, 0)
    p["root"] = (0, 0, 0, 0, -0.24 * max(k, 0), 0)
    return p


def roar(t):
    """Rugissement : debout sur les pattes arrière, gueule au ciel, tremblant."""
    up = keyed([(0, 0), (0.24, 1), (0.74, 1), (1, 0)], t)
    out = keyed([(0.12, 0), (0.28, 1), (0.72, 1), (0.88, 0)], t)
    p = rear({}, 58 * up, 0.6)
    shake = math.sin(TAU * t * 11) * out
    p["head"] = (46 * up - 34 * out, 0, 2.5 * shake)
    p["jaw"] = (38 * out, 0, 0)
    for s, m in SIDES:
        p[f"fleg.{s}"] = (20 * up, 0, -26 * m * out)
        p[f"ear.{s}"] = (-20 * out, 0, 0)
    p["root"] = (0, 0, 0, 0, 0.10 * up, 0)
    return p


def charge(t):
    """Charge : tête basse, un long bond de tout le corps."""
    k = keyed([(0, 0), (0.18, -0.4), (0.45, 1), (0.75, 1), (1, 0)], t)
    p = {"root": (0, 0, 0, 0, 0, 0.22 * max(k, 0)), "hips": (4 * k, 0, 0), "chest": (6 * k, 0, 0),
         "head": (16 * max(k, 0), 0, 0), "jaw": (20 * max(k, 0), 0, 0)}
    for s, m in SIDES:
        p[f"fleg.{s}"] = (-52 * k, 0, 0)
        p[f"hleg.{s}"] = (48 * k, 0, 0)
        p[f"hfoot.{s}"] = (18 * max(k, 0), 0, 0)
        p[f"ear.{s}"] = (-22 * max(k, 0), 0, 0)
    return p


def rise(t):
    """Fin de la métamorphose : surgit ramassé, puis se dresse en rugissant."""
    p = roar(min(1.0, 0.10 + 0.90 * t))
    low = keyed([(0, 1), (0.22, 0)], t)
    p["root"] = (0, 0, 0, 0, p["root"][4], -0.22 * low)
    return p


def channel(t):
    p = idle(t)
    p["head"] = (22 + 3 * math.sin(TAU * t), 0, 0)
    p["jaw"] = (0, 0, 0)
    return p


def death(t):
    """Chancelle, puis s'abat sur le flanc."""
    fall = keyed([(0, 0), (0.22, 0.08), (0.52, 1), (1, 1)], t)
    hit = keyed([(0.48, 0), (0.56, 1), (0.70, 0)], t)
    p = {"root": (0, 84 * fall, 0, -0.5 * fall, 0, 0.62 * fall + 0.06 * hit),
         "head": (14 * fall + keyed([(0, 0), (0.15, -18), (0.4, 0)], t), 0, 10 * fall), "jaw": (16 * fall, 0, 0)}
    for s, m in SIDES:
        p[f"fleg.{s}"] = (-24 * fall + (10 * hit), 0, 0)
        p[f"hleg.{s}"] = (18 * fall - (10 * hit), 0, 0)
        p[f"ear.{s}"] = (-18 * fall, 0, 0)
    return p


ACTIONS = {
    "Idle": (66, idle),
    "Run": (17, run),
    "Attack": (21, swipe),
    "Spell_Claws": (21, claws),
    "Spell_Roar": (36, roar),
    "Spell_Charge": (18, charge),
    "Rise": (33, rise),
    "Channel": (66, channel),
    "Death": (42, death),
}
