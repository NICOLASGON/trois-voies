"""Animations du Dragon (30 images par seconde), décrites par des fonctions du temps.

Chaque animation est (nombre d'images, pose), où `pose(t)`, t de 0 à 1, donne pour chaque os une
rotation en degrés autour des axes du modèle (x gauche, -y devant, z haut), suivie au besoin d'un
déplacement. rx > 0 penche en avant ; pour l'aile gauche, ry < 0 la lève. Les poses clés sont
interpolées en douceur ; les ailes battent par-dessus, à leur propre rythme.
"""

import math

TAU = 2 * math.pi
HOVER = 0.95  # altitude ordinaire : il vole en permanence, ses pattes loin du sol
LEAN = 16.0   # au repos, le corps penche en avant et les pattes traînent derrière
SIDES = (("l", 1.0), ("r", -1.0))


def flap(p, phase, amp=1.0, bias=0.0, sweep=0.0):
    """Battement d'ailes à la phase donnée (en tours). Le bout suit avec un temps de retard."""
    a = math.sin(TAU * phase) * 38.0 * amp + bias
    b = math.sin(TAU * (phase - 0.17)) * 30.0 * amp + bias * 0.4
    for s, m in SIDES:
        p[f"wing.{s}"] = (0.0, -a * m, -sweep * m)
        p[f"wingtip.{s}"] = (0.0, -b * m, -sweep * 0.5 * m)
    # Le corps monte quand les ailes s'abaissent.
    return -math.cos(TAU * phase) * 0.075 * amp


def tail(p, t, amp=8.0, lift=0.0):
    for k in range(3):
        w = TAU * t - 0.9 * k
        p[f"tail.{k + 1}"] = (lift + 3.0 * math.cos(w), 0.0, amp * math.sin(w))


def limbs(p, t, arm=0.0, leg=0.0):
    for s, m in SIDES:
        o = 0.0 if s == "l" else 0.35
        p[f"arm.{s}"] = (arm + 4 * math.sin(TAU * (t + o)), 0, 0)
        p[f"leg.{s}"] = (leg + 5 * math.sin(TAU * (t + o + 0.2)), 0, 0)
        p[f"foot.{s}"] = (leg * 0.5 + 6 * math.sin(TAU * (t + o)), 0, 0)
        p[f"ear.{s}"] = (0, -6 * m * math.sin(TAU * (t + 0.1)), 0)


def keyed(keys, t):
    """Valeur interpolée en douceur dans [(t, nombre ou n-uplet)...]."""
    if t <= keys[0][0]:
        return keys[0][1]
    for (ta, va), (tb, vb) in zip(keys, keys[1:]):
        if t <= tb:
            k = (t - ta) / (tb - ta)
            k = k * k * (3 - 2 * k)
            if isinstance(va, tuple):
                return tuple(a + (b - a) * k for a, b in zip(va, vb))
            return va + (vb - va) * k
    return keys[-1][1]


def idle(t):
    p = {}
    bob = flap(p, t * 2)
    tail(p, t)
    limbs(p, t, 14.0, 34.0)
    p["root"] = (0, 0, 0, 0, 0, bob)
    p["chest"] = (2 * math.sin(TAU * t), 0, 0)
    p["head"] = (-2 * math.sin(TAU * t), 3 * math.sin(TAU * t), 5 * math.sin(TAU * t))
    return p


def fly(t):
    p = {}
    bob = flap(p, t * 2, 1.25, 4.0, 10.0)
    tail(p, t, 10.0, -14.0)
    limbs(p, t, 38.0, 48.0)
    p["root"] = (0, 0, 0, 0, 0, bob + 0.08)
    p["hips"] = (30, 0, 0)
    p["chest"] = (6, 0, 0)
    p["head"] = (-30 + 2 * math.sin(TAU * t), 0, 3 * math.sin(TAU * t))
    return p


def spit(t):
    """Attaque : la tête recule, puis crache une étincelle (à mi-geste)."""
    p = {}
    bob = flap(p, t)
    tail(p, t)
    limbs(p, t, 14.0, 34.0)
    k = keyed([(0, 0.0), (0.28, -1.0), (0.48, 1.0), (0.62, 0.8), (1, 0.0)], t)
    p["root"] = (0, 0, 0, 0, -0.10 * k, bob)
    p["chest"] = (9 * k, 0, 0)
    p["head"] = (14 * k, 0, 0)
    p["jaw"] = (keyed([(0, 0), (0.32, 4), (0.45, 30), (0.65, 26), (0.85, 0), (1, 0)], t), 0, 0)
    return p


def ember(t):
    """Braise bondissante : il se gonfle, bascule en arrière et crache de tout son corps (à 45 %)."""
    p = {}
    bob = flap(p, t * 1.0 + 0.1, 1.2)
    tail(p, t, 12.0)
    limbs(p, t, 0.0, 34.0)
    k = keyed([(0, 0.0), (0.30, -1.0), (0.45, 1.0), (0.60, 0.85), (1, 0.0)], t)
    p["root"] = (0, 0, 0, 0, -0.20 * k, bob + 0.10 * abs(k))
    p["hips"] = (12 * k, 0, 0)
    p["chest"] = (14 * k, 0, 0)
    p["head"] = (12 * k, 0, 0)
    p["jaw"] = (keyed([(0, 0), (0.32, 8), (0.43, 38), (0.65, 34), (0.85, 0), (1, 0)], t), 0, 0)
    return p


def gust(t):
    """Bourrasque : ailes dressées, puis rabattues d'un coup vers l'avant (à 42 %)."""
    p = {}
    a = keyed([(0, 0.0), (0.28, 62.0), (0.42, -46.0), (0.58, -38.0), (1, 0.0)], t)
    w = keyed([(0, 0.0), (0.28, 10.0), (0.42, -52.0), (0.60, -40.0), (1, 0.0)], t)
    for s, m in SIDES:
        p[f"wing.{s}"] = (0, -a * m, w * m)
        p[f"wingtip.{s}"] = (0, -a * 0.5 * m, w * 0.5 * m)
    tail(p, t, 6.0, keyed([(0, 0), (0.42, 22), (1, 0)], t))
    limbs(p, t, keyed([(0, 0), (0.28, -30), (0.45, 24), (1, 0)], t), keyed([(0, 0), (0.42, -28), (1, 0)], t))
    k = keyed([(0, 0.0), (0.28, -1.0), (0.42, 1.0), (1, 0.0)], t)
    p["root"] = (0, 0, 0, 0, 0.16 * k, 0.22 * keyed([(0, 0), (0.28, 0.5), (0.45, 1), (1, 0)], t) - 0.045 * (1 - math.sin(math.pi * t)))
    p["chest"] = (-12 * abs(k), 0, 0)
    p["head"] = (12 * abs(k), 0, 0)
    p["jaw"] = (keyed([(0, 0), (0.35, 0), (0.45, 16), (0.7, 0), (1, 0)], t), 0, 0)
    return p


def takeoff(t):
    """Plein ciel : il se ramasse, puis s'arrache d'un coup d'ailes."""
    p = {}
    k = keyed([(0, 0.0), (0.25, -1.0), (0.55, 1.0), (1, 0.6)], t)
    flap(p, t * 2.0 + 0.15, 1.7)
    tail(p, t, 6.0, 16 * k)
    limbs(p, t, 20 * k, 30 * k)
    p["root"] = (0, 0, 0, 0, 0, keyed([(0, -0.045), (0.25, -0.24), (0.55, 0.30), (1, 0.05)], t))
    p["hips"] = (-14 * max(k, 0), 0, 0)
    p["head"] = (-14 * k, 0, 0)
    return p


def breath(t):
    """Souffle du dragon : il s'élève et inspire (22 %), puis balaie le sol de flammes jusqu'à 78 %."""
    p = {}
    up = keyed([(0, 0.0), (0.22, 1.0), (0.80, 1.0), (1, 0.0)], t)
    out = keyed([(0, 0.0), (0.17, -1.0), (0.26, 1.0), (0.78, 1.0), (0.92, 0.0), (1, 0.0)], t)
    flap(p, t * 4, 1.25)
    tail(p, t * 2, 9.0, 12 * up)
    limbs(p, t, -18.0 * up, 20.0 * up)
    shake = math.sin(TAU * t * 13) * max(out, 0.0)
    p["root"] = (0, 0, 0, 0, 0.18 * max(out, 0), 1.05 * up - 0.045 * (1 - up))
    p["hips"] = (10 * out, 0, 0)
    p["chest"] = (16 * out, 0, shake)
    # La gueule part vers ses pieds puis se relève au fur et à mesure que le feu avance.
    p["head"] = (keyed([(0, 0), (0.17, -26), (0.26, 34), (0.78, -4), (1, 0)], t), 0, 1.5 * shake)
    p["jaw"] = (keyed([(0, 0), (0.18, 0), (0.25, 42), (0.78, 40), (0.90, 0), (1, 0)], t), 0, 0)
    for s, m in SIDES:
        p[f"ear.{s}"] = (0, 14 * m * max(out, 0), -22 * m * max(out, 0))
    return p


def channel(t):
    p = idle(t)
    p["head"] = (12 + 2 * math.sin(TAU * t), 0, 0)
    for s, m in SIDES:
        p[f"arm.{s}"] = (-22 + 4 * math.sin(TAU * t), 0, 18 * m)
    return p


def airborne(pose, lean=LEAN):
    """Porte une pose à l'altitude de vol, penchée de `lean` degrés (la tête reste droite)."""
    def lifted(t):
        p = pose(t)
        r = p.get("root", (0,) * 6)
        p["root"] = r[:5] + (r[5] + HOVER,)
        h, d = p.get("hips", (0, 0, 0)), p.get("head", (0, 0, 0))
        p["hips"] = (h[0] + lean, h[1], h[2])
        p["head"] = (d[0] - lean,) + tuple(d[1:])
        return p
    return lifted


def death(t):
    """Il pique du nez, tombe sur le ventre, ailes étalées, puis repose la tête."""
    p = {}
    fall = keyed([(0, 0.0), (0.12, 0.0), (0.42, 1.0), (1, 1.0)], t)
    hit = keyed([(0.38, 0.0), (0.46, 1.0), (0.62, 0.0)], t)
    wild = 1.0 - fall
    a = 26 * wild * math.sin(TAU * t * 5) - 20 * fall
    for s, m in SIDES:
        p[f"wing.{s}"] = (0, -a * m, -14 * m * fall)
        p[f"wingtip.{s}"] = (0, (-a * 0.8 - 6 * fall + 14 * hit) * m, 0)
        p[f"arm.{s}"] = (-40 * fall, 0, 30 * m * fall)
        p[f"leg.{s}"] = (58 * fall, 0, 0)
        p[f"foot.{s}"] = (40 * fall, 0, 0)
        p[f"ear.{s}"] = (0, 30 * m * fall, 0)
    p["root"] = (0, 0, 0, 0, 0.35 * fall, HOVER * (1.0 - fall) - 0.50 * fall + 0.07 * hit)
    p["hips"] = (LEAN * wild + 76 * fall, 0, 0)
    p["chest"] = (4 * fall, 0, 0)
    p["head"] = (-LEAN * wild - 66 * fall + keyed([(0.5, 0), (0.9, 10), (1, 10)], t), 12 * keyed([(0.5, 0), (0.9, 1)], t), 0)
    for k in range(3):
        p[f"tail.{k + 1}"] = ((-34, -16, -8)[k] * fall + 10 * hit, 0, 8 * wild * math.sin(TAU * t * 2 - k))
    return p


ACTIONS = {
    "Idle": (48, airborne(idle)),
    "Fly": (36, airborne(fly, 8.0)),
    "Attack": (18, airborne(spit)),
    "Spell_Ember": (21, airborne(ember)),
    "Spell_Gust": (24, airborne(gust)),
    "Takeoff": (18, airborne(takeoff)),
    "Spell_Breath": (54, airborne(breath)),
    "Channel": (48, airborne(channel)),
    "Death": (42, death),
}
