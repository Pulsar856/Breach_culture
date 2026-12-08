extends RefCounted
## Pionnières et différenciation selon le substrat de la case.


static func place(w: SimWorld, c: Vector2i, strain_id: String) -> Dictionary:
	if not w.is_network(c):
		return SimWorld.fail("not_network")
	var sub = w.terrain_def(c).get("substrate")
	if sub == null:
		return SimWorld.fail("no_substrate")
	if w.units.has(w.idx(c)):
		return SimWorld.fail("occupied")
	if not strain_id in w.data.differentiation.get(sub, []):
		return SimWorld.fail("strain_not_allowed")
	if not w.strain_unlocked(strain_id):
		return SimWorld.fail("locked")
	var k := float(w.data.bal("pioneer.cost"))
	if w.energy < k:
		return SimWorld.fail("energy")
	w.energy -= k
	w.units[w.idx(c)] = {"strain": strain_id, "state": "differentiating", "progress": 0.0}
	w.emit("pioneer_placed", {"cell": c, "strain": strain_id})
	return SimWorld.ok()


## Les options offertes au joueur sur une case (vide si aucune).
static func options(w: SimWorld, c: Vector2i) -> Array:
	if not w.in_bounds(c):
		return []
	var sub = w.terrain_def(c).get("substrate")
	if sub == null:
		return []
	return w.data.differentiation.get(sub, []).duplicate()


static func step(w: SimWorld, dt: float) -> void:
	var keys := w.units.keys()
	keys.sort()
	for k in keys:
		var u: Dictionary = w.units[k]
		if u.state != "differentiating":
			continue
		var c := Vector2i(k % w.width, k / w.width)
		var t := float(w.data.strains[u.strain].time)
		u.progress += dt * w.env_factor(u.strain, c) / maxf(t, dt)
		if u.progress >= 1.0:
			u.state = "active"
			# Déphasage aléatoire (graine) : les productions ne tombent pas toutes au même tick.
			u.progress = w.rng.randf() * 0.5
			w.emit("differentiated", {"cell": c, "strain": u.strain})
