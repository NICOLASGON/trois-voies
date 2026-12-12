class_name NetFactory
extends RefCounted
## Création des marionnettes chez un client, à partir des descriptions d'apparition de l'hôte
## (Unit.net_desc, complétée par NetWorld : id, pos, yaw, max_hp, hp, dead).
## Ce sont les mêmes classes que sur l'hôte (visuels, portraits, interface réutilisés), avec
## `simulated = false` : ni navigation, ni IA, ni combat.


static func create(desc: Dictionary) -> Unit:
	var u: Unit = null
	match String(desc.get("k", "")):
		"hero":
			var h := Game.create_hero(String(desc.hero))
			h.team = int(desc.team)
			h.lane = String(desc.lane)
			h.set_controller(int(desc.peer))
			h.color = desc.color
			# Les noms des bots dépendent du point de vue (allié ou ennemi de ce joueur).
			h.display_name = String(desc.name) if h.is_human() else Game.bot_hero_name(h.hero_id, h.team, Game.local_team)
			u = h
		"minion":
			var m := Minion.new()
			m.setup(int(desc.team), String(desc.lane), bool(desc.caster))
			u = m
		"siege":
			var sm := SiegeMinion.new()
			sm.setup_siege(int(desc.team), String(desc.lane))
			u = sm
		"monster":
			var mo := Monster.new()
			mo.setup(String(desc.species))
			mo.home = desc.home
			u = mo
		"turret":
			var owner := Game.unit_by_id(int(desc.owner)) as Hero
			if owner == null:
				return null
			var t := Turret.new()
			t.setup(owner, bool(desc.heavy), float(desc.hp), float(desc.ad), float(desc.life))
			u = t
		"ward":
			var w := Ward.new()
			w.setup(int(desc.team), bool(desc.sentry), float(desc.reach), float(desc.life))
			u = w
		_:
			return null
	u.simulated = false
	u.net_id = int(desc.id)
	u.position = desc.pos
	Game.entity_root.add_child(u)
	u.max_hp = float(desc.max_hp)
	u.hp = float(desc.hp)
	if u.body != null:
		u.body.rotation.y = float(desc.get("yaw", 0.0))
	if bool(desc.get("dead", false)):
		u.puppet_die()
	return u
