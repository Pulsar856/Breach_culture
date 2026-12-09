extends RefCounted
## Arbre de mutations : dépense de points, application des effets déclarés en données.


static func can_apply(w: SimWorld, id: String) -> Dictionary:
	if not w.data.mutations.has(id):
		return SimWorld.fail("unknown")
	if w.mutations.has(id):
		return SimWorld.fail("already")
	var m: Dictionary = w.data.mutations[id]
	for r in m.get("requires", []):
		if not w.mutations.has(r):
			return SimWorld.fail("requires")
	if w.mutation_points < int(m.cost):
		return SimWorld.fail("points")
	return SimWorld.ok()


## État affichable d'une mutation : {state: "owned"|"available"|"requires"|"points",
## missing: [ids de prérequis manquants], cost, points}.
static func status(w: SimWorld, id: String) -> Dictionary:
	var m: Dictionary = w.data.mutations[id]
	var missing := []
	for r in m.get("requires", []):
		if not w.mutations.has(r):
			missing.append(r)
	var st := "available"
	if w.mutations.has(id):
		st = "owned"
	elif not missing.is_empty():
		st = "requires"
	elif w.mutation_points < int(m.cost):
		st = "points"
	return {"state": st, "missing": missing, "cost": int(m.cost), "points": w.mutation_points}


static func apply(w: SimWorld, id: String) -> Dictionary:
	var chk := can_apply(w, id)
	if not chk.ok:
		return chk
	w.mutation_points -= int(w.data.mutations[id].cost)
	apply_effects(w, id)
	w.emit("mutated", {"id": id})
	return SimWorld.ok()


## Effets seuls (utilisé aussi au chargement d'une sauvegarde).
static func apply_effects(w: SimWorld, id: String) -> void:
	w.mutations[id] = true
	for e in w.data.mutations[id].get("effects", []):
		match e.type:
			"unlock_strain":
				w.unlocked_strains[e.strain] = true
			"multiply":
				w.stat_mult[e.stat] = float(w.stat_mult.get(e.stat, 1.0)) * float(e.value)
			"shift_range":
				w.range_shift[e.axis] = int(w.range_shift.get(e.axis, 0)) + int(e.delta)
			_:
				push_error("mutation %s : effet inconnu %s" % [id, e.type])
