extends TestCase

const Network := preload("res://sim/systems/network.gd")
const Objectives := preload("res://sim/systems/objectives.gd")

const BENCH_DUCT := Vector2i(22, 2)
const COLD_DUCT := Vector2i(1, 17)  # (1,1) dans la chambre froide, décalée de 16 lignes


func test_rooms_are_placed_with_offsets() -> void:
	var w := new_world()
	eq(w.room_id_at(Vector2i(4, 3)), "bench_room")
	eq(w.room_id_at(COLD_DUCT), "cold_room")
	eq(w.floor_at(COLD_DUCT), 1)
	eq(w.terrain[w.idx(Vector2i(5, 14))], "void", "entre les salles : vide")
	check(not w.is_passable(Vector2i(5, 14)))
	eq(w.terrain[w.idx(COLD_DUCT)], "duct")


func test_duct_links_both_ends() -> void:
	var w := new_world()
	check(COLD_DUCT in w.neighbors(BENCH_DUCT))
	check(BENCH_DUCT in w.neighbors(COLD_DUCT))
	check(w.is_link(BENCH_DUCT, COLD_DUCT))
	eq(w.dist_map[w.idx(COLD_DUCT)], w.dist_map[w.idx(BENCH_DUCT)] + 1)


func test_reveal_stays_in_room_but_duct_reveals_other_end() -> void:
	var w := new_world()
	w.reveal(Vector2i(4, 12), 4)
	check(not w.is_revealed(Vector2i(4, 16)), "la révélation ne traverse pas le vide")
	w.reveal(BENCH_DUCT, 1)
	check(w.is_revealed(COLD_DUCT), "une bouche de gaine révèle l'autre extrémité")


func test_extend_through_duct_costs_more() -> void:
	var w := new_world()
	w.colonize(BENCH_DUCT)
	w.reveal(BENCH_DUCT, 1)
	var dist := mini(w.dist_map[w.idx(COLD_DUCT)], int(bal("network.distance_cap")))
	var expected := (bal("network.base_cost") + bal("network.cost_per_distance") * dist) * bal("network.duct_multiplier")
	near(Network.cost(w, COLD_DUCT, BENCH_DUCT), expected)
	check(w.apply_command({"type": "extend", "cell": [COLD_DUCT.x, COLD_DUCT.y]}).ok)
	eq(w.front[0].cell, COLD_DUCT)


func test_reach_room_objective() -> void:
	var w := new_world()
	var o := {"id": "t", "type": "reach_room", "params": {"room": "cold_room"}}
	check(not Objectives.is_met(w, o))
	w.colonize(Vector2i(3, 18))
	check(Objectives.is_met(w, o))


func test_pseudopod_traverses_duct() -> void:
	var w := new_world()
	eq(w.apply_command({"type": "pseudopod", "dir": [0, 0]}).reason, "no_link")
	w.colonize(Vector2i(21, 2))
	w.pseudopod = BENCH_DUCT
	check(w.apply_command({"type": "pseudopod", "dir": [0, 0]}).ok)
	eq(w.pseudopod, COLD_DUCT)
	check(w.is_revealed(Vector2i(2, 18)))


func test_new_mutations() -> void:
	var w := new_world()
	w.mutation_points = 10
	var cap0 := w.energy_cap()
	check(w.apply_command({"type": "mutate", "id": "reserve_granules"}).ok)
	near(w.energy_cap(), cap0 * 1.5)
	eq(w.apply_command({"type": "mutate", "id": "bioluminescence"}).reason, "requires")
	check(w.apply_command({"type": "mutate", "id": "thick_cords"}).ok)
	near(w.stat("transport.flow_per_thickness"), bal("transport.flow_per_thickness") * 1.5)
	check(w.apply_command({"type": "mutate", "id": "bioluminescence"}).ok)
	eq(int(round(w.stat("pseudopod.reveal_radius"))), 3)
	eq(w.apply_command({"type": "mutate", "id": "amylases"}).reason, "requires")
	check(w.apply_command({"type": "mutate", "id": "cellulases"}).ok)
	check(w.apply_command({"type": "mutate", "id": "amylases"}).ok)
	check(w.strain_unlocked("amylolytic"))


func test_cold_slows_until_psychrotolerance() -> void:
	var w := new_world()
	var starch := Vector2i(19, 18)
	near(w.env_factor("amylolytic", starch), bal("environment.off_range_factor"))
	w.mutation_points = 1
	w.apply_command({"type": "mutate", "id": "psychrotolerance"})
	near(w.env_factor("amylolytic", starch), 1.0)


func test_objective_targets() -> void:
	var w := new_world()
	var starch := Objectives.target_cells(w, {"type": "have_form", "params": {"strain": "amylolytic"}})
	eq(starch.size(), 6, "6 cases de milieu à l'amidon")
	for c in starch:
		eq(w.room_id_at(c), "cold_room")
		eq(w.terrain[w.idx(c)], "starch")
	var into := Objectives.target_cells(w, {"type": "reach_room", "params": {"room": "cold_room"}})
	eq(into, [COLD_DUCT])
	eq(Objectives.current(w).id, "first_form")
	w.objectives_done["first_form"] = true
	eq(Objectives.current(w).id, "reach_floor")


func test_every_objective_has_a_located_or_explicit_hint() -> void:
	var w := new_world()
	for o in w.data.objectives:
		var located: bool = not Objectives.target_cells(w, o).is_empty()
		check(located or o.type in ["accumulate", "network_size"], "objectif sans cible : " + o.id)
	for sub in w.data.differentiation:
		check(w.data.locale.has("sub." + sub), "substrat sans libellé : " + sub)
