extends SceneTree
## Lance tous les tests headless :
##   godot --headless --path . -s res://tests/run_tests.gd
## Code de sortie 0 si tout passe, 1 sinon.


func _init() -> void:
	var total := 0
	var failed := 0
	var dir := DirAccess.open("res://tests")
	var files := dir.get_files()
	files.sort()
	for f in files:
		if not (f.begins_with("test_") and f.ends_with(".gd")) or f == "test_case.gd":
			continue
		var script: GDScript = load("res://tests/" + f)
		var names := []
		for m in script.get_script_method_list():
			if str(m.name).begins_with("test_"):
				names.append(m.name)
		names.sort()
		for n in names:
			var inst: TestCase = script.new()
			inst._current = "%s::%s" % [f.get_basename(), n]
			inst.call(n)
			total += 1
			if inst.failures.is_empty():
				print("  ok   ", inst._current)
			else:
				failed += 1
				print("  FAIL ", inst._current)
				for msg in inst.failures:
					print("       ", msg)
	print("\n%d tests, %d échec(s)" % [total, failed])
	quit(1 if failed > 0 else 0)
