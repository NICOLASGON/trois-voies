class_name BotJungle
extends RefCounted
## Ce que les IA savent de la forêt, et les calculs d'itinéraires qui vont avec.
##
## Rien ici ne triche avec le brouillard de guerre :
## - la position des héros ennemis n'est connue que par ce que l'équipe a vu (dernière position
##   et instant), d'où l'on déduit jusqu'où un ennemi perdu de vue a pu aller ;
## - l'état d'un camp n'est connu que si l'équipe voit ses monstres, ou a vu la clairière vide ;
##   sinon l'IA raisonne sur les règles du jeu (composition du camp, délais de réapparition) ;
## - le plan de la forêt (JungleLayout) est connu de tous, comme d'un joueur qui connaît la carte :
##   il sert à trouver les points cachés d'un observateur (embuscades, fuites).

const HERO_SPEED := 8.5 ## vitesse supposée d'un héros perdu de vue
const HERO_SIGHT := 14.0 ## rayon de vision d'un héros, avec une marge

static var _stamp := -1.0
static var _observed: Array[float] = [-1.0, -1.0]
static var _seen: Array[Dictionary] = [{}, {}] ## par équipe : identifiant du héros ennemi -> [position, instant]
static var _camp_ready: Array[Dictionary] = [{}, {}] ## par équipe : identifiant du camp -> instant supposé du retour
static var _nodes := PackedVector3Array() ## points de passage de la forêt (sentiers, clairières)
static var _clumps := PackedVector3Array() ## centres des bouquets d'arbres isolés
static var _type_stats := {} ## espèce de monstre -> [PV, armure, dégâts par seconde]


## À appeler à chaque décision d'une IA : met à jour ce que son équipe sait des héros ennemis.
static func begin(team: int) -> void:
	if Game.time < _stamp:
		# Nouvelle partie : on oublie tout.
		_seen = [{}, {}]
		_camp_ready = [{}, {}]
		_observed = [-1.0, -1.0]
		_nodes = PackedVector3Array()
		_clumps = PackedVector3Array()
	_stamp = Game.time
	if Game.time - _observed[team] < 0.2:
		return
	_observed[team] = Game.time
	for h in Game.heroes:
		if h.team == team:
			continue
		if h.dead:
			# Mort annoncée à tous : il repartira de son église.
			_seen[team][h.get_instance_id()] = [Game.FOUNTAIN_POS[h.team], Game.time]
		elif h.visible_to[team]:
			_seen[team][h.get_instance_id()] = [h.global_position, Game.time]


## Dernière position connue d'un héros ennemi et instant de l'observation : [position, instant].
static func last_seen(team: int, h: Hero) -> Array:
	return _seen[team].get(h.get_instance_id(), [Game.FOUNTAIN_POS[h.team], 0.0])


## Distance minimale à laquelle un héros ennemi vivant peut se trouver du point `p`, d'après ce
## que l'équipe a vu : un ennemi perdu de vue a pu courir depuis sa dernière position connue.
## `ignore` : héros à ne pas compter (la cible d'une embuscade, par exemple).
static func enemy_reach(team: int, p: Vector3, ignore: Hero = null) -> float:
	var best := INF
	for h in Game.heroes:
		if h.team == team or h.dead or h == ignore:
			continue
		var seen := last_seen(team, h)
		var q: Vector3 = seen[0]
		var age: float = Game.time - float(seen[1])
		best = minf(best, Vector2(q.x - p.x, q.z - p.z).length() - age * HERO_SPEED)
	return best


## Distance signée à la rivière : positive du côté de l'équipe, négative chez l'adversaire.
static func own_side(team: int, p: Vector3) -> float:
	var s := (p.z - p.x) / sqrt(2.0)
	return s if team == Game.BLUE else -s


# --- Camps -----------------------------------------------------------------------

## L'équipe pense-t-elle que le camp est occupé ? (délai de première apparition, puis mémoire
## de la dernière fois où elle l'a vu vide)
static func camp_believed_ready(team: int, camp: JungleCamp) -> bool:
	return Game.time >= float(_camp_ready[team].get(camp.get_instance_id(), camp.first_spawn + 1.0))


## L'équipe a vu la clairière vide (ou vient de la vider) : le camp ne reviendra pas avant son délai.
static func note_camp_empty(team: int, camp: JungleCamp) -> void:
	_camp_ready[team][camp.get_instance_id()] = Game.time + camp.respawn_delay


## Monstres du camp que l'équipe voit en ce moment.
static func visible_monsters(team: int, camp: JungleCamp) -> Array[Monster]:
	var out: Array[Monster] = []
	for m in camp.monsters:
		if is_instance_valid(m) and not m.dead and m.visible_to[team]:
			out.append(m)
	return out


## Caractéristiques d'une espèce de monstre (règles du jeu, connues de tous) : [PV, armure, dégâts par seconde].
static func type_stats(type: String) -> Array:
	if not _type_stats.has(type):
		var m := Monster.new()
		m.setup(type)
		_type_stats[type] = [m.max_hp, m.armor, m.attack_damage * m.get_attack_speed()]
		m.free()
	return _type_stats[type]


## Estimation d'un combat contre le camp : Vector2(durée en secondes, dégâts subis).
## Si l'équipe voit le camp, on compte les monstres restants ; sinon, le camp complet.
## `extra_dps` : dégâts par seconde apportés par des alliés.
static func estimate(hero: Hero, camp: JungleCamp, extra_dps := 0.0) -> Vector2:
	var pool := 0.0 # PV à abattre, armure comprise
	var incoming := 0.0
	var count := 0
	var seen := visible_monsters(hero.team, camp)
	if not seen.is_empty():
		for m in seen:
			pool += m.hp * (1.0 + m.armor / 100.0)
			incoming += m.attack_damage * m.get_attack_speed()
			count += 1
	else:
		for t in camp.types:
			var s := type_stats(t)
			pool += float(s[0]) * (1.0 + float(s[1]) / 100.0)
			incoming += float(s[2])
			count += 1
	# Les sorts ajoutent un peu aux attaques de base.
	var dps := hero.get_attack_damage() * hero.get_attack_speed() * 1.15 * (1.0 + hero.monster_damage_bonus()) + extra_dps
	var time := pool / maxf(dps, 1.0)
	incoming *= 100.0 / (100.0 + maxf(hero.armor, 0.0))
	# À plusieurs monstres, les coups reçus diminuent à mesure qu'ils tombent.
	var fade := 1.0 if count <= 1 else 0.62
	return Vector2(time, incoming * time * fade)


# --- Plan de la forêt ---------------------------------------------------------------

static func _build_nodes() -> void:
	JungleLayout.build()
	var pts: Array[Vector2] = []
	for path in JungleLayout.smoothed_corridors():
		var line: PackedVector2Array = path[1]
		var total := 0.0
		for i in range(line.size() - 1):
			total += line[i].distance_to(line[i + 1])
		# Un point à l'intérieur de chaque bout du sentier, un autre au milieu.
		for goal: float in [7.0, total * 0.5, total - 7.0]:
			var acc := 0.0
			for i in range(line.size() - 1):
				var seg := line[i].distance_to(line[i + 1])
				if acc + seg >= goal:
					pts.append(line[i].lerp(line[i + 1], (goal - acc) / maxf(seg, 0.001)))
					break
				acc += seg
	for c in JungleLayout.CLEARINGS:
		pts.append(c[0])
	for q in 4:
		for p in pts:
			var v := MapBuilder.transform_point(p, q)
			var n := Game.snap_to_nav(Vector3(v.x, 0.0, v.y))
			var dup := false
			for o in _nodes:
				if o.distance_to(n) < 3.5:
					dup = true
					break
			if not dup and Vector2(n.x - v.x, n.z - v.y).length() < 3.0:
				_nodes.append(n)
		for c in JungleLayout.CLUMPS:
			var v := MapBuilder.transform_point(c[0], q)
			_clumps.append(Vector3(v.x, 0.0, v.y))


## Points de passage de la forêt : intérieur des sentiers et clairières.
static func nodes() -> PackedVector3Array:
	if _nodes.is_empty() and NavigationServer3D.map_get_iteration_id(Game.nav_map) != 0:
		_build_nodes()
	return _nodes


## Points où se cacher d'un observateur placé en `eye`, à moins de `radius` de `around` : les
## points de passage de la forêt, et l'arrière des bouquets d'arbres isolés (côté opposé à
## l'observateur).
static func hiding_spots(eye: Vector3, around: Vector3, radius: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for n in nodes():
		if n.distance_to(around) <= radius and hidden_from(eye, n):
			out.append(n)
	for c in _clumps:
		if c.distance_to(around) > radius + 4.0:
			continue
		var away := c - eye
		away.y = 0.0
		if away.length() < 2.0:
			continue
		var p := Game.snap_to_nav(c + away.normalized() * 3.4)
		if p.distance_to(around) <= radius and hidden_from(eye, p):
			out.append(p)
	return out


## Vrai si un héros placé en `eye` ne voit pas le point `p` (trop loin, arbres, hautes terres).
static func hidden_from(eye: Vector3, p: Vector3) -> bool:
	if Vector2(eye.x - p.x, eye.z - p.z).length() > HERO_SIGHT:
		return true
	return not JungleLayout.sight_clear(eye.x, eye.z, p.x, p.z)


## Vrai si `p` est en contrebas, à portée de vue d'un plateau : qui tient les hautes terres
## nous y verrait sans être vu.
static func under_plateau(p: Vector3) -> bool:
	if JungleLayout.level_at(p.x, p.z) != 0:
		return false
	for r: float in [4.0, 8.0]:
		for i in 8:
			var a := TAU * i / 8.0
			if JungleLayout.level_at(p.x + cos(a) * r, p.z + sin(a) * r) == 1:
				return true
	return false


# --- Itinéraires -------------------------------------------------------------------

static func nav_path(a: Vector3, b: Vector3) -> PackedVector3Array:
	return NavigationServer3D.map_get_path(Game.nav_map, Vector3(a.x, 0.0, a.z), Vector3(b.x, 0.0, b.z), true)


static func path_length(path: PackedVector3Array) -> float:
	var total := 0.0
	for i in range(path.size() - 1):
		total += Vector2(path[i].x - path[i + 1].x, path[i].z - path[i + 1].z).length()
	return total


## Longueur du trajet à pied entre deux points (INF si aucun chemin).
static func walk_distance(a: Vector3, b: Vector3) -> float:
	var path := nav_path(a, b)
	if path.is_empty():
		return INF
	var last := path[path.size() - 1]
	if Vector2(last.x - b.x, last.z - b.z).length() > 2.0:
		return INF
	return path_length(path)


## Points régulièrement espacés le long d'un trajet, après les `skip` premières unités.
static func _samples(path: PackedVector3Array, skip: float, step := 2.0) -> PackedVector3Array:
	var out := PackedVector3Array()
	var walked := 0.0
	var next := skip
	for i in range(path.size() - 1):
		var seg := Vector2(path[i].x - path[i + 1].x, path[i].z - path[i + 1].z).length()
		while next <= walked + seg and seg > 0.001:
			out.append(path[i].lerp(path[i + 1], (next - walked) / seg))
			next += step
		walked += seg
	if not path.is_empty() and walked >= skip:
		out.append(path[path.size() - 1])
	return out


## Vrai si, sur ce trajet (passé les `skip` premières unités), on serait vu d'un héros placé en `eye`.
static func path_exposed(path: PackedVector3Array, eye: Vector3, skip: float) -> bool:
	for p in _samples(path, skip):
		if not hidden_from(eye, p):
			return true
	return false


## Vrai si le trajet passe à portée d'une tour ennemie de l'équipe `team`.
static func path_under_tower(path: PackedVector3Array, team: int) -> bool:
	for p in _samples(path, 0.0, 3.0):
		if tower_covers(p, team):
			return true
	return false


## Vrai si une tour ennemie de l'équipe `team` couvre le point `p`.
static func tower_covers(p: Vector3, team: int) -> bool:
	for t in Game.towers:
		if t.dead or t.team == team:
			continue
		if Vector2(t.global_position.x - p.x, t.global_position.z - p.z).length() <= t.attack_range + t.radius + 1.5:
			return true
	return false


## Itinéraire d'embuscade vers un héros ennemi vu en `prey` : liste de points à rejoindre, le
## dernier étant le poste d'embuscade (caché de la proie, à une vingtaine de pas au plus). Tout le trajet
## reste hors de sa vue, quitte à faire un détour par un point de passage de la forêt.
## Renvoie une liste vide si aucun itinéraire discret n'existe.
static func plan_ambush(hero: Hero, prey: Vector3, max_length: float) -> Array[Vector3]:
	var me := hero.global_position
	var posts: Array[Vector3] = []
	for a in hiding_spots(prey, prey, 22.0):
		if a.distance_to(prey) < 6.0 or tower_covers(a, hero.team):
			continue
		# Pas de poste au pied d'un plateau du côté adverse.
		if own_side(hero.team, a) < 0.0 and under_plateau(a):
			continue
		posts.append(a)
	posts.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_squared_to(me) < b.distance_squared_to(me))
	if posts.size() > 4:
		posts.resize(4)
	# Relais possibles : points de passage proches de nous, cachés de la proie.
	var relays: Array[Vector3] = []
	for n in nodes():
		if n.distance_to(me) < 40.0 and n.distance_to(me) > 6.0 and hidden_from(prey, n):
			relays.append(n)
	relays.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_squared_to(me) < b.distance_squared_to(me))
	if relays.size() > 4:
		relays.resize(4)
	var relay_paths: Array[PackedVector3Array] = []
	var best: Array[Vector3] = []
	var best_cost := max_length
	for post in posts:
		# Du poste, il faut pouvoir tomber sur la proie sans faire le tour de la forêt.
		if walk_distance(post, prey) > 32.0:
			continue
		var direct := nav_path(me, post)
		var cost := path_length(direct)
		if direct.is_empty() or direct[direct.size() - 1].distance_to(post) > 2.0:
			continue
		if not path_exposed(direct, prey, 8.0) and not path_under_tower(direct, hero.team):
			if cost < best_cost:
				best_cost = cost
				best = [post]
			continue
		for i in relays.size():
			if relay_paths.size() <= i:
				relay_paths.append(nav_path(me, relays[i]))
			var first := relay_paths[i]
			var first_len := path_length(first)
			if first.is_empty() or first_len + relays[i].distance_to(post) >= best_cost:
				continue
			if path_exposed(first, prey, 8.0) or path_under_tower(first, hero.team):
				continue
			var second := nav_path(relays[i], post)
			var total := first_len + path_length(second)
			if second.is_empty() or total >= best_cost:
				continue
			if path_exposed(second, prey, 0.0) or path_under_tower(second, hero.team):
				continue
			best_cost = total
			best = [relays[i], post]
	return best


## Point où rompre la ligne de vue d'un poursuivant placé en `threat`, sans trop rallonger le
## trajet vers `home` : l'arrière d'un bouquet d'arbres ou un sentier de la forêt.
## Renvoie Vector3.INF s'il n'y a rien d'utile à proximité.
static func juke_point(hero: Hero, threat: Vector3, home: Vector3) -> Vector3:
	var me := hero.global_position
	var gap := Vector2(me.x - threat.x, me.z - threat.z).length()
	var spots: Array[Vector3] = []
	for w in hiding_spots(threat, me, 18.0):
		var d := w.distance_to(me)
		if d < 4.0 or w.distance_to(threat) < gap + 2.0 or tower_covers(w, hero.team):
			continue
		spots.append(w)
	if spots.is_empty():
		return Vector3.INF
	spots.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_squared_to(me) < b.distance_squared_to(me))
	if spots.size() > 5:
		spots.resize(5)
	var base := walk_distance(me, home)
	var best := Vector3.INF
	var best_score := INF
	for w in spots:
		var first := nav_path(me, w)
		var first_len := path_length(first)
		if first.is_empty() or first_len > w.distance_to(me) * 1.6 + 2.0:
			continue
		# Le trajet ne doit pas nous rapprocher du poursuivant.
		var closer := false
		for p in _samples(first, 1.0):
			if Vector2(p.x - threat.x, p.z - threat.z).length() < gap - 1.5:
				closer = true
				break
		if closer:
			continue
		var detour := first_len + walk_distance(w, home) - base
		if detour > 14.0:
			continue
		var score := detour + first_len * 0.3
		if score < best_score:
			best_score = score
			best = w
	return best
