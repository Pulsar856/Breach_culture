extends TestCase

const Metabolism := preload("res://sim/systems/metabolism.gd")


func _activate(w: SimWorld, c: Vector2i, strain: String) -> void:
	w.colonize(c)
	w.units[w.idx(c)] = {"strain": strain, "state": "active", "progress": 0.0}


func test_pioneer_rules() -> void:
	var w := new_world()
	eq(w.apply_command({"type": "pioneer", "cell": [5, 3], "strain": "glycolytic"}).reason, "not_network")
	eq(w.apply_command({"type": "pioneer", "cell": [4, 3], "strain": "hydrophilic"}).reason, "strain_not_allowed")
	check(w.apply_command({"type": "pioneer", "cell": [4, 3], "strain": "glycolytic"}).ok)
	eq(w.apply_command({"type": "pioneer", "cell": [4, 3], "strain": "reserve"}).reason, "occupied")
	near(w.energy, bal("energy.start") - bal("pioneer.cost"))


func test_differentiation_time() -> void:
	var w := new_world()
	w.apply_command({"type": "pioneer", "cell": [4, 3], "strain": "glycolytic"})
	var t := float(w.data.strains.glycolytic.time)
	var n := run_until(w, func(x): return x.units[x.idx(Vector2i(4, 3))].state == "active", 2000)
	check(absi(n - int(t / w.dt)) <= 1, "%s s attendues, %d ticks" % [t, n])


func test_production_rate_in_range() -> void:
	var w := new_world()
	w.induced["eps_matrix"] = 0.0  # réserve 2 glucose : le noyau n'y touche pas
	_activate(w, Vector2i(4, 3), "glycolytic")  # sur le noyau : dépôt direct
	var period := float(w.data.strains.glycolytic.produces.period)
	w.run(int(2.0 * period / w.dt) + 5)
	near(w.stocks.glucose, 2.0, 1e-9)


func test_off_range_slows_not_kills() -> void:
	var w := new_world()
	# Hydrophile sur gélose : humidité 2 dans [2,3] => OK ; sur papier humidité 1 => hors plage.
	var c := Vector2i(15, 9)  # papier
	near(w.env_factor("hydrophilic", c), 0.25)
	near(w.env_factor("glycolytic", c), 1.0)
	_activate(w, c, "hydrophilic")
	var period := float(w.data.strains.hydrophilic.produces.period)
	w.run(int(period / 0.25 / w.dt) + 5)  # 1 unité à vitesse ×0.25 (case isolée : reste dans son tampon)
	near(w.buffers.get(w.idx(c), {}).get("water", 0.0), 1.0, 1e-9)


func test_kinetics_liebig() -> void:
	var w := new_world()
	var p: Dictionary = w.data.pathways.eps_matrix
	near(Metabolism.kinetics(w, p), 0.1)
	w.stocks.glucose = 1.0
	w.stocks.water = 1.0
	near(Metabolism.kinetics(w, p), 0.1 + 0.9 * 0.5)
	w.stocks.glucose = 5.0
	near(Metabolism.kinetics(w, p), 1.0)


func test_induction_requires_exposure_to_all_inputs() -> void:
	var w := new_world()
	w.stocks.glucose = 3.0
	w.step()
	check(not w.induced.has("eps_matrix"))
	w.stocks.water = 1.0
	w.step()
	check(w.induced.has("eps_matrix"))
	var ev := w.drain_events().filter(func(e): return e.type == "induced")
	eq(ev.size(), 1)


func test_pathway_synthesis() -> void:
	var w := new_world()
	w.stocks.glucose = 2.0
	w.stocks.water = 1.0
	w.step()  # induction
	var n := run_until(w, func(x): return x.stocks.eps >= 1.0, 200)
	var t := float(w.data.pathways.eps_matrix.time)
	check(n > 0 and n <= int(t / w.dt) + 1, "%s s à vitesse maximale : %d ticks" % [t, n])
	near(w.stocks.water, 0.0)


func test_core_spares_reserved_glucose() -> void:
	var w := new_world()
	w.induced["eps_matrix"] = 0.0
	w.stocks.glucose = 2.0
	w.energy = 0.0
	w.step()
	near(w.stocks.glucose, 2.0, 1e-9, "glucose réservé à la voie induite")


func test_reserve_trait_raises_cap() -> void:
	var w := new_world()
	var base := w.energy_cap()
	_activate(w, Vector2i(5, 3), "reserve")
	near(w.energy_cap(), base + 25.0)
