extends TestCase
## Partie scriptée complète du chapitre 1 (tranche verticale) + déterminisme + sauvegarde.

const PLAN := [
	{"pioneer": [4, 3], "strain": "glycolytic"},
	{"goto": [4, 6]}, {"goto": [9, 6]}, {"goto": [9, 11]},
	{"pioneer": [9, 11], "strain": "hydrophilic"},
	{"wait": "make_eps"},
	{"mutate": "cellulases"},
	{"goto": [15, 9]},
	{"pioneer": [15, 9], "strain": "cellulolytic"},
	{"goto": [14, 4]},
	{"wait": "reach_shelf"},
	{"goto": [22, 2]},            # bouche de la gaine (niveau 2)
	{"goto": [2, 17]},            # chambre froide, à l'étage
	{"mutate": "amylases"},
	{"mutate": "psychrotolerance"},
	{"goto": [12, 18]},           # milieu à l'amidon, sur étagère réfrigérée
	{"pioneer": [12, 18], "strain": "amylolytic"},
	{"wait": "digest_starch"},
]
const MAX_TICKS := 60000  # 100 min de jeu


func _play(seed_value: int, ticks: int = MAX_TICKS) -> SimWorld:
	var w := new_world(seed_value)
	var bot := SimBot.new(w, PLAN)
	for i in ticks:
		if not bot.tick() and w.objectives_done.size() == w.data.objectives.size():
			break
	return w


func test_chapter_one_is_completable() -> void:
	var w := _play(1)
	for o in w.data.objectives:
		check(w.objectives_done.has(o.id), "objectif non atteint : " + o.id)
	check(w.tick < MAX_TICKS)
	print("       chapitre 1 terminé en %d ticks (%.1f min de jeu)" % [w.tick, w.tick * w.dt / 60.0])


func test_same_seed_same_state() -> void:
	eq(_play(7, 3000).state_hash(), _play(7, 3000).state_hash())


func test_seed_matters() -> void:
	check(_play(7, 3000).state_hash() != _play(8, 3000).state_hash())


func test_replay_from_command_log() -> void:
	var a := _play(11, 2500)
	var b := new_world(11)
	var log := a.command_log.duplicate(true)
	var k := 0
	while b.tick < a.tick:
		while k < log.size() and int(log[k][0]) == b.tick:
			check(b.apply_command(log[k][1]).ok, "commande rejouée refusée")
			k += 1
		b.step()
	eq(b.state_hash(), a.state_hash())


func test_save_roundtrip_and_continue() -> void:
	var a := _play(5, 1500)
	var saved := JSON.stringify(a.to_dict(), "", true, true)
	var parsed: Dictionary = JSON.parse_string(saved)
	var b := SimWorld.from_dict(a.data, parsed)
	eq(b.state_hash(), a.state_hash())
	a.run(500)
	b.run(500)
	eq(b.state_hash(), a.state_hash(), "la partie rechargée diverge")


## Rythme du chapitre 1 (bot scripté ≈ 2/3 du temps d'un humain, cible humaine ≈ 15 min) :
## pas plus de 2 objectifs dans la première minute, pas de creux > 3 min, total 8–13 min.
func test_chapter_one_pacing() -> void:
	var w := new_world(1)
	var bot := SimBot.new(w, PLAN)
	var times: Array[float] = []
	while w.tick < MAX_TICKS and times.size() < w.data.objectives.size():
		bot.tick()
		for e in w.drain_events():
			if e.type == "objective_done":
				times.append(w.tick * w.dt)
	eq(times.size(), w.data.objectives.size(), "chapitre incomplet")
	times.sort()
	var early := times.filter(func(t): return t < 60.0).size()
	check(early <= 2, "%d objectifs dans la première minute" % early)
	var prev := 0.0
	for t in times:
		check(t - prev <= 180.0, "creux de %.1f min avant t=%.1f min" % [(t - prev) / 60.0, t / 60.0])
		prev = t
	var total := times[-1] / 60.0
	check(total >= 8.0 and total <= 13.0, "durée du chapitre hors cible : %.1f min" % total)
