extends SceneTree
## Rapport d'équilibrage : joue le plan scripté du chapitre 1 sur plusieurs graines
## et donne le temps de jeu de chaque objectif.
##   godot --headless --path . -s res://tools/balance_report.gd [-- --seeds=5 --csv=out.csv]
## Le joueur scripté est optimal : un humain qui explore met typiquement 1,5 à 2 fois plus.

func _init() -> void:
	var seeds := 5
	var csv_path := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seeds="):
			seeds = int(a.trim_prefix("--seeds="))
		elif a.begins_with("--csv="):
			csv_path = a.trim_prefix("--csv=")
	var data := GameData.load_from_dir("res://data")
	var plan: Array = load("res://tests/test_integration.gd").PLAN
	var rows := []
	var ids := []
	for o in data.objectives:
		ids.append(o.id)
	for s in range(1, seeds + 1):
		var w := SimWorld.create(data, "bench_room", s)
		var bot := SimBot.new(w, plan)
		var t_done := {}
		var e_min := w.energy
		while w.tick < 60000 and t_done.size() < ids.size():
			bot.tick()
			e_min = minf(e_min, w.energy)
			for e in w.drain_events():
				if e.type == "objective_done":
					t_done[e.id] = w.tick * w.dt
		var row := [s]
		for id in ids:
			row.append(t_done.get(id, -1.0))
		var dmax := 0.0
		for i in w.route_order:
			dmax = maxf(dmax, w.thickness[i])
		row.append_array([w.network_size(), dmax])
		rows.append(row)
	var header := "seed\t" + "\t".join(ids) + "\treseau\tD_max"
	print(header)
	for r in rows:
		var cells := PackedStringArray()
		for v in r:
			cells.append("%.0f" % v if v is float and v >= 10.0 else str(snappedf(v, 0.01)) if v is float else str(v))
		print("\t".join(cells))
	var tot := 0.0
	for r in rows:
		var m := 0.0
		for k in range(1, ids.size() + 1):
			m = maxf(m, r[k])
		tot += m
	print("\nFin du chapitre (moyenne) : %.1f min de jeu" % (tot / rows.size() / 60.0))
	if csv_path != "":
		var f := FileAccess.open(csv_path, FileAccess.WRITE)
		f.store_line(header.replace("\t", ","))
		for r in rows:
			f.store_line(",".join(r.map(func(v): return str(v))))
	quit()
