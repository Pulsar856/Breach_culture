extends SceneTree
## Rapport d'équilibrage : joue le plan scripté du chapitre 1 sur plusieurs graines
## et donne le temps de jeu de chaque objectif.
##   godot --headless --path . -s res://tools/balance_report.gd [-- --seeds=5 --csv=out.csv
##        --set network.throughput_per_s=2 --set strains.glycolytic.time=10]
## --set modifie une valeur de données avant la partie (balance.json par défaut ; préfixes
## strains., pathways., mutations. pour les autres fichiers). Utilisé par tools/sweep.py.
## Le joueur scripté est optimal : un humain qui explore met typiquement 1,5 à 2 fois plus.

func _init() -> void:
	var seeds := 5
	var csv_path := ""
	var overrides := []
	var args := OS.get_cmdline_user_args()
	var ai := 0
	while ai < args.size():
		var a: String = args[ai]
		if a.begins_with("--seeds="):
			seeds = int(a.trim_prefix("--seeds="))
		elif a.begins_with("--csv="):
			csv_path = a.trim_prefix("--csv=")
		elif a == "--set" and ai + 1 < args.size():
			ai += 1
			overrides.append(args[ai])
		elif a.begins_with("--set="):
			overrides.append(a.trim_prefix("--set="))
		ai += 1
	var data := GameData.load_from_dir("res://data")
	for o in overrides:
		if not _override(data, o):
			printerr("--set invalide : " + o)
			quit(2)
			return
	var plan: Array = load("res://tests/test_integration.gd").PLAN
	var rows := []
	var ids := []
	for o in data.objectives:
		ids.append(o.id)
	for s in range(1, seeds + 1):
		var w := SimWorld.create(data, str(data.bal("building")), s)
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


## "a.b.c=v" : écrit v (nombre) dans le dictionnaire de données visé.
func _override(data: GameData, spec: String) -> bool:
	var parts := spec.split("=")
	if parts.size() != 2 or not parts[1].is_valid_float():
		return false
	var path := parts[0].split(".")
	var root: Variant = data.balance
	if path[0] in ["strains", "pathways", "mutations"]:
		root = data.get(path[0])
		path = path.slice(1)
	var cur: Variant = root
	for i in path.size() - 1:
		if typeof(cur) != TYPE_DICTIONARY or not cur.has(path[i]):
			return false
		cur = cur[path[i]]
	if typeof(cur) != TYPE_DICTIONARY or not cur.has(path[-1]):
		return false
	cur[path[-1]] = float(parts[1])
	return true
