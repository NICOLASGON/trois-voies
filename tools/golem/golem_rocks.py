"""Chute et rassemblement des pierres du Golem.

Chaque pierre (groupe de blocs solidaires, voir build_golem.GROUPS) est un petit corps rigide :
un ellipsoïde qui tombe, roule, se couche sur sa face la plus plate et s'empile sur les autres.
La simulation est volontairement simple et déterministe : elle sert à poser les images d'une
animation, pas à faire de la physique exacte.
"""

import math
import random

from mathutils import Matrix, Quaternion, Vector

UP = Vector((0.0, 0.0, 1.0))
GRAVITY = 26.0
SUBSTEPS = 6
INNER_SCALE = 0.6  # taille finale des masses sombres internes, une fois tombées
HEAP_RADIUS = 0.75  # au-delà, une pierre est rappelée vers le centre du tas


def _smooth(s):
    s = min(max(s, 0.0), 1.0)
    return s * s * (3.0 - 2.0 * s)


def _matrix(p, q, center, scale=1.0):
    """Transformation repos -> monde d'une pierre dont le centre est en `p`, orientée par `q`."""
    return (Matrix.Translation(p) @ q.to_matrix().to_4x4() @ Matrix.Scale(scale, 4)
            @ Matrix.Translation(-center))


def _support(body):
    """Hauteur du centre quand la pierre touche le sol dans son orientation actuelle."""
    u = body["q"].inverted() @ UP
    a, h = body["A"], body["half"]
    return 1.03 * body["s"] * math.sqrt(sum((h[k] * a.col[k].dot(u)) ** 2 for k in range(3)))


def collapse(groups, start, velocity, frames, fps=30, seed=11):
    """Simule l'écroulement. `start` : {pierre: matrice repos -> monde} à l'image de la rupture ;
    `velocity` : {pierre: vitesse du centre}. Renvoie une liste (une par image) de {pierre: matrice}."""
    rng = random.Random(seed)
    bodies = []
    for g, info in groups.items():
        w0 = start[g]
        half = info["half"]
        bodies.append({
            "g": g, "center": info["center"], "A": info["axes"], "half": half,
            "p": w0 @ info["center"], "q": w0.to_3x3().to_quaternion(), "v": velocity[g].copy(),
            "w": Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1))) * rng.uniform(1.0, 3.5),
            # Les masses sombres logées dans le corps rapetissent en tombant (voir INNER_SCALE).
            "inner": bool(info.get("inner")), "s": 1.0,
            "r": (0.72 * INNER_SCALE if info.get("inner") else 0.72) * (half.x * half.y * half.z) ** (1.0 / 3.0),
            "m": half.x * half.y * half.z * (INNER_SCALE ** 3 if info.get("inner") else 1.0),
            "flat": min(range(3), key=lambda k: half[k]),
        })
    middle = sum((b["p"] for b in bodies), Vector()) / len(bodies)
    for b in bodies:
        # Petit éclatement : les pierres s'écartent un peu du corps avant de tomber.
        out = Vector((b["p"].x - middle.x, b["p"].y - middle.y, 0.0))
        if out.length > 1e-4:
            out.normalize()
        b["v"] += out * rng.uniform(0.2, 0.8) + UP * rng.uniform(0.0, 1.2)
    n = len(bodies)
    # Les blocs s'interpénètrent dans le modèle : la distance minimale entre deux pierres part de
    # leur écart initial et ne rejoint leur taille réelle qu'en 0,4 s (sinon tout exploserait).
    k0 = {}
    for i in range(n):
        for j in range(i + 1, n):
            d0 = (bodies[i]["p"] - bodies[j]["p"]).length
            k0[(i, j)] = min(1.0, d0 / (bodies[i]["r"] + bodies[j]["r"]))
    dt = 1.0 / (fps * SUBSTEPS)
    out_frames = []
    t = 0.0
    for f in range(frames):
        calm = _smooth((f - (frames - 12)) / 8.0)  # les dernières images : tout s'immobilise
        for _ in range(SUBSTEPS):
            t += dt
            grow = _smooth(t / 0.4)
            for b in bodies:
                if b["inner"]:
                    b["s"] = 1.0 - (1.0 - INNER_SCALE) * _smooth(t / 0.3)
                b["v"].z -= GRAVITY * dt
                # Les pierres qui s'éloignent sont ramenées vers le tas : il reste ramassé.
                away = Vector((b["p"].x - middle.x, b["p"].y - middle.y, 0.0))
                if away.length > HEAP_RADIUS:
                    b["v"] -= away.normalized() * (away.length - HEAP_RADIUS) * 30.0 * dt
                b["v"].x *= 1.0 - 1.2 * dt
                b["v"].y *= 1.0 - 1.2 * dt
                b["p"] += b["v"] * dt
                wl = b["w"].length
                if wl > 1e-5:
                    b["q"] = (Quaternion(b["w"] / wl, wl * dt) @ b["q"]).normalized()
                b["contact"] = False
            for _it in range(2):
                for i in range(n):
                    bi = bodies[i]
                    for j in range(i + 1, n):
                        bj = bodies[j]
                        delta = bj["p"] - bi["p"]
                        d = delta.length
                        k = k0[(i, j)]
                        reach = (bi["r"] + bj["r"]) * (k + (1.0 - k) * grow)
                        if d >= reach or d < 1e-6:
                            continue
                        nrm = delta / d
                        wi = bj["m"] / (bi["m"] + bj["m"])
                        pen = reach - d
                        bi["p"] -= nrm * pen * wi
                        bj["p"] += nrm * pen * (1.0 - wi)
                        vn = (bj["v"] - bi["v"]).dot(nrm)
                        if vn < 0.0:
                            bi["v"] += nrm * vn * wi
                            bj["v"] -= nrm * vn * (1.0 - wi)
                        for b in (bi, bj):
                            b["v"] *= 1.0 - 2.5 * dt
                            b["w"] *= 1.0 - 2.5 * dt
                        if nrm.z > 0.5:
                            bj["contact"] = True
                        elif nrm.z < -0.5:
                            bi["contact"] = True
                for b in bodies:
                    h = _support(b)
                    if b["p"].z < h:
                        b["p"].z = h
                        b["contact"] = True
                        if b["v"].z < 0.0:
                            b["v"].z = -b["v"].z * 0.12 if b["v"].z < -1.2 else 0.0
                        # Frottement, roulement, et la pierre se couche sur sa face la plus plate.
                        b["v"].x *= 1.0 - 7.0 * dt
                        b["v"].y *= 1.0 - 7.0 * dt
                        roll = UP.cross(b["v"]) / max(b["r"], 0.12)
                        b["w"] += (roll - b["w"]) * min(1.0, 9.0 * dt)
                        axis = b["q"] @ b["A"].col[b["flat"]]
                        if axis.z < 0.0:
                            axis = -axis
                        b["w"] += axis.cross(UP) * 22.0 * dt
                        b["w"] *= 1.0 - 4.0 * dt
            if calm > 0.0:
                for b in bodies:
                    b["v"] *= 1.0 - calm * 0.5
                    b["w"] *= 1.0 - calm * 0.5
        out_frames.append({b["g"]: _matrix(b["p"], b["q"], b["center"], b["s"]) for b in bodies})
    return out_frames


def assemble(groups, heap, targets, start=2, spread=13, travel=11, seed=5):
    """Rassemblement : chaque pierre quitte le tas (`heap`) et rejoint sa place (`targets` : une
    {pierre: matrice} par image), les plus basses d'abord. Renvoie une {pierre: matrice} par image."""
    rng = random.Random(seed)
    names = sorted(groups, key=lambda g: groups[g]["center"].z + rng.uniform(-0.25, 0.25))
    order = {g: k / max(len(names) - 1, 1) for k, g in enumerate(names)}
    out = []
    for f, target in enumerate(targets):
        frame = {}
        for g, info in groups.items():
            c = info["center"]
            u = (f - start - spread * order[g]) / travel
            if u >= 1.0:
                frame[g] = target[g]
                continue
            e = _smooth(u)
            p0 = heap[g] @ c
            p1 = target[g] @ c
            _, q0, s0 = heap[g].decompose()
            q1 = target[g].to_3x3().to_quaternion()
            if q0.dot(q1) < 0.0:
                q1.negate()
            lift = math.sin(math.pi * max(u, 0.0)) * (0.5 + 0.12 * (p1 - p0).length)
            frame[g] = _matrix(p0.lerp(p1, e) + UP * lift, q0.slerp(q1, e), c, s0.x + (1.0 - s0.x) * e)
        out.append(frame)
    return out


BALL_RADIUS = 1.3  # rayon du rocher formé pour la Roulade


def _middle(groups, pose):
    """Milieu de la boîte qui contient toutes les pierres (sur l'axe du corps)."""
    pts = [m @ p for g, m in pose.items() for p in groups[g]["pts"]]
    return Vector([0.0] + [(min(p[k] for p in pts) + max(p[k] for p in pts)) * 0.5 for k in (1, 2)])


def _boulder(groups, pose, mid):
    """Place des pierres dans le rocher : {pierre: matrice}, centre à l'origine. Les masses sombres
    restent au cœur ; les autres se répartissent en coque, leur face la plus plate vers l'extérieur."""
    shell = []
    for g, info in groups.items():
        if info["inner"]:
            continue
        half = info["half"]
        flat = min(range(3), key=lambda k: half[k])
        a, b = [half[k] for k in range(3) if k != flat]
        n = pose[g] @ info["center"] - mid
        shell.append({"g": g, "n": n.normalized(), "flat": flat, "r": math.sqrt(a * b) / BALL_RADIUS})
    # Les pierres se repoussent sur la sphère jusqu'à la couvrir régulièrement.
    for _ in range(200):
        push = [Vector() for _ in shell]
        for i, p in enumerate(shell):
            for j in range(i + 1, len(shell)):
                q = shell[j]
                delta = q["n"] - p["n"]
                d = max(delta.length, 1e-4)
                gap = 1.15 * (p["r"] + q["r"]) - d
                if gap > 0.0:
                    share = q["r"] / (p["r"] + q["r"])
                    push[i] -= delta / d * gap * share * 0.3
                    push[j] += delta / d * gap * (1.0 - share) * 0.3
        for p, v in zip(shell, push):
            p["n"] = (p["n"] + v).normalized()
    out = {}
    for p in shell:
        info = groups[p["g"]]
        q = pose[p["g"]].to_3x3().to_quaternion()
        axis = q @ info["axes"].col[p["flat"]]
        if axis.dot(p["n"]) < 0.0:
            axis = -axis
        q = axis.rotation_difference(p["n"]) @ q
        reach = max((q @ (v - info["center"])).dot(p["n"]) for v in info["pts"])
        out[p["g"]] = _matrix(p["n"] * (BALL_RADIUS - reach), q, info["center"])
    for g, info in groups.items():
        if g not in out:
            c = pose[g] @ info["center"] - mid
            reach = max((pose[g] @ v - mid).length for v in info["pts"])
            out[g] = _matrix(c * min(1.0, 0.35 * BALL_RADIUS / max(reach, 1e-4)), pose[g].to_3x3().to_quaternion(),
                             info["center"], min(1.0, 0.85 * BALL_RADIUS / max(info["half"])))
    return out


def roll(groups, poses, turns, dash):
    """Roulade. `poses` : une {pierre: matrice repos -> monde} par image, corps ramassé mais sans
    rotation. Les pierres se resserrent en un rocher de rayon BALL_RADIUS, qui fait `turns` tours
    vers l'avant pendant les `dash` premières images, son point le plus bas toujours posé sur le sol.
    Renvoie (mouvement du corps par image, {pierre: matrice} par image)."""
    ref = poses[dash // 2]
    boulder = _boulder(groups, ref, _middle(groups, ref))
    spins, out = [], []
    for f, pose in enumerate(poses):
        ball = _smooth((f - 0.5) / 3.5) * (1.0 - _smooth((f - 15.5) / 4.5))
        mid = _middle(groups, pose)
        packed = {}
        for g, m in pose.items():
            c = groups[g]["center"]
            _, q1, s1 = boulder[g].decompose()
            q0 = m.to_3x3().to_quaternion()
            if q0.dot(q1) < 0.0:
                q1.negate()
            packed[g] = _matrix((m @ c).lerp(mid + boulder[g] @ c, ball), q0.slerp(q1, ball), c,
                                1.0 + (s1.x - 1.0) * ball)
        u = min(max((f - 1.0) / (dash - 1.0), 0.0), 1.0)
        angle = 2.0 * math.pi * turns * (1.0 - (1.0 - u) ** 2)
        spin = Matrix.Translation(mid) @ Matrix.Rotation(angle, 4, "X") @ Matrix.Translation(-mid)
        low = min((spin @ m @ p).z for g, m in packed.items() for p in groups[g]["pts"])
        spin = Matrix.Translation(Vector((0.0, -mid.y * ball, -low))) @ spin
        spins.append(spin)
        out.append({g: spin @ m for g, m in packed.items()})
        top = max((m @ p).z for g, m in out[-1].items() for p in groups[g]["pts"])
        print(f"GOLEM roulade {turns} tour(s), image {f} : {math.degrees(angle):.0f}°, hauteur {top:.2f}")
    return spins, out
