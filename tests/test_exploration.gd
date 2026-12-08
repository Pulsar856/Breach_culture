extends TestCase


func test_pseudopod_reveals_and_costs() -> void:
	var w := new_world()
	var e0 := w.energy
	check(not w.is_revealed(Vector2i(4, 8)))
	for i in 3:
		check(w.apply_command({"type": "pseudopod", "dir": [0, 1]}).ok)
		w.run(2)
	eq(w.pseudopod, Vector2i(4, 6))
	check(w.is_revealed(Vector2i(4, 8)), "rayon 2 autour du pseudopode")
	check(w.energy < e0 + 0.6)


func test_cooldown() -> void:
	var w := new_world()
	check(w.apply_command({"type": "pseudopod", "dir": [1, 0]}).ok)
	eq(w.apply_command({"type": "pseudopod", "dir": [1, 0]}).reason, "cooldown")


func test_tether() -> void:
	var w := new_world()
	var reason := ""
	for i in 20:
		var r := w.apply_command({"type": "pseudopod", "dir": [1, 0]})
		w.run(2)
		if not r.ok:
			reason = r.reason
			break
	eq(reason, "tether")
	eq(w.pseudopod, Vector2i(10, 3), "attache de 6 cases depuis le noyau en (4,3)")


func test_walls_block() -> void:
	var w := new_world()
	for i in 3:
		w.apply_command({"type": "pseudopod", "dir": [0, -1]})
		w.run(2)
	eq(w.pseudopod, Vector2i(4, 1))
