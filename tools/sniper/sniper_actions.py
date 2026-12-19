"""Les animations du Sniper, pose par pose (30 images/s).

Chaque animation : {"base": (animation KayKit, vitesse, image de départ, en boucle), "keys": [...]}.
Une clé : (image, {champs}, interpolation). Un champ absent garde sa dernière valeur.

    gun      pose du fusil : pos (poignée), aim (direction du canon), up (dessus de l'arme),
             space ("chest" par défaut : suit le torse ; "world" : fixe par rapport au sol)
    lh       point visé par la main gauche : ("gun", p) sur le fusil, ("world", p), ou p (torse)
    elbow_l, elbow_r   point vers lequel pointe le coude (mêmes repères)
    body     écarts de pose ajoutés à l'animation de base : {os: rotation} ou {os: (rotation, translation)}
    base_w   part de l'animation de base (1 : entière, 0 : pose de repos)

Axes : x = gauche du personnage, y = arrière, z = haut. Le personnage regarde vers -y.
"""

# Prises de la main gauche sur le fusil (repère de l'arme : canon vers -y, dessus vers +z).
FORE = ("gun", (0.0, -0.48, -0.075))   # sous le fût, sur la bande de toile
MAG = ("gun", (0.0, -0.31, -0.075))    # juste devant le chargeur
BUTT = ("gun", (0.02, 0.26, -0.12))    # sous la crosse (appui couché)

# Port d'arme : fusil en travers du torse, canon vers le bas à gauche, crosse sous la capuche à droite.
CARRY = {"pos": (-0.26, -0.43, 1.04), "aim": (0.88, -0.22, -0.42), "up": (0.1, -0.5, 0.85)}
CARRY_UP = {"pos": (-0.26, -0.43, 1.052), "aim": (0.88, -0.22, -0.40), "up": (0.1, -0.5, 0.85)}
CARRY_RUN_A = {"pos": (-0.27, -0.43, 1.05), "aim": (0.90, -0.25, -0.30), "up": (0.1, -0.5, 0.85)}
CARRY_RUN_B = {"pos": (-0.27, -0.43, 1.06), "aim": (0.90, -0.25, -0.23), "up": (0.1, -0.5, 0.85)}

# Tir debout : corps de profil (épaule gauche en avant), fusil le long du flanc droit, à l'horizontale.
TWIST = {"hips": (0, 0, -26), "spine": (0, 0, -22), "chest": (0, 0, -22), "head": (12, -7, 60)}
TWIST_KICK = {"hips": (0, 0, -26), "spine": (-3, 0, -22), "chest": (-5, 0, -22), "head": (8, -7, 60)}
NO_TWIST = {"hips": (0, 0, 0), "spine": (0, 0, 0), "chest": (0, 0, 0), "head": (0, 0, 0)}
AIM = {"pos": (-0.38, -0.22, 0.90), "aim": (0, -1, 0), "space": "world"}
AIM_KICK = {"pos": (-0.38, -0.12, 0.925), "aim": (0, -1, 0.11), "space": "world"}

# Couché : buste relevé sur les coudes, jambes à plat, fusil posé devant, main gauche sous la crosse.
PRONE = {
    "hips": ((68, 0, 0), (0, 0.25, -0.11)), "spine": (-6, 0, 0), "chest": (-6, 0, 0), "head": (-48, 0, 0),
    "ul": (8, -16, 0), "ll": (22, 0, 0), "ft": (48, 0, 0),
}
PRONE_BREATH = dict(PRONE, spine=(-7.5, 0, 0), chest=(-7.5, 0, 0), head=(-46, 0, 0))
PRONE_KICK = dict(PRONE, spine=(-8, 0, 0), chest=(-9, 0, 0), head=(-52, 0, 0))
STAND = {"hips": ((0, 0, 0), (0, 0, 0)), "spine": (0, 0, 0), "chest": (0, 0, 0), "head": (0, 0, 0),
         "ul": (0, 0, 0), "ll": (0, 0, 0), "ft": (0, 0, 0)}
HALFWAY = {"hips": ((38, 0, 0), (0, 0.10, -0.16)), "spine": (4, 0, 0), "chest": (4, 0, 0), "head": (-24, 0, 0),
           "ul": (-52, -10, 0), "ll": (62, 0, 0), "ft": (-10, 0, 0)}
PRONE_GUN = {"pos": (-0.10, -0.82, 0.30), "aim": (0, -1, 0.0), "space": "world"}
PRONE_GUN_B = {"pos": (-0.10, -0.82, 0.302), "aim": (0.012, -1, 0.004), "space": "world"}
PRONE_GUN_KICK = {"pos": (-0.10, -0.74, 0.315), "aim": (0, -1, 0.07), "space": "world"}
HALF_GUN = {"pos": (-0.22, -0.62, 0.62), "aim": (0.45, -0.85, -0.12), "space": "world"}
PRONE_ELBOWS = {"elbow_l": ("world", (0.95, -0.35, -0.2)), "elbow_r": ("world", (-0.95, -0.25, -0.2))}
STAND_ELBOWS = {"elbow_l": (0.75, 0.15, 0.55), "elbow_r": (-0.75, 0.35, 0.55)}

# Pose d'une mine : fusil relevé le long du flanc droit pendant que la main gauche travaille.
PLANT_GUN = {"pos": (-0.46, -0.28, 0.82), "aim": (0.10, -0.35, 0.93), "up": (0, -1, 0.3), "space": "world"}

ACTIONS = {
    # Attente : port d'arme, respiration, regard qui balaie.
    "Rifle_Idle": {"loop": True, "base": ("Idle", 1.0, 0.0, True), "keys": [
        (0, {"gun": CARRY, "lh": FORE, "body": {"head": (0, 0, 10)}}),
        (16, {"gun": CARRY_UP}),
        (32, {"gun": CARRY, "body": {"head": (2, 0, -14)}}),
        (48, {"gun": CARRY_UP}),
        (64, {"gun": CARRY, "body": {"head": (0, 0, 10)}}),
    ]},
    # Course : fusil serré contre le torse, plus horizontal.
    "Rifle_Run": {"loop": True, "base": ("Running_A", 1.0, 0.0, True), "keys": [
        (0, {"gun": CARRY_RUN_A, "lh": FORE}),
        (6, {"gun": CARRY_RUN_B}),
        (12, {"gun": CARRY_RUN_A}),
        (18, {"gun": CARRY_RUN_B}),
        (24, {"gun": CARRY_RUN_A}),
    ]},
    # Tir debout : épaule, coup de feu (image 6), recul, retour au port d'arme.
    "Rifle_Shoot": {"base": ("Idle", 1.0, 0.0, True), "keys": [
        (0, {"gun": CARRY, "lh": FORE, "body": NO_TWIST}),
        (5, {"gun": AIM, "lh": MAG, "body": TWIST}, "out"),
        (6, {"gun": AIM}),
        (8, {"gun": AIM_KICK, "body": TWIST_KICK}, "out"),
        (14, {"gun": AIM, "body": TWIST}),
        (18, {"gun": AIM}),
        (24, {"gun": CARRY, "lh": FORE, "body": NO_TWIST}),
    ]},
    # Visée debout tenue (boucle).
    "Rifle_Aim": {"loop": True, "base": ("Idle", 0.5, 0.0, True), "keys": [
        (0, {"gun": AIM, "lh": MAG, "body": TWIST}),
        (32, {"gun": dict(AIM, pos=(-0.38, -0.22, 0.908), aim=(0.01, -1, 0.005))}),
        (64, {"gun": AIM}),
    ]},
    # Pose d'une mine : se penche, la main gauche va au sol, le fusil reste dans la main droite.
    "Rifle_Plant": {"base": ("PickUp", 1.3, 0.0, False), "keys": [
        (0, {"gun": CARRY, "lh": FORE, "body": {"spine": (0, 0, 0), "chest": (0, 0, 0), "head": (0, 0, 0)}}),
        (10, {"gun": PLANT_GUN, "lh": ("world", (0.14, -0.62, 0.22)),
              "body": {"spine": (5, 0, 0), "chest": (5, 0, 0), "head": (-26, 0, 0)}}),
        (16, {"lh": ("world", (0.14, -0.66, 0.15))}),
        (22, {"gun": PLANT_GUN, "lh": ("world", (0.14, -0.58, 0.42)),
              "body": {"spine": (3, 0, 0), "chest": (3, 0, 0), "head": (-14, 0, 0)}}),
        (30, {"gun": CARRY, "lh": FORE, "body": {"spine": (0, 0, 0), "chest": (0, 0, 0), "head": (0, 0, 0)}}),
    ]},
    # Se coucher.
    "Prone_In": {"base": ("Idle", 1.0, 0.0, True), "keys": [
        (0, dict({"gun": CARRY, "lh": FORE, "body": STAND, "base_w": 1.0}, **STAND_ELBOWS)),
        (8, {"gun": HALF_GUN, "lh": MAG, "body": HALFWAY, "base_w": 0.0}, "in"),
        (16, dict({"gun": PRONE_GUN, "lh": BUTT, "body": PRONE}, **PRONE_ELBOWS), "out"),
    ]},
    # Couché, à l'affût (boucle).
    "Prone_Idle": {"loop": True, "keys": [
        (0, dict({"gun": PRONE_GUN, "lh": BUTT, "body": PRONE}, **PRONE_ELBOWS)),
        (30, {"gun": PRONE_GUN_B, "body": PRONE_BREATH}),
        (60, {"gun": PRONE_GUN, "body": PRONE}),
    ]},
    # Tir couché : coup de feu à l'image 2, recul, retour.
    "Prone_Shoot": {"keys": [
        (0, dict({"gun": PRONE_GUN, "lh": BUTT, "body": PRONE}, **PRONE_ELBOWS)),
        (2, {"gun": PRONE_GUN}),
        (4, {"gun": PRONE_GUN_KICK, "body": PRONE_KICK}, "out"),
        (12, {"gun": PRONE_GUN, "body": PRONE}),
        (20, {"gun": PRONE_GUN}),
    ]},
    # Se relever.
    "Prone_Out": {"base": ("Idle", 1.0, 0.0, True), "keys": [
        (0, dict({"gun": PRONE_GUN, "lh": BUTT, "body": PRONE, "base_w": 0.0}, **PRONE_ELBOWS)),
        (8, {"gun": HALF_GUN, "lh": MAG, "body": HALFWAY, "base_w": 0.0}, "in"),
        (16, dict({"gun": CARRY, "lh": FORE, "body": STAND, "base_w": 1.0}, **STAND_ELBOWS), "out"),
    ]},
}
