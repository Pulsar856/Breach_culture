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
