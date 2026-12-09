extends RefCounted

const ExplorationSystem := preload("res://sim/systems/exploration.gd")
## Réseau de cordons : extension du front de colonisation.
##
## Coût d'une case = (base + k × distance au noyau) × multiplicateur d'escalade.
## Le stock d'énergie n'est pas le facteur limitant : le débit de transport l'est
## (throughput_per_s, réparti sur le front dans l'ordre des commandes).


static func cost(w: SimWorld, target: Vector2i, from: Vector2i) -> float:
	var dist := mini(maxi(w.dist_map[w.idx(target)], 0), int(w.data.bal("network.distance_cap")))
	var c := float(w.data.bal("network.base_cost")) + float(w.data.bal("network.cost_per_distance")) * dist
	if w.is_link(target, from):
		c *= float(w.data.bal("network.duct_multiplier"))
	var dlevel := absi(w.level_at(target) - w.level_at(from))
	if dlevel > 0:
		# Escalade : ×m par niveau franchi (m = 2 par défaut, réduit par mutation).
		c *= 1.0 + (w.stat("network.climb_multiplier") - 1.0) * dlevel
	return c


## Voisin colonisé (ou en cours) le moins coûteux pour atteindre `c`, ou (-1,-1).
static func best_parent(w: SimWorld, c: Vector2i) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d := 1 << 30
	for n in w.neighbors(c):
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
		w.invested[w.idx(f.cell)] = f.cost
		w.reveal(f.cell, 1)
		w.emit("colonized", {"cell": f.cell})


static func _in_front(w: SimWorld, c: Vector2i) -> bool:
	for f in w.front:
		if f.cell == c:
			return true
	return false


# --- Rétraction (sur commande du joueur uniquement) --------------------------------

## Cases qui seraient retirées en rétractant `c` : la case elle-même et tout ce qui
## ne serait plus relié au noyau sans elle. Renvoie {ok, reason, cells, refund}.
static func retract_preview(w: SimWorld, c: Vector2i) -> Dictionary:
	if not w.is_network(c):
		return {"ok": false, "reason": "not_network", "cells": [], "refund": 0.0}
	if c == w.core:
		return {"ok": false, "reason": "core", "cells": [], "refund": 0.0}
	# BFS depuis le noyau en évitant c : ce qui n'est pas atteint est retiré.
	var keep := {w.idx(w.core): true}
	var queue := [w.core]
	var head := 0
	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		for n in w.neighbors(cur):
			if n != c and w.is_network(n) and not keep.has(w.idx(n)):
				keep[w.idx(n)] = true
				queue.append(n)
	var cells := []
	var refund := 0.0
	for i in w.network.size():
		if w.network[i] == 1 and not keep.has(i):
			if w.units.has(i):
				return {"ok": false, "reason": "has_units", "cells": [], "refund": 0.0}
			cells.append(Vector2i(i % w.width, i / w.width))
			refund += w.invested[i]
	refund *= float(w.data.bal("network.retract_refund"))
	return {"ok": true, "reason": "", "cells": cells, "refund": refund}


static func retract(w: SimWorld, c: Vector2i) -> Dictionary:
	var p := retract_preview(w, c)
	if not p.ok:
		return SimWorld.fail(p.reason)
	for cell in p.cells:
		var i := w.idx(cell)
		w.network[i] = 0
		w.thickness[i] = 0.0
		w.invested[i] = 0.0
		w.buffers.erase(i)
		w.last_flux.erase(i)
	# Le front qui ne touche plus rien est abandonné (énergie déjà versée : remboursée au même taux).
	var kept := []
	var ratio := float(w.data.bal("network.retract_refund"))
	for f in w.front:
		var attached := false
		for n in w.neighbors(f.cell):
			if w.is_network(n):
				attached = true
		if attached:
			kept.append(f)
		else:
			p.refund += f.paid * ratio
	w.front = kept
	w.energy = minf(w.energy + p.refund, w.energy_cap())
	w.tree_dirty = true
	# Pseudopode hors d'attache : il se replie sur le noyau.
	if ExplorationSystem.tether_distance(w, w.pseudopod) > int(w.data.bal("pseudopod.tether")):
		w.pseudopod = w.core
	w.emit("retracted", {"cells": p.cells, "refund": p.refund})
	return SimWorld.ok()
