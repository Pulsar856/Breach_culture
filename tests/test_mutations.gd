extends TestCase


func test_points_and_prerequisites() -> void:
	var w := new_world()
	eq(w.apply_command({"type": "mutate", "id": "cellulases"}).reason, "points")
	w.mutation_points = 2
	eq(w.apply_command({"type": "mutate", "id": "climbing_matrix"}).reason, "requires")
	check(w.apply_command({"type": "mutate", "id": "thick_cords"}).ok)
	check(w.apply_command({"type": "mutate", "id": "climbing_matrix"}).ok)
	eq(w.mutation_points, 0)
	near(w.stat("network.throughput_per_s"), bal("network.throughput_per_s") * 1.5)
	near(w.stat("network.climb_multiplier"), bal("network.climb_multiplier") * 0.75)


func test_cellulases_unlock_paper() -> void:
	var w := new_world()
	var c := Vector2i(15, 9)
	w.colonize(c)
	eq(w.apply_command({"type": "pioneer", "cell": [15, 9], "strain": "cellulolytic"}).reason, "locked")
	w.mutation_points = 1
	w.apply_command({"type": "mutate", "id": "cellulases"})
	check(w.apply_command({"type": "pioneer", "cell": [15, 9], "strain": "cellulolytic"}).ok)


func test_shift_range_is_a_tradeoff() -> void:
	var w := new_world()
	# Sol : température 1. Glycolytique [1,3] => OK ; après psychrotolérance [0,2] => toujours OK.
	# Gélose : température 2 => OK avant et après ; une case à 3 deviendrait hors plage.
	w.mutation_points = 1
	w.apply_command({"type": "mutate", "id": "psychrotolerance"})
	eq(w.range_shift.temperature, -1)
	near(w.env_factor("glycolytic", Vector2i(4, 3)), 1.0)


func test_status_explains_why_unavailable() -> void:
	var w := new_world()
	var MutationsSystem := preload("res://sim/systems/mutations.gd")
	w.mutation_points = 5
	var st: Dictionary = MutationsSystem.status(w, "amylases")
	eq(st.state, "requires")
	eq(st.missing, ["cellulases"])
	w.apply_command({"type": "mutate", "id": "cellulases"})
	eq(MutationsSystem.status(w, "amylases").state, "available")
	eq(MutationsSystem.status(w, "cellulases").state, "owned")
	w.mutation_points = 1
	st = MutationsSystem.status(w, "amylases")
	eq(st.state, "points")
	eq(st.cost, 2)


func test_every_mutation_has_a_description() -> void:
	var d := game_data()
	for id in d.mutations:
		check(d.locale.has("mut.%s.desc" % id), "description absente : " + id)
		check(d.locale.has("mut.branch." + str(d.mutations[id].branch)), "branche sans libellé : " + id)
