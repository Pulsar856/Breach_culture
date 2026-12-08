extends RefCounted
## Transport des ressources par les cordons + réseau adaptatif (inspiré de Tero et al. 2010).
##
## - Chaque case du réseau a un tampon local (ressources en transit) et une épaisseur D.
## - Les ressources remontent vers le noyau le long d'un arbre couvrant ; chaque saut prend
##   hop_interval_ticks, et une case ne laisse passer que flow_per_thickness × D par seconde.
## - Rétro-inhibition : quand le stock du noyau d'une ressource est plein, ses productrices
##   s'arrêtent (signal global, type quorum) ; une case pleine refuse aussi les entrées.
##   Ce qui arrive au noyau au-delà du plafond est perdu (dissipation), pour qu'une
##   ressource saturée n'engorge pas les cordons partagés avec les autres.
## - Adaptation : dD/dt = growth × flux − decay × (D − D_min), D ∈ [D_min, D_max].
##   Un cordon qui transporte s'épaissit, un cordon inutile s'amincit.
## - Routage : parmi les voisins plus proches du noyau, le parent est le plus épais.


static func stock_cap(w: SimWorld, res: String) -> float:
	return float(w.data.bal("storage.cap").get(res, 1e9))


static func buffer_total(w: SimWorld, i: int) -> float:
	var t := 0.0
	var b: Dictionary = w.buffers.get(i, {})
	for r in b:
		t += b[r]
	return t


## Dépose une ressource produite sur la case i. Renvoie false si elle est pleine.
static func deposit(w: SimWorld, i: int, res: String, amount: float) -> bool:
	if w.stocks[res] >= stock_cap(w, res) - 1e-9:
		return false
	if i == w.idx(w.core):
		if w.stocks[res] + amount > stock_cap(w, res) + 1e-9:
			return false
		w.stocks[res] += amount
		return true
	if buffer_total(w, i) + amount > float(w.data.bal("transport.cell_capacity")) + 1e-9:
		return false
	var b: Dictionary = w.buffers.get(i, {})
	b[res] = b.get(res, 0.0) + amount
	w.buffers[i] = b
	return true


## Recalcule l'arbre de routage (dérivé, non sauvegardé). Déterministe : BFS dans l'ordre DIRS,
## égalités d'épaisseur départagées par l'ordre des directions.
static func rebuild_tree(w: SimWorld) -> void:
	var n := w.width * w.height
	w.depth = PackedInt32Array()
	w.depth.resize(n)
	w.depth.fill(-1)
	w.parent = PackedInt32Array()
	w.parent.resize(n)
	w.parent.fill(-1)
	var root := w.idx(w.core)
	w.depth[root] = 0
	var order: Array = [root]
	var head := 0
	while head < order.size():
		var i: int = order[head]
		head += 1
		var c := Vector2i(i % w.width, i / w.width)
		for d in SimWorld.DIRS:
			var nc: Vector2i = c + d
			if w.is_network(nc) and w.depth[w.idx(nc)] < 0:
				w.depth[w.idx(nc)] = w.depth[i] + 1
				order.append(w.idx(nc))
	for i in order:
		if i == root:
			continue
		var c := Vector2i(i % w.width, i / w.width)
		var best := -1
		var best_t := -1.0
		for d in SimWorld.DIRS:
			var nc: Vector2i = c + d
			if not w.is_network(nc):
				continue
			var j := w.idx(nc)
			if w.depth[j] == w.depth[i] - 1 and w.thickness[j] > best_t:
				best_t = w.thickness[j]
				best = j
		w.parent[i] = best
	w.route_order = order
	w.tree_dirty = false


static func step(w: SimWorld, dt: float) -> void:
	if w.tree_dirty or w.tick % int(w.data.bal("transport.reroute_interval_ticks")) == 0:
		rebuild_tree(w)
	var hop := int(w.data.bal("transport.hop_interval_ticks"))
	var moved_by := {}
	if w.tick % hop == 0:
		var per_thick := float(w.data.bal("transport.flow_per_thickness")) * dt * hop
		var cell_cap := float(w.data.bal("transport.cell_capacity"))
		var root := w.idx(w.core)
		# Profondeur croissante : un parent se vide avant que ses enfants ne poussent,
		# et une ressource ne fait qu'un saut par cycle (latence ∝ distance).
		for i in w.route_order:
			if i == root or not w.buffers.has(i):
				continue
			var p: int = w.parent[i]
			if p < 0:
				continue
			var budget := per_thick * w.thickness[i]
			var b: Dictionary = w.buffers[i]
			var keys := b.keys()
			keys.sort()
			var moved := 0.0
			for r in keys:
				if budget <= 1e-9:
					break
				var room: float = 1e9 if p == root else cell_cap - buffer_total(w, p)
				var q := minf(minf(b[r], budget), maxf(room, 0.0))
				if q <= 1e-9:
					continue
				b[r] -= q
				if b[r] <= 1e-9:
					b.erase(r)
				budget -= q
				moved += q
				if p == root:
					w.stocks[r] = minf(w.stocks[r] + q, stock_cap(w, r))
				else:
					var pb: Dictionary = w.buffers.get(p, {})
					pb[r] = pb.get(r, 0.0) + q
					w.buffers[p] = pb
			if b.is_empty():
				w.buffers.erase(i)
			if moved > 0.0:
				moved_by[i] = moved / (dt * hop)
	_adapt(w, dt, moved_by, hop)


static func _adapt(w: SimWorld, dt: float, flux: Dictionary, hop: int) -> void:
	var g := float(w.data.bal("transport.growth"))
	var k := float(w.data.bal("transport.decay"))
	var dmin := float(w.data.bal("transport.thickness_min"))
	var dmax := float(w.data.bal("transport.thickness_max"))
	for i in w.route_order:
		if i == w.idx(w.core):
			continue
		var q := float(flux.get(i, 0.0)) if w.tick % hop == 0 else float(w.last_flux.get(i, 0.0))
		var d: float = w.thickness[i]
		d += (g * q - k * (d - dmin)) * dt
		w.thickness[i] = clampf(d, dmin, dmax)
	if w.tick % hop == 0:
		w.last_flux = flux
