"""Poses clés des animations du Golem de pierre (30 images par seconde).

Chaque animation : {"keys": [(image, pose, interpolation)], "loop": bool}.
Une pose : {alias: (rx, ry, rz)} ou {alias: ((rx, ry, rz), (tx, ty, tz))} ; voir golem_anim.py.
Alias : hips, spine, chest, head, ua/la/wr/hd (bras, avant-bras, poignet, main),
ik (cible du pied), pole (genou), to (orteils). Suffixe L ou R pour un seul côté.
Repères : x gauche, y arrière, z haut. Pour un bras baissé, rx < 0 le balance vers l'avant ;
pour le dos, rx > 0 penche en avant ; rz > 0 tourne vers la gauche du personnage.
"""

B = "BEZIER"
LIN = "LINEAR"


def P(base, **over):
    """Pose `base` modifiée par `over`."""
    out = dict(base)
    out.update(over)
    return out


# Posture de garde : dos voûté, bras lourds écartés du corps, poings à hauteur des hanches.
N = {
    "hips": ((4, 0, 0), (0, 0.04, -0.12)),
    "spine": (9, 0, 0),
    "chest": (8, 0, 0),
    "head": (-14, 0, 0),
    "ua": (0, 58, -18),
    "la": (0, 0, -35),
    "wr": (0, 0, 0),
    "hd": (0, 0, -10),
    "ik": ((0, 0, 12), (0.10, 0, 0)),
    "pole": ((0, 0, 0), (0.25, 0, 0)),
    "to": (0, 0, 0),
    "root": ((0, 0, 0), (0, 0, 0)),
}

ACTIONS = {}

# --- Repos : respiration lente, la tête balaie le terrain ---
ACTIONS["Idle"] = {"loop": True, "keys": [
    (0, N, B),
    (30, {"head": (-13, 0, 6)}, B),
    (45, {"hips": ((5, 0, 0), (0, 0.04, -0.17)), "chest": (11, 0, 0), "ua": (0, 61, -18), "la": (0, 0, -40)}, B),
    (75, {"head": (-13, 0, -5)}, B),
    (90, N, B),
]}


def mirror(pose):
    """Pose symétrique (gauche <-> droite)."""
    out = {}
    for key, val in pose.items():
        if key in ("root", "hips", "spine", "chest", "head"):
            if len(val) == 2 and isinstance(val[0], (tuple, list)):
                r, t = val
                out[key] = ((r[0], -r[1], -r[2]), (-t[0], t[1], t[2]))
            else:
                out[key] = (val[0], -val[1], -val[2])
        elif key[-1] == "L":
            out[key[:-1] + "R"] = val
        elif key[-1] == "R":
            out[key[:-1] + "L"] = val
        else:
            out[key] = val
    return out


def mirrored(spec):
    out = dict(spec)
    out["keys"] = [(f, mirror(p), e) for f, p, e in spec["keys"]]
    return out


def _smooth(s):
    return s * s * (3.0 - 2.0 * s)


# --- Course : foulée lourde, buste penché, les bras balancent à contretemps ---
def _run():
    import math
    n = 20
    keys = []

    def foot(u):
        u %= 1.0
        if u < 0.5:  # appui : le pied recule sous le corps
            s = u / 0.5
            pitch = -14.0 * max(0.0, 1.0 - s / 0.2) + 24.0 * max(0.0, (s - 0.7) / 0.3)
            return ((pitch, 0, 10), (0.07, -0.55 + 1.05 * s, 0.0))
        s = (u - 0.5) / 0.5  # envol : le pied passe devant
        pitch = 24.0 + 16.0 * math.sin(math.pi * min(s / 0.5, 1.0)) if s < 0.5 else 40.0 * (1.0 - (s - 0.5) / 0.5) - 14.0 * ((s - 0.5) / 0.5)
        return ((pitch, 0, 10), (0.07, 0.50 - 1.05 * _smooth(s), 0.40 * math.sin(math.pi * s) ** 0.8))

    for f in range(0, n + 1, 2):
        u = f / n
        c = math.cos(2 * math.pi * u)
        s = math.sin(2 * math.pi * u)
        bob = -0.20 + 0.07 * math.cos(4 * math.pi * (u - 0.32))
        pose = {
            "hips": ((11, 3 * s, -8 * c), (0.05 * s, -0.06, bob)),
            "spine": (15, 0, 5 * c),
            "chest": (10 + 2 * math.cos(4 * math.pi * u), 0, 9 * c),
            "head": (-22 + 3 * math.cos(4 * math.pi * (u - 0.1)), 0, -6 * c),
            "uaL": (32 * c, 55, -14),
            "uaR": (-32 * c, 55, -14),
            "laL": (0, 0, -48 + 16 * c),
            "laR": (0, 0, -48 - 16 * c),
            "hd": (0, 0, -10),
            "ikL": foot(u),
            "ikR": foot(u + 0.5),
            "pole": ((0, 0, 0), (0.25, 0, 0)),
            "to": (0, 0, 0),
            "wr": (0, 0, 0),
            "root": ((0, 0, 0), (0, 0, 0)),
        }
        keys.append((f, pose, B))
    return {"loop": True, "keys": keys}


ACTIONS["Run"] = _run()

# --- Attaque : coup de poing droit abattu de haut en bas (impact à l'image 11) ---
ACTIONS["Attack_R"] = {"keys": [
    (0, N, B),
    (7, {"hips": ((0, 0, -10), (0, 0.10, -0.06)), "spine": (0, 0, -8), "chest": (-6, 0, -24), "head": (-14, 0, 26),
         "uaR": (-125, 0, -90), "laR": (0, 0, -75), "uaL": (-10, 38, -42), "laL": (0, 0, -62)}, "QUAD:EASE_IN"),
    (11, {"hips": ((8, 0, 12), (0, -0.20, -0.22)), "spine": (14, 0, 8), "chest": (10, 0, 24), "head": (-26, 0, -24),
          "uaR": (14, 0, -94), "laR": (0, 0, -10), "uaL": (34, 58, -8), "laL": (0, 0, -42)}, B),
    (14, {"hips": ((9, 0, 13), (0, -0.22, -0.25)), "spine": (16, 0, 8), "uaR": (18, 0, -96)}, B),
    (27, N, B),
]}
ACTIONS["Attack_L"] = mirrored(ACTIONS["Attack_R"])

# --- Pointes de roche (A) : le poing gauche s'abat dans le sol, un genou fléchi ---
ACTIONS["Spell_Spikes"] = {"keys": [
    (0, N, B),
    (6, {"hips": ((-2, 0, 8), (0, 0.08, -0.02)), "spine": (-4, 0, 6), "chest": (-6, 0, 16), "head": (-10, 0, -18),
         "uaL": (-100, 0, -84), "laL": (0, 0, -40), "uaR": (-6, 44, -34), "laR": (0, 0, -55)}, "QUAD:EASE_IN"),
    (10, {"hips": ((10, 0, -8), (0, -0.12, -0.44)), "spine": (16, 0, -4), "chest": (14, 0, -12), "head": (-30, 0, 8),
          "uaL": (22, 0, -88), "laL": (0, 0, -6), "uaR": (40, 52, -6), "laR": (0, 0, -30),
          "ikR": ((30, 0, 12), (0.14, 0.55, 0.0))}, B),
    (13, {"hips": ((11, 0, -8), (0, -0.13, -0.48)), "chest": (16, 0, -12)}, B),
    (18, {"hips": ((10, 0, -8), (0, -0.12, -0.44)), "chest": (14, 0, -12), "uaL": (22, 0, -88),
          "ikR": ((30, 0, 12), (0.14, 0.55, 0.0))}, B),
    (30, N, B),
]}

# --- Peau de granit (Z) : les poings s'entrechoquent devant le torse, puis le golem se raidit ---
ACTIONS["Spell_Harden"] = {"keys": [
    (0, N, B),
    (5, {"hips": ((0, 0, 0), (0, 0.06, -0.04)), "spine": (2, 0, 0), "chest": (-8, 0, 0), "head": (-10, 0, 0),
         "ua": (0, 22, 28), "la": (0, 0, -30)}, "QUAD:EASE_IN"),
    (9, {"hips": ((8, 0, 0), (0, 0.0, -0.30)), "spine": (16, 0, 0), "chest": (12, 0, 0), "head": (-24, 0, 0),
         "ua": (-6, 12, -74), "la": (0, 0, -70)}, B),
    (11, {"ua": (-6, 12, -70), "la": (0, 0, -66), "chest": (13, 0, 0)}, B),
    (13, {"ua": (-6, 12, -74), "la": (0, 0, -70), "chest": (12, 0, 0)}, B),
    (18, {"hips": ((6, 0, 0), (0, 0.02, -0.24)), "spine": (10, 0, 0), "chest": (2, 0, 0), "head": (-14, 0, 0),
          "ua": (0, 48, -4), "la": (0, -70, -40)}, B),
    (28, N, B),
]}


# --- Roulade (E) : le golem se ramasse en rocher et roule vers l'avant ---
# Les clés ne donnent que la posture (debout, en boule, réception) : golem_rocks.roll resserre les
# pierres en boule, la fait tourner et la garde posée sur le sol. Le déplacement du jeu (Hero.dash_to,
# accélération « QUAD OUT ») dure les ROLL_DASH premières images : la rotation suit la même courbe.
ROLL_DASH = 20


def _roll(turns):
    tuck = {
        "hips": ((20, 0, 0), (0, 0, -0.10)),
        "spine": (38, 0, 0), "chest": (34, 0, 0), "head": (30, 0, 0),
        "ua": (-25, 34, -66), "la": (0, 0, -100), "hd": (0, 0, -20),
        "ul": (-100, -6, 0), "ll": (112, 0, 0), "ft": (-20, 0, 0),
    }
    start = P(N, ul=(-22, -6, 10), ll=(40, 0, 0), ft=(-18, 0, 0))
    keys = [
        (0, start, B),
        (4, P(tuck), B),
        (16, P(tuck), B),
        (20, P(start, hips=((14, 0, 0), (0, 0.0, -0.34)), spine=(16, 0, 0), ua=(10, 50, -10)), B),
        (26, start, B),
    ]
    return {"keys": keys, "ik": [(0, 1.0), (3, 0.0), (17, 0.0), (20, 1.0)], "rocks": ("roll", turns, ROLL_DASH)}


# Un tour pour une course courte, deux pour une longue (voir ROLL_TURN dans golem.gd).
ACTIONS["Spell_Roll"] = _roll(1)
ACTIONS["Spell_Roll_Long"] = _roll(2)

# --- Éboulement (R) : les deux poings levés au ciel s'abattent ensemble sur le sol ---
ACTIONS["Spell_Avalanche"] = {"keys": [
    (0, N, B),
    (10, {"hips": ((-6, 0, 0), (0, 0.10, 0.02)), "spine": (-10, 0, 0), "chest": (-12, 0, 0), "head": (-34, 0, 0),
          "ua": (-112, 0, -80), "la": (0, 0, -22)}, B),
    (13, {"hips": ((-7, 0, 0), (0, 0.11, 0.04)), "ua": (-118, 0, -80)}, "QUAD:EASE_IN"),
    (17, {"hips": ((16, 0, 0), (0, -0.16, -0.46)), "spine": (30, 0, 0), "chest": (22, 0, 0), "head": (-46, 0, 0),
          "ua": (8, 0, -84), "la": (0, 0, -6)}, B),
    (20, {"hips": ((15, 0, 0), (0, -0.15, -0.40)), "spine": (27, 0, 0)}, B),
    (26, {"hips": ((16, 0, 0), (0, -0.16, -0.44)), "spine": (29, 0, 0), "ua": (8, 0, -84), "la": (0, 0, -6)}, B),
    (40, N, B),
]}

# --- Canalisation (rappel) : poings joints, tête baissée, le corps oscille lentement ---
_CH = P(N, hips=((8, 0, 0), (0, 0.02, -0.30)), spine=(14, 0, 0), chest=(8, 0, 0), head=(6, 0, 0),
        ua=(-4, 16, -72), la=(0, 0, -68))
ACTIONS["Channel"] = {"loop": True, "keys": [
    (0, _CH, B),
    (30, {"hips": ((7, 0, 0), (0, 0.02, -0.25)), "chest": (5, 0, 0), "head": (2, 0, 0), "ua": (-10, 12, -72)}, B),
    (60, _CH, B),
]}

# --- Coup reçu ---
ACTIONS["Hit"] = {"keys": [
    (0, N, B),
    (3, {"hips": ((0, 0, 4), (0, 0.10, -0.14)), "spine": (2, 0, 4), "chest": (-6, 0, 10), "head": (-26, 0, 8),
         "ua": (10, 50, -4)}, B),
    (12, N, B),
]}

# --- Provocation : martèle son torse puis rugit, bras écartés ---
ACTIONS["Taunt"] = {"keys": [
    (0, N, B),
    (6, {"hips": ((0, 0, 0), (0, 0.06, -0.06)), "spine": (2, 0, 0), "chest": (-4, 0, 0), "head": (-20, 0, 0),
         "uaL": (0, 30, -40), "laL": (0, 0, -118), "uaR": (0, 36, 10), "laR": (0, 0, -60)}, B),
    (10, {"uaL": (0, 34, -20), "laL": (0, 0, -100), "uaR": (0, 30, -40), "laR": (0, 0, -118), "chest": (-4, 0, -5)}, B),
    (14, {"uaL": (0, 30, -40), "laL": (0, 0, -118), "uaR": (0, 34, -20), "laR": (0, 0, -100), "chest": (-4, 0, 5)}, B),
    (18, {"uaL": (0, 34, -20), "laL": (0, 0, -100), "uaR": (0, 30, -40), "laR": (0, 0, -118), "chest": (-4, 0, -5)}, B),
    (22, {"uaL": (0, 30, -40), "laL": (0, 0, -118), "uaR": (0, 34, -20), "laR": (0, 0, -100), "chest": (-4, 0, 5)}, B),
    (30, {"hips": ((-4, 0, 0), (0, 0.10, -0.02)), "spine": (-8, 0, 0), "chest": (-12, 0, 0), "head": (-36, 0, 0),
          "ua": (0, 8, 18), "la": (0, 0, -50)}, B),
    (40, {"hips": ((-5, 0, 0), (0, 0.10, 0.0)), "chest": (-14, 0, 0), "ua": (0, 4, 22)}, B),
    (54, N, B),
]}

# --- Mort : le golem vacille, puis se disloque et s'écroule en un tas de pierres ---
# Les os du corps ne font que le sursaut ; à l'image 9 chaque pierre se détache et tombe
# (voir golem_rocks.collapse).
_STAGGER = P(N, hips=((6, 0, 0), (0, 0.02, -0.26)), spine=(10, 0, 0), chest=(6, 0, -4), head=(8, 0, 6),
             ua=(8, 66, -12), la=(0, 0, -22))
ACTIONS["Death"] = {"rocks": ("collapse", 9), "keys": [
    (0, N, B),
    (5, {"hips": ((-6, 0, 0), (0, 0.16, -0.04)), "spine": (-8, 0, 0), "chest": (-12, 0, 6), "head": (-34, 0, -10),
         "ua": (0, 24, 14), "la": (0, 0, -20)}, "QUAD:EASE_IN"),
    (9, _STAGGER, B),
    (54, _STAGGER, B),
]}

# --- Réapparition : les pierres quittent le tas et se rassemblent, des pieds à la tête ---
ACTIONS["Spawn"] = {"rocks": ("assemble",), "keys": [
    (0, P(N, hips=((6, 0, 0), (0, 0.04, -0.22)), chest=(10, 0, 0)), B),
    (24, P(N, hips=((6, 0, 0), (0, 0.04, -0.22)), chest=(10, 0, 0)), B),
    (30, {"hips": ((-2, 0, 0), (0, 0.06, 0.0)), "spine": (-2, 0, 0), "chest": (-8, 0, 0), "head": (-22, 0, 0),
          "ua": (0, 30, 16), "la": (0, 0, -70)}, B),
    (40, N, B),
]}
