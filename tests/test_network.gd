extends TestCase

const Network := preload("res://sim/systems/network.gd")


func test_initial_state() -> void:
	var w := new_world()
	eq(w.network_size(), 1)
	check(w.is_network(w.core))
	check(w.is_revealed(Vector2i(4, 6)), "rayon de révélation initial = 3")
	check(not w.is_revealed(Vector2i(4, 7)))


func test_extend_requires_adjacency_and_revealed() -> void:
	var w := new_world()
	eq(w.apply_command({"type": "extend", "cell": [6, 3]}).reason, "not_adjacent")
	eq(w.apply_command({"type": "extend", "cell": [0, 0]}).reason, "not_passable")
	eq(w.apply_command({"type": "extend", "cell": [4, 3]}).reason, "already")
	check(w.apply_command({"type": "extend", "cell": [5, 3]}).ok)
	# Chaîner sur une case en cours de colonisation est permis.
	check(w.apply_command({"type": "extend", "cell": [6, 3]}).ok)


func test_cost_formula_and_climb() -> void:
	var w := new_world()
	# (5,3) : même niveau, distance 1.
	var b0 := bal("network.base_cost")
	var k := bal("network.cost_per_distance")
	var m := bal("network.climb_multiplier")
	near(Network.cost(w, Vector2i(5, 3), Vector2i(4, 3)), b0 + k * 1)
	# (4,6) depuis (4,5) : descente d'un niveau, distance 3 => ×m.
	near(Network.cost(w, Vector2i(4, 6), Vector2i(4, 5)), (b0 + k * 3) * m)


func test_throughput_limits_growth() -> void:
	var w := new_world()
	w.apply_command({"type": "extend", "cell": [5, 3]})
	var cost: float = w.front[0].cost
	var per_tick := bal("network.throughput_per_s") * w.dt
	var e0 := w.energy
	w.step()
	near(e0 - w.energy, per_tick - bal("energy.core_regen_per_s") * w.dt, 1e-6)
	var n := run_until(w, func(x): return x.is_network(Vector2i(5, 3)), 1000)
	eq(n, int(ceil(cost / per_tick)) - 1, "débit limitant : coût / débit par tick")


func test_growth_stalls_without_energy_but_resumes() -> void:
	var w := new_world()
	w.energy = 0.0
	w.apply_command({"type": "extend", "cell": [5, 3]})
	w.step()
	check(not w.is_network(Vector2i(5, 3)))
	check(run_until(w, func(x): return x.is_network(Vector2i(5, 3)), 400) > 0, "la régénération du noyau débloque la croissance")
