class_name GameData
extends RefCounted
## Contenu du jeu chargé depuis data/ (JSON). Aucune constante de gameplay ailleurs.
##
## Le chargement ne lève pas d'exception : il remplit `errors`. Un jeu de données
## avec des erreurs ne doit pas être utilisé (cf. is_valid()).

var balance: Dictionary = {}
var axes: Array = []
var terrains: Dictionary = {}        # id -> def
var resources: Dictionary = {}       # id -> def
var strains: Dictionary = {}         # id -> def
var differentiation: Dictionary = {} # substrat -> [strain ids]
var pathways: Dictionary = {}        # id -> def
var mutations: Dictionary = {}       # id -> def
var objectives: Array = []           # ordre du fichier conservé
var rooms: Dictionary = {}           # id -> def
var buildings: Dictionary = {}       # id -> def
var locale: Dictionary = {}
var errors: PackedStringArray = []


static func load_from_dir(dir: String = "res://data") -> GameData:
	var d := GameData.new()
	d.balance = d._read(dir + "/balance.json", {})
	var env: Dictionary = d._read(dir + "/environment.json", {})
	d.axes = env.get("axes", [])
	d.terrains = d._index(env.get("terrains", []), "environment.terrains")
	d.resources = d._index(d._read(dir + "/resources.json", []), "resources")
	d.strains = d._index(d._read(dir + "/strains.json", []), "strains")
	d.differentiation = d._read(dir + "/differentiation.json", {})
	d.pathways = d._index(d._read(dir + "/pathways.json", []), "pathways")
	d.mutations = d._index(d._read(dir + "/mutations.json", []), "mutations")
	d.objectives = d._read(dir + "/objectives.json", [])
	d.locale = d._read(dir + "/locale/fr.json", {})
	d.rooms = d._read_dir(dir + "/rooms")
	d.buildings = d._read_dir(dir + "/buildings")
	d._validate()
	return d


func _read_dir(path: String) -> Dictionary:
	var out := {}
	var da := DirAccess.open(path)
	if da == null:
		errors.append("%s : dossier introuvable" % path)
		return out
	var names := da.get_files()
	names.sort()
	for f in names:
		if f.ends_with(".json"):
			var item: Dictionary = _read(path + "/" + f, {})
			if item.has("id"):
				out[item.id] = item
	return out


func has_bal(path: String) -> bool:
	var cur: Variant = balance
	for k in path.split("."):
		if typeof(cur) != TYPE_DICTIONARY or not (cur as Dictionary).has(k):
			return false
		cur = cur[k]
	return true


func is_valid() -> bool:
	return errors.is_empty()


## Valeur d'équilibrage par chemin pointé, ex. "network.base_cost".
func bal(path: String) -> Variant:
	var cur: Variant = balance
	for k in path.split("."):
		if typeof(cur) != TYPE_DICTIONARY or not (cur as Dictionary).has(k):
			push_error("balance.json : clé absente " + path)
			return null
		cur = cur[k]
	return cur


## Texte localisé ; accepte "loc:clé" ou "clé".
func text(key: String) -> String:
	var k := key.trim_prefix("loc:")
	return locale.get(k, k)


# --- interne -----------------------------------------------------------------

func _read(path: String, fallback: Variant) -> Variant:
	if not FileAccess.file_exists(path):
		errors.append("%s: fichier introuvable" % path)
		return fallback
	var txt := FileAccess.get_file_as_string(path)
	var json := JSON.new()
	if json.parse(txt) != OK:
		errors.append("%s:%d: %s" % [path, json.get_error_line(), json.get_error_message()])
		return fallback
	if typeof(json.data) != typeof(fallback):
		errors.append("%s: type racine inattendu" % path)
		return fallback
	return json.data


func _index(arr: Array, label: String) -> Dictionary:
	var out := {}
	for item in arr:
		if typeof(item) != TYPE_DICTIONARY or not item.has("id"):
			errors.append("%s: entrée sans id" % label)
			continue
		if out.has(item.id):
			errors.append("%s: id dupliqué '%s'" % [label, item.id])
		out[item.id] = item
	return out


func _validate() -> void:
	# Contrôles de cohérence minimaux au chargement. Le validateur complet
	# (schémas, atteignabilité des objectifs) est tools/validate_data.py.
	for t in terrains.values():
		var sub = t.get("substrate")
		if sub != null and not differentiation.has(sub):
			errors.append("terrain %s: substrat '%s' absent de differentiation.json" % [t.id, sub])
	for sub in differentiation:
		for s in differentiation[sub]:
			if not strains.has(s):
				errors.append("differentiation[%s]: souche inconnue '%s'" % [sub, s])
	for s in strains.values():
		var p = s.get("produces")
		if p != null and not resources.has(p.get("resource", "")):
			errors.append("strain %s: ressource produite inconnue" % s.id)
		if s.has("requires") and not mutations.has(s.requires):
			errors.append("strain %s: mutation requise inconnue '%s'" % [s.id, s.requires])
		for axis in s.get("env", {}):
			if not axis in axes:
				errors.append("strain %s: axe inconnu '%s'" % [s.id, axis])
	for p in pathways.values():
		for r in p.get("inputs", {}):
			if not resources.has(r):
				errors.append("pathway %s: intrant inconnu '%s'" % [p.id, r])
		if not resources.has(p.get("output", "")):
			errors.append("pathway %s: produit inconnu" % p.id)
	for m in mutations.values():
		for r in m.get("requires", []):
			if not mutations.has(r):
				errors.append("mutation %s: prérequis inconnu '%s'" % [m.id, r])
		for e in m.get("effects", []):
			if e.get("type") == "unlock_strain" and not strains.has(e.get("strain", "")):
				errors.append("mutation %s: souche inconnue" % m.id)
			if e.get("type") == "multiply" and not has_bal(str(e.get("stat", ""))):
				errors.append("mutation %s: statistique inconnue '%s'" % [m.id, e.get("stat")])
	for o in objectives:
		var prm: Dictionary = o.get("params", {})
		match o.get("type"):
			"have_form":
				if not strains.has(prm.get("strain", "")):
					errors.append("objective %s: souche inconnue" % o.id)
			"reach_terrain":
				if not terrains.has(prm.get("terrain", "")):
					errors.append("objective %s: terrain inconnu" % o.id)
			"accumulate":
				if not resources.has(prm.get("resource", "")):
					errors.append("objective %s: ressource inconnue" % o.id)
			"reach_room":
				if not rooms.has(prm.get("room", "")):
					errors.append("objective %s: salle inconnue" % o.id)
			"reach_level", "network_size":
				pass
			_:
				errors.append("objective %s: type inconnu '%s'" % [o.get("id", "?"), o.get("type")])
	for room in rooms.values():
		_validate_room(room)
	for b in buildings.values():
		_validate_building(b)
	if not buildings.has(str(balance.get("building", ""))):
		errors.append("balance.building : bâtiment inconnu")


func _validate_room(room: Dictionary) -> void:
	var tiles: Array = room.get("tiles", [])
	var levels: Array = room.get("levels", [])
	if tiles.is_empty() or tiles.size() != levels.size():
		errors.append("room %s: tiles/levels de tailles différentes" % room.id)
		return
	var w: int = tiles[0].length()
	for y in tiles.size():
		if tiles[y].length() != w or levels[y].length() != w:
			errors.append("room %s: ligne %d de largeur incohérente" % [room.id, y])
			return
		for ch in tiles[y]:
			var tid = room.legend.get(ch)
			if tid == null or not terrains.has(tid):
				errors.append("room %s: symbole '%s' sans terrain" % [room.id, ch])
	if room.has("core"):
		var c: Array = room.core
		if not _local_ok(room, c):
			errors.append("room %s: position du noyau invalide" % room.id)


func _local_ok(room: Dictionary, c: Array) -> bool:
	if c.size() != 2 or c[0] < 0 or c[1] < 0 or c[0] >= room.tiles[0].length() or c[1] >= room.tiles.size():
		return false
	return terrains.get(room.legend.get(room.tiles[int(c[1])][int(c[0])]), {}).get("passable", false)


func _validate_building(b: Dictionary) -> void:
	for e in b.get("rooms", []):
		if not rooms.has(e.get("room", "")):
			errors.append("building %s: salle inconnue '%s'" % [b.id, e.get("room")])
			return
	var core_room: Dictionary = rooms.get(b.get("core_room", ""), {})
	if not core_room.has("core"):
		errors.append("building %s: la salle du noyau n'a pas de noyau" % b.id)
	for l in b.get("links", []):
		for end in [l.a, l.b]:
			if not rooms.has(end.room) or not _local_ok(rooms[end.room], end.cell):
				errors.append("building %s: extrémité de gaine invalide %s" % [b.id, end])
