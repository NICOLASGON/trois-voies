# Génère le héros démon de feu dans Blender (modèle, squelette, animations, export GLB).
# Usage : blender -b -P generer_demon.py -- <dossier_sortie> [--render] [--video]
#   --render : images apercu_*.png   --video : apercu_marche.mp4 et apercu_sort_*.mp4 (nécessite --render)
#   VUES=devant,tete,... limite les images rendues ; HALO=0 désactive le halo de compositing
import bpy, bmesh, math, sys, os, random
import numpy as np
from mathutils import Vector, Matrix, Euler, Quaternion

args = sys.argv[sys.argv.index("--")+1:]
OUT = os.path.abspath(args[0]); RENDER = "--render" in args; VIDEO = "--video" in args
random.seed(7)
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
 "armure":  mat("Armure", "3b3638", 0.40, metal=0.9),
 "armure2": mat("ArmureSombre", "1d1a1c", 0.50, metal=0.85),
 "bord":    mat("ArmureBord", "6a4a3c", 0.35, metal=1.0),
 "os":      mat("Os", "b3a287", 0.7),
 "orbite":  mat("Orbite", "200300", 0.6, emis="e02200", force=1.6),
 "dent":    mat("Dents", "e6dcc4", 0.45),
 "corne":   mat("Corne", "2a1714", 0.38),
 "tissu":   mat("Tissu", "140e0e", 0.9),
 "cuir":    mat("Cuir", "3a1410", 0.7),
 "braise":  mat("Braise", "2a0500", 0.5, emis="ff4a0a", force=3.0),
 "coeur":   mat("CoeurDeFeu", "401000", 0.4, emis="ff9a20", force=5.0),
 "lave":    mat_tex("Lave", lave_c, lave_e, 2.5, rough=0.75),
 "flamme":  mat_tex("Flamme", None, texture_flamme(), 3.0, rough=1.0, apercu="ff7a18"),
}

# =====================================================================
# Outils de modélisation
# =====================================================================
PARENTS = []; TRAINEE = []; SOCKETS = []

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

def m_axes(centre, ax, ay, az, dims):
    m = Matrix((ax, ay, az)).transposed() @ Matrix.Diagonal(dims)
    return Matrix.Translation(Vector(centre)) @ m.to_4x4()

def ellipsoide(name, r3, loc, material, parent=None, rot=(0, 0, 0), seg=24, rings=12, groupe=None):
    return sphere_m(name, m_trs(loc, rot, r3), material, parent, seg, rings, groupe=groupe)

def gemme(name, mat4, material, parent=None, groupe=None):
    return sphere_m(name, mat4, material, parent, seg=4, rings=2, sm=False, groupe=groupe)

def pique(name, base, direction, L, r, material, parent, courbure=0.0, axe=(0, 0, 1), segs=6, n=5, groupe=None):
    d = Vector(direction).normalized(); b = Vector(base) - d*0.02; ax = Vector(axe)
    ts = [i/(n-1) for i in range(n)]
    return tube(name, [b + d*(L+0.02)*t + ax*courbure*L*t*t for t in ts], [max(r*(1-t)**0.85, 0.0008) for t in ts],
                material, parent, segs=segs, angle=30, groupe=groupe)

def anneau(name, mat4, Rx, Ry, r, material, parent=None, n=40, segs=8, squash=(1, 1)):
    """Tore elliptique dans le plan XY local, placé par mat4."""
    rings = []
    for i in range(n+1):
        a = 2*math.pi*i/n; c = Vector((Rx*math.cos(a), Ry*math.sin(a), 0)); out = Vector((math.cos(a), math.sin(a), 0))
        rings.append([mat4 @ (c + (out*math.cos(b)*squash[0] + Vector((0, 0, 1))*math.sin(b)*squash[1])*r)
                      for b in (2*math.pi*j/segs for j in range(segs))])
    return loft(name, rings, material, parent, caps=False)

def plaque(name, origine, bas, normale, L, W, material, parent=None, bombe=0.22, ep=0.014, pointe=0.5,
           nu=7, ns=10, arete=0.10, haut=0.8):
    """Plaque d'armure en écu pointu (bombée, avec arête centrale). Renvoie (objet, surface(s,u), repère)."""
    o_ = Vector(origine); b = Vector(bas).normalized(); nrm = Vector(normale)
    nrm = (nrm - b*nrm.dot(b)).normalized(); lat = b.cross(nrm)
    def demi(s):
        if s < pointe: return W/2*(haut + (1-haut)*math.sin(math.pi/2*s/pointe))
        return W/2*max(1e-4, ((1-s)/(1-pointe))**0.85)
    def surf(s, u, dy=0.0):
        hw = demi(s)
        return o_ + b*(s*L) + lat*(u*hw) + nrm*(bombe*hw*(1-u*u) + arete*hw*(1-abs(u)) + dy)
    rings = []
    for i in range(ns):
        s = i/(ns-1); us = [-1 + 2*k/(nu-1) for k in range(nu)]
        rings.append([surf(s, u) for u in us] + [surf(s, u, -ep) for u in reversed(us)])
    return loft(name, rings, material, parent, angle=35), surf, (b, lat, nrm)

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

def blob(name, bosses, voxel, material, lissage=3):
    """Fusion organique de plusieurs ellipsoïdes (remaillage voxel)."""
    bm = bmesh.new()
    for r3, loc, rot in bosses:
        res = bmesh.ops.create_uvsphere(bm, u_segments=24, v_segments=12, radius=1.0)
        bmesh.ops.transform(bm, matrix=m_trs(loc, rot, r3), verts=res["verts"])
    o = objet(name, bm); o.data.materials.append(material)
    bpy.context.view_layer.objects.active = o
    md = o.modifiers.new("Remesh", "REMESH"); md.mode = 'VOXEL'; md.voxel_size = voxel
    bpy.ops.object.modifier_apply(modifier=md.name)
    if lissage:
        md = o.modifiers.new("Lisse", "SMOOTH"); md.factor = 0.5; md.iterations = lissage
        bpy.ops.object.modifier_apply(modifier=md.name)
    return o

def creuser(o, bosses, material):
    """Soustraction booléenne ; les faces creusées prennent le matériau donné."""
    bm = bmesh.new()
    for r3, loc, rot in bosses:
        res = bmesh.ops.create_uvsphere(bm, u_segments=20, v_segments=10, radius=1.0)
        bmesh.ops.transform(bm, matrix=m_trs(loc, rot, r3), verts=res["verts"])
    c = objet("Coupe", bm); c.data.materials.append(material)
    for p in c.data.polygons: p.use_smooth = True
    bpy.context.view_layer.objects.active = o
    md = o.modifiers.new("Bool", "BOOLEAN"); md.operation = 'DIFFERENCE'; md.object = c; md.solver = 'EXACT'
    md.use_self = True
    try: md.material_mode = 'TRANSFER'
    except Exception: pass
    bpy.ops.object.modifier_apply(modifier=md.name)
    bpy.data.objects.remove(c)

def touche(origin, direction=(0, 1, 0)):
    bpy.context.view_layer.update()
    ok, loc, nrm, *_ = scene.ray_cast(bpy.context.evaluated_depsgraph_get(), Vector(origin), Vector(direction))
    return loc if ok else None

OS = []
def os_(nom, a, b, parent=None, connect=False): OS.append((nom, Vector(a), Vector(b), parent, connect))
def socket(nom, loc, bone): SOCKETS.append((nom, Vector(loc), bone))

X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))
AVANT = -Y   # le personnage regarde vers -Y ; côté gauche (L) = +X

# =====================================================================
# Squelette central
# =====================================================================
os_("Racine", (0, 0, 0), (0, -0.3, 0))
os_("Hanches", (0, 0, 1.00), (0, 0, 1.18), "Racine")
os_("Torse", (0, 0, 1.18), (0, 0, 1.42), "Hanches", True)
os_("Poitrine", (0, 0, 1.42), (0, 0, 1.70), "Torse", True)
os_("Cou", (0, 0.01, 1.70), (0, 0.01, 1.82), "Poitrine")
os_("Tete", (0, 0.01, 1.82), (0, 0.01, 2.06), "Cou", True)
os_("Machoire", (0, 0.0, 1.85), (0, -0.12, 1.76), "Tete")
for k in (1, 2, 3): os_(f"Flamme.Tete.{k}", (0, 0.02, 2.00), (0, 0.02, 2.20), "Tete")
os_("Robe.1", (0, 0, 1.05), (0, 0, 0.65), "Hanches")
os_("Robe.2", (0, 0, 0.65), (0, 0, 0.22), "Robe.1", True)
os_("Flamme.Sol", (0, 0, 0), (0, 0, 0.2), "Racine")

# =====================================================================
# Tête : crâne, mâchoire, cornes, couronne de flammes
# =====================================================================
_i0 = len(PARENTS)
crane = blob("Crane", [
    ((0.100, 0.120, 0.105), (0, 0.020, 1.950), (0, 0, 0)),          # boîte crânienne
    ((0.080, 0.056, 0.076), (0, -0.062, 1.905), (0, 0, 0)),         # front / face
    ((0.050, 0.045, 0.048), (0, -0.098, 1.838), (0, 0, 0)),         # maxillaire
    ((0.036, 0.032, 0.016), (0.072, -0.078, 1.872), (0, -12, 0)),   # pommettes saillantes
    ((0.036, 0.032, 0.016), (-0.072, -0.078, 1.872), (0, 12, 0)),
    ((0.058, 0.026, 0.020), (0.044, -0.116, 1.936), (0, -24, 0)),   # arcades froncées
    ((0.058, 0.026, 0.020), (-0.044, -0.116, 1.936), (0, 24, 0)),
], 0.0055, M["os"])
creuser(crane, [
    ((0.035, 0.050, 0.022), (0.047, -0.130, 1.895), (0, -26, 0)),   # orbites en amande
    ((0.035, 0.050, 0.022), (-0.047, -0.130, 1.895), (0, 26, 0)),
    ((0.011, 0.040, 0.024), (0.008, -0.140, 1.846), (0, 14, 0)),    # fosse nasale
    ((0.011, 0.040, 0.024), (-0.008, -0.140, 1.846), (0, -14, 0)),
], M["orbite"])
creuser(crane, [
    ((0.022, 0.045, 0.030), (0.110, -0.060, 1.905), (0, 0, 0)),     # tempes
    ((0.022, 0.045, 0.030), (-0.110, -0.060, 1.905), (0, 0, 0)),
    ((0.020, 0.040, 0.030), (0.074, -0.100, 1.826), (0, 0, 0)),     # joues creuses
    ((0.020, 0.040, 0.030), (-0.074, -0.100, 1.826), (0, 0, 0)),
    ((0.038, 0.040, 0.022), (0, -0.090, 1.790), (0, 0, 0)),         # voûte du palais
], M["os"])
bpy.context.view_layer.objects.active = crane
_md = crane.modifiers.new("Allege", "DECIMATE"); _md.ratio = 0.38
bpy.ops.object.modifier_apply(modifier=_md.name)
finish(crane, None, "Tete", angle=50)
for sd in (1, -1):
    ellipsoide(f"Pupille.{sd}", (0.011, 0.011, 0.011), (0.047*sd, -0.100, 1.893), M["coeur"], "Tete", seg=10, rings=6)
ellipsoide("Gueule.Braise", (0.034, 0.035, 0.022), (0, -0.082, 1.800), M["coeur"], "Tete", seg=12, rings=8)

# dents du haut (canines longues) et mâchoire
for k in range(-4, 5):
    if k == 0: continue
    phi = rad(k*16 - (8 if k > 0 else -8)); long_ = 0.046 if abs(k) == 3 else 0.026
    p = Vector((0.043*math.sin(phi), -0.078 - 0.052*math.cos(phi), 1.812))
    pique(f"Dent.Haut.{k}", p, (0, 0, -1), long_, 0.0105, M["dent"], "Tete", segs=6, n=3)
mach = courbe([(0.072, 0.000, 1.866), (0.071, -0.004, 1.796), (0.058, -0.036, 1.764), (0.034, -0.102, 1.753),
               (0, -0.130, 1.750),
               (-0.034, -0.102, 1.753), (-0.058, -0.036, 1.764), (-0.071, -0.004, 1.796), (-0.072, 0.000, 1.866)], 33)
tube("Mandibule", mach, [0.010 + 0.007*math.sin(math.pi*i/32)**4 for i in range(33)], M["os"], "Machoire",
     segs=8, squash=(1.5, 0.8))
pique("Menton", (0, -0.128, 1.745), (0, -0.5, -1), 0.03, 0.014, M["os"], "Machoire", n=3)
for k in range(-4, 5):
    if k == 0: continue
    phi = rad(k*15 - (7.5 if k > 0 else -7.5)); long_ = 0.036 if abs(k) == 2 else 0.022
    p = Vector((0.038*math.sin(phi), -0.078 - 0.048*math.cos(phi), 1.760))
    pique(f"Dent.Bas.{k}", p, (0, 0, 1), long_, 0.009, M["dent"], "Machoire", segs=6, n=3)

# cornes
for s, sd in (("L", 1), ("R", -1)):
    pts = courbe([(0.080*sd, 0.005, 1.985), (0.190*sd, 0.030, 2.015), (0.285*sd, 0.045, 2.110), (0.315*sd, 0.030, 2.250),
                  (0.270*sd, -0.010, 2.380), (0.190*sd, -0.060, 2.470)], 28)
    rr = [max(0.046*(1 - i/27)**0.75 * (1 + 0.07*math.sin(i*1.9)), 0.001) for i in range(28)]
    tube(f"Corne.{s}", pts, rr, M["corne"], "Tete", segs=10)
    anneau(f"Corne.Bague.{s}", m_axes(pts[3], (pts[4]-pts[2]).normalized().cross(Y).normalized(), Y,
                                      (pts[4]-pts[2]).normalized(), (1, 1, 1)), 0.047, 0.047, 0.009, M["bord"], "Tete", n=20, segs=6)
    # petites cornes de mâchoire
    pique(f"Corne.Joue.{s}", (0.092*sd, -0.04, 1.86), (0.8*sd, -0.3, 0.25), 0.09, 0.018, M["corne"], "Tete", courbure=0.3)

# couronne de flammes
Cc = Vector((0, 0.015, 1.945))
k = 0
for rho, nb, hmin, hmax, r in ((0.30, 5, 0.34, 0.50, 0.066), (0.74, 9, 0.22, 0.38, 0.060), (0.97, 8, 0.14, 0.26, 0.050)):
    for i in range(nb):
        a = 2*math.pi*(i + random.uniform(-0.2, 0.2))/nb + rho*3
        p = Cc + Vector((0.105*rho*math.cos(a), 0.125*rho*math.sin(a), 0.108*math.sqrt(1 - rho*rho)))
        avant = math.sin(a) < -0.4
        d = Z + Vector((math.cos(a), math.sin(a), 0))*0.22*rho + Y*0.12
        h = random.uniform(hmin, hmax)*(0.7 if avant else 1.0)
        flamme(f"Flamme.Tete.{k}", p, d, h, r*random.uniform(0.85, 1.1), f"Flamme.Tete.{k % 3 + 1}"); k += 1
socket("Sort.Bouche", (0, -0.16, 1.80), "Tete")
# la tête est agrandie d'un bloc autour de la base du crâne (pièces, os et point d'ancrage)
K_TETE = 1.5; PIV = Vector((0, 0.01, 1.82))
_mk = Matrix.Translation(PIV) @ Matrix.Scale(K_TETE, 4) @ Matrix.Translation(-PIV)
for o, _b in PARENTS[_i0:]: o.data.transform(_mk)
for i, (nom, a, b, par, co) in enumerate(OS):
    if nom == "Tete" or nom == "Machoire" or nom.startswith("Flamme.Tete"): OS[i] = (nom, _mk @ a, _mk @ b, par, co)
SOCKETS[-1] = ("Sort.Bouche", _mk @ SOCKETS[-1][1], "Tete")

# =====================================================================
# Torse : cuirasse, cœur de braise, col de piques, ceinture
# =====================================================================
tube("Cou", [(0, 0.012, 1.64), (0, 0.012, 1.86)], [0.050, 0.040], M["armure2"], "Cou", segs=12)
for i, z in enumerate((1.71, 1.75, 1.79)):
    anneau(f"Cou.Vertebre.{i}", m_trs((0, 0.012, z)), 0.046, 0.046, 0.014, M["os"], "Cou", n=16, segs=6)
ellipsoide("Poitrine", (0.255, 0.175, 0.200), (0, -0.005, 1.475), M["armure"], "Poitrine")
ellipsoide("Dos", (0.215, 0.130, 0.190), (0, 0.075, 1.500), M["armure2"], "Poitrine")
for sd in (1, -1):   # pectoraux en plaques
    plaque(f"Pectoral.{sd}", (0.105*sd, -0.150, 1.615), (0.25*sd, -0.05, -1), (0.2*sd, -1, 0.25), 0.27, 0.21, M["armure"],
           "Poitrine", bombe=0.30, pointe=0.45, arete=0.16)
anneau("Gorgerin", m_trs((0, 0.0, 1.665), (-8, 0, 0)), 0.105, 0.095, 0.030, M["bord"], "Poitrine", squash=(1, 1.3))
for i, (z, rx, ry) in enumerate(((1.300, 0.205, 0.145), (1.225, 0.190, 0.135), (1.150, 0.180, 0.130))):
    ellipsoide(f"Abdomen.{i}", (rx, ry, 0.062), (0, 0, z), M["armure2"], "Torse")
    anneau(f"Abdomen.Bord.{i}", m_trs((0, 0, z - 0.012)), rx*1.01, ry*1.01, 0.012, M["bord"], "Torse", n=32, segs=6)
# cœur de braise serti dans la poitrine
p = touche((0, -2, 1.47)) or Vector((0, -0.18, 1.47))
gemme("Coeur.Braise", m_trs((0, p.y + 0.004, 1.47), (0, 0, 0), (0.042, 0.026, 0.075)), M["coeur"], "Poitrine")
anneau("Coeur.Sertissage", m_trs((0, p.y + 0.012, 1.47), (90, 0, 0)), 0.052, 0.088, 0.011, M["bord"], "Poitrine", n=24, segs=6)
for a in (45, 135, 225, 315):
    c = Vector((0.050*math.cos(rad(a)), p.y + 0.012, 1.47 + 0.085*math.sin(rad(a))))
    pique(f"Coeur.Griffe.{a}", c, (-math.cos(rad(a)), -0.5, -math.sin(rad(a))*0.9), 0.045, 0.011, M["bord"], "Poitrine", n=3)
# col de piques derrière la tête
for kk, L in ((-3, 0.40), (-2, 0.58), (-1, 0.50), (1, 0.50), (2, 0.58), (3, 0.40)):
    a = rad(kk*24)
    pique(f"Col.Pique.{kk}", (0.17*math.sin(a), 0.150, 1.60 + 0.07*math.cos(a)), (math.sin(a), 0.42, math.cos(a)), L, 0.024,
          M["armure"], "Poitrine", courbure=0.18, axe=(0, -1, 0), n=7)
# épines dorsales
for i, z in enumerate((1.58, 1.48, 1.38, 1.28)):
    pique(f"Dos.Epine.{i}", (0, 0.185 - 0.02*i, z), (0, 1, 0.45), 0.17 - 0.02*i, 0.026, M["armure"], "Poitrine" if i < 2 else "Torse",
          courbure=0.25, axe=(0, 0, -1))
# ceinture + boucle
anneau("Ceinture", m_trs((0, 0, 1.075)), 0.190, 0.140, 0.036, M["cuir"], "Hanches", squash=(0.8, 1.25))
p = touche((0, -2, 1.075)) or Vector((0, -0.18, 1.075))
gemme("Ceinture.Boucle", m_trs((0, p.y, 1.075), (0, 0, 0), (0.050, 0.024, 0.050)), M["braise"], "Hanches")
anneau("Ceinture.Sertissage", m_trs((0, p.y - 0.004, 1.075), (90, 0, 0)), 0.058, 0.058, 0.011, M["bord"], "Hanches", n=20, segs=6)

# =====================================================================
# Robe de lave (maillage déformé par Hanches → Robe.1 → Robe.2 → Racine)
# =====================================================================
PROFIL = [(1.10, 0.185), (1.02, 0.215), (0.90, 0.260), (0.75, 0.310), (0.60, 0.370), (0.45, 0.440), (0.30, 0.520),
          (0.18, 0.600), (0.09, 0.670), (0.045, 0.730), (0.022, 0.800), (0.012, 0.860), (0.005, 0.900), (0.0, 0.920)]
_pz = [p[0] for p in PROFIL][::-1]; _pr = [p[1] for p in PROFIL][::-1]
def robe_r(z): return float(np.interp(z, _pz, _pr))
def robe_pt(z, th):
    kk = max(0.0, 1 - z/1.10); r = robe_r(z)
    f = 1 + (0.012 + 0.11*kk**1.4)*(0.6*math.sin(7*th + 2.0*kk) + 0.4*math.sin(13*th + 1.3 - 3.0*kk))
    if z < 0.05: f *= 1 + (1 - z/0.05)*0.11*(math.sin(3*th + 1.0) + 0.6*math.sin(5*th + 2.5))
    return Vector((r*f*math.cos(th), r*f*0.92*math.sin(th), z))
zs = [1.10 - (1.10-0.09)*i/22 for i in range(23)] + [0.045, 0.022, 0.012, 0.005, 0.0]
NTH = 96
rings = [[robe_pt(z, 2*math.pi*j/NTH) for j in range(NTH)] for z in zs]
arc = [0.0]
for i in range(1, len(zs)):
    arc.append(arc[-1] + math.hypot(zs[i]-zs[i-1], robe_r(zs[i])-robe_r(zs[i-1])))
robe = loft("Robe", rings, M["lave"], vs=[1 - a/arc[-1] for a in arc], angle=80)
def poids_robe(z):
    def bas(b, w): return min(1.0, max(0.0, (b + w/2 - z)/w))
    t1, t2, t3 = bas(1.05, 0.25), bas(0.65, 0.25), bas(0.20, 0.30)
    return {"Hanches": 1-t1, "Robe.1": t1*(1-t2), "Robe.2": t1*t2*(1-t3), "Racine": t1*t2*t3}
for nom in ("Hanches", "Robe.1", "Robe.2", "Racine"): robe.vertex_groups.new(name=nom)
for v in robe.data.vertices:
    for nom, w in poids_robe(v.co.z).items():
        if w > 1e-4: robe.vertex_groups[nom].add([v.index], w, 'REPLACE')

# cape en lambeaux (peau progressive : poitrine → hanches → robe)
CAPE = []
def peau_verticale(o, ancres):
    for _z, nom in ancres: o.vertex_groups.new(name=nom)
    for v in o.data.vertices:
        z = v.co.z
        for i, (za, nom) in enumerate(ancres):
            if z >= za or i == len(ancres) - 1:
                if i == 0 or z < za: o.vertex_groups[nom].add([v.index], 1.0, 'REPLACE')
                else:
                    t = (z - za)/(ancres[i-1][0] - za)
                    o.vertex_groups[ancres[i-1][1]].add([v.index], t, 'REPLACE'); o.vertex_groups[nom].add([v.index], 1 - t, 'REPLACE')
                break
for ang, zb, W in ((158, 0.34, 0.30), (-158, 0.42, 0.30), (118, 0.52, 0.28), (-118, 0.46, 0.28)):
    a = rad(ang)
    haut_ = Vector((math.sin(a)*0.20, -math.cos(a)*0.15 + 0.035, 1.62))
    rb = robe_r(zb)*1.22 + 0.07
    bas_ = Vector((math.sin(a)*rb, -math.cos(a)*0.92*rb, zb))
    out = Vector((math.sin(a), -math.cos(a), 0.25))
    o, _s, _r = plaque(f"Cape.{ang}", haut_, bas_ - haut_, out, (bas_ - haut_).length, W, M["tissu"], None, bombe=0.16, ep=0.008,
                       pointe=0.72, nu=7, ns=14, arete=0.0, haut=0.7)
    peau_verticale(o, [(1.45, "Poitrine"), (1.25, "Torse"), (1.05, "Hanches"), (0.80, "Robe.1"), (0.40, "Robe.2")])
    CAPE.append(o)
# tassettes : lames d'armure pendues à la ceinture, par-dessus la robe
def tassette(nom, ang, L, W, parent="Hanches", gem=True):
    a = rad(ang); r0 = 0.0; z0 = 1.06
    out = Vector((math.sin(a), -math.cos(a)*0.92, 0))          # ang = 0 → devant
    def pos(z): return Vector((math.sin(a)*(robe_r(z)*1.10 + 0.035), -math.cos(a)*0.92*(robe_r(z)*1.10 + 0.035), z))
    top, bot = pos(z0), pos(z0 - L*0.92)
    bas_ = (bot - top).normalized()
    o, surf, _ = plaque(nom, top, bas_, out, L, W, M["armure"], parent, bombe=0.20, pointe=0.62, arete=0.14, haut=0.85)
    plaque(nom + ".Bord", top - out*0.010 - bas_*0.012, bas_, out, L + 0.035, W + 0.03, M["bord"], parent, bombe=0.20,
           pointe=0.62, arete=0.14, haut=0.85)
    if gem:
        c = surf(0.45, 0)
        gemme(nom + ".Braise", m_axes(c, bas_.cross(out), out, bas_, (0.020, 0.010, 0.036)), M["braise"], parent)
tassette("Tassette.Avant", 0, 0.62, 0.20, "Robe.1")
for ang, L, W in ((38, 0.40, 0.17), (-38, 0.40, 0.17), (78, 0.46, 0.19), (-78, 0.46, 0.19), (122, 0.40, 0.18),
                  (-122, 0.40, 0.18), (160, 0.48, 0.18), (-160, 0.48, 0.18)):
    tassette(f"Tassette.{ang}", ang, L, W, "Hanches", gem=abs(ang) < 100)

# flammèches au bord de la flaque de lave
for i in range(16):
    a = 2*math.pi*(i + random.uniform(-0.3, 0.3))/16; rr_ = random.uniform(0.62, 0.86)
    p = Vector((rr_*math.cos(a), rr_*0.92*math.sin(a), 0.01))
    flamme(f"Flamme.Sol.{i}", p, Z + Vector((math.cos(a), math.sin(a), 0))*0.15, random.uniform(0.10, 0.26),
           random.uniform(0.028, 0.045), "Flamme.Sol", segs=6, n=9)
socket("Sort.Sol", (0, -1.2, 0.0), "Racine")

# =====================================================================
# Bras : épaulières à piques, gantelets, mains griffues
# =====================================================================
ANG = rad(40)        # pose A : bras à 40° de la verticale
FLEX = {}            # axe de flexion du coude, par côté
def doigt(nom, s, base, d0, vers, longueurs, r, parent, plis, griffe=0.034):
    axe = d0.cross(vers).normalized(); a = Vector(base); ang = 0.0
    for i, (l, c) in enumerate(zip(longueurs, plis), 1):
        ang += c; dv = Quaternion(axe, rad(ang)) @ d0
        b = a + dv*l; bone = f"{nom}.{i}.{s}"
        os_(bone, a, b, parent, i > 1)
        sphere_m(f"{nom}.Articulation.{i}.{s}", m_trs(a, (0, 0, 0), (r*1.2,)*3), M["armure2"], bone, seg=8, rings=6)
        tube(f"{nom}.Phalange.{i}.{s}", [a, b], [r, r*0.9], M["armure"], bone, segs=8)
        parent = bone; a = b
    dv2 = Quaternion(axe, rad(ang + plis[-1]*0.5)) @ d0
    tube(f"{nom}.Griffe.{s}", [a - dv*0.005, a + (dv + dv2).normalized()*griffe*0.55, a + (dv + dv2*1.6).normalized()*griffe],
         [r*0.9, r*0.55, 0.001], M["corne"], parent, segs=6)

REP = {}
for s, sd in (("L", 1), ("R", -1)):
    S = Vector((0.27*sd, 0, 1.60)); d = Vector((math.sin(ANG)*sd, 0, -math.cos(ANG)))
    n_ = Vector((-math.cos(ANG)*sd, 0, -math.sin(ANG))); o_ = -n_            # paume vers le corps / extérieur
    E = S + d*0.30; Wp = E + d*0.28
    FLEX[s] = d.cross(AVANT).normalized()
    REP[s] = dict(S=S, E=E, W=Wp, d=d, n=n_, o=o_)
    os_(f"Epaule.{s}", (0.08*sd, 0, 1.63), S, "Poitrine")
    os_(f"Bras.{s}", S, E, f"Epaule.{s}", True)
    os_(f"AvantBras.{s}", E, Wp, f"Bras.{s}", True)
    os_(f"Main.{s}", Wp, Wp + d*0.10, f"AvantBras.{s}", True)
    # épaulière : trois lames + éventail de piques
    P = Vector((0.335*sd, 0, 1.655))
    ellipsoide(f"Epauliere.1.{s}", (0.175, 0.165, 0.100), P, M["armure"], f"Epaule.{s}", rot=(0, 20*sd, 0))
    anneau(f"Epauliere.Bord.{s}", m_trs(P, (0, 20*sd, 0)) @ Matrix.Translation((0, 0, -0.034)), 0.166, 0.157, 0.013, M["bord"],
           f"Epaule.{s}", n=32, segs=6)
    ellipsoide(f"Epauliere.2.{s}", (0.130, 0.140, 0.085), (0.435*sd, 0, 1.560), M["armure2"], f"Bras.{s}", rot=(0, 45*sd, 0))
    ellipsoide(f"Epauliere.3.{s}", (0.100, 0.120, 0.070), (0.480*sd, 0, 1.475), M["armure"], f"Bras.{s}", rot=(0, 58*sd, 0))
    for i, (beta, L, yv) in enumerate(((2, 0.26, -0.25), (26, 0.40, 0.22), (50, 0.46, -0.10), (74, 0.36, 0.28), (98, 0.24, -0.22))):
        b_ = rad(beta); dirp = Vector((math.sin(b_)*sd, yv, math.cos(b_)))
        base = P + Vector((math.sin(b_)*0.150*sd, yv*0.30, math.cos(b_)*0.085))
        pique(f"Epauliere.Pique.{i}.{s}", base, dirp, L, 0.027, M["armure"], f"Epaule.{s}", courbure=0.14, n=6)
    pique(f"Epauliere.Pique.bas.{s}", (0.52*sd, 0.02, 1.50), (sd, 0.2, -0.25), 0.16, 0.022, M["armure"], f"Bras.{s}", courbure=0.2)
    # bras, coude, gantelet
    tube(f"Bras.{s}", [S, E], [0.062, 0.052], M["tissu"], f"Bras.{s}", segs=12)
    sphere_m(f"Coude.{s}", m_trs(E, (0, 0, 0), (0.060,)*3), M["armure2"], f"AvantBras.{s}", seg=14, rings=8)
    pique(f"Coude.Pique.{s}", E + Y*0.03, o_*0.35 + Y*0.8 - d*0.4, 0.17, 0.026, M["armure"], f"AvantBras.{s}", courbure=0.15, axe=-d)
    tube(f"Gantelet.{s}", [E + d*0.02, E + d*0.07, E + d*0.20, Wp + d*0.005], [0.058, 0.072, 0.054, 0.047], M["armure"],
         f"AvantBras.{s}", segs=12)
    anneau(f"Gantelet.Bord.{s}", m_axes(E + d*0.07, n_, Y*sd, d, (1, 1, 1)), 0.072, 0.072, 0.010, M["bord"], f"AvantBras.{s}", n=20, segs=6)
    anneau(f"Poignet.Bord.{s}", m_axes(Wp, n_, Y*sd, d, (1, 1, 1)), 0.048, 0.048, 0.009, M["bord"], f"AvantBras.{s}", n=20, segs=6)
    if s == "L":
        for i, t in enumerate((0.07, 0.13, 0.19)):
            pique(f"Gantelet.Lame.{i}.{s}", E + d*t + o_*0.05, o_*0.85 - d*0.55, 0.13 - 0.02*i, 0.022, M["armure"],
                  f"AvantBras.{s}", courbure=0.2, axe=-d)
    # main fermée (poignée d'épée / sangle de bouclier)
    sphere_m(f"Paume.{s}", m_axes(Wp + d*0.05, d, Y, n_, (0.052, 0.046, 0.021)), M["armure2"], f"Main.{s}", seg=14, rings=8)
    plaque(f"Main.Dos.{s}", Wp + d*0.005 + o_*0.012, d, o_, 0.115, 0.095, M["armure"], f"Main.{s}", bombe=0.25, ep=0.008, pointe=0.6)
    for i, (dy, lg) in enumerate(((-0.032, (0.044, 0.034)), (-0.011, (0.048, 0.036)), (0.011, (0.045, 0.034)), (0.032, (0.038, 0.030))), 1):
        K = Wp + d*0.10 + Y*dy
        doigt(f"Doigt{i}", s, K, d, n_, lg, 0.0125, f"Main.{s}", (62, 82))
        pique(f"Phalange.Pique.{i}.{s}", K + o_*0.008, o_*0.8 + d*0.5, 0.032, 0.010, M["corne"], f"Main.{s}", n=3)
    doigt("Pouce", s, Wp + d*0.035 - Y*0.044 + n_*0.008, (d*0.55 - Y*0.75 + n_*0.35).normalized(), (n_ + Y*0.5 + d*0.2).normalized(),
          (0.040, 0.032), 0.0135, f"Main.{s}", (20, 45))

# =====================================================================
# Épée de feu (main gauche)
# =====================================================================
r_ = REP["L"]; d, n_, o_ = r_["d"], r_["n"], r_["o"]; f = AVANT
G = r_["W"] + d*0.10 + n_*0.033
os_("Arme.L", G, G + f*0.30, "Main.L")
os_("Flamme.Lame", G + f*0.14, G + f*0.44, "Arme.L")
tube("Epee.Poignee", [G - f*0.10, G + f*0.10], [0.0165, 0.0165], M["cuir"], "Arme.L", segs=10)
for i in range(5):
    anneau(f"Epee.Filigrane.{i}", m_axes(G + f*(-0.07 + 0.035*i), d, n_, f, (1, 1, 1)), 0.017, 0.017, 0.004, M["bord"], "Arme.L", n=12, segs=5)
gemme("Epee.Pommeau", m_axes(G - f*0.125, d, n_, f, (0.030, 0.030, 0.040)), M["braise"], "Arme.L")
pique("Epee.Pommeau.Pique", G - f*0.15, -f, 0.06, 0.014, M["bord"], "Arme.L", n=3)
GC = G + f*0.115
sphere_m("Epee.Garde", m_axes(GC, d, n_, f, (0.050, 0.028, 0.026)), M["bord"], "Arme.L", seg=14, rings=8)
for sg in (1, -1):
    tube(f"Epee.Quillon.{sg}", courbe([GC, GC + d*sg*0.09 + f*0.005, GC + d*sg*0.17 + f*0.07], 7),
         [0.022, 0.020, 0.017, 0.014, 0.010, 0.006, 0.001], M["bord"], "Arme.L", segs=8)
    gemme(f"Epee.Garde.Braise.{sg}", m_axes(GC + n_*sg*0.024, d, n_, f, (0.018, 0.010, 0.018)), M["coeur"], "Arme.L")
LB = 1.08; B0 = G + f*0.125
def lame_w(t):
    return float(np.interp(t, [0, 0.06, 0.30, 0.55, 0.78, 0.90, 1.0], [0.034, 0.056, 0.046, 0.052, 0.064, 0.042, 0.0006]))
def lame_ep(t): return 0.0115*(1 - 0.55*t)
def lame_c(t): return B0 + f*LB*t
rings = []; glow = []
for i in range(41):
    t = i/40; w = lame_w(t); ond = 0.007*math.sin(t*2*math.pi*5.5)*(1 - t)**0.3 if 0.05 < t < 0.92 else 0
    c = lame_c(t)
    rings.append([c + d*(w + ond), c + n_*lame_ep(t), c - d*(w - ond), c - n_*lame_ep(t)])
    if 0.03 <= t <= 0.84:
        g = 0.014*(1 - max(0, (t-0.6)/0.24)*0.8); h = lame_ep(t)*(1 - g/w) + 0.0022
        glow.append([c + d*g + n_*h, c - d*g + n_*h, c - d*g - n_*h, c + d*g - n_*h])
loft("Epee.Lame", rings, M["armure2"], "Arme.L", sm=False)
loft("Epee.Lame.Braise", glow, M["coeur"], "Arme.L", sm=False)
flamme("Flamme.Lame.Coeur", lame_c(0.0), f, LB*1.18, 0.034, "Flamme.Lame", segs=8, n=22, ond=0.025)
for kk in range(18):
    t = 0.04 + 0.86*kk/17 + random.uniform(-0.02, 0.02); sg = random.choice((1, -1)) if kk % 3 else (1 if kk % 2 else -1)
    flamme(f"Flamme.Lame.{kk}", lame_c(t) + d*sg*lame_w(t)*0.3 + n_*random.uniform(-0.01, 0.01),
           f*random.uniform(0.55, 0.95) + d*sg*random.uniform(0.25, 0.75) + n_*random.uniform(-0.35, 0.35),
           random.uniform(0.16, 0.40)*(1 - 0.2*t), random.uniform(0.036, 0.062), "Flamme.Lame", segs=7, n=10, ond=0.14)
flamme("Flamme.Lame.Pointe", lame_c(0.92), f, 0.34, 0.048, "Flamme.Lame", segs=7, n=10)
socket("Sort.Lame", lame_c(1.0), "Arme.L")

# =====================================================================
# Bouclier (avant-bras droit)
# =====================================================================
r_ = REP["R"]; d, n_, o_ = r_["d"], r_["n"], r_["o"]
os_("Bouclier.R", r_["E"] + o_*0.075, r_["E"] + o_*0.075 + d*0.30, "AvantBras.R")
top = r_["E"] - d*0.22 + o_*0.070
bc, surf, (b_, lat, nrm) = plaque("Bouclier", top, d, o_, 1.02, 0.58, M["armure"], "Bouclier.R", bombe=0.30, ep=0.028,
                                  pointe=0.40, nu=11, ns=16, arete=0.12, haut=0.88)
plaque("Bouclier.Bord", top - nrm*0.014 - b_*0.025, d, o_, 1.09, 0.64, M["bord"], "Bouclier.R", bombe=0.30, ep=0.022,
       pointe=0.40, nu=11, ns=16, arete=0.12, haut=0.88)
for u, s0, L in ((-0.42, 0.40, 0.13), (0.0, 0.42, 0.19), (0.42, 0.40, 0.13)):   # trois griffures de braise
    c = surf(s0, u)
    gemme(f"Bouclier.Griffure.{u}", m_axes(c, lat, nrm, b_, (0.024, 0.014, L)), M["coeur"], "Bouclier.R")
pique("Bouclier.Umbo", surf(0.14, 0), nrm, 0.15, 0.036, M["bord"], "Bouclier.R", n=4)
anneau("Bouclier.Umbo.Base", m_axes(surf(0.14, 0), lat, b_, nrm, (1, 1, 1)), 0.045, 0.045, 0.012, M["bord"], "Bouclier.R", n=20, segs=6)
for u in (-0.85, 0.85):
    pique(f"Bouclier.Pique.{u}", surf(0.03, u), -b_*0.9 + lat*u*0.45 + nrm*0.15, 0.22, 0.028, M["armure"], "Bouclier.R", courbure=0.1, axe=nrm)
    pique(f"Bouclier.Pique.Cote.{u}", surf(0.36, u*1.1), lat*u + b_*0.25 + nrm*0.1, 0.13, 0.024, M["armure"], "Bouclier.R")
for i, s0 in enumerate((0.62, 0.74, 0.86)):
    gemme(f"Bouclier.Rivet.{i}", m_axes(surf(s0, 0), lat, nrm, b_, (0.013, 0.008, 0.022)), M["braise"], "Bouclier.R")
tube("Bouclier.Sangle", [r_["E"] + d*0.10, r_["E"] + d*0.10 + o_*0.085], [0.030, 0.030], M["cuir"], "Bouclier.R", segs=8)
socket("Sort.Main.R", r_["W"] + d*0.12, "Main.R")

# =====================================================================
# Traînée de flammes (visible pendant la marche)
# =====================================================================
NT = 10; VITESSE = 1.6; N_MARCHE = 32; FPS = 24
PARCOURS = VITESSE * N_MARCHE / FPS; Y_NAISSANCE = 0.72
TR_X = [random.uniform(-0.30, 0.30) for _ in range(NT)]
os_("Trainee.Sol", (0, 0.45, 0), (0, 0.95, 0), "Racine")
# pas de coulée de lave au sol sous la traînée : seulement les flammes (l'os Trainee.Sol reste pour les animations)
for k in range(NT):
    y = Y_NAISSANCE + (k + 0.5)/NT*PARCOURS; x = TR_X[k]
    os_(f"Trainee.{k+1}", (x, y, 0), (x, y, 0.2), "Racine")
    flamme(f"Trainee.Flamme.{k+1}", (x, y, 0.01), Z, random.uniform(0.62, 0.85), 0.115, f"Trainee.{k+1}", n=14, groupe=TRAINEE)
    for j in range(3):
        a = 2*math.pi*(j + random.uniform(-0.3, 0.3))/3; rr_ = random.uniform(0.13, 0.20)
        flamme(f"Trainee.Flamme.{k+1}.{j}", (x + rr_*math.cos(a), y + rr_*math.sin(a), 0.01), Z + Vector((math.cos(a), math.sin(a), 0))*0.22,
               random.uniform(0.26, 0.44), 0.062, f"Trainee.{k+1}", segs=6, n=9, groupe=TRAINEE)

# =====================================================================
# Squelette + peau (chaque pièce suit son os ; un seul maillage par ensemble)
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
arm = squelette("Demon", OS); arm_data = arm.data; arm.show_in_front = True

def fusionner(nom, pieces, extra=(), sq=None):
    sq = sq or arm; objs = []
    for o, bone in pieces:
        o.vertex_groups.new(name=bone).add(range(len(o.data.vertices)), 1.0, 'REPLACE'); objs.append(o)
    objs += list(extra)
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
corps = fusionner("Demon.Corps", PARENTS, extra=[robe] + CAPE)
trainee = fusionner("Demon.Trainee", TRAINEE)
sockets = []
for nom, loc, bone in SOCKETS:
    e = bpy.data.objects.new(nom, None); scene.collection.objects.link(e)
    e.empty_display_type = 'SPHERE'; e.empty_display_size = 0.05; e.location = loc
    bpy.context.view_layer.update(); mw = e.matrix_world.copy()
    e.parent = arm; e.parent_type = 'BONE'; e.parent_bone = bone
    bpy.context.view_layer.update(); e.matrix_world = mw; sockets.append(e)
col = bpy.data.collections.new("Demon"); scene.collection.children.link(col)
for o in [arm, corps, trainee] + sockets:
    for c in list(o.users_collection): c.objects.unlink(o)
    col.objects.link(o)
bpy.context.view_layer.update()
print("TRIANGLES", sum(len(p.vertices) - 2 for o in (corps, trainee) for p in o.data.polygons), "OS", len(OS))

# =====================================================================
# Poses et animations (Repos, Marche avec traînée de flammes, Incantation)
# =====================================================================
def _rot(rots):
    R = Matrix.Identity(3)
    for ax, deg in rots:
        R = Matrix.Rotation(rad(deg), 3, ax if isinstance(ax, str) else Vector(ax).normalized()) @ R
    return R
def poser(bone, rots=(), loc=None, ech=None, sq=None):
    """Rotations successives (axe, degrés) dans le repère du corps au repos ; loc en mètres (repère corps) ;
    ech = (latéral, longueur de l'os)."""
    sq = sq or arm
    pb = sq.pose.bones[bone]; B = sq.data.bones[bone].matrix_local.to_3x3()
    pb.rotation_mode = 'QUATERNION'; pb.rotation_quaternion = (B.inverted() @ _rot(rots) @ B).to_quaternion()
    pb.location = B.inverted() @ Vector(loc) if loc is not None else (0, 0, 0)
    pb.scale = (ech[0], ech[1], ech[0]) if ech is not None else (1, 1, 1)

# Posture de garde : bouclier présenté de face, épée de feu dressée
GARDE = {
    "Bras.L": [('Y', 20), ('Z', 42)], "AvantBras.L": [(FLEX["L"], 62)],
    "Bras.R": [('Y', -18), ('Z', 60)], "AvantBras.R": [(FLEX["R"], -35)],
    "Machoire": [('X', 13)],
}
def pose_complete(extra, sq=None):
    """extra = {os: (rotations, déplacement, échelle)} ; pour le héros, s'ajoute à la posture de garde."""
    sq = sq or arm; base = GARDE if sq is arm else {}
    for pb in sq.pose.bones:
        rots, loc, ech = extra.get(pb.name, ((), None, None))
        poser(pb.name, list(base.get(pb.name, ())) + list(rots), loc, ech, sq)

def vac(f, N, k):
    """Vacillement pseudo-aléatoire, périodique sur N images."""
    t = 2*math.pi*f/N
    return 0.5*math.sin(2*t + 1.7*k) + 0.3*math.sin(5*t + 2.9*k) + 0.2*math.sin(7*t + 4.1*k)
def lisse(x): x = min(1.0, max(0.0, x)); return x*x*(3 - 2*x)
ECH0 = (0.001, 0.001)
def flammes(e, f, N, tete=1.0, lame=1.0, sol=1.0, penche=0.0):
    for k in (1, 2, 3):
        v = vac(f, N, k)
        e[f"Flamme.Tete.{k}"] = ([('X', penche + 5*vac(f, N, k+3)), ('Y', 5*vac(f, N, k+7))], None,
                                 (max((1 - 0.06*v)*(0.85 + 0.15*tete)*min(1.0, tete*2.5), 0.001), max((1 + 0.16*v)*tete, 0.001)))
    e["Flamme.Lame"] = ([], None, (max((1 + 0.10*vac(f, N, 11))*lame, 0.001), (1 + 0.08*vac(f, N, 12))*(0.7 + 0.3*lame)))
    e["Flamme.Sol"] = ([], None, (0.7 + 0.3*sol, max((1 + 0.25*vac(f, N, 13))*sol, 0.001)))
def trainee_eteinte(e):
    e["Trainee.Sol"] = ([], None, ECH0)
    for k in range(NT): e[f"Trainee.{k+1}"] = ([], None, ECH0)

def repos(f, N=48):
    w = 2*math.pi*f/N; e = {}
    e["Hanches"] = ([('X', 1.0*math.sin(w))], (0, 0, 0.012*math.sin(w)), None)
    e["Poitrine"] = ([('X', 1.5*math.sin(w - 0.6))], None, None)
    e["Tete"] = ([('X', 2*math.sin(w - 1.2)), ('Z', 3*math.sin(w))], None, None)
    e["Machoire"] = ([('X', 3 + 3*math.sin(w - 2.0))], None, None)
    e["Bras.L"] = ([('X', 2*math.sin(w - 0.8))], None, None); e["AvantBras.L"] = ([(FLEX["L"], 3*math.sin(w - 1.5))], None, None)
    e["Bras.R"] = ([('X', 1.5*math.sin(w - 1.0))], None, None)
    e["Robe.1"] = ([('X', 1.2*math.sin(w - 0.5)), ('Y', 1.0*math.sin(w))], None, None)
    e["Robe.2"] = ([('X', 1.5*math.sin(w - 1.2)), ('Y', 1.2*math.sin(w - 0.7))], None, None)
    flammes(e, f, N); trainee_eteinte(e)
    return e

def marche(f, N=N_MARCHE):
    w = 2*math.pi*f/N; e = {}
    e["Hanches"] = ([('X', 7 + math.sin(2*w)), ('Z', 3*math.sin(w)), ('Y', 1.5*math.sin(w))], (0, 0, 0.02*math.sin(2*w)), None)
    e["Poitrine"] = ([('Z', -4*math.sin(w)), ('X', 2)], None, None)
    e["Tete"] = ([('X', -6), ('Z', -1.5*math.sin(w))], None, None)
    e["Bras.L"] = ([('X', 6*math.sin(w))], None, None); e["Bras.R"] = ([('X', -6*math.sin(w))], None, None)
    e["AvantBras.L"] = ([(FLEX["L"], 4*math.sin(w - 0.5))], None, None)
    e["Robe.1"] = ([('X', 4 + 3*math.sin(2*w - 0.6)), ('Y', 2*math.sin(w - 0.4))], None, None)
    e["Robe.2"] = ([('X', 7 + 4*math.sin(2*w - 1.4)), ('Y', 3*math.sin(w - 1.0))], None, None)
    flammes(e, f, N, tete=1.2, lame=1.12, sol=1.15, penche=-26)
    # traînée : chaque foyer naît derrière la robe, reste sur place au sol (donc recule par rapport au héros) et s'éteint
    for k in range(NT):
        u = (f/N + k/NT) % 1.0
        y = Y_NAISSANCE + u*PARCOURS; y0 = Y_NAISSANCE + (k + 0.5)/NT*PARCOURS
        s = lisse(u/0.08)**0.7 * (1 - u)**0.95
        e[f"Trainee.{k+1}"] = ([('X', 8*vac(f, N, k+20)), ('Y', 8*vac(f, N, k+30))], (0, y - y0, 0),
                               (max(s*(1 + 0.10*vac(f, N, k+40)), 0.001), max(s*(1 + 0.25*vac(f, N, k+50)), 0.001)))
    e["Trainee.Sol"] = ([], None, (1 + 0.04*math.sin(2*w), 1 + 0.03*math.sin(2*w + 1)))
    return e

def sort_boule(f, N=30):
    """Boule de feu : l'épée monte au-dessus de l'épaule puis s'abat, pointe vers la cible (la boule part image 13)."""
    a = lisse(f/9) * (1 - lisse((f - 9)/4))                   # armé
    c = lisse((f - 9)/4) * (1 - lisse((f - 19)/11))           # frappe
    e = {}
    e["Hanches"] = ([('X', -4*a + 8*c)], (0, 0, 0.02*a - 0.04*c), None)
    e["Torse"] = ([('Z', 10*a - 10*c)], None, None)
    e["Poitrine"] = ([('Z', 6*a - 6*c), ('X', -5*a + 5*c)], None, None)
    e["Tete"] = ([('X', -4*a + 4*c)], None, None)
    e["Machoire"] = ([('X', 16*c)], None, None)
    e["Bras.L"] = ([('Z', -42*c), ('X', -140*a - 25*c)], None, None)
    e["AvantBras.L"] = ([(FLEX["L"], 15*a - 52*c)], None, None)
    e["Bras.R"] = ([('X', 8*a - 6*c)], None, None)
    e["Robe.1"] = ([('X', -2*a + 4*c)], None, None)
    flammes(e, f, N, tete=1 + 0.3*a + 0.3*c, lame=1 + 0.6*a - 0.5*c, sol=1 + 0.4*c)
    trainee_eteinte(e)
    return e

def touche(f, N=14):
    """Touché : le coup le fait reculer, la tête part en arrière, les flammes vacillent."""
    a = lisse(f/3) * (1 - lisse((f - 3)/11)); e = {}
    e["Hanches"] = ([('X', -8*a)], (0, 0.07*a, -0.02*a), None)
    e["Poitrine"] = ([('X', -10*a), ('Z', 8*a)], None, None)
    e["Tete"] = ([('X', -14*a), ('Z', -6*a)], None, None)
    e["Machoire"] = ([('X', 16*a)], None, None)
    e["Bras.L"] = ([('X', 14*a)], None, None); e["Bras.R"] = ([('X', 10*a)], None, None)
    e["Robe.1"] = ([('X', -4*a)], None, None)
    flammes(e, f, N, tete=1 - 0.45*a, lame=1 - 0.35*a, sol=1 - 0.2*a)
    trainee_eteinte(e)
    return e

def attaque(f, N=16):
    """Attaque de base : l'épée de feu s'arme derrière l'épaule puis fauche vers l'avant (impact image 6)."""
    a = lisse(f/4) * (1 - lisse((f - 4)/2.5))                 # armé
    c = lisse((f - 4)/2.5) * (1 - lisse((f - 8)/8))           # frappe
    e = {}
    e["Hanches"] = ([('X', -3*a + 7*c), ('Z', 6*a - 10*c)], (0, 0.02*a - 0.06*c, 0.01*a - 0.03*c), None)
    e["Torse"] = ([('Z', 12*a - 16*c)], None, None)
    e["Poitrine"] = ([('Z', 8*a - 12*c), ('X', -4*a + 6*c)], None, None)
    e["Tete"] = ([('Z', -8*a + 10*c), ('X', 3*c)], None, None)
    e["Machoire"] = ([('X', 14*c)], None, None)
    e["Bras.L"] = ([('Z', -50*c), ('X', -120*a - 35*c)], None, None)
    e["AvantBras.L"] = ([(FLEX["L"], 20*a - 55*c)], None, None)
    e["Bras.R"] = ([('X', 10*a - 8*c)], None, None)
    e["Robe.1"] = ([('X', -2*a + 5*c)], None, None); e["Robe.2"] = ([('X', -3*a + 7*c)], None, None)
    flammes(e, f, N, tete=1 + 0.2*c, lame=1 + 0.3*a + 0.5*c, sol=1 + 0.2*c)
    trainee_eteinte(e)
    return e

def canalisation(f, N=48):
    """Canalisation (rappel) : tête baissée, épée dressée devant lui, flammes qui enflent et retombent ; boucle."""
    w = 2*math.pi*f/N; p = 0.5 + 0.5*math.sin(w); e = {}
    e["Hanches"] = ([('X', 3 + math.sin(w))], (0, 0, -0.03 + 0.01*math.sin(w)), None)
    e["Poitrine"] = ([('X', 5 + 1.5*math.sin(w - 0.6))], None, None)
    e["Tete"] = ([('X', 14 + 2*math.sin(w - 1.2))], None, None)
    e["Machoire"] = ([('X', 6 + 4*p)], None, None)
    e["Bras.L"] = ([('X', -38 + 3*math.sin(w)), ('Z', -30)], None, None)
    e["AvantBras.L"] = ([(FLEX["L"], 22 + 3*math.sin(w - 0.8))], None, None)
    e["Bras.R"] = ([('X', -6 + 2*math.sin(w - 1.0))], None, None)
    e["Robe.1"] = ([('X', 1.5*math.sin(w - 0.5)), ('Y', 1.2*math.sin(w))], None, None)
    e["Robe.2"] = ([('X', 2*math.sin(w - 1.2)), ('Y', 1.5*math.sin(w - 0.7))], None, None)
    flammes(e, f, N, tete=1.25 + 0.3*p, lame=1.3 + 0.35*p, sol=1.3 + 0.4*p)
    trainee_eteinte(e)
    return e

def mort(f, N=48):
    """Mort : il vacille, ses flammes s'éteignent, puis il s'effondre vers l'avant et s'enfonce dans sa lave.
    La dernière image est à conserver (le corps reste affaissé, flammes éteintes)."""
    g1 = lisse(f/12); g2 = lisse((f - 10)/26); ext = lisse((f - 4)/28); e = {}
    e["Hanches"] = ([('X', -7*g1*(1 - g2) + 20*g2)], (0, -0.08*g2, -0.12*g1 - 0.70*g2), None)
    e["Torse"] = ([('X', 5*g2)], None, None)
    e["Poitrine"] = ([('X', -6*g1*(1 - g2) + 12*g2), ('Y', 6*g2)], None, None)
    e["Tete"] = ([('X', -12*g1*(1 - g2) + 22*g2), ('Z', 16*g2), ('Y', 8*g2)], None, None)
    e["Machoire"] = ([('X', 22*g1)], None, None)
    e["Bras.L"] = ([('Z', -42*g2), ('X', 22*g2)], None, None)             # le bras d'épée retombe
    e["AvantBras.L"] = ([(FLEX["L"], -55*g2)], None, None)
    e["Bras.R"] = ([('Z', -42*g2), ('X', 8*g2)], None, None)              # le bouclier s'abaisse
    e["AvantBras.R"] = ([(FLEX["R"], 25*g2)], None, None)
    e["Robe.1"] = ([('X', 8*g2)], None, None)
    flammes(e, f, N, tete=1 - 0.97*ext, lame=1 - 0.97*ext, sol=1 - 0.75*ext)
    trainee_eteinte(e)
    return e

def sort_souffle(f, N=52):
    """Souffle infernal : il inspire en se cambrant, puis crache le feu gueule grande ouverte (le souffle part image 12)."""
    a = lisse(f/10) * (1 - lisse((f - 10)/3))                 # inspiration
    c = lisse((f - 10)/3) * (1 - lisse((f - 38)/12))          # souffle
    e = {}
    e["Hanches"] = ([('X', -6*a + 10*c)], (0, 0, 0.02*a - 0.03*c), None)
    e["Poitrine"] = ([('X', -6*a + 8*c)], None, None)
    e["Tete"] = ([('X', -14*a + 8*c)], None, None)
    e["Machoire"] = ([('X', -8*a + 30*c)], None, None)
    e["Bras.L"] = ([('Y', -14*c), ('X', 6*a + 14*c)], None, None)
    e["Bras.R"] = ([('Y', 14*c), ('X', 4*a + 10*c)], None, None)
    e["Robe.1"] = ([('X', -2*a + 3*c)], None, None)
    flammes(e, f, N, tete=1 - 0.3*a + 0.6*c, lame=1 - 0.1*c, sol=1 + 0.3*c)
    trainee_eteinte(e)
    return e

def sort_eruption(f, N=40):
    """Éruption : l'épée est levée puis plantée vers le sol, le héros s'accroupit (le sol s'ouvre image 15)."""
    a = lisse(f/11) * (1 - lisse((f - 11)/4))                 # armé
    c = lisse((f - 11)/4) * (1 - lisse((f - 26)/14))          # l'épée frappe le sol
    e = {}
    e["Hanches"] = ([('X', -4*a + 14*c)], (0, 0, 0.03*a - 0.07*c), None)
    e["Torse"] = ([('Z', 8*a - 6*c)], None, None)
    e["Poitrine"] = ([('X', -4*a + 3*c)], None, None)
    e["Tete"] = ([('X', -5*a - 8*c)], None, None)
    e["Machoire"] = ([('X', 14*c)], None, None)
    e["Bras.L"] = ([('Z', -42*c), ('X', -140*a + 30*c)], None, None)
    e["AvantBras.L"] = ([(FLEX["L"], 15*a - 58*c)], None, None)
    e["Bras.R"] = ([('X', 8*c)], None, None)
    e["Robe.1"] = ([('X', -2*a + 3*c)], None, None)
    flammes(e, f, N, tete=1 + 0.4*c, lame=1 + 0.6*a - 0.3*c, sol=1 + 0.8*c)
    trainee_eteinte(e)
    return e

def sort_embrasement(f, N=40):
    """Embrasement : l'épée de feu est brandie, la gueule s'ouvre, toutes les flammes enflent (le sort part image 17)."""
    a = lisse(f/12) * (1 - lisse((f - 12)/5))                 # armé
    c = lisse((f - 12)/5) * (1 - lisse((f - 26)/14))          # déchaînement du sort
    e = {}
    e["Hanches"] = ([('X', -3*a + 6*c)], (0, 0, -0.02*a + 0.03*c), None)
    e["Torse"] = ([('Z', 10*a - 8*c)], None, None)
    e["Poitrine"] = ([('Z', 8*a - 6*c), ('X', -4*a + 4*c)], None, None)
    e["Tete"] = ([('X', 6*a - 10*c)], None, None)
    e["Machoire"] = ([('X', 22*c)], None, None)
    e["Bras.L"] = ([('X', 22*a - 95*c), ('Y', -18*a), ('Z', 42*c)], None, None)
    e["AvantBras.L"] = ([(FLEX["L"], 25*a - 50*c)], None, None)
    e["Bras.R"] = ([('X', 10*c), ('Y', -12*c)], None, None)
    e["Robe.1"] = ([('X', -2*a + 3*c)], None, None)
    flammes(e, f, N, tete=1 + 0.7*c - 0.15*a, lame=1 + 0.9*c - 0.2*a, sol=1 + 1.4*c)
    trainee_eteinte(e)
    return e

def activer(act, sq=None):
    sq = sq or arm
    if sq.animation_data is None: sq.animation_data_create()
    ad = sq.animation_data; ad.action = act
    try:
        if act is not None and len(act.slots) and ad.action_slot is None: ad.action_slot = act.slots[0]
    except Exception: pass
def cuire(nom, fonction, N, boucle=True, sq=None):
    """Enregistre une animation image par image (N images ; N+1 = 1 si boucle)."""
    sq = sq or arm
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
ACTIONS = {"Repos": cuire("Repos", repos, 48), "Sort.Embrasement": cuire("Sort.Embrasement", sort_embrasement, 40, boucle=False),
           "Sort.BouleDeFeu": cuire("Sort.BouleDeFeu", sort_boule, 30, boucle=False),
           "Sort.Souffle": cuire("Sort.Souffle", sort_souffle, 52, boucle=False),
           "Sort.Eruption": cuire("Sort.Eruption", sort_eruption, 40, boucle=False),
           "Touche": cuire("Touche", touche, 14, boucle=False), "Mort": cuire("Mort", mort, 48, boucle=False),
           "Attaque": cuire("Attaque", attaque, 16, boucle=False), "Canalisation": cuire("Canalisation", canalisation, 48),
           "Marche": cuire("Marche", marche, N_MARCHE)}
def jouer(nom, image):
    activer(ACTIONS[nom]); scene.frame_set(image); bpy.context.view_layer.update()
ranger(arm, ACTIONS, "Marche")
jouer("Marche", 1); scene.frame_start = 1; scene.frame_end = N_MARCHE

# =====================================================================
# Sorts de feu : objets séparés (squelette + maillage + animations), exportés dans sorts/*.glb
#   Embrasement  : à poser sur la cible. Debut → Brule (boucle, à répéter le temps voulu) → Fin
#   Boule de feu : projectile orienté vers -Y. Vol (boucle) → Impact (explosion)
#   Souffle      : cône de flammes vers -Y, à poser sur Sort.Bouche. Debut → Boucle → Fin
#   Éruption     : colonne de flammes jaillissant du sol sous la cible (animation unique)
# =====================================================================
col_sorts = bpy.data.collections.new("Sorts"); scene.collection.children.link(col_sorts)
OS_HEROS = OS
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
N_BOUCLE = 32          # toutes les boucles (marche, brûlure, vol) font 32 images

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
ACT_E = {"Embrasement.Debut": cuire("Embrasement.Debut", embr_debut, 14, False, sq_e),
         "Embrasement.Fin": cuire("Embrasement.Fin", embr_fin, 18, False, sq_e),
         "Embrasement.Brule": cuire("Embrasement.Brule", embr_brule, N_BOUCLE, True, sq_e)}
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
ACT_B = {"BouleDeFeu.Impact": cuire("BouleDeFeu.Impact", boule_impact, 16, False, sq_b),
         "BouleDeFeu.Vol": cuire("BouleDeFeu.Vol", boule_vol, N_BOUCLE, True, sq_b)}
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
ACT_S = {"Souffle.Debut": cuire("Souffle.Debut", souffle_debut, 8, False, sq_s),
         "Souffle.Fin": cuire("Souffle.Fin", souffle_fin, 12, False, sq_s),
         "Souffle.Boucle": cuire("Souffle.Boucle", souffle_boucle, N_BOUCLE, True, sq_s)}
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
ACT_R = {"Eruption": cuire("Eruption", eruption, 40, False, sq_r)}
ranger(sq_r, ACT_R, "Eruption")
SORTS = {"embrasement": (sq_e, me_e), "boule_de_feu": (sq_b, me_b), "souffle": (sq_s, me_s), "eruption": (sq_r, me_r)}
OS = OS_HEROS

# ---------------- Rendu
def preparer_rendu():
    cr = bpy.data.collections.new("Rendu"); scene.collection.children.link(cr)
    cam = bpy.data.objects.new("Camera", bpy.data.cameras.new("Camera")); cr.objects.link(cam); scene.camera = cam
    bm = bmesh.new(); bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=30)
    me = bpy.data.meshes.new("Sol"); bm.to_mesh(me); bm.free()
    sol = bpy.data.objects.new("Sol", me); cr.objects.link(sol)
    sol.data.materials.append(mat("Roche", "171313", 0.85))
    def lampe(nom, typ, loc, energie, couleur, taille=1.0, cible=None):
        l = bpy.data.objects.new(nom, bpy.data.lights.new(nom, typ)); cr.objects.link(l)
        l.location = loc; l.data.energy = energie; l.data.color = couleur
        if typ == 'AREA': l.data.size = taille
        else: l.data.shadow_soft_size = taille
        if cible is not None: l.rotation_euler = (Vector(cible) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
        return l
    lampe("Cle", 'AREA', (-3.5, -5.0, 4.5), 700, (0.72, 0.80, 1.0), 3.0, (0, 0, 1.4))
    lampe("Contre", 'AREA', (3.0, 5.0, 3.5), 900, (1.0, 0.30, 0.10), 3.0, (0, 0, 1.4))
    lampe("Appoint", 'AREA', (5.0, -3.0, 2.0), 160, (1.0, 0.60, 0.40), 4.0, (0, 0, 1.2))
    lampe("Feu.Tete", 'POINT', (0, -0.45, 2.35), 22, (1.0, 0.45, 0.10), 0.15)
    lampe("Feu.Sol.1", 'POINT', (0.0, -0.95, 0.35), 60, (1.0, 0.28, 0.05), 0.3)
    lampe("Feu.Sol.2", 'POINT', (0.9, 0.4, 0.35), 50, (1.0, 0.28, 0.05), 0.3)
    lampe("Feu.Sol.3", 'POINT', (-0.9, 0.4, 0.35), 50, (1.0, 0.28, 0.05), 0.3)
    w = bpy.data.worlds.new("Monde"); scene.world = w; w.use_nodes = True
    bg = w.node_tree.nodes["Background"]; bg.inputs[0].default_value = (0.030, 0.018, 0.018, 1); bg.inputs[1].default_value = 1.0
    scene.render.engine = 'BLENDER_EEVEE'
    scene.eevee.taa_render_samples = 48
    for k, v in (("use_raytracing", True), ("use_shadows", True)):
        try: setattr(scene.eevee, k, v)
        except Exception: pass
    try: scene.view_settings.view_transform = 'Standard'
    except Exception as e: print("vue", e)
    try:   # halo des flammes (compositing)
        if os.environ.get('HALO') == '0': raise RuntimeError('désactivé')
        ng = bpy.data.node_groups.new("Halo", "CompositorNodeTree")
        ng.interface.new_socket("Image", in_out='OUTPUT', socket_type='NodeSocketColor')
        rl = ng.nodes.new("CompositorNodeRLayers"); gl = ng.nodes.new("CompositorNodeGlare"); go = ng.nodes.new("NodeGroupOutput")
        gl.inputs["Type"].default_value = 'Bloom'
        gl.inputs["Threshold"].default_value = 1.0; gl.inputs["Strength"].default_value = 0.35; gl.inputs["Size"].default_value = 0.45
        ng.links.new(rl.outputs["Image"], gl.inputs["Image"]); ng.links.new(gl.outputs["Image"], go.inputs[0])
        scene.compositing_node_group = ng
    except Exception as e: print("HALO indisponible :", e)
    return cam

def photo(cam, nom, loc, cible, res=(900, 1100), lens=70):
    cam.location = loc; cam.data.lens = lens
    cam.rotation_euler = (Vector(cible) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
    scene.render.resolution_x, scene.render.resolution_y = res
    scene.render.filepath = f"{OUT}/apercu_{nom}.png"
    bpy.ops.render.render(write_still=True)

cam = preparer_rendu()
def montrer(objs, oui):
    for o in objs: o.hide_render = not oui

# cible d'entraînement et lumière d'appoint pour les démonstrations de sorts
CIBLE = Vector((0, -6.0, 0)); CIBLE_C = CIBLE + Vector((0, 0, 1.15))
M_BOIS = mat("Bois", "6b4a2e", 0.8); M_PAILLE = mat("Paille", "b89a50", 0.9)
_pc = []
tube("M.Poteau", [(0, 0, 0), (0, 0, 1.5)], [0.06, 0.05], M_BOIS, "x", segs=10, groupe=_pc)
tube("M.Bras", [(-0.55, 0, 1.32), (0.55, 0, 1.32)], [0.04, 0.04], M_BOIS, "x", segs=8, ref=(0, 1, 0), groupe=_pc)
tube("M.Socle", [(0, 0, 0), (0, 0, 0.08)], [0.32, 0.28], M_BOIS, "x", segs=14, groupe=_pc)
sphere_m("M.Torse", m_trs((0, 0, 1.02), (0, 0, 0), (0.24, 0.19, 0.36)), M_PAILLE, "x", groupe=_pc)
sphere_m("M.Tete", m_trs((0, 0, 1.62), (0, 0, 0), (0.15, 0.15, 0.17)), M_PAILLE, "x", groupe=_pc)
bpy.ops.object.select_all(action='DESELECT')
for o, _b in _pc: o.select_set(True)
bpy.context.view_layer.objects.active = _pc[0][0]; bpy.ops.object.join()
mannequin = bpy.context.object; mannequin.name = "Mannequin"; mannequin.location = CIBLE; mannequin.select_set(False)
lum = bpy.data.objects.new("Feu.Sort", bpy.data.lights.new("Feu.Sort", 'POINT')); lum.data.color = (1.0, 0.35, 0.08)
lum.data.shadow_soft_size = 0.3; lum.data.energy = 0
for o in (mannequin, lum):
    for c in list(o.users_collection): c.objects.unlink(o)
    bpy.data.collections["Rendu"].objects.link(o)
TOUS_SORTS = [o for paire in SORTS.values() for o in paire]
montrer(TOUS_SORTS + [mannequin], False)
VUES = os.environ.get("VUES", "").split(",") if os.environ.get("VUES") else None
def vue(nom): return RENDER and (VUES is None or nom in VUES)
C = (0, 0, 1.32)
jouer("Repos", 1)
if vue("devant"): photo(cam, "devant", (0, -7.6, 1.45), C)
if vue("derriere"): photo(cam, "derriere", (0, 7.6, 1.45), C)
if vue("profil"): photo(cam, "profil", (7.6, 0, 1.45), C)
if vue("trois_quarts"): photo(cam, "trois_quarts", (-4.3, -6.2, 2.2), C)
if vue("tete"): photo(cam, "tete", (0.75, -2.3, 2.15), (0, -0.02, 2.08), res=(900, 900))
for im in (5, 8, 11):
    jouer("Attaque", im)
    if vue("attaque"): photo(cam, f"attaque_{im}", (-4.3, -6.2, 2.2), C)
jouer("Canalisation", 13)
if vue("canalisation"): photo(cam, "canalisation", (-4.3, -6.2, 2.2), C)
jouer("Touche", 5)
if vue("touche"): photo(cam, "touche", (-4.3, -6.2, 2.2), C)
jouer("Mort", 49)
if vue("mort"): photo(cam, "mort", (-4.3, -6.2, 2.2), (0, -0.2, 0.8))
jouer("Mort", 20)
if vue("mort_debut"): photo(cam, "mort_debut", (-4.3, -6.2, 2.2), (0, -0.2, 0.8))
jouer("Marche", 9)
if vue("marche"): photo(cam, "marche", (8.6, -2.8, 2.1), (0, 1.1, 1.05), res=(1400, 900), lens=60)
if vue("marche_dos"): photo(cam, "marche_dos", (4.2, 8.0, 3.2), (0, 1.0, 0.9), res=(1100, 900), lens=60)

if RENDER and VIDEO and vue("marche"):   # boucle de marche filmée (image par image, assemblée par ffmpeg s'il est installé)
    import subprocess, shutil, tempfile
    tmp = tempfile.mkdtemp(prefix="demon_marche_")
    cam.location = (7.4, -4.2, 2.3); cam.data.lens = 55
    cam.rotation_euler = (Vector((0, 1.0, 1.0)) - cam.location).to_track_quat('-Z', 'Y').to_euler()
    scene.render.resolution_x, scene.render.resolution_y = 960, 640; scene.eevee.taa_render_samples = 16
    activer(ACTIONS["Marche"])
    for i in range(1, N_MARCHE + 1):
        scene.frame_set(i); scene.render.filepath = f"{tmp}/{i:03d}.png"; bpy.ops.render.render(write_still=True)
    scene.eevee.taa_render_samples = 48
    if shutil.which("ffmpeg"):
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-stream_loop", "3", "-framerate", str(FPS), "-i", f"{tmp}/%03d.png",
                        "-pix_fmt", "yuv420p", "-crf", "18", OUT + "/apercu_marche.mp4"], check=False)
        shutil.rmtree(tmp, ignore_errors=True)
    else: print("ffmpeg absent : images de la marche dans", tmp)

# ---------------- Démonstrations des sorts : le héros lance, le sort agit sur la cible d'entraînement
def filmer(nom, nb, preparer, loc, cible, res=(1280, 640), lens=38, arrets=()):
    """Rend la séquence image par image ; arrets = {image: nom} enregistre aussi des images fixes en pleine qualité."""
    import subprocess, shutil, tempfile
    cam.location = loc; cam.data.lens = lens; cam.rotation_euler = (Vector(cible) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
    scene.render.resolution_x, scene.render.resolution_y = res
    for i, nom_image in dict(arrets).items():
        if vue(nom_image):
            preparer(i); bpy.context.view_layer.update(); scene.eevee.taa_render_samples = 48
            scene.render.filepath = f"{OUT}/apercu_{nom_image}.png"; bpy.ops.render.render(write_still=True)
    if not (VIDEO and vue(nom)): return
    tmp = tempfile.mkdtemp(prefix="demon_" + nom + "_"); scene.eevee.taa_render_samples = 16
    for i in range(nb):
        preparer(i); bpy.context.view_layer.update()
        scene.render.filepath = f"{tmp}/{i+1:03d}.png"; bpy.ops.render.render(write_still=True)
    scene.eevee.taa_render_samples = 48
    if shutil.which("ffmpeg"):
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-framerate", str(FPS), "-i", f"{tmp}/%03d.png",
                        "-pix_fmt", "yuv420p", "-crf", "18", f"{OUT}/apercu_{nom}.mp4"], check=False)
        shutil.rmtree(tmp, ignore_errors=True)
    else: print("ffmpeg absent : images dans", tmp)

def heros_libre(e): activer(None); pose_complete(e)
def sort_libre(sq, e, pos=None, vers=None):
    activer(None, sq); pose_complete(e, sq)
    if pos is not None: sq.location = pos
    sq.rotation_euler = Vector(vers).to_track_quat('-Y', 'Z').to_euler() if vers is not None else (0, 0, 0)
def teinte(m, hexa, t):
    """Fait virer un matériau vers le noir de charbon (t = 0..1)."""
    c0 = Vector(srgb(hexa)); c1 = Vector(srgb("0c0908"))
    principled(m).inputs["Base Color"].default_value = (*c0.lerp(c1, t), 1)

if RENDER:
    scene.frame_set(1); montrer([mannequin], True)
    pointe = bpy.data.objects["Sort.Lame"]
    # --- Boule de feu : part de la pointe de l'épée (image 13), vole 12 images, explose sur la cible
    LACHER, VOL = 13, 12
    heros_libre(sort_boule(LACHER, 30)); bpy.context.view_layer.update(); P0 = pointe.matrix_world.translation.copy()
    def demo_boule(i):
        heros_libre(sort_boule(i, 30) if i <= 30 else repos(i - 30))
        k = i - LACHER
        if 0 <= k < VOL:
            p = P0.lerp(CIBLE_C, k/VOL); montrer(SORTS["boule_de_feu"], True)
            sort_libre(sq_b, boule_vol(k), p, CIBLE_C - P0); lum.location = p + Vector((0.8, 0, 0.4)); lum.data.energy = 260
        elif VOL <= k < VOL + 16:
            montrer(SORTS["boule_de_feu"], True); sort_libre(sq_b, boule_impact(k - VOL, 16), CIBLE_C, CIBLE_C - P0)
            lum.location = CIBLE_C + Vector((1.2, 0.6, 0.4)); lum.data.energy = 1400*(1 - (k - VOL)/16)**1.5
        else: montrer(SORTS["boule_de_feu"], False); lum.data.energy = 0
    filmer("sort_boule_de_feu", 46, demo_boule, (9.0, -3.3, 2.3), (0, -2.9, 1.25),
           arrets={LACHER + 7: "sort_boule_de_feu", LACHER + VOL + 5: "sort_boule_impact"})
    montrer(SORTS["boule_de_feu"], False)
    # --- Embrasement : la cible prend feu (image 17), brûle en boucle, puis les flammes retombent
    DEPART, ND, NBR, NF = 17, 14, 2*N_BOUCLE, 18
    def demo_embrasement(i):
        heros_libre(sort_embrasement(i, 40) if i <= 40 else repos(i - 40))
        k = i - DEPART
        if 0 <= k < ND + NBR + NF:
            e = embr_debut(k, ND) if k < ND else embr_brule((k - ND) % N_BOUCLE) if k < ND + NBR else embr_fin(k - ND - NBR, NF)
            montrer(SORTS["embrasement"], True); sort_libre(sq_e, e, CIBLE)
            force = lisse(k/ND) * (1 - lisse((k - ND - NBR)/NF))
            lum.location = CIBLE + Vector((1.3, 0.5, 1.3)); lum.data.energy = 500*force
        else: montrer(SORTS["embrasement"], False); lum.data.energy = 0
        t = lisse((k - 8)/(ND + NBR)); teinte(M_PAILLE, "b89a50", t); teinte(M_BOIS, "6b4a2e", 0.8*t)   # la cible se consume
    filmer("sort_embrasement", DEPART + ND + NBR + NF + 8, demo_embrasement, (9.0, -3.3, 2.3), (0, -2.9, 1.25),
           arrets={DEPART + ND + 40: "sort_embrasement"})
    teinte(M_PAILLE, "b89a50", 0); teinte(M_BOIS, "6b4a2e", 0); lum.data.energy = 0
    montrer(SORTS["embrasement"], False)
    # --- Souffle infernal : sort de corps-à-corps, la cible est rapprochée ; le cône suit la tête du héros
    bouche = bpy.data.objects["Sort.Bouche"]; PRES = Vector((0, -2.7, 0))
    D_S, ND_S, NB_S, NF_S = 12, 8, 16, 12
    def demo_souffle(i):
        heros_libre(sort_souffle(i, 52) if i <= 52 else repos(i - 52)); bpy.context.view_layer.update()
        mw = bouche.matrix_world; k = i - D_S
        if 0 <= k < ND_S + NB_S + NF_S:
            e = souffle_debut(k, ND_S) if k < ND_S else souffle_boucle(k - ND_S) if k < ND_S + NB_S else souffle_fin(k - ND_S - NB_S, NF_S, NB_S)
            montrer(SORTS["souffle"], True); sort_libre(sq_s, e, mw.translation.copy(), mw.to_3x3() @ Vector((0, -1, 0)))
            lum.location = (1.4, -1.6, 2.0); lum.data.energy = 420*lisse(k/ND_S)*(1 - lisse((k - ND_S - NB_S)/NF_S))
        else: montrer(SORTS["souffle"], False); lum.data.energy = 0
        t = lisse((k - 6)/30); teinte(M_PAILLE, "b89a50", t); teinte(M_BOIS, "6b4a2e", 0.8*t)
    mannequin.location = PRES
    filmer("sort_souffle", 58, demo_souffle, (6.6, -1.7, 2.0), (0, -1.5, 1.2), arrets={D_S + ND_S + 9: "sort_souffle"})
    mannequin.location = CIBLE; montrer(SORTS["souffle"], False); teinte(M_PAILLE, "b89a50", 0); teinte(M_BOIS, "6b4a2e", 0)
    # --- Éruption : l'épée frappe le sol, la colonne jaillit sous la cible (image 15)
    D_R = 15
    def demo_eruption(i):
        heros_libre(sort_eruption(i, 40) if i <= 40 else repos(i - 40)); k = i - D_R
        if 0 <= k <= 40:
            montrer(SORTS["eruption"], True); sort_libre(sq_r, eruption(k, 40), CIBLE)
            lum.location = CIBLE + Vector((2.0, 1.2, 1.6)); lum.data.energy = 900*lisse((k - 8)/4)*(1 - lisse((k - 26)/10))
        else: montrer(SORTS["eruption"], False); lum.data.energy = 0
        t = lisse((k - 10)/20); teinte(M_PAILLE, "b89a50", t); teinte(M_BOIS, "6b4a2e", 0.8*t)
    filmer("sort_eruption", 62, demo_eruption, (9.6, -3.3, 2.7), (0, -2.9, 1.65), arrets={D_R + 15: "sort_eruption"})
    teinte(M_PAILLE, "b89a50", 0); teinte(M_BOIS, "6b4a2e", 0); lum.data.energy = 0

# ---------------- Sauvegarde / export
# dans le fichier .blend : le héros marche ; devant lui, la cible brûle (Embrasement.Brule), une boule de feu est en vol,
# et le souffle et l'éruption sont posés sur le côté
montrer(TOUS_SORTS + [mannequin], True)
for sq, pos in ((sq_e, CIBLE), (sq_b, (0.9, -3.2, 1.5)), (sq_s, (3.0, -2.5, 1.3)), (sq_r, (4.0, -5.5, 0))):
    sq.location = pos; sq.rotation_euler = (0, 0, 0)
activer(ACT_E["Embrasement.Brule"], sq_e); activer(ACT_B["BouleDeFeu.Vol"], sq_b)
activer(ACT_S["Souffle.Boucle"], sq_s); activer(ACT_R["Eruption"], sq_r)
jouer("Marche", 1)
arm.show_in_front = False
for scr in bpy.data.screens:   # à l'ouverture : vue caméra en mode rendu (feu et halo visibles)
    for area in scr.areas:
        for sp in area.spaces:
            if sp.type == 'VIEW_3D':
                sp.shading.type = 'RENDERED'; sp.region_3d.view_perspective = 'CAMERA'
                try: sp.shading.use_compositor = 'ALWAYS'
                except Exception: pass
cam.location = (-4.3, -6.2, 2.2); cam.data.lens = 70; cam.rotation_euler = (Vector(C) - cam.location).to_track_quat('-Z', 'Y').to_euler()
scene.render.resolution_x, scene.render.resolution_y = 900, 1100
scene.render.filepath = OUT + "/rendu.png"
bpy.ops.object.select_all(action='DESELECT')
bpy.ops.wm.save_as_mainfile(filepath=OUT + "/demon.blend")
def exporter(objs, chemin):
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs: o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    try:    # seulement les animations de cet objet (action active + pistes NLA), pas toutes celles du fichier
        bpy.ops.export_scene.gltf(filepath=chemin, export_format='GLB', use_selection=True, export_anim_single_armature=False)
    except TypeError:
        bpy.ops.export_scene.gltf(filepath=chemin, export_format='GLB', use_selection=True)
exporter([arm] + [o for o in col.objects if o is not arm], OUT + "/demon.glb")
os.makedirs(OUT + "/sorts", exist_ok=True)
for nom, (sq, me) in SORTS.items():
    loc = sq.location.copy(); sq.location = (0, 0, 0); bpy.context.view_layer.update()
    exporter([sq, me], f"{OUT}/sorts/{nom}.glb"); sq.location = loc
