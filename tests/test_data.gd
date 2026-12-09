extends TestCase


func test_shipped_data_is_valid() -> void:
	var d := GameData.load_from_dir("res://data")
	check(d.is_valid(), "\n".join(d.errors))
	check(d.rooms.has("bench_room") and d.rooms.has("cold_room"))
	check(d.buildings.has(str(d.bal("building"))))
	eq(d.bal("tick_rate"), 10.0)


func test_every_loc_key_exists() -> void:
	var d := game_data()
	var keys := []
	for group in [d.terrains, d.resources, d.strains, d.pathways, d.mutations, d.rooms]:
		for item in group.values():
			keys.append(item.name)
	for o in d.objectives:
		keys.append("obj." + o.id)
		keys.append_array(o.hints)
	for k in keys:
		check(d.locale.has(str(k).trim_prefix("loc:")), "clé de locale absente : " + str(k))


func test_broken_reference_is_reported() -> void:
	var src := "res://data"
	var dst := "user://broken_data"
	_copy_tree(src, dst)
	var f := FileAccess.open(dst + "/differentiation.json", FileAccess.WRITE)
	f.store_string('{"agar": ["glycolytic", "ghost"], "water": ["hydrophilic"], "cellulose": ["cellulolytic"]}')
	f.close()
	var d := GameData.load_from_dir(dst)
	check(not d.is_valid())
	check(", ".join(d.errors).contains("ghost"), "l'erreur doit nommer la souche fautive")


func test_malformed_json_is_reported() -> void:
	var dst := "user://malformed_data"
	_copy_tree("res://data", dst)
	var f := FileAccess.open(dst + "/resources.json", FileAccess.WRITE)
	f.store_string("[ { \"id\": \"glucose\", ")
	f.close()
	var d := GameData.load_from_dir(dst)
	check(not d.is_valid())


func _copy_tree(src: String, dst: String) -> void:
	DirAccess.make_dir_recursive_absolute(dst)
	var dir := DirAccess.open(src)
	for f in dir.get_files():
		DirAccess.copy_absolute(src + "/" + f, dst + "/" + f)
	for sub in dir.get_directories():
		_copy_tree(src + "/" + sub, dst + "/" + sub)
