class_name LaneDraft
extends RefCounted
## Répartition initiale des héros sur les voies, selon les héros choisis.
## À cinq : le lanceur de sorts au milieu ; le plus solide seul sur la voie du haut, épaulé par
## un coureur des bois (« jungler ») qui vit en forêt de ce côté ; les deux derniers ensemble en bas.
## En solo, toute l'équipe est répartie ; au salon, les joueurs gardent la voie qu'ils ont choisie
## et les bots se partagent les rôles restants.

const SOLO_LANE := "top"
const DUO_LANE := "bot"
## Goût pour la forêt (soins sur les coups, dégâts aux monstres…) : le plus haut devient jungler.
const JUNGLE_AFFINITY := {"hiker": 5.0, "vampire": 3.0, "barbarian": 2.5, "blackknight": 2.0, "tiefling": 2.0,
	"caveman": 1.5, "clanker": 1.0, "golem": 1.0, "soldier": 1.0}


## Rôles à pourvoir pour une équipe de `size` héros : [voie, rôle].
static func _roles(size: int) -> Array:
	match size:
		1:
			return [["mid", "mid"]]
		2:
			return [["mid", "mid"], [SOLO_LANE, "solo"]]
		3:
			return [["mid", "mid"], [SOLO_LANE, "solo"], [DUO_LANE, "duo"]]
		4:
			return [["mid", "mid"], [SOLO_LANE, "solo"], [DUO_LANE, "duo"], [DUO_LANE, "duo"]]
	return [["mid", "mid"], [SOLO_LANE, "solo"], [SOLO_LANE, "jungle"], [DUO_LANE, "duo"], [DUO_LANE, "duo"]]


## Aptitude du héros `id` à chaque rôle, lue sur une instance jetable.
static func _profile(id: String) -> Dictionary:
	var h := Game.create_hero(id)
	var mid := 0.0
	if h.primary == "int":
		mid += 3.0
	if h.ranged:
		mid += 1.5
	var solo := (h.base_hp + h.base_armor * 10.0) / 100.0 + (2.0 if h.primary == "str" else 0.0) - (1.0 if h.ranged else 0.0)
	var jungle := float(JUNGLE_AFFINITY.get(id, 0.0)) + h.monster_damage_bonus() * 5.0 - (1.5 if h.ranged else 0.0)
	h.free()
	return {"mid": mid, "solo": solo, "jungle": jungle, "duo": 0.0}


## Fixe "lane" et "jungler" de chaque place de `slots` (tableau de dictionnaires, voir Main).
## `keep_humans` : les joueurs gardent leur voie ; seuls les bots sont répartis.
static func assign(slots: Array, keep_humans := false) -> void:
	for team in [Game.BLUE, Game.RED]:
		var mine: Array = []
		for s: Dictionary in slots:
			if int(s.team) == team:
				mine.append(s)
		if mine.is_empty():
			continue
		var roles := _roles(mine.size())
		var free: Array = []
		for s: Dictionary in mine:
			s["jungler"] = false
			if keep_humans and not bool(s.bot):
				# Le joueur occupe un rôle de sa voie (le moins spécialisé d'abord).
				for want in ["duo", "solo", "mid", "jungle"]:
					var taken := false
					for r: Array in roles:
						if r[0] == String(s.lane) and r[1] == want:
							roles.erase(r)
							taken = true
							break
					if taken:
						break
			else:
				free.append(s)
		var profiles := {}
		for s: Dictionary in free:
			profiles[s] = _profile(String(s.hero_id))
		# Les rôles les plus exigeants d'abord : milieu, forêt, voie en solitaire, puis le duo.
		for want in ["mid", "jungle", "solo", "duo"]:
			for r: Array in roles.duplicate():
				if r[1] != want or free.is_empty():
					continue
				var best: Dictionary = free[0]
				for s: Dictionary in free:
					if float(profiles[s][want]) > float(profiles[best][want]):
						best = s
				best["lane"] = r[0]
				best["jungler"] = want == "jungle"
				free.erase(best)
				roles.erase(r)
		# Plus de héros que de rôles (ne devrait pas arriver) : en renfort sur le duo.
		for s: Dictionary in free:
			s["lane"] = DUO_LANE
