extends RefCounted

const Transport := preload("res://sim/systems/transport.gd")
## Production des formes actives, voies induites, budget énergétique du noyau.
##
## Ordre dans un tick : production -> exposition/induction -> voies -> noyau.
## Le noyau ne consomme que le glucose non réservé aux voies induites, sinon
## il affamerait systématiquement les voies (le stock serait toujours vidé).


static func step(w: SimWorld, dt: float) -> void:
	_produce(w, dt)
	_expose_and_induce(w)
	_run_pathways(w, dt)
	_core(w, dt)


static func _produce(w: SimWorld, dt: float) -> void:
	var keys := w.units.keys()
	keys.sort()
	for k in keys:
		var u: Dictionary = w.units[k]
		if u.state != "active":
			continue
		var p = w.data.strains[u.strain].get("produces")
		if p == null:
			continue
		var c := Vector2i(k % w.width, k / w.width)
		u.progress += dt * w.env_factor(u.strain, c) / float(p.period)
		while u.progress >= 1.0:
			# Rétro-inhibition : si le tampon local est plein, la production attend.
			if not Transport.deposit(w, k, p.resource, float(p.amount)):
				u.progress = 1.0
				break
			u.progress -= 1.0
			w.emit("produced", {"cell": c, "resource": p.resource, "amount": p.amount})


static func _expose_and_induce(w: SimWorld) -> void:
	for r in w.stocks:
		if w.stocks[r] > 0.0 and not w.seen.has(r):
			w.seen[r] = true
			w.emit("exposed", {"resource": r})
	var ids := w.data.pathways.keys()
	ids.sort()
	for pid in ids:
		if w.induced.has(pid):
			continue
		var p: Dictionary = w.data.pathways[pid]
		if p.get("unlock", "induction") != "induction":
			continue
		var all_seen := true
		for r in p.inputs:
			if not w.seen.has(r):
				all_seen = false
				break
		if all_seen:
			w.induced[pid] = 0.0
			w.emit("induced", {"pathway": pid})


## Cinétique : vitesse = floor + (1 - floor) × min_i(min(stock_i / besoin_i, 1)).
static func kinetics(w: SimWorld, p: Dictionary) -> float:
	var m := 1.0
	for r in p.inputs:
		m = minf(m, minf(w.stocks[r] / float(p.inputs[r]), 1.0))
	var fl := float(w.data.bal("kinetics.floor"))
	return fl + (1.0 - fl) * m


static func _run_pathways(w: SimWorld, dt: float) -> void:
	var ids := w.induced.keys()
	ids.sort()
	for pid in ids:
		var p: Dictionary = w.data.pathways[pid]
		var prog: float = minf(w.induced[pid] + dt * kinetics(w, p) / float(p.time), 1.0)
		var full: bool = w.stocks[p.output] + float(p.get("amount", 1)) > Transport.stock_cap(w, p.output) + 1e-9
		if prog >= 1.0 and _has_inputs(w, p) and not full:
			for r in p.inputs:
				w.stocks[r] -= float(p.inputs[r])
			w.stocks[p.output] += float(p.get("amount", 1))
			prog = 0.0
			w.emit("synthesized", {"pathway": pid, "resource": p.output})
		w.induced[pid] = prog


static func _has_inputs(w: SimWorld, p: Dictionary) -> bool:
	for r in p.inputs:
		if w.stocks[r] < float(p.inputs[r]):
			return false
	return true


static func reserved(w: SimWorld, res: String) -> float:
	var total := 0.0
	for pid in w.induced:
		total += float(w.data.pathways[pid].inputs.get(res, 0))
	return total


static func _core(w: SimWorld, dt: float) -> void:
	var gain := float(w.data.bal("energy.core_regen_per_s")) * dt
	var free_glucose := maxf(w.stocks.get("glucose", 0.0) - reserved(w, "glucose"), 0.0)
	var uptake := minf(free_glucose, float(w.data.bal("energy.glucose_uptake_per_s")) * dt)
	if uptake > 0.0:
		w.stocks["glucose"] -= uptake
		gain += uptake * float(w.data.bal("energy.glucose_to_energy"))
	w.energy = minf(w.energy + gain, w.energy_cap())
