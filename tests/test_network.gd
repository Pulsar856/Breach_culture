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
	near(Network.cost(w, Vector2i(5, 3), Vector2i(4, 3)), 4.0 + 0.5 * 1)
	# (4,6) depuis (4,5) : descente d'un niveau, distance 3 => ×2.
	near(Network.cost(w, Vector2i(4, 6), Vector2i(4, 5)), (4.0 + 0.5 * 3) * 2.0)


func test_throughput_limits_growth() -> void:
	var w := new_world()
	w.apply_command({"type": "extend", "cell": [5, 3]})   # coût 4.5
	var e0 := w.energy
	w.step()
	# Débit 6/s, dt 0.1 => 0.6 payé au plus par tick (+ régénération 0.1).
	near(e0 - w.energy, 0.6 - 0.1, 1e-6)
	var n := run_until(w, func(x): return x.is_network(Vector2i(5, 3)), 100)
	eq(n, 7, "4.5 / 0.6 => colonisé au 8e tick")


func test_growth_stalls_without_energy_but_resumes() -> void:
	var w := new_world()
	w.energy = 0.0
	w.apply_command({"type": "extend", "cell": [5, 3]})
	w.step()
	check(not w.is_network(Vector2i(5, 3)))
	check(run_until(w, func(x): return x.is_network(Vector2i(5, 3)), 400) > 0, "la régénération du noyau débloque la croissance")
