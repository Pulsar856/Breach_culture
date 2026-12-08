extends RefCounted
## Réseau de cordons : extension du front de colonisation.
##
## Coût d'une case = (base + k × distance au noyau) × multiplicateur d'escalade.
## Le stock d'énergie n'est pas le facteur limitant : le débit de transport l'est
## (throughput_per_s, réparti sur le front dans l'ordre des commandes).


static func cost(w: SimWorld, target: Vector2i, from: Vector2i) -> float:
	var dist := absi(target.x - w.core.x) + absi(target.y - w.core.y)
	var c := float(w.data.bal("network.base_cost")) + float(w.data.bal("network.cost_per_distance")) * dist
	var dlevel := absi(w.level_at(target) - w.level_at(from))
	if dlevel > 0:
		# Escalade : ×m par niveau franchi (m = 2 par défaut, réduit par mutation).
		c *= 1.0 + (w.stat("network.climb_multiplier") - 1.0) * dlevel
	return c


## Voisin colonisé (ou en cours) le moins coûteux pour atteindre `c`, ou (-1,-1).
static func best_parent(w: SimWorld, c: Vector2i) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d := 1 << 30
	for d in SimWorld.DIRS:
		var n: Vector2i = c + d
		if w.is_network(n) or _in_front(w, n):
			var dl := absi(w.level_at(n) - w.level_at(c))
			if dl < best_d:
				best_d = dl
				best = n
	return best


static func extend(w: SimWorld, c: Vector2i) -> Dictionary:
	if not w.in_bounds(c) or not w.is_passable(c):
		return SimWorld.fail("not_passable")
	if not w.is_revealed(c):
		return SimWorld.fail("not_revealed")
	if w.is_network(c) or _in_front(w, c):
		return SimWorld.fail("already")
	var parent := best_parent(w, c)
	if parent.x < 0:
		return SimWorld.fail("not_adjacent")
	var k := cost(w, c, parent)
	# Monter exige de la matrice d'adhésion (EPS), en plus du coût d'escalade.
	var up := w.level_at(c) - w.level_at(parent)
	if up > 0:
		var res := str(w.data.bal("network.climb_up_resource"))
		var need := float(w.data.bal("network.climb_up_amount")) * up
		if w.stocks.get(res, 0.0) < need - 1e-9:
			return SimWorld.fail("climb_resource")
		w.stocks[res] -= need
	w.front.append({"cell": c, "paid": 0.0, "cost": k})
	w.emit("front_added", {"cell": c, "cost": k})
	return SimWorld.ok()


static func step(w: SimWorld, dt: float) -> void:
	if w.front.is_empty():
		return
	var budget := w.stat("network.throughput_per_s") * dt
	var done := []
	for f in w.front:
		if budget <= 0.0 or w.energy <= 0.0:
			break
		var pay := minf(minf(f.cost - f.paid, budget), w.energy)
		f.paid += pay
		budget -= pay
		w.energy -= pay
		if f.paid >= f.cost - 1e-9:
			done.append(f)
	for f in done:
		w.front.erase(f)
		w.colonize(f.cell)
		w.reveal(f.cell, 1)
		w.emit("colonized", {"cell": f.cell})


static func _in_front(w: SimWorld, c: Vector2i) -> bool:
	for f in w.front:
		if f.cell == c:
			return true
	return false
