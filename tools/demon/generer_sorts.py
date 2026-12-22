# Génère les effets des quatre sorts du Démon de feu dans Blender (maillages, squelettes, animations, export GLB).
# Usage : blender -b -P generer_sorts.py -- <dossier_sortie>   (écrit sorts/*.glb et textures/*.png)
# Le héros lui-même est produit par build_demon.py.
import bpy, bmesh, math, sys, os, random
import numpy as np
from mathutils import Vector, Matrix, Euler, Quaternion

OUT = os.path.abspath(sys.argv[sys.argv.index("--")+1])
random.seed(7)
for _ in range(1151): random.getrandbits(32)   # position du tirage qui a donné les effets actuels du jeu
rad = math.radians

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
os.makedirs(OUT + "/textures", exist_ok=True)

# =====================================================================
# Textures procédurales (numpy), enregistrées en PNG pour l'export GLB
# =====================================================================
def bruit(w, h, fx, fy, seed):
    """Bruit de valeur périodique (raccord parfait en u et v)."""
    g = np.random.default_rng(seed).random((fy, fx))
    x = np.arange(w) * fx / w; y = np.arange(h) * fy / h
    xi = x.astype(int); yi = y.astype(int); xf = x - xi; yf = y - yi
    sx = (xf*xf*(3-2*xf))[None, :]; sy = (yf*yf*(3-2*yf))[:, None]
    g00 = g[np.ix_(yi % fy, xi % fx)]; g10 = g[np.ix_(yi % fy, (xi+1) % fx)]
    g01 = g[np.ix_((yi+1) % fy, xi % fx)]; g11 = g[np.ix_((yi+1) % fy, (xi+1) % fx)]
    return (g00*(1-sx) + g10*sx)*(1-sy) + (g01*(1-sx) + g11*sx)*sy

def fbm(w, h, fx, fy, octaves, seed):
    out = np.zeros((h, w)); amp = 1.0; tot = 0.0
    for o in range(octaves):
        out += amp * bruit(w, h, fx*2**o, fy*2**o, seed+o); tot += amp; amp *= 0.5
    return out / tot

def rampe(t, stops):
    """Dégradé de couleurs : stops = [(position, (r,g,b)), ...]."""
    xs = [s[0] for s in stops]
    return np.stack([np.interp(t, xs, [s[1][c] for s in stops]) for c in range(3)], axis=-1)

def image(nom, rgb):
    h, w = rgb.shape[:2]
    px = np.concatenate([np.clip(rgb, 0, 1), np.ones((h, w, 1))], axis=-1).astype(np.float32)
    img = bpy.data.images.new(nom, w, h, alpha=False)
    img.pixels.foreach_set(px.ravel())
    img.filepath_raw = f"{OUT}/textures/{nom}.png"; img.file_format = 'PNG'; img.save()
    return img

FEU = [(0.0, (0, 0, 0)), (0.25, (0.45, 0.02, 0.0)), (0.55, (1.0, 0.22, 0.02)), (0.8, (1.0, 0.62, 0.10)), (1.0, (1.0, 0.95, 0.62))]

def texture_lave(W=1024, H=1024):
    v = (np.arange(H) / (H-1))[:, None]                  # 0 = ourlet (sol), 1 = taille
    warp = fbm(W, H, 4, 4, 3, 11) - 0.5
    n = fbm(W, H, 14, 3, 5, 3)                            # veines étirées verticalement (coulées)
    n = np.clip(n + warp*0.25, 0, 1)
    crete = 1 - np.abs(2*n - 1)
    crete2 = 1 - np.abs(2*fbm(W, H, 9, 5, 4, 23) - 1)
    largeur = 0.05 + 0.75 * np.clip(1 - v/0.55, 0, 1)**1.6  # veines fines en haut, lave pleine en bas
    I = np.clip((crete - (1 - largeur)) / np.maximum(largeur, 1e-3), 0, 1)
    I = np.maximum(I, 0.6*np.clip((crete2 - (1 - largeur*0.6)) / np.maximum(largeur*0.6, 1e-3), 0, 1))
    I *= np.clip((0.97 - v) / 0.35, 0, 1)                  # s'éteint vers la taille
    I = np.clip(I + 0.35*np.clip(1 - v/0.22, 0, 1)**2, 0, 1)
    croute = fbm(W, H, 24, 24, 4, 41)
    I *= 0.75 + 0.5*croute
    emis = rampe(np.clip(I, 0, 1)**0.9, FEU)
    base = np.stack([0.060 + 0.05*croute, 0.042 + 0.03*croute, 0.040 + 0.03*croute], axis=-1)
    base = base*(1 - I[..., None]) + np.array([0.35, 0.05, 0.02])*I[..., None]
    return image("lave_couleur", base), image("lave_emission", emis)

def texture_flamme(W=32, H=256):
    v = (np.arange(H) / (H-1))[:, None] * np.ones((1, W))
    return image("flamme_emission", rampe(v, [(0.0, (1.0, 0.93, 0.60)), (0.18, (1.0, 0.72, 0.16)), (0.45, (1.0, 0.36, 0.03)),
                                               (0.75, (0.85, 0.10, 0.0)), (1.0, (0.40, 0.02, 0.0))]))

# =====================================================================
# Matériaux
# =====================================================================
def srgb(h):
    h = h.lstrip('#'); c = [int(h[i:i+2], 16)/255 for i in (0, 2, 4)]
    return tuple(((x+0.055)/1.055)**2.4 if x > 0.04045 else x/12.92 for x in c)

def principled(m):
    return next(n for n in m.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')

def mat(name, hexa, rough=0.5, metal=0.0, emis=None, force=0.0):
    m = bpy.data.materials.new(name); m.use_nodes = True
    b = principled(m)
    b.inputs["Base Color"].default_value = (*srgb(hexa), 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if emis:
        b.inputs["Emission Color"].default_value = (*srgb(emis), 1)
        b.inputs["Emission Strength"].default_value = force
    m.diffuse_color = (*srgb(emis or hexa), 1)
    return m

def mat_tex(name, img_base, img_emis, force, rough=0.8, apercu="ff5a10"):
    m = bpy.data.materials.new(name); m.use_nodes = True
    nt = m.node_tree; b = principled(m)
    b.inputs["Roughness"].default_value = rough
    if img_base:
        t = nt.nodes.new("ShaderNodeTexImage"); t.image = img_base; t.location = (-400, 300)
        nt.links.new(t.outputs["Color"], b.inputs["Base Color"])
    else:
        b.inputs["Base Color"].default_value = (0, 0, 0, 1)
    te = nt.nodes.new("ShaderNodeTexImage"); te.image = img_emis; te.location = (-400, -100)
    nt.links.new(te.outputs["Color"], b.inputs["Emission Color"])
    uvn = nt.nodes.new("ShaderNodeUVMap"); uvn.uv_map = "UVMap"; uvn.location = (-650, 100)
    for n in nt.nodes:
        if n.type == 'TEX_IMAGE': nt.links.new(uvn.outputs["UV"], n.inputs["Vector"])
    b.inputs["Emission Strength"].default_value = force
    m.diffuse_color = (*srgb(apercu), 1)
    return m

lave_c, lave_e = texture_lave()
M = {
 "coeur":   mat("CoeurDeFeu", "401000", 0.4, emis="ff9a20", force=5.0),
 "lave":    mat_tex("Lave", lave_c, lave_e, 2.5, rough=0.75),
 "flamme":  mat_tex("Flamme", None, texture_flamme(), 3.0, rough=1.0, apercu="ff7a18"),
}

# =====================================================================
# Outils de modélisation
# =====================================================================


def finish(o, material, parent=None, sm=True, angle=45, groupe=None):
    if material: o.data.materials.append(material)
    for p in o.data.polygons: p.use_smooth = sm
    if sm:
        try: o.data.set_sharp_from_angle(angle=rad(angle))
        except Exception: pass
    if parent: (groupe if groupe is not None else PARENTS).append((o, parent))
    return o

def objet(name, bm):
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new(name, me); scene.collection.objects.link(o)
    return o

def loft(name, rings, material=None, parent=None, vs=None, closed=True, caps=True, sm=True, angle=45,
         u_rep=1.0, haut=False, groupe=None):
    """Peau tendue entre des anneaux de points (avec UV : u autour, v le long)."""
    bm = bmesh.new(); uvl = bm.loops.layers.uv.new("UVMap")
    m_, n = len(rings), len(rings[0])
    V = [[bm.verts.new(p) for p in r] for r in rings]
    if vs is None: vs = [i/(m_-1) for i in range(m_)]
    nj = n if closed else n-1
    for i in range(m_-1):
        for j in range(nj):
            j2 = (j+1) % n
            f = bm.faces.new((V[i][j], V[i][j2], V[i+1][j2], V[i+1][j]))
            for l, (u_, v_) in zip(f.loops, ((j/nj, vs[i]), ((j+1)/nj, vs[i]), ((j+1)/nj, vs[i+1]), (j/nj, vs[i+1]))):
                l[uvl].uv = (u_*u_rep, v_)
    if closed and caps:
        for ring, v_ in ((V[0], vs[0]), (V[-1], vs[-1])):
            f = bm.faces.new(ring)
            for l in f.loops: l[uvl].uv = (0.5*u_rep, v_)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if haut:
        bm.normal_update()
        if sum(f.normal.z for f in bm.faces) < 0: bmesh.ops.reverse_faces(bm, faces=bm.faces)
    return finish(objet(name, bm), material, parent, sm, angle, groupe)

def tube(name, pts, radii, material, parent=None, segs=10, squash=(1, 1), ref=(0, 0, 1), sm=True, angle=45, groupe=None):
    pts = [Vector(p) for p in pts]; n = len(pts)
    T = [(pts[min(i+1, n-1)] - pts[max(i-1, 0)]).normalized() for i in range(n)]
    N = Vector(ref)
    if abs(N.dot(T[0])) > 0.95: N = Vector((1, 0, 0)) if abs(T[0].x) < 0.9 else Vector((0, 1, 0))
    rings = []
    for i in range(n):
        N = (N - T[i]*N.dot(T[i])).normalized(); B = T[i].cross(N)
        r = radii[i] if hasattr(radii, '__len__') else radii
        rings.append([pts[i] + (N*math.cos(a)*squash[0] + B*math.sin(a)*squash[1])*r
                      for a in (2*math.pi*j/segs for j in range(segs))])
    return loft(name, rings, material, parent, sm=sm, angle=angle, groupe=groupe)

def courbe(pts, n):
    """Rééchantillonne un chemin en spline de Catmull-Rom."""
    P = [Vector(p) for p in pts]; P = [P[0]*2 - P[1]] + P + [P[-1]*2 - P[-2]]
    out = []; segs = len(P) - 3
    for k in range(n):
        t = k/(n-1)*segs; i = min(int(t), segs-1); u = t - i
        p0, p1, p2, p3 = P[i:i+4]
        out.append(0.5*((2*p1) + (-p0+p2)*u + (2*p0-5*p1+4*p2-p3)*u*u + (-p0+3*p1-3*p2+p3)*u**3))
    return out

def sphere_m(name, mat4, material, parent=None, seg=20, rings=10, sm=True, groupe=None):
    bm = bmesh.new(); bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=rings, radius=1.0)
    bmesh.ops.transform(bm, matrix=mat4, verts=bm.verts)
    if mat4.determinant() < 0: bmesh.ops.reverse_faces(bm, faces=bm.faces)
    return finish(objet(name, bm), material, parent, sm, 60, groupe)

def m_trs(loc, rot=(0, 0, 0), r3=(1, 1, 1)):
    return Matrix.Translation(Vector(loc)) @ Euler([rad(a) for a in rot], 'XYZ').to_matrix().to_4x4() @ Matrix.Diagonal((*r3, 1))



def gemme(name, mat4, material, parent=None, groupe=None):
    return sphere_m(name, mat4, material, parent, seg=4, rings=2, sm=False, groupe=groupe)

def pique(name, base, direction, L, r, material, parent, courbure=0.0, axe=(0, 0, 1), segs=6, n=5, groupe=None):
    d = Vector(direction).normalized(); b = Vector(base) - d*0.02; ax = Vector(axe)
    ts = [i/(n-1) for i in range(n)]
    return tube(name, [b + d*(L+0.02)*t + ax*courbure*L*t*t for t in ts], [max(r*(1-t)**0.85, 0.0008) for t in ts],
                material, parent, segs=segs, angle=30, groupe=groupe)



def flamme(name, base, direction, h, r, parent, segs=8, n=12, ond=0.10, groupe=None):
    d = Vector(direction).normalized(); base = Vector(base) - d*0.02
    c1 = d.cross(Vector((0, 1, 0)))
    if c1.length < 0.1: c1 = d.cross(Vector((1, 0, 0)))
    c1.normalize(); c2 = d.cross(c1)
    ph, ph2 = random.uniform(0, 6.28), random.uniform(0, 6.28)
    pts, rr = [], []
    for i in range(n):
        t = i/(n-1)
        pts.append(base + d*h*t + c1*(ond*h*t*math.sin(2*math.pi*t*0.9 + ph)) + c2*(ond*0.6*h*t*math.sin(2*math.pi*t*0.7 + ph2)))
        rr.append(max(r*((0.45 + 0.55*(t/0.22)**0.7) if t < 0.22 else ((1-t)/0.78)**1.15), 0.0008))
    return tube(name, pts, rr, M["flamme"], parent, segs=segs, groupe=groupe)




OS = []
def os_(nom, a, b, parent=None, connect=False): OS.append((nom, Vector(a), Vector(b), parent, connect))

X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))
AVANT = -Y   # le personnage regarde vers -Y ; côté gauche (L) = +X

# =====================================================================
# Squelette + peau (chaque pièce suit son os ; un seul maillage par sort)
# =====================================================================
def squelette(nom, liste):
    data = bpy.data.armatures.new(nom + "_Squelette")
    sq = bpy.data.objects.new(nom, data); scene.collection.objects.link(sq)
    data.display_type = 'STICK'
    bpy.ops.object.select_all(action='DESELECT')
    bpy.context.view_layer.objects.active = sq; sq.select_set(True)
    bpy.ops.object.mode_set(mode='EDIT')
    for nom_, a_, b_, parent, connect in liste:
        eb = data.edit_bones.new(nom_); eb.head = a_; eb.tail = b_; eb.roll = 0.0
    for nom_, a_, b_, parent, connect in liste:
        if parent:
            eb = data.edit_bones[nom_]; eb.parent = data.edit_bones[parent]; eb.use_connect = connect
    bpy.ops.object.mode_set(mode='OBJECT'); sq.select_set(False)
    return sq

def fusionner(nom, pieces, sq):
    objs = []
    for o, bone in pieces:
        o.vertex_groups.new(name=bone).add(range(len(o.data.vertices)), 1.0, 'REPLACE'); objs.append(o)
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs: o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]; bpy.ops.object.join()
    o = bpy.context.object; o.name = nom; o.data.name = nom
    uv = o.data.uv_layers.get("UVMap")
    if uv: o.data.uv_layers.active = uv; uv.active_render = True
    if o.data.validate(): print("maillage corrigé :", nom)
    o.parent = sq
    md = o.modifiers.new("Squelette", "ARMATURE"); md.object = sq
    o.select_set(False)
    return o
# =====================================================================
# Poses et animations
# =====================================================================
FPS = 24
ECH0 = (0.001, 0.001)
def _rot(rots):
    R = Matrix.Identity(3)
    for ax, deg in rots:
        R = Matrix.Rotation(rad(deg), 3, ax if isinstance(ax, str) else Vector(ax).normalized()) @ R
    return R
def poser(bone, rots=(), loc=None, ech=None, *, sq):
    """Rotations successives (axe, degrés) dans le repère du corps au repos ; loc en mètres (repère corps) ;
    ech = (latéral, longueur de l'os)."""
    pb = sq.pose.bones[bone]; B = sq.data.bones[bone].matrix_local.to_3x3()
    pb.rotation_mode = 'QUATERNION'; pb.rotation_quaternion = (B.inverted() @ _rot(rots) @ B).to_quaternion()
    pb.location = B.inverted() @ Vector(loc) if loc is not None else (0, 0, 0)
    pb.scale = (ech[0], ech[1], ech[0]) if ech is not None else (1, 1, 1)

def pose_complete(extra, sq):
    """extra = {os: (rotations, déplacement, échelle)}."""
    for pb in sq.pose.bones:
        rots, loc, ech = extra.get(pb.name, ((), None, None))
        poser(pb.name, rots, loc, ech, sq=sq)

def vac(f, N, k):
    """Vacillement pseudo-aléatoire, périodique sur N images."""
    t = 2*math.pi*f/N
    return 0.5*math.sin(2*t + 1.7*k) + 0.3*math.sin(5*t + 2.9*k) + 0.2*math.sin(7*t + 4.1*k)
def lisse(x): x = min(1.0, max(0.0, x)); return x*x*(3 - 2*x)
ECH0 = (0.001, 0.001)
def activer(act, sq):
    if sq.animation_data is None: sq.animation_data_create()
    ad = sq.animation_data; ad.action = act
    try:
        if act is not None and len(act.slots) and ad.action_slot is None: ad.action_slot = act.slots[0]
    except Exception: pass
def cuire(nom, fonction, N, boucle=True, *, sq):
    """Enregistre une animation image par image (N images ; N+1 = 1 si boucle)."""
    act = bpy.data.actions.new(nom); act.use_fake_user = True; activer(act, sq)
    prec = {}
    for i in range(N + 1):
        pose_complete(fonction(i if (boucle or i < N) else N, N), sq)
        for pb in sq.pose.bones:
            q = pb.rotation_quaternion.copy()
            if pb.name in prec and prec[pb.name].dot(q) < 0: q.negate(); pb.rotation_quaternion = q
            prec[pb.name] = q
            for ch in ("rotation_quaternion", "location", "scale"): pb.keyframe_insert(ch, frame=i + 1)
    try:
        act.frame_range = (1, N + 1); act.use_frame_range = True; act.use_cyclic = boucle
    except Exception: pass
    return act
def ranger(sq, actions, active):
    """Les animations non actives sont rangées dans des pistes NLA muettes (elles sont ainsi exportées en GLB)."""
    for nom, act in actions.items():
        if nom != active:
            tr = sq.animation_data.nla_tracks.new(); tr.name = nom; tr.strips.new(nom, 1, act); tr.mute = True
    activer(actions[active], sq)
scene.render.fps = FPS
# =====================================================================
# Sorts de feu : objets séparés (squelette + maillage + animations), exportés dans sorts/*.glb
#   Embrasement  : à poser sur la cible. Debut → Brule (boucle, à répéter le temps voulu) → Fin
#   Boule de feu : projectile orienté vers -Y. Vol (boucle) → Impact (explosion)
#   Souffle      : cône de flammes vers -Y. Debut → Boucle → Fin
#   Éruption     : colonne de flammes jaillissant du sol sous la cible (animation unique)
# =====================================================================
col_sorts = bpy.data.collections.new("Sorts"); scene.collection.children.link(col_sorts)
def nouveau_sort():
    global OS
    OS = []; return []
def finir_sort(nom, pieces):
    sq = squelette(nom, OS); me = fusionner(nom + ".Maillage", pieces, sq=sq)
    for o in (sq, me):
        for c in list(o.users_collection): c.objects.unlink(o)
        col_sorts.objects.link(o)
    return sq, me
def disque_lave(nom, R, bone, groupe, v0=0.03, v1=0.60, n=40, nr=9):
    rings = []; vs = []
    for i in range(nr):
        t = i/(nr - 1); r = 0.02 + (R - 0.02)*t
        rings.append([Vector((r*(1 + t*(0.12*math.sin(3*a + 1) + 0.07*math.sin(7*a + 2)))*math.cos(a),
                              r*(1 + t*(0.12*math.sin(3*a + 1) + 0.07*math.sin(7*a + 2)))*math.sin(a), 0.010 - 0.004*t))
                      for a in (2*math.pi*j/n for j in range(n))]); vs.append(v0 + (v1 - v0)*t)
    return loft(nom, rings, M["lave"], bone, vs=vs, caps=False, haut=True, groupe=groupe)
N_BOUCLE = 32          # toutes les boucles (brûlure, vol) font 32 images

# ---------------- Embrasement (gabarit : cible debout d'environ 1,8 m ; à mettre à l'échelle de la cible)
pc = nouveau_sort()
os_("Racine", (0, 0, 0), (0, -0.3, 0))
os_("Sol", (0, 0, 0), (0, 0, 0.2), "Racine")
# pas de flaque de lave sous la cible : seulement les flammes (l'os Sol reste pour les animations)
for k in (1, 2, 3): os_(f"Base.{k}", (0, 0, 0), (0, 0, 0.2), "Racine")
for i in range(14):
    a = 2*math.pi*(i + random.uniform(-0.3, 0.3))/14; r = random.uniform(0.36, 0.52); rd = Vector((math.cos(a), math.sin(a), 0))
    flamme(f"Embrasement.Base.{i}", rd*r + Z*0.01, Z - rd*0.12, random.uniform(0.50, 1.00), random.uniform(0.07, 0.10),
           f"Base.{i % 3 + 1}", groupe=pc)
NM = 8; H_MONTEE = (0.15, 1.45); Z_MONTEE = 0.80
for k in range(NM):
    a = 2*math.pi*((k*3) % NM)/NM + random.uniform(-0.2, 0.2); rd = Vector((math.cos(a), math.sin(a), 0)); tg = Z.cross(rd)
    p = rd*0.30 + Z*Z_MONTEE; bone = f"Montee.{k+1}"
    os_(bone, p, p + Z*0.2, "Racine")
    flamme(f"Embrasement.Montee.{k}", p - Z*0.25, Z - rd*0.10, random.uniform(0.65, 0.90), 0.105, bone, n=12, ond=0.14, groupe=pc)
    for sg in (1, -1):
        flamme(f"Embrasement.Montee.{k}.{sg}", p - Z*0.20 + tg*sg*0.13 + rd*0.03, Z + tg*sg*0.15, random.uniform(0.30, 0.45), 0.07,
               bone, segs=6, n=9, groupe=pc)
        q = p + rd*random.uniform(0.08, 0.18) + tg*sg*random.uniform(0.05, 0.2) + Z*random.uniform(0.15, 0.55)
        gemme(f"Embrasement.Braise.{k}.{sg}", m_trs(q, (random.uniform(0, 90), random.uniform(0, 90), 0), (0.018, 0.018, 0.026)), M["coeur"], bone, groupe=pc)
os_("Cime", (0, 0, 1.45), (0, 0, 1.65), "Racine")
for i in range(6):
    a = 2*math.pi*(i + random.uniform(-0.25, 0.25))/6; rd = Vector((math.cos(a), math.sin(a), 0))
    flamme(f"Embrasement.Cime.{i}", rd*0.16 + Z*1.40, Z + rd*0.10, random.uniform(0.50, 0.85), 0.11, "Cime", groupe=pc)
sq_e, me_e = finir_sort("Embrasement", pc)

def embr_brule(f, N=N_BOUCLE, env=(1, 1, 1, 1)):
    """Boucle de brûlure. env = intensité (0..1) du sol, des flammes de base, des flammes montantes et de la cime."""
    e = {}; mx = lambda x: max(x, 0.001)
    e["Sol"] = ([], None, (mx(env[0]*(1 + 0.03*vac(f, N, 1))), 1))
    for k in (1, 2, 3):
        v = vac(f, N, k + 2)
        e[f"Base.{k}"] = ([], None, (mx(env[1]**0.5*(1 - 0.05*v)), mx(env[1]*(1 + 0.22*v))))
    for k in range(NM):   # les foyers montent le long de la cible en grossissant puis s'éteignent, à tour de rôle
        u = (f/N + k/NM) % 1.0; z = H_MONTEE[0] + u*(H_MONTEE[1] - H_MONTEE[0])
        s = lisse(u/0.15)**0.7 * (1 - u)**0.8 * 1.25 * env[2]
        e[f"Montee.{k+1}"] = ([('X', 6*vac(f, N, k + 10)), ('Y', 6*vac(f, N, k + 20))], (0, 0, z - Z_MONTEE),
                              (mx(s*(1 + 0.10*vac(f, N, k + 30))), mx(s*(1 + 0.25*vac(f, N, k + 40)))))
    v = vac(f, N, 50)
    e["Cime"] = ([('X', 5*vac(f, N, 51)), ('Y', 5*vac(f, N, 52))], None, (mx(env[3]*(1 - 0.06*v)), mx(env[3]*(1 + 0.2*v))))
    return e
def embr_debut(f, N=14):
    g = f/N
    return embr_brule((f - N) % N_BOUCLE, N_BOUCLE, (lisse(g/0.5), lisse(g/0.6), lisse((g - 0.25)/0.75), lisse((g - 0.5)/0.5)))
def embr_fin(f, N=18):
    g = f/N
    return embr_brule(f % N_BOUCLE, N_BOUCLE, (1 - lisse((g - 0.5)/0.5), 1 - lisse((g - 0.3)/0.6), 1 - lisse(g/0.6), 1 - lisse(g/0.4)))
ACT_E = {"Embrasement.Debut": cuire("Embrasement.Debut", embr_debut, 14, False, sq=sq_e),
         "Embrasement.Fin": cuire("Embrasement.Fin", embr_fin, 18, False, sq=sq_e),
         "Embrasement.Brule": cuire("Embrasement.Brule", embr_brule, N_BOUCLE, True, sq=sq_e)}
ranger(sq_e, ACT_E, "Embrasement.Brule")

# ---------------- Boule de feu
pc = nouveau_sort()
os_("Racine", (0, 0, 0), (0, -0.3, 0))
os_("Noyau", (0, 0, 0), (0, -0.2, 0), "Racine")
os_("Eclair", (0, 0, 0), (0, 0, 0.2), "Racine")
sphere_m("Boule.Noyau", m_trs((0, 0, 0), (0, 0, 0), (0.15, 0.17, 0.15)), M["coeur"], "Noyau", seg=16, rings=10, groupe=pc)
sphere_m("Boule.Eclair", m_trs((0, 0, 0), (0, 0, 0), (0.22, 0.22, 0.22)), M["coeur"], "Eclair", seg=16, rings=10, groupe=pc)
for k in (1, 2, 3): os_(f"Queue.{k}", (0, 0, 0), (0, 0.3, 0), "Racine")
for i in range(16):       # flammes rabattues vers l'arrière (+Y) : la queue de comète
    a = 2*math.pi*(i + random.uniform(-0.3, 0.3))/16; rd = Vector((math.cos(a), 0, math.sin(a)))
    flamme(f"Boule.Queue.{i}", rd*0.13*random.uniform(0.6, 1.0) + Y*random.uniform(-0.08, 0.08), Y + rd*random.uniform(0.10, 0.38),
           random.uniform(0.50, 1.05), random.uniform(0.09, 0.14), f"Queue.{i % 3 + 1}", n=12, groupe=pc)
for i in range(6):        # petites flammes à l'avant
    a = 2*math.pi*(i + 0.5)/6; rd = Vector((math.cos(a), 0, math.sin(a)))
    flamme(f"Boule.Avant.{i}", rd*0.10 - Y*0.09, rd - Y*0.35, 0.20, 0.08, f"Queue.{i % 3 + 1}", segs=6, n=8, groupe=pc)
NE = 22; ECLATS = []
for k in range(NE):       # éclats de l'explosion, répartis sur une sphère
    zz = 1 - 2*(k + 0.5)/NE; rr_ = math.sqrt(1 - zz*zz); a = k*2.39996
    dk = Vector((rr_*math.cos(a), rr_*math.sin(a), zz)); ECLATS.append(dk)
    os_(f"Eclat.{k+1}", (0, 0, 0), dk*0.3, "Racine")
    flamme(f"Boule.Eclat.{k}", dk*0.05, dk, random.uniform(0.55, 1.05), random.uniform(0.075, 0.12), f"Eclat.{k+1}", n=12, ond=0.16, groupe=pc)
sq_b, me_b = finir_sort("BouleDeFeu", pc)

def boule_vol(f, N=N_BOUCLE):
    e = {"Racine": ([('Y', 720.0*f/N)], None, None)}           # deux tours sur elle-même par boucle
    e["Noyau"] = ([], None, (1 + 0.08*vac(f, N, 1), 1 + 0.08*vac(f, N, 2)))
    e["Eclair"] = ([], None, ECH0)
    for k in (1, 2, 3):
        v = vac(f, N, k + 3); e[f"Queue.{k}"] = ([], None, (1 - 0.06*v, 1 + 0.18*v))
    for k in range(NE): e[f"Eclat.{k+1}"] = ([], None, ECH0)
    return e
def boule_impact(f, N=16):
    g = f/N; e = {}; mx = lambda x: max(x, 0.001)
    e["Noyau"] = ([], None, (mx(1 - lisse(g/0.2)),)*2)
    fl = lisse(g/0.15)*(1 - lisse((g - 0.15)/0.35))
    e["Eclair"] = ([], None, (mx(2.0*fl),)*2)
    for k in (1, 2, 3): e[f"Queue.{k}"] = ([], None, (mx(1 - lisse(g/0.25)),)*2)
    for k in range(NE):
        dist = 0.75*(1 - (1 - g)**2.2)*(0.7 + 0.6*((k*7) % 5)/4)
        e[f"Eclat.{k+1}"] = ([], ECLATS[k]*dist, (mx(1.1*lisse(g/0.2)*(1 - lisse((g - 0.3)/0.7))), mx(1.3*lisse(g/0.15)*(1 - lisse((g - 0.45)/0.55)))))
    return e
ACT_B = {"BouleDeFeu.Impact": cuire("BouleDeFeu.Impact", boule_impact, 16, False, sq=sq_b),
         "BouleDeFeu.Vol": cuire("BouleDeFeu.Vol", boule_vol, N_BOUCLE, True, sq=sq_b)}
ranger(sq_b, ACT_B, "BouleDeFeu.Vol")

# ---------------- Souffle infernal (cône de flammes ; portée d'environ 2,6 m)
pc = nouveau_sort()
os_("Racine", (0, 0, 0), (0, -0.3, 0))
os_("Gueule", (0, 0, 0), (0, -0.2, 0), "Racine")
for i in range(6):
    a = 2*math.pi*(i + 0.5)/6; rd = Vector((math.cos(a), 0, math.sin(a)))
    flamme(f"Souffle.Gueule.{i}", rd*0.03 + Y*0.03, -Y + rd*0.25, random.uniform(0.35, 0.55), 0.06, "Gueule", segs=6, n=9, groupe=pc)
NJ = 12; PORTEE = 2.6; JET = []
for k in range(NJ):
    a = 2*math.pi*((k*5) % NJ)/NJ + random.uniform(-0.3, 0.3); rd = Vector((math.cos(a), 0, math.sin(a)))
    d0 = 0.2 + 0.2*k; p = -Y*d0; bone = f"Jet.{k+1}"; JET.append((rd*random.uniform(0.25, 1.0), d0))
    os_(bone, p, p - Y*0.3, "Racine")
    flamme(f"Souffle.Jet.{k}", p + Y*0.30, -Y + rd*0.10, random.uniform(0.70, 0.95), 0.14, bone, n=12, ond=0.14, groupe=pc)
    for j in range(3):
        b = 2*math.pi*(j + random.uniform(-0.3, 0.3))/3; rj = Vector((math.cos(b), 0, math.sin(b)))
        flamme(f"Souffle.Jet.{k}.{j}", p + Y*0.20 + rj*0.13, -Y + rj*0.30, random.uniform(0.35, 0.50), 0.075, bone, segs=6, n=9, groupe=pc)
sq_s, me_s = finir_sort("Souffle", pc)

def souffle_boucle(f, N=N_BOUCLE, pres=-9.0, loin=99.0, gueule=1.0):
    """Boucle du souffle : les foyers filent de la gueule vers l'avant en grossissant. Seuls ceux situés entre
    les distances pres et loin sont visibles (sert au départ et à l'arrêt du souffle)."""
    e = {}; mx = lambda x: max(x, 0.001)
    e["Gueule"] = ([], None, (mx(gueule*(1 - 0.08*vac(f, N, 1))), mx(gueule*(1 + 0.2*vac(f, N, 2)))))
    for k in range(NJ):
        u = (2*f/N + k/NJ) % 1.0; d = 0.12 + u*PORTEE; ecart, d0 = JET[k]
        s = (0.40 + 1.0*u) * lisse(u/0.08) * (1 - lisse((u - 0.72)/0.28)) * lisse((loin - d)/0.35) * lisse((d - pres)/0.35)
        e[f"Jet.{k+1}"] = ([('Y', 90*u*(1 if k % 2 else -1))], -Y*(d - d0) + ecart*d*0.20,
                           (mx(s*(1 + 0.10*vac(f, N, k + 10))), mx(s*(1 + 0.20*vac(f, N, k + 30)))))
    return e
def souffle_debut(f, N=8):
    g = f/N; return souffle_boucle((f - N) % N_BOUCLE, N_BOUCLE, loin=(PORTEE + 0.5)*g, gueule=lisse(g/0.4))
def souffle_fin(f, N=12, t0=0):
    g = f/N; return souffle_boucle((t0 + f) % N_BOUCLE, N_BOUCLE, pres=(PORTEE + 0.6)*g - 0.3, gueule=1 - lisse(g/0.3))
ACT_S = {"Souffle.Debut": cuire("Souffle.Debut", souffle_debut, 8, False, sq=sq_s),
         "Souffle.Fin": cuire("Souffle.Fin", souffle_fin, 12, False, sq=sq_s),
         "Souffle.Boucle": cuire("Souffle.Boucle", souffle_boucle, N_BOUCLE, True, sq=sq_s)}
ranger(sq_s, ACT_S, "Souffle.Boucle")

# ---------------- Éruption (colonne de flammes ; rayon d'environ 1,3 m, hauteur 3 m)
M["roche"] = mat("RocheVolcanique", "1c1614", 0.85)
pc = nouveau_sort()
os_("Racine", (0, 0, 0), (0, -0.3, 0))
os_("Sol", (0, 0, 0), (0, 0, 0.2), "Racine")
disque_lave("Eruption.Sol", 1.35, "Sol", pc)
os_("Roches", (0, 0, 0), (0, 0, 0.2), "Racine")
for i in range(9):
    a = 2*math.pi*(i + random.uniform(-0.3, 0.3))/9; rd = Vector((math.cos(a), math.sin(a), 0))
    pique(f"Eruption.Roche.{i}", rd*random.uniform(0.80, 1.10), Z + rd*random.uniform(0.35, 0.75), random.uniform(0.35, 0.70),
          random.uniform(0.07, 0.11), M["roche"], "Roches", segs=5, n=4, groupe=pc)
for k in (1, 2, 3): os_(f"Colonne.{k}", (0, 0, 0), (0, 0, 0.2), "Racine")
for i in range(7):
    a = 2*math.pi*i/6; rd = Vector((math.cos(a), math.sin(a), 0)); r = 0.0 if i == 6 else random.uniform(0.18, 0.40)
    flamme(f"Eruption.Colonne.{i}", rd*r + Z*0.01, Z + rd*0.05, 3.3 if i == 6 else random.uniform(2.0, 2.9),
           0.36 if i == 6 else random.uniform(0.24, 0.32), f"Colonne.{i % 3 + 1}", segs=10, n=18, ond=0.07, groupe=pc)
for k in (1, 2): os_(f"Couronne.{k}", (0, 0, 0), (0, 0, 0.2), "Racine")
for i in range(24):
    a = 2*math.pi*(i + random.uniform(-0.3, 0.3))/24; rd = Vector((math.cos(a), math.sin(a), 0)); grand = i % 2 == 0
    flamme(f"Eruption.Couronne.{i}", rd*(random.uniform(0.60, 0.92) if grand else random.uniform(1.00, 1.25)) + Z*0.01, Z + rd*0.18,
           random.uniform(0.9, 1.7) if grand else random.uniform(0.30, 0.60), random.uniform(0.13, 0.19) if grand else 0.07,
           f"Couronne.{i % 4 // 2 + 1}", segs=8 if grand else 6, n=12 if grand else 9, groupe=pc)
sq_r, me_r = finir_sort("Eruption", pc)

def eruption(f, N=40):
    """Le sol rougit et se fend (signal), la colonne jaillit (image 9), brûle, puis retombe."""
    e = {}; mx = lambda x: max(x, 0.001)
    e["Sol"] = ([], None, (mx(lisse(f/8)*(1 - lisse((f - 34)/6))), 1))
    e["Roches"] = ([], None, (1, mx(lisse((f - 8)/3)*(1 - lisse((f - 33)/7)))))
    large = lisse((f - 9)/4)*(1 - lisse((f - 30)/8))
    haut_ = lisse((f - 9)/3)*(1 + 0.3*max(0.0, 1 - abs(f - 12)/5))*(1 - lisse((f - 28)/9))
    for k in (1, 2, 3):
        e[f"Colonne.{k}"] = ([('X', 2*vac(f, N, k + 6)), ('Y', 2*vac(f, N, k + 9))], None,
                             (mx(large*(1 - 0.05*vac(f, N, k))), mx(haut_*(1 + 0.12*vac(f, N, k + 3)))))
    cour = lisse((f - 7)/5)*(1 - lisse((f - 26)/10))
    for k in (1, 2):
        e[f"Couronne.{k}"] = ([], None, (mx(0.55 + 0.45*cour) if cour > 0 else 0.001, mx(cour*(1 + 0.2*vac(f, N, k + 12)))))
    return e
ACT_R = {"Eruption": cuire("Eruption", eruption, 40, False, sq=sq_r)}
ranger(sq_r, ACT_R, "Eruption")
SORTS = {"embrasement": (sq_e, me_e), "boule_de_feu": (sq_b, me_b), "souffle": (sq_s, me_s), "eruption": (sq_r, me_r)}

# ---------------- Export
def exporter(objs, chemin):
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs: o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    # seulement les animations de cet objet (action active + pistes NLA), pas toutes celles du fichier
    bpy.ops.export_scene.gltf(filepath=chemin, export_format='GLB', use_selection=True, export_anim_single_armature=False)
os.makedirs(OUT + "/sorts", exist_ok=True)
for nom, (sq, me) in SORTS.items(): exporter([sq, me], f"{OUT}/sorts/{nom}.glb")
