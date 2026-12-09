extends RefCounted
## Objectifs : les types sont du code, les instances sont des données (objectives.json).


static func step(w: SimWorld) -> void:
	for o in w.data.objectives:
		if w.objectives_done.has(o.id):
			continue
		if is_met(w, o):
			w.objectives_done[o.id] = true
			var pts := int(o.get("reward", {}).get("mutation_points", 0))
			w.mutation_points += pts
			w.emit("objective_done", {"id": o.id, "points": pts})


static func is_met(w: SimWorld, o: Dictionary) -> bool:
	var prm: Dictionary = o.get("params", {})
	match o.type:
		"have_form":
			for u in w.units.values():
				if u.strain == prm.strain and u.state == "active":
					return true
			return false
		"reach_terrain":
			for i in w.network.size():
				if w.network[i] == 1 and w.terrain[i] == prm.terrain:
					return true
			return false
		"reach_level":
			for i in w.network.size():
				if w.network[i] == 1 and w.level[i] == int(prm.level):
					return true
			return false
		"reach_room":
			for i in w.network.size():
				if w.network[i] == 1 and w.room_of[i] >= 0 and w.rooms[w.room_of[i]].id == prm.room:
					return true
			return false
		"accumulate":
			return w.stocks.get(prm.resource, 0.0) >= float(prm.amount)
		"network_size":
			return w.network_size() >= int(prm.size)
	return false


## Cases qui permettent de remplir l'objectif (repères visuels, indices). Vide si l'objectif
## n'a pas de lieu précis (accumulate, network_size).
static func target_cells(w: SimWorld, o: Dictionary) -> Array:
	var prm: Dictionary = o.get("params", {})
	var out := []
	match o.type:
		"have_form":
			var subs := []
			for sub in w.data.differentiation:
				if prm.strain in w.data.differentiation[sub]:
					subs.append(sub)
			for i in w.terrain.size():
				if w.data.terrains[w.terrain[i]].get("substrate") in subs:
					out.append(Vector2i(i % w.width, i / w.width))
		"reach_terrain":
			for i in w.terrain.size():
				if w.terrain[i] == prm.terrain:
					out.append(Vector2i(i % w.width, i / w.width))
		"reach_level":
			for i in w.level.size():
				if w.level[i] == int(prm.level) and w.room_of[i] >= 0 and bool(w.data.terrains[w.terrain[i]].passable):
					out.append(Vector2i(i % w.width, i / w.width))
		"reach_room":
			# Entrées de la salle : bouches de gaine qui y mènent.
			for i in w.links:
				for other in w.links[i]:
					if w.room_id_at(other) == prm.room:
						out.append(other)
	return out


## Premier objectif non rempli (celui que l'interface met en avant), ou {}.
static func current(w: SimWorld) -> Dictionary:
	for o in w.data.objectives:
		if not w.objectives_done.has(o.id):
			return o
	return {}
