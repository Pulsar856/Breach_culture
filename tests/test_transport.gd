extends TestCase

const Transport := preload("res://sim/systems/transport.gd")


## Ligne de réseau (5..x_end, 3) sur la paillasse, productrice glycolytique au bout.
func _line(x_end: int, strain: String = "glycolytic") -> SimWorld:
	var w := new_world()
	for x in range(5, x_end + 1):
		w.colonize(Vector2i(x, 3))
	w.units[w.idx(Vector2i(x_end, 3))] = {"strain": strain, "state": "active", "progress": 0.999}
	w.induced["eps_matrix"] = 0.0  # réserve le glucose : le noyau ne le consomme pas
	return w


func test_latency_grows_with_distance() -> void:
	var near_w := _line(5)
	var far_w := _line(9)
	var t_near := run_until(near_w, func(x): return x.stocks.glucose > 0.0, 500)
	var t_far := run_until(far_w, func(x): return x.stocks.glucose > 0.0, 500)
	check(t_near > 0 and t_far > t_near, "proche %d, loin %d" % [t_near, t_far])
	var hop := int(near_w.data.bal("transport.hop_interval_ticks"))
	check(t_far - t_near >= 4 * hop - hop, "≈ un saut par cycle : écart %d ticks" % (t_far - t_near))


func test_isolated_cell_keeps_its_buffer() -> void:
	var w := new_world()
	var c := Vector2i(15, 9)
	w.colonize(c)
	w.units[w.idx(c)] = {"strain": "glycolytic", "state": "active", "progress": 0.0}
	w.run(200)
	near(w.stocks.glucose, 0.0)
	check(Transport.buffer_total(w, w.idx(c)) > 0.0)


func test_core_cap_and_backpressure() -> void:
	# Eau : aucun consommateur ici, donc le stock du noyau sature.
	var w := _line(7, "hydrophilic")
	w.induced.erase("eps_matrix")
	var cap := Transport.stock_cap(w, "water")
	w.run(int(9.0 * 4.0 * float(w.data.strains.hydrophilic.produces.period) / w.dt))  # > 8 unités à ×0.25
	near(w.stocks.water, cap, 1e-6, "stock plafonné")
	var cell_cap := float(w.data.bal("transport.cell_capacity"))
	for x in range(5, 8):
		check(Transport.buffer_total(w, w.idx(Vector2i(x, 3))) <= cell_cap + 1e-6, "tampon borné en (%d,3)" % x)
	w.run(int(float(w.data.strains.hydrophilic.produces.period) / 0.25 / w.dt) + 5)
	check(w.buffers.is_empty(), "plus rien en transit une fois la production arrêtée")
	var u: Dictionary = w.units[w.idx(Vector2i(7, 3))]
	near(u.progress, 1.0, 1e-9, "la productrice attend (rétro-inhibition)")


func test_used_cord_thickens_unused_thins() -> void:
	var w := _line(7)
	w.colonize(Vector2i(4, 2))  # branche morte, sans flux
	var d0 := float(w.data.bal("transport.thickness_init"))
	w.run(600)
	check(w.thickness[w.idx(Vector2i(6, 3))] > d0, "cordon utilisé : %f" % w.thickness[w.idx(Vector2i(6, 3))])
	check(w.thickness[w.idx(Vector2i(4, 2))] < d0, "cordon inutile : %f" % w.thickness[w.idx(Vector2i(4, 2))])
	check(w.thickness[w.idx(Vector2i(4, 2))] >= float(w.data.bal("transport.thickness_min")))


func test_routing_prefers_thicker_parent() -> void:
	var w := new_world()
	# Carré : (5,3) et (4,4) sont tous deux à distance 1 du noyau ; (5,4) a les deux pour parents.
	for c in [Vector2i(5, 3), Vector2i(4, 4), Vector2i(5, 4)]:
		w.colonize(c)
	w.thickness[w.idx(Vector2i(4, 4))] = 2.5
	Transport.rebuild_tree(w)
	eq(w.parent[w.idx(Vector2i(5, 4))], w.idx(Vector2i(4, 4)))
	w.thickness[w.idx(Vector2i(5, 3))] = 2.9
	Transport.rebuild_tree(w)
	eq(w.parent[w.idx(Vector2i(5, 4))], w.idx(Vector2i(5, 3)))


func test_climbing_up_costs_eps() -> void:
	var w := new_world()
	# Descendre de la paillasse vers le sol est libre en EPS ; remonter coûte 1 EPS par niveau.
	for c in [Vector2i(4, 4), Vector2i(4, 5), Vector2i(4, 6), Vector2i(3, 6), Vector2i(2, 6)]:
		w.colonize(c)
		w.reveal(c, 1)
	w.stocks.eps = 0.0
	# (2,5) : paillasse (niv. 1) dont le seul voisin du réseau est (2,6), au sol.
	var r := w.apply_command({"type": "extend", "cell": [2, 5]})
	eq(r.reason, "climb_resource")
	w.stocks.eps = 1.0
	check(w.apply_command({"type": "extend", "cell": [2, 5]}).ok)
	near(w.stocks.eps, 0.0)
	# Même niveau : aucun EPS requis.
	check(w.apply_command({"type": "extend", "cell": [1, 6]}).ok)
